// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/rx/qam_demapper.sv
// Purpose: Adaptive Gray-coded QAM demapper and decision slicer for
//          QPSK, 16-QAM, and 64-QAM.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module qam_demapper (
    input  logic             clk,
    input  logic             rst_n,
    input  mod_type_t        mod_sel,
    // Stream from Channel Equalizer (48 data symbols)
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_equalized_sym,
    input  logic             in_last,
    // Stream of recovered bits
    output logic             out_valid,
    input  logic             out_ready,
    output logic [5:0]       out_bits,
    output logic             out_last
);

    // Decision slicing thresholds in Q2.13 format
    localparam logic signed [15:0] TH16_2 = 16'sh143D; // 2/sqrt(10) ~ 0.6325 (5181)

    localparam logic signed [15:0] TH64_2 = 16'sh09E0; // 2/sqrt(42) ~ 0.3086 (2528)
    localparam logic signed [15:0] TH64_4 = 16'sh13C0; // 4/sqrt(42) ~ 0.6172 (5056)
    localparam logic signed [15:0] TH64_6 = 16'sh1DA0; // 6/sqrt(42) ~ 0.9258 (7584)

    // Slicing functions
    function automatic [1:0] slice_16qam(input logic signed [15:0] val);
        begin
            if (val < -TH16_2)      slice_16qam = 2'b00;
            else if (val < 16'sh0)  slice_16qam = 2'b01;
            else if (val < TH16_2)  slice_16qam = 2'b11;
            else                    slice_16qam = 2'b10;
        end
    endfunction

    function automatic [2:0] slice_64qam(input logic signed [15:0] val);
        begin
            if (val < -TH64_6)      slice_64qam = 3'b000;
            else if (val < -TH64_4) slice_64qam = 3'b001;
            else if (val < -TH64_2) slice_64qam = 3'b011;
            else if (val < 16'sh0)  slice_64qam = 3'b010;
            else if (val < TH64_2)  slice_64qam = 3'b110;
            else if (val < TH64_4)  slice_64qam = 3'b111;
            else if (val < TH64_6)  slice_64qam = 3'b101;
            else                    slice_64qam = 3'b100;
        end
    endfunction

    logic [5:0] sliced_bits;

    always_comb begin
        unique case (mod_sel)
            MOD_QPSK: begin
                // Bit 1: I, Bit 0: Q
                sliced_bits[1]   = (in_equalized_sym.re >= 16'sh0);
                sliced_bits[0]   = (in_equalized_sym.im >= 16'sh0);
                sliced_bits[5:2] = 4'b0000;
            end

            MOD_16QAM: begin
                sliced_bits[3:2] = slice_16qam(in_equalized_sym.re);
                sliced_bits[1:0] = slice_16qam(in_equalized_sym.im);
                sliced_bits[5:4] = 2'b00;
            end

            MOD_64QAM: begin
                sliced_bits[5:3] = slice_64qam(in_equalized_sym.re);
                sliced_bits[2:0] = slice_64qam(in_equalized_sym.im);
            end

            default: begin
                sliced_bits[1]   = (in_equalized_sym.re >= 16'sh0);
                sliced_bits[0]   = (in_equalized_sym.im >= 16'sh0);
                sliced_bits[5:2] = 4'b0000;
            end
        endcase
    end

    // Pipeline output registers
    assign in_ready = out_ready || !out_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0;
            out_last  <= 1'b0;
            out_bits  <= '0;
        end else if (in_ready) begin
            out_valid <= in_valid;
            out_last  <= in_last;
            if (in_valid) begin
                out_bits <= sliced_bits;
            end
        end
    end

endmodule
