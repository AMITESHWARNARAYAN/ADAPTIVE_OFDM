"""
Wireless Channel and Equalization Module
Implements:
- Configurable AWGN Channel
- Frequency-Selective Multipath Rayleigh Fading Channel
- Least-Squares (LS) Pilot-Based Channel Estimation with Linear Interpolation
- Zero-Forcing (ZF) and MMSE Equalization
- Preamble/Pilot-Based SNR Estimation
"""

import numpy as np


class WirelessChannel:
    """
    Configurable physical channel for OFDM baseband simulations.
    Supports AWGN and multipath Rayleigh fading with exponential decay profile.
    """

    def __init__(self, channel_type: str = "awgn", snr_db: float = 20.0, num_taps: int = 4, seed: int = None):
        self.channel_type = channel_type.lower()
        self.snr_db = snr_db
        self.num_taps = num_taps
        self.rng = np.random.default_rng(seed)
        self.h_time = None
        self.H_freq = None

    def generate_rayleigh_cir(self, num_taps: int = 4, max_delay: int = 8) -> np.ndarray:
        """
        Generates a normalized Channel Impulse Response (CIR) h[n]
        with Rayleigh distributed tap amplitudes and exponential Power Delay Profile (PDP).
        """
        # Exponential PDP: E[|h[l]|^2] = exp(-l / decay)
        decay = 2.5
        delays = np.arange(num_taps)
        pdp = np.exp(-delays / decay)
        pdp = pdp / np.sum(pdp)  # Normalized total average power to 1.0

        # Complex Gaussian taps (Rayleigh envelope)
        real_part = self.rng.normal(0, np.sqrt(pdp / 2.0))
        imag_part = self.rng.normal(0, np.sqrt(pdp / 2.0))
        h = real_part + 1j * imag_part
        return h

    def filter_signal(self, tx_signal: np.ndarray, snr_db: float = None) -> tuple:
        """
        Passes the time-domain OFDM signal through the channel.
        Applies multipath convolution (if Rayleigh) and adds AWGN according to snr_db.
        Returns:
            rx_signal: np.ndarray
            cir: np.ndarray (Channel Impulse Response)
        """
        if snr_db is None:
            snr_db = self.snr_db

        tx_signal = np.asarray(tx_signal, dtype=np.complex128)

        if self.channel_type == "awgn":
            # CIR is an ideal Dirac delta
            h = np.array([1.0 + 0.0j], dtype=np.complex128)
            faded_signal = tx_signal.copy()
        elif self.channel_type == "rayleigh":
            if self.h_time is not None:
                h = self.h_time
            else:
                h = self.generate_rayleigh_cir(self.num_taps)
                self.h_time = h
            # Linear convolution with channel taps
            faded_signal = np.convolve(tx_signal, h, mode="full")[:len(tx_signal)]
        else:
            raise ValueError(f"Unknown channel type: {self.channel_type}")

        self.h_time = h

        # Calculate signal power and add AWGN
        sig_power = np.mean(np.abs(faded_signal) ** 2)
        snr_lin = 10.0 ** (snr_db / 10.0)
        noise_var = sig_power / snr_lin if snr_lin > 0 else 0.0

        noise_real = self.rng.normal(0, np.sqrt(noise_var / 2.0), len(faded_signal))
        noise_imag = self.rng.normal(0, np.sqrt(noise_var / 2.0), len(faded_signal))
        noise = noise_real + 1j * noise_imag

        rx_signal = faded_signal + noise
        return rx_signal, h


class ChannelEqualizer:
    """
    Channel Estimation and Equalization Engine for 64-point OFDM.
    """

    def __init__(self, subcarrier_mapper):
        self.scm = subcarrier_mapper

    def estimate_channel_ls(self, received_pilots: np.ndarray, pilot_polarity: float = 1.0) -> np.ndarray:
        """
        Computes Least-Squares channel frequency response at pilot locations
        and performs linear interpolation across all 64 subcarriers.
        """
        known_pilots = self.scm.PILOT_VALUES * pilot_polarity
        # LS at pilot subcarriers: H_p = Y_p / X_p = Y_p * X_p* (since |X_p| = 1)
        H_pilots = received_pilots / known_pilots

        # Linear interpolation across logical indices (-26 to +26)
        logical_pilot_idx = self.scm.LOGICAL_PILOT_INDICES
        H_full_logical = np.zeros(64, dtype=np.complex128)

        # Interpolate real and imaginary parts across logical grid [-26..26]
        grid = np.arange(-26, 27)
        interp_real = np.interp(grid, logical_pilot_idx, H_pilots.real)
        interp_imag = np.interp(grid, logical_pilot_idx, H_pilots.imag)
        H_interpolated_logical = interp_real + 1j * interp_imag

        # Map back to 64 FFT bin positions
        H_est = np.zeros(64, dtype=np.complex128)
        for idx, k in enumerate(grid):
            bin_idx = k if k >= 0 else 64 + k
            H_est[bin_idx] = H_interpolated_logical[idx]

        return H_est

    def equalize_zf(self, Y_data: np.ndarray, H_est: np.ndarray) -> np.ndarray:
        """
        Zero-Forcing (ZF) equalizer: X_hat = Y / H_est for active data subcarriers.
        """
        H_data = H_est[self.scm.data_bins]
        # Prevent division by zero with small regularizer epsilon
        eps = 1e-12
        H_data_reg = np.where(np.abs(H_data) < eps, eps, H_data)
        return Y_data / H_data_reg

    def equalize_mmse(self, Y_data: np.ndarray, H_est: np.ndarray, snr_lin: float) -> np.ndarray:
        """
        MMSE equalizer: X_hat = Y * H* / (|H|^2 + 1/SNR).
        """
        H_data = H_est[self.scm.data_bins]
        snr_inv = 1.0 / max(snr_lin, 1e-4)
        W_mmse = np.conj(H_data) / (np.abs(H_data) ** 2 + snr_inv)
        return Y_data * W_mmse

    def estimate_snr_from_pilots(self, received_pilots: np.ndarray, H_est: np.ndarray, pilot_polarity: float = 1.0) -> float:
        """
        Estimates channel SNR in dB from pilot EVM and residual noise variance.
        """
        known_pilots = self.scm.PILOT_VALUES * pilot_polarity
        H_p = H_est[self.scm.pilot_bins]
        expected_rx = H_p * known_pilots
        noise_residual = received_pilots - expected_rx
        noise_var = np.mean(np.abs(noise_residual) ** 2)
        signal_power = np.mean(np.abs(expected_rx) ** 2)

        if noise_var < 1e-12:
            return 40.0  # Cap at 40 dB for clean channel
        snr_lin = signal_power / noise_var
        return float(10.0 * np.log10(max(snr_lin, 1.0)))
