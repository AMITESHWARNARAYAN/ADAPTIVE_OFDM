"""
Adaptive Numerical Precision Characterization Experiment
Evaluates the impact of datapath word-lengths B in {8, 10, 12, 14, 16} bits
on BER, Quantization Noise, and SQNR for QPSK, 16-QAM, and 64-QAM.
Saves plots to results/plots/ber_vs_precision.png and results/plots/sqnr_vs_precision.png.
"""

import os
import sys
import numpy as np
import matplotlib.pyplot as plt

# Add models path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../models")))
from ofdm_transceiver import OFDMTransceiver
from channel import WirelessChannel
from fixed_point import FixedPointQuantizer, FixedPointFFT64


def run_precision_experiment():
    print("================================================================")
    print("STARTING ADAPTIVE NUMERICAL PRECISION EXPERIMENT")
    print("================================================================")

    precisions = [8, 10, 12, 14, 16]
    modulations = [4, 16, 64]
    mod_names = {4: "QPSK", 16: "16-QAM", 64: "64-QAM"}
    colors = {8: "#d62728", 10: "#ff7f0e", 12: "#9467bd", 14: "#1f77b4", 16: "#2ca02c"}
    markers = {8: "x", 10: "s", 12: "^", 14: "d", 16: "o"}

    csv_rows = ["Modulation,Precision_Bits,SNR_dB,Total_Bits,Bit_Errors,BER,SQNR_dB"]

    # 1. First, measure SQNR of the 64-Point FFT across precisions
    print("\n--- Measuring 64-Point FFT SQNR vs Precision ---")
    sqnr_results = {}
    N_test_fft = 500
    for prec in precisions:
        q = FixedPointQuantizer(total_bits=prec, int_bits=2)
        fft_fx = FixedPointFFT64(q)
        rng = np.random.default_rng(42)

        err_power_total = 0.0
        sig_power_total = 0.0
        for _ in range(N_test_fft):
            # Complex baseband signal with peak within dynamic range
            x_flt = (rng.normal(0, 0.3, 64) + 1j * rng.normal(0, 0.3, 64))
            X_flt = np.fft.fft(x_flt)

            X_fx = fft_fx.forward_fft(x_flt, scale_each_stage=False)
            err = X_flt - X_fx
            err_power_total += np.mean(np.abs(err) ** 2)
            sig_power_total += np.mean(np.abs(X_flt) ** 2)

        sqnr = 10.0 * np.log10(sig_power_total / err_power_total)
        sqnr_results[prec] = sqnr
        print(f"FFT Precision B = {prec:2d} bits -> Measured SQNR = {sqnr:6.2f} dB (Theoretical ~ {6.02 * prec - 5:.1f} dB)")

    # 2. End-to-End Transceiver BER vs Precision under AWGN
    fig, axes = plt.subplots(1, 3, figsize=(18, 5.5))

    for idx, mod in enumerate(modulations):
        name = mod_names[mod]
        ax = axes[idx]
        print(f"\n--- Simulating {name} Transceiver BER vs Precision ---")

        if mod == 4:
            snr_range = np.arange(4, 16, 2)
        elif mod == 16:
            snr_range = np.arange(10, 22, 2)
        else:
            snr_range = np.arange(16, 28, 2)

        for prec in precisions:
            ber_list = []
            trx = OFDMTransceiver(modulation_order=mod, precision_bits=prec, is_fixed_point=True, seed=42)

            for snr in snr_range:
                ch = WirelessChannel(channel_type="awgn", snr_db=snr, seed=snr * 3 + prec)
                total_bits = 0
                bit_errors = 0
                symbols = 0
                max_symbols = 400

                while bit_errors < 100 and symbols < max_symbols:
                    res = trx.run_frame(num_symbols=40, channel=ch, snr_db=snr)
                    total_bits += res["total_bits"]
                    bit_errors += res["bit_errors"]
                    symbols += 40
                    if bit_errors > 250:
                        break

                ber = bit_errors / total_bits if total_bits > 0 else 0.0
                ber_list.append(ber)
                csv_rows.append(f"{name},{prec},{snr},{total_bits},{bit_errors},{ber:.6e},{sqnr_results[prec]:.2f}")
                print(f"[{name} B={prec:2d}b] SNR={snr:2d} dB: Bits={total_bits:6d}, Errors={bit_errors:4d}, BER={ber:.4e}")

            # Plot curve
            valid = [i for i, b in enumerate(ber_list) if b > 0]
            ax.semilogy(
                snr_range[valid],
                np.array(ber_list)[valid],
                marker=markers[prec],
                color=colors[prec],
                label=f"B = {prec} bits",
                linewidth=1.8
            )

        ax.set_title(f"{name} OFDM: BER vs Precision", fontsize=12, fontweight="bold")
        ax.set_xlabel("Channel SNR (dB)", fontsize=11)
        ax.set_ylabel("Bit Error Rate (BER)", fontsize=11)
        ax.grid(True, which="both", linestyle=":", alpha=0.6)
        ax.set_ylim([1e-4, 0.5])
        ax.axhline(1e-3, color="black", linestyle="-.", alpha=0.7, label=r"$\text{BER}_{\text{target}} = 10^{-3}$")
        ax.legend(fontsize=9, loc="lower left")

    plt.tight_layout()
    plot_path_ber = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/plots/ber_vs_precision.png"))
    plt.savefig(plot_path_ber, dpi=300)
    print(f"\n[SUCCESS] Saved BER vs Precision plot to: {plot_path_ber}")

    # Plot SQNR vs Word-Length
    plt.figure(figsize=(7, 5))
    precs = list(sqnr_results.keys())
    sqnrs = list(sqnr_results.values())
    plt.plot(precs, sqnrs, marker="o", color="#1f77b4", linewidth=2.2, label="Measured FFT SQNR")
    # Linear fit comparison: 6.02 * B - C
    b_fit = np.linspace(7.5, 16.5, 50)
    plt.plot(b_fit, 6.02 * b_fit - 5.5, linestyle="--", color="gray", label=r"Theoretical slope $6.02 B - 5.5\text{ dB}$")
    plt.title("64-Point FFT SQNR vs Datapath Word-Length", fontsize=12, fontweight="bold")
    plt.xlabel("Datapath Precision $B$ (bits)", fontsize=11)
    plt.ylabel("Signal-to-Quantization-Noise Ratio (dB)", fontsize=11)
    plt.xticks(precisions)
    plt.grid(True, linestyle=":", alpha=0.6)
    plt.legend(fontsize=10)
    plt.tight_layout()

    plot_path_sqnr = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/plots/sqnr_vs_precision.png"))
    plt.savefig(plot_path_sqnr, dpi=300)
    print(f"[SUCCESS] Saved SQNR plot to: {plot_path_sqnr}")

    # Save CSV
    csv_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/data/precision_results.csv"))
    with open(csv_path, "w") as f:
        f.write("\n".join(csv_rows) + "\n")
    print(f"[SUCCESS] Saved precision experimental dataset to: {csv_path}")


if __name__ == "__main__":
    run_precision_experiment()
