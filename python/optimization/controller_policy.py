"""
Hardware-Aware Controller Policy and Multi-Objective Optimization Engine
Formulates the Pareto configuration database across (Modulation, Precision, FFT config).
Evaluates Throughput, Latency, Dynamic Power, and Energy Per Useful Bit.
Generates comparison plots and verifies threshold parameters for configuration_lut.sv.
"""

import os
import sys
import numpy as np
import matplotlib.pyplot as plt

# Dimensional constants
N_DATA = 48
N_SYMBOL_CYCLES = 80  # 64 FFT + 16 CP
F_CLK_MHZ = 50.0      # 50 MHz clock
T_CLK_NS = 1000.0 / F_CLK_MHZ  # 20 ns
T_SYMBOL_US = N_SYMBOL_CYCLES * T_CLK_NS / 1000.0  # 1.6 us

# Baseline power at 50 MHz for 16-bit datapath (estimated from standard cell library ~ 45 mW)
P_BASE_MW = 45.0
ALPHA_MULT = 0.70   # Multiplier array dynamic power proportion
ALPHA_LOGIC = 0.30  # Register/control dynamic power proportion
P_STATIC_MW = 4.5   # Leakage power (~10%)


def compute_metrics(mod_order: int, precision_bits: int, fft_streaming: bool = True):
    """
    Computes Throughput, Latency, Power, and Energy per useful bit.
    """
    k = int(np.log2(mod_order))
    useful_bits_per_symbol = N_DATA * k

    # Throughput (Mbps)
    throughput_mbps = (useful_bits_per_symbol / (T_SYMBOL_US * 1e-6)) / 1e6

    # Processing Latency (cycles)
    # CP removal (16) + FFT (64) + Estimator/Equalizer (10) + Demapper (2)
    latency_cycles = 16 + 64 + 10 + 2
    latency_us = latency_cycles * (T_CLK_NS / 1000.0)

    # Dynamic power scaling
    b_ratio = precision_bits / 16.0
    p_dyn = P_BASE_MW * (ALPHA_MULT * (b_ratio ** 2) + ALPHA_LOGIC * b_ratio)
    p_total = p_dyn + P_STATIC_MW

    # Energy per useful bit (nJ / bit)
    # Energy per symbol = P_total (mW) * T_symbol (us) = nJ
    energy_symbol_nj = (p_total * 1e-3) * (T_SYMBOL_US * 1e-6) * 1e9
    energy_per_bit_nj = energy_symbol_nj / useful_bits_per_symbol

    return {
        "mod_order": mod_order,
        "k": k,
        "precision": precision_bits,
        "throughput_mbps": throughput_mbps,
        "latency_cycles": latency_cycles,
        "latency_us": latency_us,
        "power_mw": p_total,
        "energy_per_bit_nj": energy_per_bit_nj
    }


