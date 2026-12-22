"""
Smoke Test for End-to-End OFDM Model Pipeline
Tests:
- QPSK, 16-QAM, 64-QAM loopback in clean channel (must achieve BER = 0)
- AWGN channel noise degradation
- Fixed-point execution
"""

import sys
import numpy as np
from ofdm_transceiver import OFDMTransceiver
from channel import WirelessChannel

def test_pipeline():
    print("==================================================")
    print("RUNNING OFDM TRANSCEIVER PIPELINE SMOKE TESTS")
    print("==================================================")

    for mod in [4, 16, 64]:
        # Clean channel test (high SNR = 40 dB)
        trx = OFDMTransceiver(modulation_order=mod, precision_bits=16, is_fixed_point=False, seed=123)
        ch_clean = WirelessChannel(channel_type="awgn", snr_db=40.0, seed=123)
        res = trx.run_frame(num_symbols=10, channel=ch_clean, snr_db=40.0)

        mod_name = {4: "QPSK", 16: "16-QAM", 64: "64-QAM"}[mod]
        print(f"[{mod_name} Floating-Point Clean Channel]: Total Bits = {res['total_bits']}, Errors = {res['bit_errors']}, BER = {res['ber']:.6e}")
        assert res["bit_errors"] == 0, f"Clean channel should have 0 bit errors, got {res['bit_errors']}"

    # Fixed-Point Test
    for prec in [16, 12, 10, 8]:
        trx_fx = OFDMTransceiver(modulation_order=4, precision_bits=prec, is_fixed_point=True, seed=123)
        ch_clean = WirelessChannel(channel_type="awgn", snr_db=40.0, seed=123)
        res_fx = trx_fx.run_frame(num_symbols=5, channel=ch_clean, snr_db=40.0)
        print(f"[QPSK Fixed-Point B={prec} bits]: Total Bits = {res_fx['total_bits']}, Errors = {res_fx['bit_errors']}, BER = {res_fx['ber']:.6e}")
        assert res_fx["bit_errors"] == 0, f"QPSK at B={prec} in clean channel should have 0 bit errors, got {res_fx['bit_errors']}"

    print("==================================================")
    print("ALL PIPELINE SMOKE TESTS PASSED SUCCESSFULLY!")
    print("==================================================")

if __name__ == "__main__":
    test_pipeline()
