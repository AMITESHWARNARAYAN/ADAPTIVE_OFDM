// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/compute/butterfly_unit.sv
// Purpose: Radix-2 Butterfly Processing Element with dynamic bit-truncation,
//          saturation, and 1-bit right-shift overflow scaling.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module butterfly_unit #(
    parameter int WIDTH = 16
)(
    input  logic                     clk,
    input  logic                     rst_n,
    input  prec_type_t               prec_sel,    // Dynamic word-length
    input  logic                     scale_en,    // Enable 1-bit right shift for overflow prevention
    input  logic                     in_valid,
    output logic                     in_ready,
    input  complex_t                 in_u,        // Top butterfly input
    input  complex_t                 in_t,        // Bottom butterfly input (rotated by twiddle)
    output logic                     out_valid,
    input  logic                     out_ready,
    output complex_t                 out_top,     // Top output: (u + t) * scale
    output complex_t                 out_bot      // Bottom output: (u - t) * scale
);

    wire signed [WIDTH-1:0] u_re = in_u.re;
    wire signed [WIDTH-1:0] u_im = in_u.im;
    wire signed [WIDTH-1:0] t_re = in_t.re;
    wire signed [WIDTH-1:0] t_im = in_t.im;

    logic signed [WIDTH:0] sum_re, diff_re;
    logic signed [WIDTH:0] sum_im, diff_im;

    always_comb begin
        sum_re  = u_re + t_re;
        diff_re = u_re - t_re;
        sum_im  = u_im + t_im;
        diff_im = u_im - t_im;
    end

    function automatic logic signed [WIDTH-1:0] saturate_and_scale(
        input logic signed [WIDTH:0] val,
        input logic                  scale
    );
        logic signed [WIDTH:0] temp;
        begin
            if (scale) begin
                temp = val >>> 1;
                saturate_and_scale = temp[WIDTH-1:0];
            end else begin
                if (val > 17'sd32767) begin
                    saturate_and_scale = 16'sd32767;
                end else if (val < -17'sd32768) begin
                    saturate_and_scale = -16'sd32768;
                end else begin
                    saturate_and_scale = val[WIDTH-1:0];
                end
            end
        end
    endfunction

    // Dynamic operand masking mask
    logic [WIDTH-1:0] mask;
    always_comb begin
        case (prec_sel)
            PREC_8BIT:  mask = 16'hFF00;
            PREC_10BIT: mask = 16'hFFC0;
            PREC_12BIT: mask = 16'hFFF0;
            PREC_14BIT: mask = 16'hFFFC;
            PREC_16BIT: mask = 16'hFFFF;
            default:    mask = 16'hFFFF;
        endcase
    end

    logic signed [WIDTH-1:0] scaled_top_re, scaled_top_im;
    logic signed [WIDTH-1:0] scaled_bot_re, scaled_bot_im;

    always_comb begin
        scaled_top_re = saturate_and_scale(sum_re,  scale_en) & mask;
        scaled_top_im = saturate_and_scale(sum_im,  scale_en) & mask;
        scaled_bot_re = saturate_and_scale(diff_re, scale_en) & mask;
        scaled_bot_im = saturate_and_scale(diff_im, scale_en) & mask;
    end

    assign in_ready       = 1'b1;
    assign out_valid      = in_valid;
    assign out_top.re     = scaled_top_re;
    assign out_top.im     = scaled_top_im;
    assign out_bot.re     = scaled_bot_re;
    assign out_bot.im     = scaled_bot_im;

endmodule