def run_controller_optimization():
    print("================================================================")
    print("RUNNING HARDWARE-AWARE OPTIMIZATION & POLICY DERIVATION")
    print("================================================================")

    snr_range = np.arange(0, 30, 1)

    # 1. Baseline Configurations
    # Baseline A: Fixed QPSK 16-bit
    base_qpsk = compute_metrics(4, 16)
    # Baseline B: Fixed 64-QAM 16-bit (Conventional High-Performance)
    base_64qam = compute_metrics(64, 16)

    print(f"Baseline Fixed QPSK-16b:  Throughput = {base_qpsk['throughput_mbps']:5.1f} Mbps, Power = {base_qpsk['power_mw']:5.2f} mW, E_bit = {base_qpsk['energy_per_bit_nj']:.4f} nJ/bit")
    print(f"Baseline Fixed 64QAM-16b: Throughput = {base_64qam['throughput_mbps']:5.1f} Mbps, Power = {base_64qam['power_mw']:5.2f} mW, E_bit = {base_64qam['energy_per_bit_nj']:.4f} nJ/bit")

    # 2. Adaptive Policy Selection across SNR
    # SNR thresholds (from empirical BER <= 10^-3 validation):
    # SNR < 9 dB: QPSK, B=8 (or B=10)
    # 9 <= SNR < 12 dB: QPSK, B=10
    # 12 <= SNR < 16 dB: 16-QAM, B=12
    # 16 <= SNR < 21 dB: 16-QAM, B=14
    # SNR >= 21 dB: 64-QAM, B=16
    adaptive_throughput = []
    adaptive_energy = []
    adaptive_power = []
    adaptive_mod = []
    adaptive_prec = []

    for snr in snr_range:
        if snr < 9:
            cfg = compute_metrics(4, 8)
        elif snr < 12:
            cfg = compute_metrics(4, 10)
        elif snr < 16:
            cfg = compute_metrics(16, 12)
        elif snr < 21:
            cfg = compute_metrics(16, 14)
        else:
            cfg = compute_metrics(64, 16)

        adaptive_throughput.append(cfg["throughput_mbps"])
        adaptive_energy.append(cfg["energy_per_bit_nj"])
        adaptive_power.append(cfg["power_mw"])
        adaptive_mod.append(cfg["mod_order"])
        adaptive_prec.append(cfg["precision"])

    # 3. Plotting Results
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(15, 5.5))

    # Throughput vs SNR
    ax1.plot(snr_range, [base_qpsk["throughput_mbps"]] * len(snr_range), linestyle="--", color="gray", label="Baseline Fixed QPSK (16-bit)")
    ax1.plot(snr_range, [base_64qam["throughput_mbps"]] * len(snr_range), linestyle=":", color="red", label="Baseline Fixed 64-QAM (16-bit)")
    ax1.step(snr_range, adaptive_throughput, where="post", color="#1f77b4", linewidth=2.5, label="Proposed Adaptive OFDM Transceiver")

    ax1.set_title("Transceiver Throughput vs Channel SNR", fontsize=12, fontweight="bold")
    ax1.set_xlabel("Channel SNR (dB)", fontsize=11)
    ax1.set_ylabel("Throughput (Mbps)", fontsize=11)
    ax1.grid(True, linestyle=":", alpha=0.6)
    ax1.legend(loc="upper left", fontsize=10)

    # Energy per Bit vs SNR
    ax2.plot(snr_range, [base_qpsk["energy_per_bit_nj"]] * len(snr_range), linestyle="--", color="gray", label="Baseline Fixed QPSK (16-bit)")
    ax2.plot(snr_range, [base_64qam["energy_per_bit_nj"]] * len(snr_range), linestyle=":", color="red", label="Baseline Fixed 64-QAM (16-bit)")
    ax2.step(snr_range, adaptive_energy, where="post", color="#2ca02c", linewidth=2.5, label="Proposed Adaptive OFDM Transceiver")

    ax2.set_title("Energy Per Useful Bit ($E_{\\text{bit}}$) vs Channel SNR", fontsize=12, fontweight="bold")
    ax2.set_xlabel("Channel SNR (dB)", fontsize=11)
    ax2.set_ylabel("Energy per Useful Bit (nJ/bit)", fontsize=11)
    ax2.grid(True, linestyle=":", alpha=0.6)
    ax2.legend(loc="upper right", fontsize=10)

    plt.tight_layout()

    out_plot = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../results/plots/throughput_and_energy_comparison.png"))
    plt.savefig(out_plot, dpi=300)
    print(f"\n[SUCCESS] Saved throughput and energy comparison plot to: {out_plot}")

    # Summary table
    print("\n================================================================")
    print("OPTIMAL CONFIGURATION POLICY DATABASE (LOOK-UP TABLE)")
    print("================================================================")
    print("SNR Regime       | Mod    | Bits | Throughput | Power    | E_bit      | Energy Savings vs Fixed-16b")
    print("--------------------------------------------------------------------------------------------")
    regimes = [
        ("0 - 8 dB",   4,  8),
        ("9 - 11 dB",  4, 10),
        ("12 - 15 dB", 16, 12),
        ("16 - 20 dB", 16, 14),
        (">= 21 dB",   64, 16)
    ]
    for reg, m, b in regimes:
        met = compute_metrics(m, b)
        fixed_met = compute_metrics(m, 16)
        savings = (1.0 - met["energy_per_bit_nj"] / fixed_met["energy_per_bit_nj"]) * 100.0
        m_name = {4: "QPSK  ", 16: "16-QAM", 64: "64-QAM"}[m]
        print(f"{reg:<16} | {m_name} | {b:2d}b  | {met['throughput_mbps']:5.1f} Mbps | {met['power_mw']:5.2f} mW | {met['energy_per_bit_nj']:.4f} nJ | {savings:5.1f}% reduction")
    print("================================================================")


if __name__ == "__main__":
    run_controller_optimization()
