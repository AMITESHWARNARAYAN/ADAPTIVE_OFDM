// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/rx/cyclic_prefix_remove.sv
// Purpose: Cyclic Prefix Remover discarding the first 16 multipath-corrupted
//          samples and streaming the 64 information samples to the receiver FFT.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module cyclic_prefix_remove (
    input  logic             clk,
    input  logic             rst_n,
    // Stream from ADC / Channel (80 samples per symbol)
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_sample,
    input  logic             in_last,
    // Stream to 64-Point FFT (64 samples per symbol)
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_sample,
    output logic             out_last
);

    logic [6:0] sample_cnt; // 0 to 79

    assign in_ready = out_ready || (sample_cnt < 7'd16);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_cnt <= '0;
        end else if (in_valid && in_ready) begin
            if (sample_cnt == 7'd79 || in_last) begin
                sample_cnt <= '0;
            end else begin
                sample_cnt <= sample_cnt + 1'b1;
            end
        end
    end

    // Only forward samples 16 to 79 (64 total samples)
    always_comb begin
        if (in_valid && (sample_cnt >= 7'd16)) begin
            out_valid  = 1'b1;
            out_sample = in_sample;
            out_last   = (sample_cnt == 7'd79) || in_last;
        end else begin
            out_valid  = 1'b0;
            out_sample.re = '0;
            out_sample.im = '0;
            out_last   = 1'b0;
        end
    end

endmodule
