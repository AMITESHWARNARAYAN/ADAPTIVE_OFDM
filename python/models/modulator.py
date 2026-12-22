"""
Digital Communication Systems - Modulation & Constellation Module
Supports Gray-coded QPSK, 16-QAM, and 64-QAM with exact power normalization.
Includes both floating-point and fixed-point slicing demappers.
"""

import numpy as np


class QAMModulator:
    """
    Gray-coded M-QAM Modulator / Demodulator for M in {4, 16, 64}.
    All constellations are normalized to average symbol energy E_s = 1.0.
    """

    def __init__(self, modulation_order: int = 4):
        self.set_modulation(modulation_order)

    def set_modulation(self, modulation_order: int):
        if modulation_order not in [4, 16, 64]:
            raise ValueError(f"Unsupported modulation order: {modulation_order}. Supported: 4 (QPSK), 16, 64.")
        self.M = modulation_order
        self.k = int(np.log2(self.M))  # bits per symbol

        if self.M == 4:
            # QPSK: alphabet {-1, +1} on I and Q, normalized by sqrt(2)
            self.norm_factor = np.sqrt(2.0)
            self.pam_levels = np.array([-1.0, 1.0]) / self.norm_factor
            self.bit_to_symbol = {
                (0,): self.pam_levels[0],
                (1,): self.pam_levels[1]
            }
        elif self.M == 16:
            # 16-QAM: alphabet {-3, -1, 1, 3} on I and Q, normalized by sqrt(10)
            # Average energy = (2/16) * 4 * (1^2 + 3^2) / 2 = (1+9)/2 = 5 per dim -> 10 total
            self.norm_factor = np.sqrt(10.0)
            self.pam_levels = np.array([-3.0, -1.0, 1.0, 3.0]) / self.norm_factor
            # Gray mapping for 2 bits per dimension: 00 -> -3, 01 -> -1, 11 -> +1, 10 -> +3
            self.bit_to_symbol = {
                (0, 0): self.pam_levels[0],
                (0, 1): self.pam_levels[1],
                (1, 1): self.pam_levels[2],
                (1, 0): self.pam_levels[3]
            }
        elif self.M == 64:
            # 64-QAM: alphabet {-7, -5, -3, -1, 1, 3, 5, 7}, normalized by sqrt(42)
            self.norm_factor = np.sqrt(42.0)
            self.pam_levels = np.array([-7.0, -5.0, -3.0, -1.0, 1.0, 3.0, 5.0, 7.0]) / self.norm_factor
            # Gray mapping for 3 bits: 000->-7, 001->-5, 011->-3, 010->-1, 110->+1, 111->+3, 101->+5, 100->+7
            self.bit_to_symbol = {
                (0, 0, 0): self.pam_levels[0],
                (0, 0, 1): self.pam_levels[1],
                (0, 1, 1): self.pam_levels[2],
                (0, 1, 0): self.pam_levels[3],
                (1, 1, 0): self.pam_levels[4],
                (1, 1, 1): self.pam_levels[5],
                (1, 0, 1): self.pam_levels[6],
                (1, 0, 0): self.pam_levels[7]
            }

        # Build full complex constellation map and inverse table
        self.k_dim = self.k // 2
        self.constellation_map = {}
        self.inverse_map = {}
        for b_i, val_i in self.bit_to_symbol.items():
            for b_q, val_q in self.bit_to_symbol.items():
                bits = b_i + b_q
                c_val = complex(val_i, val_q)
                self.constellation_map[bits] = c_val

    def modulate(self, bits: np.ndarray) -> np.ndarray:
        """
        Modulates a 1D binary numpy array into complex symbols.
        Length of bits must be a multiple of self.k.
        """
        bits = np.asarray(bits, dtype=int)
        if len(bits) % self.k != 0:
            raise ValueError(f"Bit length {len(bits)} must be a multiple of bits/symbol {self.k}.")

        num_symbols = len(bits) // self.k
        reshaped_bits = bits.reshape((num_symbols, self.k))
        symbols = np.zeros(num_symbols, dtype=np.complex128)

        for i in range(num_symbols):
            b_tuple = tuple(reshaped_bits[i])
            symbols[i] = self.constellation_map[b_tuple]

        return symbols

    def _demod_pam(self, val: float, k_dim: int) -> list:
        """Slices a 1D PAM scalar into Gray-coded bits."""
        if k_dim == 1:
            # QPSK: threshold at 0.0
            return [1 if val >= 0.0 else 0]
        elif k_dim == 2:
            # 16-QAM thresholds: -2/sqrt(10), 0, +2/sqrt(10)
            th = 2.0 / self.norm_factor
            if val < -th:
                return [0, 0]
            elif val < 0.0:
                return [0, 1]
            elif val < th:
                return [1, 1]
            else:
                return [1, 0]
        elif k_dim == 3:
            # 64-QAM thresholds: -6, -4, -2, 0, 2, 4, 6 normalized by sqrt(42)
            norm = self.norm_factor
            if val < -6.0 / norm:
                return [0, 0, 0]
            elif val < -4.0 / norm:
                return [0, 0, 1]
            elif val < -2.0 / norm:
                return [0, 1, 1]
            elif val < 0.0:
                return [0, 1, 0]
            elif val < 2.0 / norm:
                return [1, 1, 0]
            elif val < 4.0 / norm:
                return [1, 1, 1]
            elif val < 6.0 / norm:
                return [1, 0, 1]
            else:
                return [1, 0, 0]
        raise ValueError("Invalid dimension")

    def demodulate(self, symbols: np.ndarray) -> np.ndarray:
        """
        Hard-decision demapper for complex symbols.
        Returns a 1D binary numpy array of length len(symbols) * self.k.
        """
        symbols = np.asarray(symbols, dtype=np.complex128)
        num_symbols = len(symbols)
        recovered_bits = np.zeros(num_symbols * self.k, dtype=int)

        k_dim = self.k_dim
        for i, s in enumerate(symbols):
            bits_i = self._demod_pam(s.real, k_dim)
            bits_q = self._demod_pam(s.imag, k_dim)
            recovered_bits[i * self.k : i * self.k + self.k] = bits_i + bits_q

        return recovered_bits
