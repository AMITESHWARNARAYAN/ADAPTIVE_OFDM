// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    tb/unit/tb_controller.sv
// Purpose: Unit testbench verifying Adaptive Controller FSM, configuration LUT,
//          and safe frame-boundary handshaking.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module tb_controller;

    logic        clk;
    logic        rst_n;
    logic        enable_adaptation;
    logic [8:0]  snr_est_q4;
    logic        snr_valid;
    logic        frame_boundary;

    mod_type_t   active_mod_sel;
    prec_type_t  active_prec_sel;
    fft_cfg_t    active_fft_cfg;
    logic        config_valid;
    logic [15:0] switch_count;
    logic [2:0]  fsm_state;

    int error_count = 0;
    int test_count  = 0;

    initial clk = 0;
    always #10 clk = ~clk;

    adaptive_controller dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .enable_adaptation (enable_adaptation),
        .snr_est_q4        (snr_est_q4),
        .snr_valid         (snr_valid),
        .frame_boundary    (frame_boundary),
        .active_mod_sel    (active_mod_sel),
        .active_prec_sel   (active_prec_sel),
        .active_fft_cfg    (active_fft_cfg),
        .config_valid      (config_valid),
        .config_ready      (1'b1),
        .switch_count      (switch_count),
        .fsm_state_out     (fsm_state)
    );

    initial begin
        $display("==================================================");
        $display("STARTING UNIT TEST: ADAPTIVE CONTROLLER FSM & LUT");
        $display("==================================================");

        rst_n             = 0;
        enable_adaptation = 1;
        snr_est_q4        = 9'd100; // ~6.2 dB
        snr_valid         = 0;
        frame_boundary    = 0;

        repeat (4) @(posedge clk);
        rst_n = 1;
        repeat (2) @(posedge clk);

        // Test 1: Low SNR (< 9 dB) -> should select QPSK with 8-bit precision
        test_count++;
        snr_est_q4 = 9'd112; // 7.0 dB (7 * 16 = 112)
        snr_valid  = 1;
        repeat (2) @(posedge clk);
        snr_valid  = 0;

        repeat (2) @(posedge clk);
        // Assert frame boundary to latch
        frame_boundary = 1;
        @(posedge clk);
        frame_boundary = 0;
        repeat (2) @(posedge clk);

        if (active_mod_sel == MOD_QPSK && active_prec_sel == PREC_8BIT) begin
            $display("[PASS] Test 1 (SNR=7 dB): Selected QPSK, 8-bit precision");
        end else begin
            $display("[FAIL] Test 1: Expected QPSK/8b, got mod=%0d, prec=%0d", active_mod_sel, active_prec_sel);
            error_count++;
        end

        // Test 2: Moderate SNR (14 dB -> 14 * 16 = 224 in Q5.4) -> should select 16-QAM with 12-bit precision
        test_count++;
        snr_est_q4 = 9'd224;
        snr_valid  = 1;
        repeat (2) @(posedge clk);
        snr_valid  = 0;

        repeat (2) @(posedge clk);
        // Before frame boundary, active config must NOT change yet!
        if (active_mod_sel != MOD_QPSK) begin
            $display("[FAIL] Test 2: Config updated prematurely before frame_boundary!");
            error_count++;
        end else begin
            $display("[PASS] Test 2: Staged config held safely before frame boundary");
        end

        // Trigger frame boundary
        $display("[DBG] BEFORE BOUNDARY: snr_est=%0d, lut_mod=%0d, staged_mod=%0d, active_mod=%0d",
            snr_est_q4, dut.lut_mod_sel, dut.staged_mod_sel, active_mod_sel);
        frame_boundary = 1;
        @(posedge clk);
        #1;
        $display("[DBG] AT BOUNDARY POSEDGE: staged_mod=%0d, active_mod=%0d", dut.staged_mod_sel, active_mod_sel);
        frame_boundary = 0;
        repeat (2) @(posedge clk);
        #1;
        $display("[DBG] AFTER BOUNDARY: staged_mod=%0d, active_mod=%0d", dut.staged_mod_sel, active_mod_sel);

        if (active_mod_sel == MOD_16QAM && active_prec_sel == PREC_12BIT) begin
            $display("[PASS] Test 2 (SNR=14 dB): Safely transitioned to 16-QAM, 12-bit precision on boundary");
        end else begin
            $display("[FAIL] Test 2: Expected 16-QAM/12b, got mod=%0d, prec=%0d", active_mod_sel, active_prec_sel);
            error_count++;
        end

        // Test 3: High SNR (24 dB -> 24 * 16 = 384) -> should select 64-QAM with 16-bit precision
        test_count++;
        snr_est_q4 = 9'd384;
        snr_valid  = 1;
        repeat (2) @(posedge clk);
        snr_valid  = 0;

        repeat (2) @(posedge clk);
        frame_boundary = 1;
        @(posedge clk);
        frame_boundary = 0;
        repeat (2) @(posedge clk);

        if (active_mod_sel == MOD_64QAM && active_prec_sel == PREC_16BIT) begin
            $display("[PASS] Test 3 (SNR=24 dB): Safely transitioned to 64-QAM, 16-bit precision");
        end else begin
            $display("[FAIL] Test 3: Expected 64-QAM/16b, got mod=%0d, prec=%0d", active_mod_sel, active_prec_sel);
            error_count++;
        end

        // Check switch counter
        $display("[INFO] Total adaptive switches recorded: %0d", switch_count);
        if (switch_count >= 2) begin
            $display("[PASS] Switch counter correctly incremented on transitions");
        end else begin
            $display("[FAIL] Switch counter expected >= 2, got %0d", switch_count);
            error_count++;
        end

        $display("==================================================");
        $display("CONTROLLER UNIT TEST SUMMARY: %0d Tests, %0d Failures", test_count, error_count);
        $display("==================================================");

        if (error_count == 0) $finish(0);
        else $finish(1);
    end

endmodule
