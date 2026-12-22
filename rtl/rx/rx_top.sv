// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/rx/rx_top.sv
// Purpose: Top-Level Receiver Subsystem integrating Cyclic Prefix Remover,
//          64-Point FFT, Channel Estimator, Equalizer, and Adaptive QAM Demapper.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module rx_top (
    input  logic             clk,
    input  logic             rst_n,
    // Dynamic Configuration
    input  mod_type_t        mod_sel,
    input  prec_type_t       prec_sel,
    input  fft_cfg_t         fft_cfg,
    // Input 80-sample time-domain OFDM stream from ADC / Channel
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_sample,
    input  logic             in_last,
    // Output Recovered Bits
    output logic             out_valid,
    input  logic             out_ready,
    output logic [5:0]       out_bits,
    output logic             out_last,
    // Estimated Channel Quality to Adaptive Controller
    output logic [8:0]       snr_est_q4,
    output logic             snr_valid
);

    // -------------------------------------------------------------------------
    // 1. Cyclic Prefix Remover (discards 16 samples, outputs 64 samples)
    // -------------------------------------------------------------------------
    complex_t cpr_sym;
    logic     cpr_valid, cpr_ready, cpr_last;

    cyclic_prefix_remove u_cp_remove (
        .clk        (clk),
        .rst_n      (rst_n),
        .in_valid   (in_valid),
        .in_ready   (in_ready),
        .in_sample  (in_sample),
        .in_last    (in_last),
        .out_valid  (cpr_valid),
        .out_ready  (cpr_ready),
        .out_sample (cpr_sym),
        .out_last   (cpr_last)
    );

    // -------------------------------------------------------------------------
    // 2. 64-Point Forward FFT Processor
    // -------------------------------------------------------------------------
    complex_t fft_sym;
    logic     fft_valid, fft_ready, fft_last;

    fft_64 #(
        .WIDTH (MAX_WIDTH)
    ) u_fft_64 (
        .clk       (clk),
        .rst_n     (rst_n),
        .prec_sel  (prec_sel),
        .ifft_mode (1'b0), // Forward FFT
        .scale_en  (1'b0),
        .in_valid  (cpr_valid),
        .in_ready  (cpr_ready),
        .in_data   (cpr_sym),
        .in_last   (cpr_last),
        .out_valid (fft_valid),
        .out_ready (fft_ready),
        .out_data  (fft_sym),
        .out_last  (fft_last)
    );

    // -------------------------------------------------------------------------
    // 3. Channel Estimator & SNR Metric Engine
    // -------------------------------------------------------------------------
    complex_t ce_data_sym, ce_h_est;
    logic     ce_valid, ce_ready, ce_last;

    channel_estimator u_chan_est (
        .clk                 (clk),
        .rst_n               (rst_n),
        .in_valid            (fft_valid),
        .in_ready            (fft_ready),
        .in_subcarrier       (fft_sym),
        .in_last             (fft_last),
        .out_valid           (ce_valid),
        .out_ready           (ce_ready),
        .out_data_subcarrier (ce_data_sym),
        .out_h_est           (ce_h_est),
        .out_last            (ce_last),
        .snr_est_q4          (snr_est_q4),
        .snr_valid           (snr_valid)
    );

    // -------------------------------------------------------------------------
    // 4. Channel Equalizer & Active Subcarrier Filter (outputs 48 data symbols)
    // -------------------------------------------------------------------------
    complex_t eq_sym;
    logic     eq_valid, eq_ready, eq_last;

    channel_equalizer #(
        .WIDTH (MAX_WIDTH)
    ) u_chan_eq (
        .clk               (clk),
        .rst_n             (rst_n),
        .prec_sel          (prec_sel),
        .in_valid          (ce_valid),
        .in_ready          (ce_ready),
        .in_subcarrier     (ce_data_sym),
        .in_h_est          (ce_h_est),
        .in_last           (ce_last),
        .out_valid         (eq_valid),
        .out_ready         (eq_ready),
        .out_equalized_sym (eq_sym),
        .out_last          (eq_last)
    );

    // -------------------------------------------------------------------------
    // 5. Adaptive QAM Demapper
    // -------------------------------------------------------------------------
    qam_demapper u_qam_demap (
        .clk              (clk),
        .rst_n            (rst_n),
        .mod_sel          (mod_sel),
        .in_valid         (eq_valid),
        .in_ready         (eq_ready),
        .in_equalized_sym (eq_sym),
        .in_last          (eq_last),
        .out_valid        (out_valid),
        .out_ready        (out_ready),
        .out_bits         (out_bits),
        .out_last         (out_last)
    );

endmodule
