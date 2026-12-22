"""
Subcarrier Mapping and Frame Multiplexing Module for 64-Point OFDM
Allocates 48 data subcarriers, 4 pilot subcarriers, 1 DC null, and 11 guard band nulls.
Converts logical subcarrier indices to 64-point FFT/IFFT bin order.
"""

import numpy as np


class SubcarrierMapper:
    """
    Subcarrier mapping for 64-point OFDM (compatible with IEEE 802.11a/g allocation).
    - 48 Data subcarriers
    - 4 Pilot subcarriers: indices -21, -7, +7, +21
    - 1 DC subcarrier: index 0
    - 11 Guard subcarriers: indices [-32..-27, +27..+31]
    """

    N_FFT = 64
    N_DATA = 48
    N_PILOT = 4
    N_ACTIVE = 52  # 48 data + 4 pilots

    # Logical subcarrier indices (-32 to +31)
    LOGICAL_PILOT_INDICES = np.array([-21, -7, 7, 21])
    LOGICAL_DATA_INDICES = np.array([
        -26, -25, -24, -23, -22, -20, -19, -18, -17, -16, -15, -14, -13, -12, -11, -10, -9, -8,
        -6, -5, -4, -3, -2, -1,
        1, 2, 3, 4, 5, 6,
        8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
        22, 23, 24, 25, 26
    ])

    # Known BPSK pilot values
    PILOT_VALUES = np.array([1.0 + 0.0j, 1.0 + 0.0j, 1.0 + 0.0j, -1.0 + 0.0j], dtype=np.complex128)

    def __init__(self):
        # Map logical indices to 64-point FFT bins (0..63)
        # Logical k in [0..31] maps to bin k
        # Logical k in [-32..-1] maps to bin 64 + k
        self.data_bins = np.array([(k if k >= 0 else 64 + k) for k in self.LOGICAL_DATA_INDICES])
        self.pilot_bins = np.array([(k if k >= 0 else 64 + k) for k in self.LOGICAL_PILOT_INDICES])
        self.active_bins = np.sort(np.concatenate([self.data_bins, self.pilot_bins]))

    def map_subcarriers(self, data_symbols: np.ndarray, pilot_polarity: float = 1.0) -> np.ndarray:
        """
        Maps 48 complex data symbols and 4 pilot symbols into a 64-point frequency vector.
        """
        data_symbols = np.asarray(data_symbols, dtype=np.complex128)
        if len(data_symbols) != self.N_DATA:
            raise ValueError(f"Expected {self.N_DATA} data symbols, got {len(data_symbols)}")

        X = np.zeros(self.N_FFT, dtype=np.complex128)
        X[self.data_bins] = data_symbols
        X[self.pilot_bins] = self.PILOT_VALUES * pilot_polarity
        return X

    def debar_subcarriers(self, Y: np.ndarray):
        """
        Extracts 48 data symbols and 4 pilot symbols from a 64-point received FFT vector.
        Returns:
            extracted_data: np.ndarray (48,)
            extracted_pilots: np.ndarray (4,)
        """
        Y = np.asarray(Y, dtype=np.complex128)
        if len(Y) != self.N_FFT:
            raise ValueError(f"Expected 64-point FFT vector, got {len(Y)}")

        extracted_data = Y[self.data_bins]
        extracted_pilots = Y[self.pilot_bins]
        return extracted_data, extracted_pilots
