// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/compute/complex_multiplier.sv
// Purpose: Pipelined signed complex multiplier with dynamic operand masking
//          for adaptive word-length energy scaling.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module complex_multiplier #(
    parameter int WIDTH = 16,
    parameter int FRAC  = 13   // Default Q2.13 representation
)(
    input  logic                     clk,
    input  logic                     rst_n,
    input  prec_type_t               prec_sel,      // Word-length selector
    input  logic                     in_valid,
    output logic                     in_ready,
    input  complex_t                 in_a,          // Complex input A
    input  complex_t                 in_b,          // Complex input B (e.g. twiddle factor)
    output logic                     out_valid,
    input  logic                     out_ready,
    output complex_t                 out_p          // Complex product output
);

    // -------------------------------------------------------------------------
    // Step 1: Dynamic Operand Masking Logic
    // -------------------------------------------------------------------------
    wire signed [WIDTH-1:0] raw_a_re = in_a.re;
    wire signed [WIDTH-1:0] raw_a_im = in_a.im;
    wire signed [WIDTH-1:0] raw_b_re = in_b.re;
    wire signed [WIDTH-1:0] raw_b_im = in_b.im;

    logic signed [WIDTH-1:0] a_re_masked, a_im_masked;
    logic signed [WIDTH-1:0] b_re_masked, b_im_masked;
    logic [WIDTH-1:0]        mask;

    always_comb begin
        case (prec_sel)
            PREC_8BIT:  mask = 16'hFF00; // Lower 8 bits masked to 0
            PREC_10BIT: mask = 16'hFFC0; // Lower 6 bits masked to 0
            PREC_12BIT: mask = 16'hFFF0; // Lower 4 bits masked to 0
            PREC_14BIT: mask = 16'hFFFC; // Lower 2 bits masked to 0
            PREC_16BIT: mask = 16'hFFFF; // All 16 bits active
            default:    mask = 16'hFFFF;
        endcase

        a_re_masked = raw_a_re & mask;
        a_im_masked = raw_a_im & mask;
        b_re_masked = raw_b_re & mask;
        b_im_masked = raw_b_im & mask;
    end

    // -------------------------------------------------------------------------
    // Step 2: Pipeline Stage 1 - Partial Products
    // -------------------------------------------------------------------------
    logic signed [2*WIDTH-1:0] prod_rr, prod_ii, prod_ri, prod_ir;
    logic                      pipe1_valid;

    assign in_ready = out_ready || !pipe1_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prod_rr     <= '0;
            prod_ii     <= '0;
            prod_ri     <= '0;
            prod_ir     <= '0;
            pipe1_valid <= 1'b0;
        end else if (in_ready) begin
            pipe1_valid <= in_valid;
            if (in_valid) begin
                prod_rr <= a_re_masked * b_re_masked;
                prod_ii <= a_im_masked * b_im_masked;
                prod_ri <= a_re_masked * b_im_masked;
                prod_ir <= a_im_masked * b_re_masked;
            end
        end
    end

    // -------------------------------------------------------------------------
    // Step 3: Pipeline Stage 2 - Subtraction/Addition, Scaling and Saturation
    // -------------------------------------------------------------------------
    logic signed [2*WIDTH:0] diff_real; // 33-bit accumulator
    logic signed [2*WIDTH:0] sum_imag;  // 33-bit accumulator
    logic signed [2*WIDTH:0] diff_shifted;
    logic signed [2*WIDTH:0] sum_shifted;
    logic signed [WIDTH-1:0] res_re, res_im;

    wire signed [WIDTH-1:0] diff_low = diff_shifted[WIDTH-1:0];
    wire signed [WIDTH-1:0] sum_low  = sum_shifted[WIDTH-1:0];

    always_comb begin
        diff_real    = prod_rr - prod_ii;
        sum_imag     = prod_ri + prod_ir;
        diff_shifted = diff_real >>> FRAC;
        sum_shifted  = sum_imag >>> FRAC;

        // Symmetric 16-bit saturation
        if (diff_shifted > 33'sd32767) begin
            res_re = 16'sd32767;
        end else if (diff_shifted < -33'sd32768) begin
            res_re = -16'sd32768;
        end else begin
            res_re = diff_low;
        end

        if (sum_shifted > 33'sd32767) begin
            res_im = 16'sd32767;
        end else if (sum_shifted < -33'sd32768) begin
            res_im = -16'sd32768;
        end else begin
            res_im = sum_low;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_p.re  <= '0;
            out_p.im  <= '0;
            out_valid <= 1'b0;
        end else if (out_ready) begin
            out_valid <= pipe1_valid;
            if (pipe1_valid) begin
                out_p.re <= res_re;
                out_p.im <= res_im;
            end
        end
    end

endmodule
