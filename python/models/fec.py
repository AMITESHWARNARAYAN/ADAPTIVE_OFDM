#!/usr/bin/env python3
"""
=============================================================================
Project: Adaptive RTL-Based OFDM Transceiver
File:    python/models/fec.py
Purpose: Rate-Compatible Forward Error Correction (FEC) & Block Interleaver
         Implements:
         1. Convolutional Encoder (K=3, Rate 1/2, g0=7_8, g1=5_8)
         2. Matrix Block Interleaver & Deinterleaver
         3. Maximum Likelihood Viterbi Trellis Decoder
=============================================================================
"""

import numpy as np


class ConvolutionalEncoder:
    """
    Standard K=3, Rate 1/2 Convolutional Encoder.
    Generator polynomials:
        g0 = 7_8 = 111_2 (out0 = bit[n] ^ bit[n-1] ^ bit[n-2])
        g1 = 5_8 = 101_2 (out1 = bit[n] ^ bit[n-2])
    """

    def __init__(self):
        self.K = 3
        self.states = 4

    def encode(self, bits: np.ndarray) -> np.ndarray:
        """Encodes an array of input bits into Rate 1/2 codeword bits."""
        bits = np.asarray(bits, dtype=np.uint8)
        n_bits = len(bits)
        out = np.zeros(n_bits * 2, dtype=np.uint8)

        state = 0
        for i, b in enumerate(bits):
            state = ((state << 1) | int(b)) & 0x07
            g0 = (state ^ (state >> 1) ^ (state >> 2)) & 1
            g1 = (state ^ (state >> 2)) & 1
            out[2 * i] = g0
            out[2 * i + 1] = g1

        return out


class BlockInterleaver:
    """
    Matrix Block Interleaver to disperse burst errors across OFDM subcarriers.
    Writes bits row-by-row, reads column-by-column.
    """

    def __init__(self, block_size: int = 96, rows: int = 6, cols: int = 16):
        self.block_size = block_size
        self.rows = rows
        self.cols = cols
        assert rows * cols == block_size, "rows * cols must equal block_size"

    def interleave(self, bits: np.ndarray) -> np.ndarray:
        bits = np.asarray(bits, dtype=np.uint8)
        pad_len = (self.block_size - (len(bits) % self.block_size)) % self.block_size
        padded = np.pad(bits, (0, pad_len), mode="constant", constant_values=0)
        n_blocks = len(padded) // self.block_size
        reshaped = padded.reshape((n_blocks, self.rows, self.cols))
        interleaved = np.transpose(reshaped, (0, 2, 1)).flatten()
        return interleaved[: len(bits)]

    def deinterleave(self, bits: np.ndarray) -> np.ndarray:
        bits = np.asarray(bits, dtype=np.uint8)
        pad_len = (self.block_size - (len(bits) % self.block_size)) % self.block_size
        padded = np.pad(bits, (0, pad_len), mode="constant", constant_values=0)
        n_blocks = len(padded) // self.block_size
        reshaped = padded.reshape((n_blocks, self.cols, self.rows))
        deinterleaved = np.transpose(reshaped, (0, 2, 1)).flatten()
        return deinterleaved[: len(bits)]


# Alias for explicit deinterleaver naming
BlockDeinterleaver = BlockInterleaver


class ViterbiDecoder:
    """
    Maximum Likelihood Viterbi Trellis Decoder for K=3, Rate 1/2 Convolutional Code.
    Uses precomputed trellis transitions for fast vector execution.
    """

    # Transitions table: (prev_state, input_bit, next_state, out0, out1)
    TRANSITIONS = [
        (0, 0, 0, 0, 0),
        (0, 1, 1, 1, 1),
        (1, 0, 2, 1, 0),
        (1, 1, 3, 0, 1),
        (2, 0, 0, 1, 1),
        (2, 1, 1, 0, 0),
        (3, 0, 2, 0, 1),
        (3, 1, 3, 1, 0),
    ]

    def decode(self, rx_bits: np.ndarray) -> np.ndarray:
        """
        Decodes a stream of received noisy bits back to the original information bits.
        """
        rx_bits = np.asarray(rx_bits, dtype=np.uint8)
        n_steps = len(rx_bits) // 2
        rx_pairs = rx_bits[: n_steps * 2].reshape(-1, 2)

        # Path metrics initialization
        path_metrics = np.array([0, 10000, 10000, 10000], dtype=np.int32)
        history = np.zeros((n_steps, 4), dtype=np.uint8)
        input_history = np.zeros((n_steps, 4), dtype=np.uint8)

        # Forward Trellis Traversal (Unrolled 4-state butterfly)
        new_metrics = np.zeros(4, dtype=np.int32)
        for t in range(n_steps):
            r0 = int(rx_pairs[t, 0])
            r1 = int(rx_pairs[t, 1])

            d0_a = r0 + r1
            d0_b = (1 - r0) + (1 - r1)
            c0_a = path_metrics[0] + d0_a
            c0_b = path_metrics[2] + d0_b
            if c0_a <= c0_b:
                new_metrics[0] = c0_a
                history[t, 0] = 0
            else:
                new_metrics[0] = c0_b
                history[t, 0] = 2

            c1_a = path_metrics[0] + d0_b
            c1_b = path_metrics[2] + d0_a
            if c1_a <= c1_b:
                new_metrics[1] = c1_a
                history[t, 1] = 0
                input_history[t, 1] = 1
            else:
                new_metrics[1] = c1_b
                history[t, 1] = 2
                input_history[t, 1] = 1

            d2_a = (1 - r0) + r1
            d2_b = r0 + (1 - r1)
            c2_a = path_metrics[1] + d2_a
            c2_b = path_metrics[3] + d2_b
            if c2_a <= c2_b:
                new_metrics[2] = c2_a
                history[t, 2] = 1
            else:
                new_metrics[2] = c2_b
                history[t, 2] = 3

            c3_a = path_metrics[1] + d2_b
            c3_b = path_metrics[3] + d2_a
            if c3_a <= c3_b:
                new_metrics[3] = c3_a
                history[t, 3] = 1
                input_history[t, 3] = 1
            else:
                new_metrics[3] = c3_b
                history[t, 3] = 3
                input_history[t, 3] = 1

            path_metrics[:] = new_metrics

        # Traceback from minimum path metric state
        best_state = int(np.argmin(path_metrics))
        decoded = np.zeros(n_steps, dtype=np.uint8)
        curr = best_state

        for t in range(n_steps - 1, -1, -1):
            decoded[t] = input_history[t, curr]
            curr = history[t, curr]

        return decoded
