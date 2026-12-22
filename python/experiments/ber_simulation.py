"""
Monte-Carlo BER Simulation for OFDM Transceiver over AWGN and Rayleigh Channels
Compares simulated BER against exact analytical theoretical curves for QPSK, 16-QAM, and 64-QAM.
Saves plot to results/plots/ber_theoretical_vs_sim.png and CSV to results/data/ber_simulation_results.csv.
"""

import os
import sys
import numpy as np
import matplotlib.pyplot as plt
from scipy.special import erfc

# Add models path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "../models")))
from ofdm_transceiver import OFDMTransceiver
from channel import WirelessChannel

def q_function(x):
    """Gaussian Q-function: Q(x) = 0.5 * erfc(x / sqrt(2))."""
    return 0.5 * erfc(x / np.sqrt(2.0))


def theoretical_ber_awgn(ebno_db: np.ndarray, mod_order: int) -> np.ndarray:
    """
    Computes exact/tight-bound theoretical BER in AWGN for Gray-coded M-QAM.
    ebno_db: SNR per bit (Eb/N0 in dB).
    """
    ebno_lin = 10.0 ** (ebno_db / 10.0)
    k = np.log2(mod_order)

    if mod_order == 4:
        # QPSK: Pb = Q(sqrt(2 * Eb/N0))
        return q_function(np.sqrt(2.0 * ebno_lin))
    elif mod_order == 16:
        # 16-QAM: Pb approx (3/4) * Q(sqrt(4/5 * Eb/N0))
        gamma_s = 4.0 * ebno_lin
        return 0.75 * q_function(np.sqrt(0.2 * gamma_s))
    elif mod_order == 64:
        # 64-QAM: Pb approx (7/12) * Q(sqrt(6/21 * Eb/N0))
        gamma_s = 6.0 * ebno_lin
        return (7.0 / 12.0) * q_function(np.sqrt(gamma_s / 7.0))
    else:
        raise ValueError("Unsupported modulation")


def theoretical_ber_rayleigh(ebno_db: np.ndarray, mod_order: int) -> np.ndarray:
    """Theoretical average BER for frequency-flat Rayleigh fading."""
    ebno_lin = 10.0 ** (ebno_db / 10.0)
    if mod_order == 4:
        # QPSK in Rayleigh: Pb = 0.5 * (1 - sqrt(EbN0 / (1 + EbN0)))
        return 0.5 * (1.0 - np.sqrt(ebno_lin / (1.0 + ebno_lin)))
    elif mod_order == 16:
        gamma_s = 4.0 * ebno_lin
        c = 0.1
        return 0.75 * (1.0 - np.sqrt(c * gamma_s / (1.0 + c * gamma_s)))
    elif mod_order == 64:
        gamma_s = 6.0 * ebno_lin
        c = 1.0 / 14.0
        return (7.0 / 12.0) * (1.0 - np.sqrt(c * gamma_s / (1.0 + c * gamma_s)))
    return None


