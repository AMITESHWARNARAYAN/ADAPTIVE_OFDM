#!/usr/bin/env bash
# =============================================================================
# Project: Adaptive RTL-Based OFDM Transceiver
# File:    sim/run_simulations.sh
# Purpose: Regression runner compiling and executing all SystemVerilog testbenches
#          using Icarus Verilog (iverilog -g2012) and vvp.
# =============================================================================

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

echo "=================================================================="
echo "STARTING SYSTEMVERILOG RTL REGRESSION SUITE (ICARUS VERILOG 12.0)"
echo "=================================================================="

INC_DIRS="-I rtl/common -I rtl/compute -I rtl/tx -I rtl/rx -I rtl/channel -I rtl/controller"

# 1. Complex Multiplier Unit Test
echo ""
echo "[RUNNING] Unit Test 1: Complex Multiplier with Dynamic Masking..."
iverilog -g2012 $INC_DIRS -o sim/tb_complex_multiplier.vvp \
    rtl/common/ofdm_defines.svh \
    rtl/compute/complex_multiplier.sv \
    tb/unit/tb_complex_multiplier.sv
vvp sim/tb_complex_multiplier.vvp

# 2. QAM Codec Unit Test
echo ""
echo "[RUNNING] Unit Test 2: QAM Mapper & Demapper..."
iverilog -g2012 $INC_DIRS -o sim/tb_qam_codec.vvp \
    rtl/common/ofdm_defines.svh \
    rtl/tx/qam_mapper.sv \
    rtl/rx/qam_demapper.sv \
    tb/unit/tb_qam_codec.sv
vvp sim/tb_qam_codec.vvp

# 3. Adaptive Controller Unit Test
echo ""
echo "[RUNNING] Unit Test 3: Adaptive Controller FSM & LUT..."
iverilog -g2012 $INC_DIRS -o sim/tb_controller.vvp \
    rtl/common/ofdm_defines.svh \
    rtl/controller/configuration_lut.sv \
    rtl/controller/adaptive_controller.sv \
    tb/unit/tb_controller.sv
vvp sim/tb_controller.vvp

# 4. Top-Level Integration & Adaptive Transceiver Test
echo ""
echo "[RUNNING] Integration Test 4: Top-Level Adaptive OFDM Transceiver..."
iverilog -g2012 $INC_DIRS -o sim/tb_adaptive_ofdm_top.vvp \
    rtl/common/ofdm_defines.svh \
    rtl/compute/complex_multiplier.sv \
    rtl/compute/butterfly_unit.sv \
    rtl/compute/twiddle_rom_64.sv \
    rtl/compute/fft_64.sv \
    rtl/tx/bit_generator.sv \
    rtl/tx/qam_mapper.sv \
    rtl/tx/subcarrier_mapper.sv \
    rtl/tx/cyclic_prefix_insert.sv \
    rtl/tx/tx_top.sv \
    rtl/channel/channel_emulator.sv \
    rtl/rx/cyclic_prefix_remove.sv \
    rtl/rx/channel_estimator.sv \
    rtl/rx/channel_equalizer.sv \
    rtl/rx/qam_demapper.sv \
    rtl/rx/rx_top.sv \
    rtl/controller/configuration_lut.sv \
    rtl/controller/adaptive_controller.sv \
    rtl/adaptive_ofdm_top.sv \
    tb/integration/tb_adaptive_ofdm_top.sv
vvp sim/tb_adaptive_ofdm_top.vvp

# 5. Deterministic A/B Hardware Benchmark (Reference vs Adaptive)
echo ""
echo "[RUNNING] Benchmark Test 5: Deterministic RTL A/B Benchmark (Reference vs. Adaptive)..."
iverilog -g2012 $INC_DIRS -o sim/tb_ab_comparison.vvp \
    rtl/common/ofdm_defines.svh \
    rtl/compute/complex_multiplier.sv \
    rtl/compute/butterfly_unit.sv \
    rtl/compute/twiddle_rom_64.sv \
    rtl/compute/fft_64.sv \
    rtl/tx/bit_generator.sv \
    rtl/tx/qam_mapper.sv \
    rtl/tx/subcarrier_mapper.sv \
    rtl/tx/cyclic_prefix_insert.sv \
    rtl/tx/tx_top.sv \
    rtl/channel/channel_emulator.sv \
    rtl/rx/cyclic_prefix_remove.sv \
    rtl/rx/channel_estimator.sv \
    rtl/rx/channel_equalizer.sv \
    rtl/rx/qam_demapper.sv \
    rtl/rx/rx_top.sv \
    rtl/controller/configuration_lut.sv \
    rtl/controller/adaptive_controller.sv \
    rtl/adaptive_ofdm_top.sv \
    tb/integration/tb_ab_comparison.sv
vvp sim/tb_ab_comparison.vvp

echo ""
echo "=================================================================="
echo "ALL SYSTEMVERILOG SIMULATION TESTS PASSED SUCCESSFULLY!"
echo "=================================================================="
