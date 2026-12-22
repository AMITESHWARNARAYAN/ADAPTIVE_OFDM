// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/tx/qam_mapper.sv
// Purpose: Adaptive Gray-coded QAM constellation mapper for QPSK, 16-QAM, 64-QAM
//          with exact unit-average-power fixed-point scaling (Q2.13).
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module qam_mapper (
    input  logic             clk,
    input  logic             rst_n,
    input  mod_type_t        mod_sel,
    input  logic             in_valid,
    output logic             in_ready,
    input  logic [5:0]       in_bits,
    input  logic             in_last,
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_symbol,
    output logic             out_last
);

    // Fixed-point constellation amplitude levels (Q2.13 format)
    localparam logic signed [15:0] QPSK_AMP    = 16'sh16A1; // 1/sqrt(2)  ~ 0.7071 (5793)

    localparam logic signed [15:0] QAM16_LVL1  = 16'sh0A1E; // 1/sqrt(10) ~ 0.3162 (2590)
    localparam logic signed [15:0] QAM16_LVL3  = 16'sh1E5C; // 3/sqrt(10) ~ 0.9487 (7772)

    localparam logic signed [15:0] QAM64_LVL1  = 16'sh04F0; // 1/sqrt(42) ~ 0.1543 (1264)
    localparam logic signed [15:0] QAM64_LVL3  = 16'sh0ED0; // 3/sqrt(42) ~ 0.4629 (3792)
    localparam logic signed [15:0] QAM64_LVL5  = 16'sh18B0; // 5/sqrt(42) ~ 0.7715 (6320)
    localparam logic signed [15:0] QAM64_LVL7  = 16'sh2290; // 7/sqrt(42) ~ 1.0801 (8848)

    logic signed [15:0] map_i, map_q;

    // Combinational mapping logic
    always_comb begin
        unique case (mod_sel)
            MOD_QPSK: begin
                // Bit 1: I, Bit 0: Q
                map_i = in_bits[1] ? QPSK_AMP : -QPSK_AMP;
                map_q = in_bits[0] ? QPSK_AMP : -QPSK_AMP;
            end

            MOD_16QAM: begin
                // Bits [3:2]: I Gray map
                unique case (in_bits[3:2])
                    2'b00: map_i = -QAM16_LVL3;
                    2'b01: map_i = -QAM16_LVL1;
                    2'b11: map_i =  QAM16_LVL1;
                    2'b10: map_i =  QAM16_LVL3;
                endcase
                // Bits [1:0]: Q Gray map
                unique case (in_bits[1:0])
                    2'b00: map_q = -QAM16_LVL3;
                    2'b01: map_q = -QAM16_LVL1;
                    2'b11: map_q =  QAM16_LVL1;
                    2'b10: map_q =  QAM16_LVL3;
                endcase
            end

            MOD_64QAM: begin
                // Bits [5:3]: I Gray map
                unique case (in_bits[5:3])
                    3'b000: map_i = -QAM64_LVL7;
                    3'b001: map_i = -QAM64_LVL5;
                    3'b011: map_i = -QAM64_LVL3;
                    3'b010: map_i = -QAM64_LVL1;
                    3'b110: map_i =  QAM64_LVL1;
                    3'b111: map_i =  QAM64_LVL3;
                    3'b101: map_i =  QAM64_LVL5;
                    3'b100: map_i =  QAM64_LVL7;
                endcase
                // Bits [2:0]: Q Gray map
                unique case (in_bits[2:0])
                    3'b000: map_q = -QAM64_LVL7;
                    3'b001: map_q = -QAM64_LVL5;
                    3'b011: map_q = -QAM64_LVL3;
                    3'b010: map_q = -QAM64_LVL1;
                    3'b110: map_q =  QAM64_LVL1;
                    3'b111: map_q =  QAM64_LVL3;
                    3'b101: map_q =  QAM64_LVL5;
                    3'b100: map_q =  QAM64_LVL7;
                endcase
            end

            default: begin
                map_i = in_bits[1] ? QPSK_AMP : -QPSK_AMP;
                map_q = in_bits[0] ? QPSK_AMP : -QPSK_AMP;
            end
        endcase
    end

    // Pipeline output registers
    assign in_ready = out_ready || !out_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid     <= 1'b0;
            out_last      <= 1'b0;
            out_symbol.re <= '0;
            out_symbol.im <= '0;
        end else if (in_ready) begin
            out_valid <= in_valid;
            out_last  <= in_last;
            if (in_valid) begin
                out_symbol.re <= map_i;
                out_symbol.im <= map_q;
            end
        end
    end

endmodule
