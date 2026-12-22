// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    tb/integration/tb_adaptive_ofdm_top.sv
// Purpose: Full End-to-End Transceiver Integration Testbench verifying
//          TX, Channel Emulator, RX, and Hardware Adaptive Controller.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module tb_adaptive_ofdm_top;

    logic        clk;
    logic        rst_n;
    logic        enable_trx;
    logic        enable_adaptation;
    logic        channel_bypass;
    logic [8:0]  manual_snr_q4;

    mod_type_t   manual_mod_sel;
    prec_type_t  manual_prec_sel;
    fft_cfg_t    manual_fft_cfg;

    mod_type_t   active_mod_sel;
    prec_type_t  active_prec_sel;
    fft_cfg_t    active_fft_cfg;
    logic [2:0]  controller_state;
    logic [15:0] adaptation_switches;
    logic [8:0]  measured_snr_q4;

    logic        rx_data_valid;
    logic [5:0]  rx_data_bits;
    logic        rx_data_last;
    logic        frame_boundary_strobe;

    int total_rx_symbols = 0;
    int total_rx_bits    = 0;
    int frames_observed  = 0;

    // Clock generation (50 MHz)
    initial clk = 0;
    always #10 clk = ~clk;

    // Instantiate Top-Level Device Under Test (DUT)
    adaptive_ofdm_top dut (
        .clk                   (clk),
        .rst_n                 (rst_n),
        .enable_trx            (enable_trx),
        .enable_adaptation     (enable_adaptation),
        .channel_bypass        (channel_bypass),
        .manual_snr_q4         (manual_snr_q4),
        .manual_mod_sel        (manual_mod_sel),
        .manual_prec_sel       (manual_prec_sel),
        .manual_fft_cfg        (manual_fft_cfg),
        .active_mod_sel        (active_mod_sel),
        .active_prec_sel       (active_prec_sel),
        .active_fft_cfg        (active_fft_cfg),
        .controller_state      (controller_state),
        .adaptation_switches   (adaptation_switches),
        .measured_snr_q4       (measured_snr_q4),
        .rx_data_valid         (rx_data_valid),
        .rx_data_bits          (rx_data_bits),
        .rx_data_last          (rx_data_last),
        .frame_boundary_strobe (frame_boundary_strobe)
    );

    // Frame boundary monitor
    always @(posedge clk) begin
        if (frame_boundary_strobe) begin
            frames_observed++;
            $display("[SIM TIME %0t ns] FRAME BOUNDARY #%0d DETECTED! Active Config: Mod=%s, Prec=%0d bits, Switches=%0d",
                $time, frames_observed,
                (active_mod_sel == MOD_QPSK) ? "QPSK" : (active_mod_sel == MOD_16QAM) ? "16-QAM" : "64-QAM",
                (active_prec_sel == PREC_8BIT) ? 8 : (active_prec_sel == PREC_10BIT) ? 10 :
                (active_prec_sel == PREC_12BIT) ? 12 : (active_prec_sel == PREC_14BIT) ? 14 : 16,
                adaptation_switches
            );
        end
    end

    // Receiver bit stream monitor
    always @(posedge clk) begin
        if (rx_data_valid) begin
            total_rx_bits++;
            if (rx_data_last) begin
                total_rx_symbols++;
            end
        end
    end

    initial begin
        $display("=================================================================");
        $display("STARTING FULL TRANSCEIVER INTEGRATION & ADAPTIVE VERIFICATION");
        $display("=================================================================");

        // Setup waveform dumping for GTKWave
        $dumpfile("sim/waves_adaptive_ofdm_top.vcd");
        $dumpvars(0, tb_adaptive_ofdm_top);

        rst_n             = 0;
        enable_trx        = 0;
        enable_adaptation = 0;
        channel_bypass    = 1; // Start in clean loopback
        manual_snr_q4     = 9'd112; // 7 dB
        manual_mod_sel    = MOD_QPSK;
        manual_prec_sel   = PREC_8BIT;
        manual_fft_cfg    = FFT_CFG_STREAMING;

        repeat (5) @(posedge clk);
        rst_n = 1;
        repeat (5) @(posedge clk);

        // -------------------------------------------------------------
        // Step 1: Baseline Static Manual Transmission (QPSK, 8-bit)
        // -------------------------------------------------------------
        $display("\n--- Step 1: Testing Manual Baseline (QPSK, 8-bit, Ideal Loopback) ---");
        enable_trx = 1;

        // Monitor internal TX pipeline state
        repeat (10) begin
            $display("[DBG TX STATE time=%0t] gen_valid=%b, gen_ready=%b, scm_state=%0d, scm_cnt=(%0d,%0d), ifft_state=%0d, ifft_in_cnt=%0d, cp_state=%0d",
                $time,
                dut.u_tx.gen_valid, dut.u_tx.gen_ready,
                dut.u_tx.u_scm.state, dut.u_tx.u_scm.in_cnt, dut.u_tx.u_scm.out_bin_cnt,
                dut.u_tx.u_ifft_64.state, dut.u_tx.u_ifft_64.in_cnt,
                dut.u_tx.u_cp_insert.state
            );
            repeat (20) @(posedge clk);
        end

        // -------------------------------------------------------------
        // Step 2: Enable Autonomous Adaptive Controller
        // -------------------------------------------------------------
        $display("\n--- Step 2: Enabling Autonomous Adaptation Controller ---");
        enable_adaptation = 1;
        channel_bypass    = 0; // Active channel emulation

        // Condition A: Severe channel noise (SNR = 6 dB -> 6 * 16 = 96 in Q5.4)
        $display("\n--- Channel Condition A: Severe Noise (SNR = 6 dB) ---");
        manual_snr_q4 = 9'd96;
        repeat (600) @(posedge clk);

        // Condition B: Improving channel (SNR = 14 dB -> 14 * 16 = 224 in Q5.4)
        // Expect transition to 16-QAM, 12-bit precision
        $display("\n--- Channel Condition B: Improving Link (SNR = 14 dB) ---");
        manual_snr_q4 = 9'd224;
        repeat (800) @(posedge clk);

        // Condition C: Excellent channel (SNR = 24 dB -> 24 * 16 = 384 in Q5.4)
        // Expect transition to 64-QAM, 16-bit precision
        $display("\n--- Channel Condition C: Pristine Channel (SNR = 24 dB) ---");
        manual_snr_q4 = 9'd384;
        repeat (800) @(posedge clk);

        // Condition D: Sudden deep fade back to severe noise (SNR = 7 dB)
        $display("\n--- Channel Condition D: Rapid Deep Fade (SNR = 7 dB) ---");
        manual_snr_q4 = 9'd112;
        repeat (800) @(posedge clk);

        $display("\n=================================================================");
        $display("TRANSCEIVER INTEGRATION VERIFICATION COMPLETE");
        $display("Total Frames Observed:      %0d", frames_observed);
        $display("Total Data Symbols Decoded: %0d", total_rx_symbols);
        $display("Total Data Subcarriers:     %0d", total_rx_bits);
        $display("Adaptive Transitions Made:  %0d", adaptation_switches);
        $display("Final Controller FSM State: %0d", controller_state);
        $display("Final Active Modulation:    %s",
            (active_mod_sel == MOD_QPSK) ? "QPSK" : (active_mod_sel == MOD_16QAM) ? "16-QAM" : "64-QAM");
        $display("Final Active Precision:     %0d bits",
            (active_prec_sel == PREC_8BIT) ? 8 : (active_prec_sel == PREC_10BIT) ? 10 :
            (active_prec_sel == PREC_12BIT) ? 12 : (active_prec_sel == PREC_14BIT) ? 14 : 16);
        $display("=================================================================");

        if (frames_observed >= 4 && adaptation_switches >= 2) begin
            $display("[RESULT] >>> TRANSCEIVER VERIFICATION PASSED WITH FLYING COLORS! <<<");
            $finish(0);
        end else begin
            $display("[RESULT] >>> TRANSCEIVER VERIFICATION FAILED TO OBSERVE TRANSITIONS <<<");
            $finish(1);
        end
    end

endmodule
