#!/usr/bin/env python3
"""
=============================================================================
Project: Adaptive RTL-Based OFDM Transceiver
File:    python/models/subband.py
Purpose: Sub-Band Adaptive Bit Loading for Frequency-Selective Channels
         Partitions 48 OFDM data subcarriers into 4 coherent sub-bands
         (12 subcarriers each) and dynamically allocates modulation
         M_b in {4, 16, 64} per sub-band based on local spectral gain.
=============================================================================
"""

import numpy as np
try:
    from .modulator import QAMModulator
except ImportError:
    from modulator import QAMModulator


class SubBandBitLoader:
    """
    Sub-Band Adaptive Bit Allocation Engine.
    Splits 48 data subcarriers into N_SUBBANDS coherent clusters.
    """

    def __init__(self, n_subbands: int = 4, data_bins: np.ndarray = None):
        self.n_subbands = n_subbands
        self.subband_size = 48 // n_subbands  # 12 subcarriers each
        self.data_bins = data_bins if data_bins is not None else np.arange(48)

        self.modulators = {
            4: QAMModulator(4),
            16: QAMModulator(16),
            64: QAMModulator(64)
        }

    def allocate_subbands(self, H_freq: np.ndarray, snr_lin: float, channel_type: str = "rayleigh") -> list:
        """
        Calculates average channel gain per sub-band and allocates modulation order.
        Returns:
            list of dicts containing subband index, avg gain, eff SNR, and allocated mod.
        """
        allocations = []

        # Thresholds for sub-band selection
        if channel_type == "rayleigh":
            th_qpsk = 10.0
            th_16qam = 18.0
        else:
            th_qpsk = 9.5
            th_16qam = 17.5

        for b in range(self.n_subbands):
            sb_bins = self.data_bins[b * self.subband_size : (b + 1) * self.subband_size]
            gains = np.abs(H_freq[sb_bins]) ** 2
            avg_gain = float(np.mean(gains))
            eff_snr_lin = avg_gain * snr_lin
            eff_snr_db = float(10.0 * np.log10(max(eff_snr_lin, 1e-4)))

            if eff_snr_db < th_qpsk:
                mod = 4
                k = 2
                mod_str = "QPSK"
            elif eff_snr_db < th_16qam:
                mod = 16
                k = 4
                mod_str = "16-QAM"
            else:
                mod = 64
                k = 6
                mod_str = "64-QAM"

            allocations.append({
                "subband_idx": b,
                "avg_gain": avg_gain,
                "eff_snr_db": eff_snr_db,
                "mod_order": mod,
                "bits_per_subcarrier": k,
                "mod_str": mod_str,
                "subband_bits": self.subband_size * k
            })

        return allocations

    def map_symbol(self, bits_stream: np.ndarray, allocations: list) -> tuple:
        """
        Maps a slice of bits across the 4 sub-bands according to their allocated modulations.
        Returns:
            data_symbols: np.ndarray (48 complex symbols)
            consumed_bits: int
        """
        total_bits_needed = sum(alloc["subband_bits"] for alloc in allocations)
        if len(bits_stream) < total_bits_needed:
            bits_stream = np.pad(bits_stream, (0, total_bits_needed - len(bits_stream)), mode="constant")

        data_symbols = np.zeros(48, dtype=np.complex128)
        bit_ptr = 0

        for b, alloc in enumerate(allocations):
            sb_bits_len = alloc["subband_bits"]
            sb_bits = bits_stream[bit_ptr : bit_ptr + sb_bits_len]
            bit_ptr += sb_bits_len

            mod = alloc["mod_order"]
            modulator = self.modulators[mod]
            sb_syms = modulator.modulate(sb_bits)

            start_idx = b * self.subband_size
            data_symbols[start_idx : start_idx + self.subband_size] = sb_syms

        return data_symbols, total_bits_needed

    def demap_symbol(self, equalized_data: np.ndarray, allocations: list) -> np.ndarray:
        """
        Demodulates received equalized subcarrier symbols across the 4 sub-bands.
        """
        recovered_bits_list = []

        for b, alloc in enumerate(allocations):
            start_idx = b * self.subband_size
            sb_syms = equalized_data[start_idx : start_idx + self.subband_size]

            mod = alloc["mod_order"]
            modulator = self.modulators[mod]
            sb_bits = modulator.demodulate(sb_syms)
            recovered_bits_list.append(sb_bits)

        return np.concatenate(recovered_bits_list)