def run_ber_experiment():
    print("================================================================")
    print("STARTING MONTE-CARLO BER SIMULATIONS (AWGN & RAYLEIGH)")
    print("================================================================")

    snr_db_range = np.arange(0, 26, 2)  # 0, 2, 4, ..., 24 dB
    modulations = [4, 16, 64]
    mod_names = {4: "QPSK", 16: "16-QAM", 64: "64-QAM"}
    colors = {4: "#1f77b4", 16: "#ff7f0e", 64: "#2ca02c"}

    results = {}
    csv_rows = ["Channel,Modulation,SNR_dB,EbN0_dB,Total_Bits,Bit_Errors,BER,Theory_BER"]

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(15, 6))

    for mod in modulations:
        k = int(np.log2(mod))
        name = mod_names[mod]
        trx = OFDMTransceiver(modulation_order=mod, precision_bits=16, is_fixed_point=False, seed=42)

        # -------------------------------------------------------------
        # 1. AWGN Channel
        # -------------------------------------------------------------
        ber_awgn_sim = []
        print(f"\n--- Simulating {name} over AWGN Channel ---")

        for snr in snr_db_range:
            # OFDM active subcarrier ratio: 52 / 64; CP overhead: 80 / 64
            # Es/N0 = SNR * (80/64) * (64/52)
            # Eb/N0 = (Es/N0) / k
            ebno_db = snr - 10.0 * np.log10(k)

            ch = WirelessChannel(channel_type="awgn", snr_db=snr, seed=snr)
            total_bits = 0
            bit_errors = 0
            num_symbols_per_batch = 50

            # Run until at least 150 bit errors or max 1200 symbols (up to 345,000 bits)
            max_symbols = 1200
            symbols_simulated = 0

            while bit_errors < 150 and symbols_simulated < max_symbols:
                res = trx.run_frame(num_symbols=num_symbols_per_batch, channel=ch, snr_db=snr)
                total_bits += res["total_bits"]
                bit_errors += res["bit_errors"]
                symbols_simulated += num_symbols_per_batch

                # If low SNR with plenty of errors, break early to save compute
                if bit_errors > 400:
                    break

            ber = bit_errors / total_bits if total_bits > 0 else 0.0
            ber_awgn_sim.append(ber)
            th_ber = theoretical_ber_awgn(np.array([ebno_db]), mod)[0]

            print(f"[{name} AWGN] SNR={snr:2d} dB (Eb/N0={ebno_db:5.1f} dB): Bits={total_bits:6d}, Errors={bit_errors:4d}, BER={ber:.4e} (Theory={th_ber:.4e})")
            csv_rows.append(f"AWGN,{name},{snr},{ebno_db:.2f},{total_bits},{bit_errors},{ber:.6e},{th_ber:.6e}")

        # Compute continuous theoretical curve
        ebno_smooth = np.linspace(-2, 22, 100)
        th_curve = theoretical_ber_awgn(ebno_smooth, mod)
        ebno_sim = snr_db_range - 10.0 * np.log10(k)

        # Plot AWGN
        ax1.semilogy(ebno_smooth, th_curve, linestyle="--", color=colors[mod], label=f"{name} Theory (AWGN)")
        # Filter zero BER for log plotting
        valid_idx = [i for i, b in enumerate(ber_awgn_sim) if b > 0]
        ax1.semilogy(ebno_sim[valid_idx], np.array(ber_awgn_sim)[valid_idx], marker="o", linestyle="", color=colors[mod], label=f"{name} Simulated (AWGN)")

        # -------------------------------------------------------------
        # 2. Rayleigh Fading Channel (Multipath 4-tap)
        # -------------------------------------------------------------
        ber_ray_sim = []
        print(f"\n--- Simulating {name} over Rayleigh Fading Channel ---")

        for snr in snr_db_range:
            ebno_db = snr - 10.0 * np.log10(k)
            ch = WirelessChannel(channel_type="rayleigh", snr_db=snr, num_taps=4, seed=snr * 7 + 13)

            total_bits = 0
            bit_errors = 0
            symbols_simulated = 0
            max_symbols = 800

            while bit_errors < 150 and symbols_simulated < max_symbols:
                res = trx.run_frame(num_symbols=40, channel=ch, snr_db=snr)
                total_bits += res["total_bits"]
                bit_errors += res["bit_errors"]
                symbols_simulated += 40
                if bit_errors > 400:
                    break

            ber = bit_errors / total_bits if total_bits > 0 else 0.0
            ber_ray_sim.append(ber)
            th_ber_ray = theoretical_ber_rayleigh(np.array([ebno_db]), mod)[0]
            print(f"[{name} Rayleigh] SNR={snr:2d} dB: Bits={total_bits:6d}, Errors={bit_errors:4d}, BER={ber:.4e}")
            csv_rows.append(f"Rayleigh,{name},{snr},{ebno_db:.2f},{total_bits},{bit_errors},{ber:.6e},{th_ber_ray:.6e}")

        # Plot Rayleigh
        th_curve_ray = theoretical_ber_rayleigh(ebno_smooth, mod)
        ax2.semilogy(ebno_smooth, th_curve_ray, linestyle="--", color=colors[mod], label=f"{name} Theory (Rayleigh)")
        valid_idx_r = [i for i, b in enumerate(ber_ray_sim) if b > 0]
        ax2.semilogy(ebno_sim[valid_idx_r], np.array(ber_ray_sim)[valid_idx_r], marker="s", linestyle="", color=colors[mod], label=f"{name} Simulated (Rayleigh)")

    # Formatting AWGN plot
    ax1.set_title("OFDM BER vs $E_b/N_0$ in AWGN Channel", fontsize=13, fontweight="bold")
    ax1.set_xlabel("$E_b/N_0$ (dB)", fontsize=11)
    ax1.set_ylabel("Bit Error Rate (BER)", fontsize=11)
    ax1.grid(True, which="both", linestyle=":", alpha=0.6)
    ax1.set_ylim([1e-5, 1.0])
    ax1.set_xlim([-2, 20])
    ax1.legend(loc="lower left", fontsize=9)
    # Add horizontal threshold line at BER_target = 10^-3
    ax1.axhline(1e-3, color="red", linestyle="-.", alpha=0.7, label=r"$\text{BER}_{\text{target}} = 10^{-3}$")

    # Formatting Rayleigh plot
    ax2.set_title("OFDM BER vs $E_b/N_0$ in Multipath Rayleigh Fading Channel", fontsize=13, fontweight="bold")
    ax2.set_xlabel("$E_b/N_0$ (dB)", fontsize=11)
    ax2.set_ylabel("Bit Error Rate (BER)", fontsize=11)
    ax2.grid(True, which="both", linestyle=":", alpha=0.6)
    ax2.set_ylim([1e-4, 1.0])
    ax2.set_xlim([-2, 22])
    ax2.legend(loc="lower left", fontsize=9)
    ax2.axhline(1e-3, color="red", linestyle="-.", alpha=0.7)

    plt.tight_layout()

    # Save outputs
    plot_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/plots/ber_theoretical_vs_sim.png"))
    plt.savefig(plot_path, dpi=300)
    print(f"\n[SUCCESS] Saved BER plot to: {plot_path}")

    csv_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/data/ber_simulation_results.csv"))
    with open(csv_path, "w") as f:
        f.write("\n".join(csv_rows) + "\n")
    print(f"[SUCCESS] Saved simulation dataset to: {csv_path}")


if __name__ == "__main__":
    run_ber_experiment()
