"""
Comprehensive End-to-End OFDM Transceiver Model
Supports:
- Floating-Point and Fixed-Point Simulation Modes
- Dynamic Modulation Selection (QPSK, 16-QAM, 64-QAM)
- Dynamic Precision Selection (8, 10, 12, 14, 16 bits)
- Channel Estimation & Equalization (ZF and MMSE)
- Test Vector Generation for Verilog RTL Verification
"""

import numpy as np
try:
    from .modulator import QAMModulator
    from .subcarrier import SubcarrierMapper
    from .channel import WirelessChannel, ChannelEqualizer
    from .fixed_point import FixedPointQuantizer, FixedPointFFT64
except ImportError:
    from modulator import QAMModulator
    from subcarrier import SubcarrierMapper
    from channel import WirelessChannel, ChannelEqualizer
    from fixed_point import FixedPointQuantizer, FixedPointFFT64


class OFDMTransceiver:
    """
    End-to-End 64-Point Adaptive OFDM Transceiver.
    """

    N_FFT = 64
    N_CP = 16
    N_SYMBOL = N_FFT + N_CP  # 80 samples
    N_DATA = 48
    N_PILOT = 4

    def __init__(self, modulation_order: int = 4, precision_bits: int = 16, is_fixed_point: bool = False, seed: int = 42):
        self.mod_order = modulation_order
        self.prec_bits = precision_bits
        self.is_fixed_point = is_fixed_point
        self.rng = np.random.default_rng(seed)

        # Initialize submodules
        self.modulator = QAMModulator(self.mod_order)
        self.scm = SubcarrierMapper()
        self.quantizer = FixedPointQuantizer(total_bits=precision_bits, int_bits=2)
        self.fft_engine = FixedPointFFT64(self.quantizer)
        self.equalizer = ChannelEqualizer(self.scm)

    def set_configuration(self, modulation_order: int, precision_bits: int):
        """Dynamically reconfigures modulation and bit precision."""
        self.mod_order = modulation_order
        self.prec_bits = precision_bits
        self.modulator.set_modulation(modulation_order)
        self.quantizer.set_precision(precision_bits, int_bits=2)
        self.fft_engine = FixedPointFFT64(self.quantizer)

    def generate_random_bits(self, num_symbols: int) -> np.ndarray:
        """Generates random payload bits for the specified number of OFDM symbols."""
        bits_per_symbol = self.N_DATA * self.modulator.k
        total_bits = num_symbols * bits_per_symbol
        return self.rng.integers(0, 2, size=total_bits, dtype=int)

    def transmit_symbol(self, payload_bits: np.ndarray, pilot_polarity: float = 1.0) -> np.ndarray:
        """
        Transmitter pipeline:
        Bits -> QAM Mapper -> Subcarrier Mapper -> 64-Point IFFT -> Cyclic Prefix Insert (80 samples)
        """
        # 1. Modulate payload bits
        data_symbols = self.modulator.modulate(payload_bits)

        # 2. Subcarrier mapping (insert data, pilots, DC, guards)
        freq_vector = self.scm.map_subcarriers(data_symbols, pilot_polarity)

        # 3. 64-point IFFT
        if self.is_fixed_point:
            freq_q = self.quantizer.quantize_complex(freq_vector)
            time_samples = self.fft_engine.inverse_ifft(freq_q)
        else:
            # Standard floating-point normalized IFFT: (1/sqrt(N)) * ifft
            # Using standard numpy ifft (which includes 1/N scaling):
            time_samples = np.fft.ifft(freq_vector)

        # 4. Insert Cyclic Prefix (copy last N_CP samples to front)
        cp = time_samples[-self.N_CP:]
        tx_ofdm_symbol = np.concatenate([cp, time_samples])

        if self.is_fixed_point:
            tx_ofdm_symbol = self.quantizer.quantize_complex(tx_ofdm_symbol)

        return tx_ofdm_symbol

    def receive_symbol(self, rx_ofdm_symbol: np.ndarray, channel_cir: np.ndarray = None, snr_lin: float = 100.0, pilot_polarity: float = 1.0) -> tuple:
        """
        Receiver pipeline:
        CP Removal -> 64-Point FFT -> Channel Estimation -> Equalization -> QAM Demapper -> Recovered Bits
        """
        if len(rx_ofdm_symbol) != self.N_SYMBOL:
            raise ValueError(f"Expected symbol length {self.N_SYMBOL}, got {len(rx_ofdm_symbol)}")

        if self.is_fixed_point:
            rx_ofdm_symbol = self.quantizer.quantize_complex(rx_ofdm_symbol)

        # 1. Cyclic prefix removal (discard first N_CP samples)
        time_samples = rx_ofdm_symbol[self.N_CP:]

        # 2. 64-point FFT
        if self.is_fixed_point:
            freq_vector = self.fft_engine.forward_fft(time_samples, scale_each_stage=False)
            freq_vector = self.quantizer.quantize_complex(freq_vector)
        else:
            freq_vector = np.fft.fft(time_samples)

        # 3. Extract subcarriers
        rx_data_raw, rx_pilots = self.scm.debar_subcarriers(freq_vector)

        # 4. Channel Estimation
        if channel_cir is not None:
            if len(channel_cir) == 1 and np.abs(channel_cir[0] - 1.0) < 1e-6:
                # Ideal AWGN channel: H is known identity
                H_est = np.ones(self.N_FFT, dtype=np.complex128)
            else:
                # Multipath CIR given (from preamble/LTS channel estimation)
                H_est = np.fft.fft(channel_cir, self.N_FFT)
        else:
            # Pilot-based LS estimation
            H_est = self.equalizer.estimate_channel_ls(rx_pilots, pilot_polarity)

        # 5. Equalization (MMSE for multipath to prevent noise enhancement, ZF for flat channel)
        if channel_cir is not None and len(channel_cir) > 1:
            equalized_data = self.equalizer.equalize_mmse(rx_data_raw, H_est, snr_lin=snr_lin)
        else:
            equalized_data = self.equalizer.equalize_zf(rx_data_raw, H_est)

        if self.is_fixed_point:
            equalized_data = self.quantizer.quantize_complex(equalized_data)

        # 6. Demodulate to bits
        recovered_bits = self.modulator.demodulate(equalized_data)

        # Estimate SNR from pilots
        estimated_snr = self.equalizer.estimate_snr_from_pilots(rx_pilots, H_est, pilot_polarity)

        return recovered_bits, equalized_data, estimated_snr

    def run_frame(self, num_symbols: int, channel: WirelessChannel, snr_db: float) -> dict:
        """
        Runs an entire OFDM frame through the end-to-end communication chain.
        Calculates bit errors and Bit Error Rate (BER).
        """
        bits_per_symbol = self.N_DATA * self.modulator.k
        tx_bits = self.generate_random_bits(num_symbols)
        tx_signal_stream = []

        # Transmitter
        for s in range(num_symbols):
            sym_bits = tx_bits[s * bits_per_symbol : (s + 1) * bits_per_symbol]
            tx_sym = self.transmit_symbol(sym_bits)
            tx_signal_stream.append(tx_sym)

        tx_signal = np.concatenate(tx_signal_stream)

        # Channel
        rx_signal, cir = channel.filter_signal(tx_signal, snr_db=snr_db)

        # Receiver
        rx_bits = []
        snr_estimates = []
        for s in range(num_symbols):
            rx_sym = rx_signal[s * self.N_SYMBOL : (s + 1) * self.N_SYMBOL]
            rec_bits, eq_data, est_snr = self.receive_symbol(rx_sym, channel_cir=cir, snr_lin=10.0**(snr_db/10.0))
            rx_bits.append(rec_bits)
            snr_estimates.append(est_snr)

        recovered_bits = np.concatenate(rx_bits)
        bit_errors = int(np.sum(tx_bits != recovered_bits))
        total_bits = len(tx_bits)
        ber = bit_errors / total_bits if total_bits > 0 else 0.0

        return {
            "num_symbols": num_symbols,
            "total_bits": total_bits,
            "bit_errors": bit_errors,
            "ber": ber,
            "mean_est_snr": float(np.mean(snr_estimates)),
            "modulation": self.mod_order,
            "precision": self.prec_bits
        }

    def export_test_vectors(self, filename_prefix: str, num_symbols: int = 2):
        """
        Exports bit-accurate test vectors to text files formatted for SystemVerilog $readmemh.
        """
        bits_per_sym = self.N_DATA * self.modulator.k
        tx_bits = self.generate_random_bits(num_symbols)

        tx_samples_all = []
        for s in range(num_symbols):
            sym_bits = tx_bits[s * bits_per_sym : (s + 1) * bits_per_sym]
            tx_samples = self.transmit_symbol(sym_bits)
            tx_samples_all.append(tx_samples)

        tx_samples_flat = np.concatenate(tx_samples_all)

        # Export bits
        with open(f"{filename_prefix}_tx_bits.txt", "w") as f:
            for b in tx_bits:
                f.write(f"{b}\n")

        # Export 16-bit hex samples (Real and Imag in Q2.13 or Q2.14)
        scale = 2.0 ** 13
        with open(f"{filename_prefix}_tx_samples.hex", "w") as f:
            for sample in tx_samples_flat:
                re_int = int(np.clip(np.round(sample.real * scale), -32768, 32767)) & 0xFFFF
                im_int = int(np.clip(np.round(sample.imag * scale), -32768, 32767)) & 0xFFFF
                # 32-bit hex: {re[15:0], im[15:0]}
                f.write(f"{re_int:04x}{im_int:04x}\n")
