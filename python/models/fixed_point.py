"""
Bit-Accurate Fixed-Point Arithmetic and Quantization Engine
Supports word-lengths B in {8, 10, 12, 14, 16} bits with signed two's complement arithmetic.
Includes dynamic operand masking, saturation, convergent rounding, and fixed-point FFT/IFFT.
"""

import numpy as np


class FixedPointQuantizer:
    """
    Fixed-point quantizer representing numbers in signed two's complement Q_{I.F}.
    Total word-length B = 1 (sign) + I (integer) + F (fractional).
    Standard configuration for baseband: I = 2 (range [-2.0, 2.0 - 2^-F)), F = B - 1 - I.
    """

    def __init__(self, total_bits: int = 16, int_bits: int = 2, round_mode: str = "round", overflow_mode: str = "saturate"):
        self.set_precision(total_bits, int_bits, round_mode, overflow_mode)

    def set_precision(self, total_bits: int, int_bits: int = 2, round_mode: str = "round", overflow_mode: str = "saturate"):
        if total_bits not in [8, 10, 12, 14, 16]:
            raise ValueError(f"Unsupported word-length {total_bits}. Supported: 8, 10, 12, 14, 16.")
        self.total_bits = total_bits
        self.int_bits = int_bits
        self.frac_bits = total_bits - 1 - int_bits
        if self.frac_bits < 0:
            raise ValueError("Integer bits exceed word-length.")
        self.round_mode = round_mode  # "round" (nearest) or "trunc"
        self.overflow_mode = overflow_mode  # "saturate" or "wrap"

        self.scale = 2.0 ** self.frac_bits
        self.min_int = -(1 << (self.total_bits - 1))
        self.max_int = (1 << (self.total_bits - 1)) - 1
        self.min_val = self.min_int / self.scale
        self.max_val = self.max_int / self.scale
        self.step_size = 1.0 / self.scale

    def quantize_real(self, x: np.ndarray) -> np.ndarray:
        """Quantizes real floating-point values into fixed-point values."""
        x_scaled = x * self.scale
        if self.round_mode == "round":
            x_int = np.round(x_scaled)
        else:
            x_int = np.floor(x_scaled)

        if self.overflow_mode == "saturate":
            x_int = np.clip(x_int, self.min_int, self.max_int)
        else:  # wrap (two's complement overflow)
            x_int = ((x_int - self.min_int) % (1 << self.total_bits)) + self.min_int

        return x_int / self.scale

    def quantize_complex(self, z: np.ndarray) -> np.ndarray:
        """Quantizes real and imaginary components independently."""
        z = np.asarray(z, dtype=np.complex128)
        re_q = self.quantize_real(z.real)
        im_q = self.quantize_real(z.imag)
        return re_q + 1j * im_q

    def apply_operand_mask(self, val_16bit: np.ndarray, active_bits: int) -> np.ndarray:
        """
        Hardware operand masking:
        In a 16-bit register datapath, masks out the lower (16 - active_bits) bits to zero.
        Suppresses switching activity on unneeded lower bit-slices.
        """
        if active_bits >= 16:
            return val_16bit

        mask_shift = 16 - active_bits
        # Scale to 16-bit integer representation
        scale_16 = 2.0 ** (16 - 1 - self.int_bits)
        val_int = np.round(val_16bit * scale_16).astype(np.int64)
        # Clear lower bits
        mask = ~((1 << mask_shift) - 1)
        val_masked = val_int & mask
        return val_masked / scale_16

    def complex_mult(self, a: np.ndarray, b: np.ndarray) -> np.ndarray:
        """
        Bit-accurate fixed-point complex multiplication:
        (a_r + j a_i) * (b_r + j b_i) = (a_r*b_r - a_i*b_i) + j(a_r*b_i + a_i*b_r).
        Quantizes each product and intermediate summation.
        """
        p1 = self.quantize_real(a.real * b.real)
        p2 = self.quantize_real(a.imag * b.imag)
        p3 = self.quantize_real(a.real * b.imag)
        p4 = self.quantize_real(a.imag * b.real)
        re = self.quantize_real(p1 - p2)
        im = self.quantize_real(p3 + p4)
        return re + 1j * im


class FixedPointFFT64:
    """
    Bit-accurate 64-point Radix-2 Decimation-In-Time (DIT) FFT / IFFT.
    Matches the synthesizable SystemVerilog butterfly datapath.
    Includes stage-by-stage dynamic precision and conditional 1-bit right-shift scaling.
    """

    def __init__(self, quantizer: FixedPointQuantizer):
        self.q = quantizer
        self.N = 64
        self.num_stages = int(np.log2(self.N))  # 6 stages

        # Precompute quantized twiddle factors W_N^k = exp(-j * 2*pi*k / N)
        k = np.arange(self.N // 2)
        twiddles_flt = np.exp(-1j * 2.0 * np.pi * k / self.N)
        # Twiddle factors are in range [-1, 1], represented in fixed-point
        self.twiddles = self.q.quantize_complex(twiddles_flt)

    def _bit_reverse(self, x: np.ndarray) -> np.ndarray:
        """Bit-reversal permutation for 64 points."""
        indices = np.arange(self.N)
        rev_indices = np.zeros(self.N, dtype=int)
        for i in range(self.N):
            b = bin(i)[2:].zfill(self.num_stages)
            rev_indices[i] = int(b[::-1], 2)
        return x[rev_indices]

    def forward_fft(self, x: np.ndarray, scale_each_stage: bool = True) -> np.ndarray:
        """
        Computes 64-point forward FFT with fixed-point arithmetic.
        """
        x_q = self.q.quantize_complex(x)
        A = self._bit_reverse(x_q)

        # 6 Butterfly stages
        for stage in range(1, self.num_stages + 1):
            m = 1 << stage          # Sub-transform size: 2, 4, 8, 16, 32, 64
            m2 = m >> 1             # Half size: 1, 2, 4, 8, 16, 32
            twiddle_step = self.N // m

            for k in range(0, self.N, m):
                for j in range(m2):
                    twiddle_idx = j * twiddle_step
                    W = self.twiddles[twiddle_idx]

                    # Butterfly inputs
                    u = A[k + j]
                    t = self.q.complex_mult(A[k + j + m2], W)

                    # Butterfly outputs
                    val_top = u + t
                    val_bot = u - t

                    if scale_each_stage:
                        # 1-bit right shift scaling to prevent overflow
                        val_top = val_top * 0.5
                        val_bot = val_bot * 0.5

                    A[k + j] = self.q.quantize_complex(val_top)
                    A[k + j + m2] = self.q.quantize_complex(val_bot)

        return A

    def inverse_ifft(self, X: np.ndarray) -> np.ndarray:
        """
        Computes 64-point IFFT using FFT duality:
        IFFT(X) = (1/N) * conj(FFT(conj(X))).
        """
        # Conjugate input
        X_conj = np.conj(X)
        # Forward FFT without stage-scaling (or with stage scaling accounting for 1/N = 1/64 = 2^-6)
        # Note: 6 stages with scale_each_stage=True naturally scales by 2^-6 = 1/64!
        fft_out = self.forward_fft(X_conj, scale_each_stage=True)
        # Conjugate output
        ifft_out = np.conj(fft_out)
        return self.q.quantize_complex(ifft_out)
