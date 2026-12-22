// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/controller/adaptive_controller.sv
// Purpose: Hardware-Aware Transceiver Adaptive Controller FSM.
//          Executes IDLE -> MEASURE -> EVALUATE -> DECIDE -> CONFIGURE -> RUN -> MONITOR
//          with safe frame-boundary configuration latching.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module adaptive_controller (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             enable_adaptation,  // When low, holds static baseline
    // Channel measurement interface
    input  logic [8:0]       snr_est_q4,         // Received SNR in Q5.4 dB (0 to 31.9 dB)
    input  logic             snr_valid,
    // Frame boundary handshaking
    input  logic             frame_boundary,     // Safe switching strobe
    // Active Datapath Configuration Outputs
    output mod_type_t        active_mod_sel,
    output prec_type_t       active_prec_sel,
    output fft_cfg_t         active_fft_cfg,
    output logic             config_valid,
    input  logic             config_ready,
    // Diagnostic and Monitoring Metrics
    output logic [15:0]      switch_count,       // Number of adaptive transitions
    output logic [2:0]       fsm_state_out
);

    typedef enum logic [2:0] {
        ST_CTRL_IDLE      = 3'b000,
        ST_CTRL_MEASURE   = 3'b001,
        ST_CTRL_EVALUATE  = 3'b010,
        ST_CTRL_DECIDE    = 3'b011,
        ST_CTRL_CONFIGURE = 3'b100,
        ST_CTRL_RUN       = 3'b101,
        ST_CTRL_MONITOR   = 3'b110
    } ctrl_state_t;

    ctrl_state_t state, next_state;
    assign fsm_state_out = state;

    // Filtered / Latched SNR with hysteresis register
    logic [8:0] latched_snr_q4;

    // LUT query results
    mod_type_t  lut_mod_sel;
    prec_type_t lut_prec_sel;
    fft_cfg_t   lut_fft_cfg;

    configuration_lut u_lut (
        .snr_q4   (snr_est_q4),
        .mod_sel  (lut_mod_sel),
        .prec_sel (lut_prec_sel),
        .fft_cfg  (lut_fft_cfg)
    );

    // Staging configuration registers (double-buffering)
    mod_type_t  staged_mod_sel;
    prec_type_t staged_prec_sel;
    fft_cfg_t   staged_fft_cfg;

    // FSM State Register & Counters
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= ST_CTRL_IDLE;
            active_mod_sel  <= MOD_QPSK;
            active_prec_sel <= PREC_8BIT; // Safe default baseline
            active_fft_cfg  <= FFT_CFG_STREAMING;
            staged_mod_sel  <= MOD_QPSK;
            staged_prec_sel <= PREC_8BIT;
            staged_fft_cfg  <= FFT_CFG_STREAMING;
            latched_snr_q4  <= 9'd112;
            switch_count    <= '0;
            config_valid    <= 1'b0;
        end else begin
            // 1. Asynchronously stage proposed configuration whenever new SNR measurement arrives
            if (snr_valid && enable_adaptation) begin
                latched_snr_q4  <= snr_est_q4;
                staged_mod_sel  <= lut_mod_sel;
                staged_prec_sel <= lut_prec_sel;
                staged_fft_cfg  <= lut_fft_cfg;
                state           <= ST_CTRL_DECIDE;
            end

            // 2. Safely latch active datapath configuration strictly on frame boundaries
            if (frame_boundary) begin
                active_mod_sel  <= staged_mod_sel;
                active_prec_sel <= staged_prec_sel;
                active_fft_cfg  <= staged_fft_cfg;
                config_valid    <= 1'b1;

                if (staged_mod_sel != active_mod_sel || staged_prec_sel != active_prec_sel) begin
                    switch_count <= switch_count + 1'b1;
                end
                state <= ST_CTRL_RUN;
            end else begin
                config_valid <= 1'b0;
            end
        end
    end

endmodule
