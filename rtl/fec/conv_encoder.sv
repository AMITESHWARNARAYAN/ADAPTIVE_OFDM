// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// Module:  conv_encoder.sv
// Purpose: Synthesizable Rate-1/2, Constraint Length K=3 Convolutional Encoder
// Polynomials:
//   g0 = 7_8 = 111_2 (out0 = in ^ s1 ^ s0)
//   g1 = 5_8 = 101_2 (out1 = in ^ s0)
// =============================================================================

`timescale 1ns/1ps

module conv_encoder (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid_in,
    input  logic        data_in,
    output logic        valid_out,
    output logic [1:0]  code_out
);

    // 2-bit state shift register (K-1 = 2)
    logic [1:0] shift_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shift_reg  <= 2'b00;
            valid_out  <= 1'b0;
            code_out   <= 2'b00;
        end else if (valid_in) begin
            // Parity computations
            code_out[0] <= data_in ^ shift_reg[1] ^ shift_reg[0]; // g0 = 111
            code_out[1] <= data_in ^ shift_reg[0];                // g1 = 101
            valid_out   <= 1'b1;

            // Shift in new bit
            shift_reg   <= {data_in, shift_reg[1]};
        end else begin
            valid_out   <= 1'b0;
        end
    end

endmodule
