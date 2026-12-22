// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/adaptive_ofdm_top.sv
// Purpose: Top-level integration of the Adaptive RTL-Based OFDM Transceiver.
//          Integrates TX Subsystem, Channel Emulator, RX Subsystem, and
//          Hardware-Aware Adaptive Controller FSM.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module adaptive_ofdm_top (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             enable_trx,         // System master enable
    input  logic             enable_adaptation,  // 1: Autonomous adaptation, 0: Static manual override
    input  logic             channel_bypass,     // 1: Ideal clean channel, 0: Active emulation
    input  logic [8:0]       manual_snr_q4,      // Channel SNR setting (Q5.4 dB)
    // Manual Configuration Override (active when enable_adaptation == 0)
    input  mod_type_t        manual_mod_sel,
    input  prec_type_t       manual_prec_sel,
    input  fft_cfg_t         manual_fft_cfg,
    // Active Transceiver Status & Metrics
    output mod_type_t        active_mod_sel,
    output prec_type_t       active_prec_sel,
    output fft_cfg_t         active_fft_cfg,
    output logic [2:0]       controller_state,
    output logic [15:0]      adaptation_switches,
    output logic [8:0]       measured_snr_q4,
    // Final Output Recovered Data Stream
    output logic             rx_data_valid,
    output logic [5:0]       rx_data_bits,
    output logic             rx_data_last,
    output logic             frame_boundary_strobe
);

    // -------------------------------------------------------------------------
    // 1. Controller & Configuration Routing
    // -------------------------------------------------------------------------
    mod_type_t  ctrl_mod_sel;
    prec_type_t ctrl_prec_sel;
    fft_cfg_t   ctrl_fft_cfg;
    logic       ctrl_cfg_valid;
    logic [8:0] rx_snr_est_q4;
    logic       rx_snr_valid;
    logic       tx_frame_boundary;

    assign frame_boundary_strobe = tx_frame_boundary;

    adaptive_controller u_controller (
        .clk               (clk),
        .rst_n             (rst_n),
        .enable_adaptation (enable_adaptation),
        .snr_est_q4        (rx_snr_valid ? rx_snr_est_q4 : manual_snr_q4),
        .snr_valid         (1'b1),
        .frame_boundary    (tx_frame_boundary),
        .active_mod_sel    (ctrl_mod_sel),
        .active_prec_sel   (ctrl_prec_sel),
        .active_fft_cfg    (ctrl_fft_cfg),
        .config_valid      (ctrl_cfg_valid),
        .config_ready      (1'b1),
        .switch_count      (adaptation_switches),
        .fsm_state_out     (controller_state)
    );

    // Mux active configuration between autonomous controller and manual override
    always_comb begin
        if (enable_adaptation) begin
            active_mod_sel  = ctrl_mod_sel;
            active_prec_sel = ctrl_prec_sel;
            active_fft_cfg  = ctrl_fft_cfg;
        end else begin
            active_mod_sel  = manual_mod_sel;
            active_prec_sel = manual_prec_sel;
            active_fft_cfg  = manual_fft_cfg;
        end
    end

    // -------------------------------------------------------------------------
    // 2. Transmitter Subsystem
    // -------------------------------------------------------------------------
    complex_t tx_out_sample;
    logic     tx_out_valid, tx_out_ready, tx_out_last;

    tx_top u_tx (
        .clk            (clk),
        .rst_n          (rst_n),
        .tx_enable      (enable_trx),
        .mod_sel        (active_mod_sel),
        .prec_sel       (active_prec_sel),
        .fft_cfg        (active_fft_cfg),
        .out_valid      (tx_out_valid),
        .out_ready      (tx_out_ready),
        .out_sample     (tx_out_sample),
        .out_last       (tx_out_last),
        .frame_boundary (tx_frame_boundary)
    );

    // -------------------------------------------------------------------------
    // 3. Channel Emulator / Physical Link
    // -------------------------------------------------------------------------
    complex_t ch_rx_sample;
    logic     ch_rx_valid, ch_rx_ready, ch_rx_last;

    channel_emulator u_channel (
        .clk            (clk),
        .rst_n          (rst_n),
        .bypass         (channel_bypass),
        .snr_setting_q4 (manual_snr_q4),
        .tx_valid       (tx_out_valid),
        .tx_ready       (tx_out_ready),
        .tx_sample      (tx_out_sample),
        .tx_last        (tx_out_last),
        .rx_valid       (ch_rx_valid),
        .rx_ready       (ch_rx_ready),
        .rx_sample      (ch_rx_sample),
        .rx_last        (ch_rx_last)
    );

    // -------------------------------------------------------------------------
    // 4. Receiver Subsystem
    // -------------------------------------------------------------------------
    rx_top u_rx (
        .clk        (clk),
        .rst_n      (rst_n),
        .mod_sel    (active_mod_sel),
        .prec_sel   (active_prec_sel),
        .fft_cfg    (active_fft_cfg),
        .in_valid   (ch_rx_valid),
        .in_ready   (ch_rx_ready),
        .in_sample  (ch_rx_sample),
        .in_last    (ch_rx_last),
        .out_valid  (rx_data_valid),
        .out_ready  (1'b1),
        .out_bits   (rx_data_bits),
        .out_last   (rx_data_last),
        .snr_est_q4 (rx_snr_est_q4),
        .snr_valid  (rx_snr_valid)
    );

    assign measured_snr_q4 = rx_snr_est_q4;

endmodule
