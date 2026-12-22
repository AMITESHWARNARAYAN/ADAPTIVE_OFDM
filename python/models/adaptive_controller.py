#!/usr/bin/env python3
"""
=============================================================================
Project: Adaptive RTL-Based OFDM Transceiver
File:    python/models/adaptive_controller.py
Purpose: Hardware-Aware Adaptive Link Controller with Hysteresis & Backoff
         Prevents ping-pong oscillations at threshold boundaries and
         optimizes energy per useful bit subject to BER <= 1e-3.
=============================================================================
"""

import numpy as np


class AdaptiveLinkController:
    """
    Link Adaptation State Machine with Dual-Threshold Hysteresis.
    """

    def __init__(self, hysteresis_db: float = 1.5, channel_type: str = "awgn"):
        self.hysteresis_db = hysteresis_db
        self.half_hyst = hysteresis_db / 2.0
        self.channel_type = channel_type

        # Base switching thresholds
        if channel_type == "rayleigh":
            self.th_qpsk_base = 14.0
            self.th_16qam_base = 22.0
        else:
            self.th_qpsk_base = 9.5
            self.th_16qam_base = 17.5

        # Current state: 'QPSK_8B', '16QAM_12B', '64QAM_16B'
        self.current_state = '16QAM_12B'

    def update(self, snr_db: float, doppler_hz: float = 0.0) -> dict:
        """
        Evaluates current channel SNR and Doppler spread, applying
        safety backoff and hysteresis to select the next state.
        """
        # 1. Doppler-aware backoff margin
        margin_db = 0.0
        if doppler_hz > 5.0:
            margin_db = min(2.5, 0.1 * doppler_hz)

        effective_snr = snr_db - margin_db

        # 2. Hysteresis State Machine
        if self.current_state == 'QPSK_8B':
            # Needs higher SNR to upgrade to 16-QAM
            if effective_snr >= (self.th_qpsk_base + self.half_hyst):
                if effective_snr >= (self.th_16qam_base + self.half_hyst):
                    self.current_state = '64QAM_16B'
                else:
                    self.current_state = '16QAM_12B'

        elif self.current_state == '16QAM_12B':
            if effective_snr < (self.th_qpsk_base - self.half_hyst):
                self.current_state = 'QPSK_8B'
            elif effective_snr >= (self.th_16qam_base + self.half_hyst):
                self.current_state = '64QAM_16B'

        elif self.current_state == '64QAM_16B':
            # Needs to drop below lower threshold to downgrade
            if effective_snr < (self.th_16qam_base - self.half_hyst):
                if effective_snr < (self.th_qpsk_base - self.half_hyst):
                    self.current_state = 'QPSK_8B'
                else:
                    self.current_state = '16QAM_12B'

        # Map state to hardware parameters
        if self.current_state == 'QPSK_8B':
            mod = 4
            prec = 8
            k = 2
            mode_str = "QPSK / 8-bit"
            power_mw = 38.6
        elif self.current_state == '16QAM_12B':
            mod = 16
            prec = 12
            k = 4
            mode_str = "16-QAM / 12-bit"
            power_mw = 50.8
        else:
            mod = 64
            prec = 16
            k = 6
            mode_str = "64-QAM / 16-bit"
            power_mw = 67.3

        return {
            "state": self.current_state,
            "mod_order": mod,
            "precision_bits": prec,
            "bits_per_subcarrier": k,
            "mode_str": mode_str,
            "power_mw": power_mw,
            "margin_applied_db": margin_db,
            "effective_snr_db": effective_snr
        }
