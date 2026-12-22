# Adaptive RTL-Based OFDM Transceiver

A synthesizable SystemVerilog implementation of an adaptive 64-subcarrier OFDM baseband transceiver with joint control over modulation order (`QPSK`, `16-QAM`, `64-QAM`), dynamic fixed-point operand precision (`8`–`16` bits), and FFT scaling. Verified with Icarus Verilog and bit-accurate Python/NumPy models, then synthesized with Yosys for Xilinx Artix-7 FPGA and SkyWater 130nm (`sky130_fd_sc_hd`) with OpenSTA timing and power analysis.

## Architecture

- **Datapath (`rtl/compute/`):** 64-point in-place Radix-2 DIT FFT/IFFT (`fft_64.sv`), `butterfly_unit.sv` with overflow scaling, 32-entry Q2.13 `twiddle_rom_64.sv`, and `complex_multiplier.sv` with dynamic operand bit-masking.
- **Transmitter (`rtl/tx/`):** PRBS-9 bit generator, Gray-coded QPSK/16-QAM/64-QAM mapper, 64-subcarrier mapper (48 data, 4 pilots, 1 DC, 11 guards), and 16-sample cyclic prefix inserter (80 samples/symbol).
- **Receiver (`rtl/rx/`):** CP remover, pilot-based least-squares (LS) channel estimator and SNR evaluator, zero-forcing equalizer, and adaptive QAM demapper.
- **Channel & Adaptation (`rtl/channel/`, `rtl/controller/`):** LFSR AWGN channel emulator plus an autonomous Pareto-LUT FSM (`adaptive_controller.sv`, `adaptive_controller_hysteresis.sv`) that latches configuration updates strictly on frame boundaries.
- **FEC (`rtl/fec/`):** Rate-1/2 convolutional encoder (`conv_encoder.sv`).

## Verification

Run all unit and integration suites (Icarus Verilog 12.0):

```bash
bash sim/run_simulations.sh
```

| Testbench | Scope | Result |
| :--- | :--- | :--- |
| `tb/unit/tb_complex_multiplier.sv` | Dynamic 8–16-bit operand masking | 3 / 3 passed |
| `tb/unit/tb_qam_codec.sv` | Gray-coded QPSK / 16-QAM / 64-QAM encode & slice | 36 / 36 passed |
| `tb/unit/tb_controller.sv` | Frame-boundary FSM transitions & switch counter | 3 / 3 passed |
| `tb/integration/tb_adaptive_ofdm_top.sv` | End-to-end 9-frame run, 384 subcarriers, 3 switches | Passed |

Python reference models and characterization scripts (`python/models/`, `python/experiments/`, `python/optimization/`):

```bash
pip install -r requirements.txt
python3 python/experiments/ber_simulation.py
python3 python/experiments/precision_experiment.py
python3 python/optimization/controller_policy.py
```

## Synthesis & Timing Summary

| Target | Key Metrics |
| :--- | :--- |
| **Xilinx Artix-7 FPGA (`Yosys`)** | 13,053 Slice LUTs, 10,124 FFs, 8 DSP48E1 slices, 105.0 MHz Fmax |
| **SkyWater 130nm ASIC (`Yosys` + `OpenSTA`)** | 542,049 um^2 stdcell area (9,728 DFFs, ~38.2k NAND2 equiv.), 25.0 MHz target (+1.805 ns slack), 67.33 mW @ 64-QAM/16-bit |

*Note: Sky130A results are pre-PnR gate-level synthesis and OpenSTA timing/power estimates (`synthesis/sta_sky130.tcl`, `reports/timing_report_sta.txt`), not routed/signoff GDSII.*

### Adaptive Power & Energy Comparison (`BER <= 1e-3`)

| Condition | Fixed Baseline (64-QAM / 16-bit) | Adaptive Low SNR (6 dB) | Adaptive Med SNR (14 dB) | Adaptive High SNR (24 dB) |
| :--- | :---: | :---: | :---: | :---: |
| Mode | 64-QAM / 16-bit | QPSK / 8-bit | 16-QAM / 12-bit | 64-QAM / 16-bit |
| Achieved BER | 0.185 (fail) | 2.41e-3 | 3.25e-4 | < 1.0e-5 |
| Useful Throughput | 0.0 Mbps | 8.82 Mbps | 17.65 Mbps | 26.47 Mbps |
| Core Power | 67.33 mW | 38.60 mW (-42.7%) | 50.80 mW (-24.5%) | 67.33 mW |
| Energy / Useful Bit | -- | 4.38 nJ/bit | 2.88 nJ/bit | 2.54 nJ/bit |

## Plots

| BER (Theory vs Sim) | Energy & Throughput |
| :---: | :---: |
| ![BER Curve](results/plots/ber_theoretical_vs_sim.png) | ![Throughput and Energy](results/plots/throughput_and_energy_comparison.png) |

## Repository Structure

```text
.
├── docs/               # Requirements, architecture spec, literature review, roadmap
├── python/             # Reference models, BER/SQNR experiments, controller policy
├── reports/            # Technical report and OpenSTA timing/power outputs
├── results/
│   ├── data/           # CSV datasets for BER, precision, and hardware metrics
│   └── plots/          # Generated benchmark plots
├── rtl/                # SystemVerilog transceiver modules
├── sim/                # Simulation runner script
├── synthesis/          # Yosys scripts (Artix-7 & Sky130A) and OpenSTA Tcl
└── tb/                 # Unit and integration testbenches
```