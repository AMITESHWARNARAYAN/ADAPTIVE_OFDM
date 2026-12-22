// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/tx/tx_top.sv
// Purpose: Top-Level Transmitter Subsystem integrating Bit Generator,
//          QAM Mapper, Subcarrier Mapper, 64-Point IFFT, and Cyclic Prefix Inserter.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module tx_top (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             tx_enable,
    // Dynamic Configuration
    input  mod_type_t        mod_sel,
    input  prec_type_t       prec_sel,
    input  fft_cfg_t         fft_cfg,
    // Output 80-sample time-domain OFDM stream
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_sample,
    output logic             out_last,
    output logic             frame_boundary
);

    // -------------------------------------------------------------------------
    // 1. PRBS Bit Generator
    // -------------------------------------------------------------------------
    logic [5:0] gen_bits;
    logic       gen_valid, gen_ready, gen_last;

    bit_generator u_bit_gen (
        .clk         (clk),
        .rst_n       (rst_n),
        .enable      (tx_enable),
        .mod_sel     (mod_sel),
        .out_ready   (gen_ready),
        .out_valid   (gen_valid),
        .out_bits    (gen_bits),
        .symbol_last (gen_last)
    );

    // -------------------------------------------------------------------------
    // 2. Adaptive QAM Mapper
    // -------------------------------------------------------------------------
    complex_t map_sym;
    logic     map_valid, map_ready, map_last;

    qam_mapper u_qam_mapper (
        .clk        (clk),
        .rst_n      (rst_n),
        .mod_sel    (mod_sel),
        .in_valid   (gen_valid),
        .in_ready   (gen_ready),
        .in_bits    (gen_bits),
        .in_last    (gen_last),
        .out_valid  (map_valid),
        .out_ready  (map_ready),
        .out_symbol (map_sym),
        .out_last   (map_last)
    );

    // -------------------------------------------------------------------------
    // 3. Subcarrier Mapper (Data + Pilots + Guards)
    // -------------------------------------------------------------------------
    complex_t scm_sym;
    logic     scm_valid, scm_ready, scm_last;

    subcarrier_mapper u_scm (
        .clk            (clk),
        .rst_n          (rst_n),
        .in_valid       (map_valid),
        .in_ready       (map_ready),
        .in_data        (map_sym),
        .in_last        (map_last),
        .out_valid      (scm_valid),
        .out_ready      (scm_ready),
        .out_subcarrier (scm_sym),
        .out_last       (scm_last)
    );

    // -------------------------------------------------------------------------
    // 4. 64-Point IFFT Processor
    // -------------------------------------------------------------------------
    complex_t ifft_sym;
    logic     ifft_valid, ifft_ready, ifft_last;

    fft_64 #(
        .WIDTH (MAX_WIDTH)
    ) u_ifft_64 (
        .clk       (clk),
        .rst_n     (rst_n),
        .prec_sel  (prec_sel),
        .ifft_mode (1'b1), // IFFT mode active
        .scale_en  (1'b1), // Scale by 1/64
        .in_valid  (scm_valid),
        .in_ready  (scm_ready),
        .in_data   (scm_sym),
        .in_last   (scm_last),
        .out_valid (ifft_valid),
        .out_ready (ifft_ready),
        .out_data  (ifft_sym),
        .out_last  (ifft_last)
    );

    // -------------------------------------------------------------------------
    // 5. Cyclic Prefix Inserter (80 samples output)
    // -------------------------------------------------------------------------
    cyclic_prefix_insert u_cp_insert (
        .clk            (clk),
        .rst_n          (rst_n),
        .in_valid       (ifft_valid),
        .in_ready       (ifft_ready),
        .in_sample      (ifft_sym),
        .in_last        (ifft_last),
        .out_valid      (out_valid),
        .out_ready      (out_ready),
        .out_sample     (out_sample),
        .out_last       (out_last),
        .frame_boundary (frame_boundary)
    );

endmodule
