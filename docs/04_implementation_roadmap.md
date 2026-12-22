# Implementation Roadmap & Verification Plan

**Project:** Adaptive RTL-Based OFDM Transceiver  
**Document:** Implementation Roadmap and Milestone Verification Plan  
**Status:** Approved  

---

## 1. Project Phase Breakdown

```mermaid
flowchart TD
    P1["Phase 1: Research, Requirements & Architecture Specification"] --> P2["Phase 2: Comprehensive Python Reference Model & Simulation"]
    P2 --> P3["Phase 3: Fixed-Point & Precision Adaptation Characterization"]
    P3 --> P4["Phase 4: Synthesizable SystemVerilog RTL Design"]
    P4 --> P5["Phase 5: Multi-Level RTL Verification & Python Co-Simulation"]
    P5 --> P6["Phase 6: FPGA & ASIC Synthesis and Resource/Energy Evaluation"]
    P6 --> P7["Phase 7: Comparative Evaluation & Final Deliverables"]
```

---

## 2. Milestone Descriptions and Deliverables

### Phase 1: Research, Requirements & Architecture (COMPLETED)
- **Deliverables:**
  - `docs/01_literature_review.md`: Literature review with verified DOIs, mathematical formulations, and comparison matrix.
  - `docs/02_system_requirements.md`: Optimization problem formulation, trade-offs, and technical specifications.
  - `docs/03_architecture_specification.md`: Subsystem architectures, datapath word-lengths, handshaking protocols, and FSM design.
  - `docs/04_implementation_roadmap.md`: Step-by-step development schedule with pass/fail criteria.

### Phase 2: Comprehensive Python Reference Model (`python/models/`)
- **Objectives:**
  1. Build end-to-end floating-point OFDM transceiver pipeline:
     - PRBS bit generator.
     - Gray-mapped QPSK, 16-QAM, and 64-QAM modulation/demodulation.
     - Subcarrier mapping (48 data, 4 pilots at $\pm 7, \pm 21$, 1 DC null, 11 guard bands).
     - 64-point IFFT / FFT.
     - Cyclic prefix insertion ($N_{\text{CP}} = 16$) and removal.
     - AWGN and Rayleigh fading channels with configurable SNR ($0$ to $35\text{ dB}$).
     - LS pilot-based channel estimation and Zero-Forcing / MMSE equalization.
  2. Run Monte-Carlo simulations to validate theoretical vs. experimental BER curves:
     - Generate publication-quality plots: `results/plots/ber_awgn_theoretical_vs_sim.png` and `ber_rayleigh_sim.png`.
     - Verify $\pm 0.2\text{ dB}$ alignment with analytical formulas.

### Phase 3: Fixed-Point Arithmetic & Precision Adaptation Characterization (`python/experiments/`)
- **Objectives:**
  1. Implement bit-accurate fixed-point emulation classes ($Q_{m.n}$, truncation, saturation, rounding).
  2. Evaluate word-lengths $B \in \{8, 10, 12, 14, 16\}$ bits across all three modulation schemes.
  3. Measure Signal-to-Quantization-Noise Ratio (SQNR) and BER degradation curves:
     - Generate `results/plots/ber_vs_precision.png`.
     - Extract SNR threshold boundaries where lower precision yields zero BER loss.
  4. Build the configuration database table ($M, B, \text{SNR}, \text{BER}, E_{\text{bit}}$) to populate the RTL Configuration LUT.

### Phase 4: Synthesizable SystemVerilog RTL Implementation (`rtl/`)
- **Objectives:**
  1. **Common Modules (`rtl/common/`):**
     - Parameterized FIFO, pipeline registers, dual-port RAM, handshake controllers.
  2. **Compute Modules (`rtl/compute/`):**
     - Complex multiplier (`complex_multiplier.sv`) with operand gating for dynamic word-length.
     - Radix-2 butterfly unit (`butterfly_unit.sv`) with scaling and truncation.
     - 64-point FFT / IFFT core (`fft_64.sv`, `ifft_64.sv`).
  3. **Transmitter Modules (`rtl/tx/`):**
     - PRBS generator (`bit_generator.sv`).
     - QAM mapper (`qam_mapper.sv`).
     - Subcarrier mapper (`subcarrier_mapper.sv`).
     - Cyclic prefix inserter (`cyclic_prefix_insert.sv`).
  4. **Receiver Modules (`rtl/rx/`):**
     - Cyclic prefix remover (`cyclic_prefix_remove.sv`).
     - Pilot extractor & LS channel estimator (`channel_estimator.sv`).
     - Equalizer (`channel_equalizer.sv`).
     - QAM demapper (`qam_demapper.sv`).
  5. **Adaptive Controller Subsystem (`rtl/controller/`):**
     - SNR estimator (`snr_estimator.sv`).
     - Synthesizable Pareto Configuration LUT (`configuration_lut.sv`).
     - Transceiver Controller FSM (`adaptive_controller.sv`).
  6. **Top-Level Transceiver (`rtl/adaptive_ofdm_top.sv`):**
     - Complete closed-loop top-level with loopback channel and external interface.

### Phase 5: Verification & Simulation Suite (`tb/` & `sim/`)
- **Objectives:**
  1. Unit testbenches for all submodules (`tb/unit/`).
  2. Integration testbenches (`tb/integration/tb_tx_top.sv`, `tb_rx_top.sv`, `tb_adaptive_ofdm_top.sv`).
  3. Co-simulation scripts comparing RTL outputs against Python reference test vectors.
  4. Automated regression runner (`sim/run_simulations.sh`) executing in Icarus Verilog 12.0.

### Phase 6: FPGA & ASIC Synthesis and Resource/Energy Evaluation (`synthesis/`)
- **Objectives:**
  1. **FPGA Synthesis (Yosys `synth_xilinx -family xc7`):**
     - Synthesize individual modules and top-level.
     - Report LUTs, Flip-Flops, DSP48 slices, BRAMs, and estimated $F_{\text{max}}$.
  2. **ASIC Synthesis (OpenLane / SKY130):**
     - Standard-cell synthesis, gate count, silicon area ($\mu\text{m}^2$).
     - Static timing analysis and power estimation.
  3. Energy per bit calculation across all $(M, B)$ modes.

### Phase 7: Comparative Evaluation & Final Project Report (`docs/`, `reports/`)
- **Objectives:**
  1. Compare Baseline (fixed 16-bit 64-QAM) vs. Proposed Adaptive Transceiver.
  2. Generate final performance comparison charts ($E_{\text{bit}}$ reduction %, throughput, latency, area).
  3. Document experimental conclusions and future enhancements.
