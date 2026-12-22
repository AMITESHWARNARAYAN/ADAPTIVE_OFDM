// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/tx/bit_generator.sv
// Purpose: Deterministic PRBS bit generator (15-bit LFSR: x^15 + x^14 + 1)
//          with dynamic modulation-rate adaptation (2, 4, or 6 bits/cycle).
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module bit_generator (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             enable,
    input  mod_type_t        mod_sel,      // QPSK (2b), 16QAM (4b), 64QAM (6b)
    input  logic             out_ready,
    output logic             out_valid,
    output logic [5:0]       out_bits,     // Packed bits for current subcarrier
    output logic             symbol_last   // Asserts on 48th active data subcarrier
);

    logic [14:0] lfsr_reg;
    logic [5:0]  subcarrier_cnt;

    function automatic [14:0] step_lfsr(input [14:0] state);
        logic feedback;
        begin
            feedback = state[14] ^ state[13];
            step_lfsr = {state[13:0], feedback};
        end
    endfunction

    logic [14:0] next_lfsr_1, next_lfsr_2, next_lfsr_3, next_lfsr_4, next_lfsr_5, next_lfsr_6;
    always_comb begin
        next_lfsr_1 = step_lfsr(lfsr_reg);
        next_lfsr_2 = step_lfsr(next_lfsr_1);
        next_lfsr_3 = step_lfsr(next_lfsr_2);
        next_lfsr_4 = step_lfsr(next_lfsr_3);
        next_lfsr_5 = step_lfsr(next_lfsr_4);
        next_lfsr_6 = step_lfsr(next_lfsr_5);
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_reg       <= 15'h5ACE;
            subcarrier_cnt <= '0;
            out_valid      <= 1'b0;
            out_bits       <= '0;
            symbol_last    <= 1'b0;
        end else if (enable) begin
            out_valid <= 1'b1;

            if (out_ready) begin
                case (mod_sel)
                    MOD_QPSK: begin
                        out_bits <= {4'b0000, lfsr_reg[14], next_lfsr_1[14]};
                        lfsr_reg <= next_lfsr_2;
                    end
                    MOD_16QAM: begin
                        out_bits <= {2'b00, lfsr_reg[14], next_lfsr_1[14], next_lfsr_2[14], next_lfsr_3[14]};
                        lfsr_reg <= next_lfsr_4;
                    end
                    MOD_64QAM: begin
                        out_bits <= {lfsr_reg[14], next_lfsr_1[14], next_lfsr_2[14], next_lfsr_3[14], next_lfsr_4[14], next_lfsr_5[14]};
                        lfsr_reg <= next_lfsr_6;
                    end
                    default: begin
                        out_bits <= {4'b0000, lfsr_reg[14], next_lfsr_1[14]};
                        lfsr_reg <= next_lfsr_2;
                    end
                endcase

                if (subcarrier_cnt == 6'd47) begin
                    subcarrier_cnt <= '0;
                    symbol_last    <= 1'b1;
                end else begin
                    subcarrier_cnt <= subcarrier_cnt + 1'b1;
                    symbol_last    <= 1'b0;
                end
            end
        end else begin
            out_valid   <= 1'b0;
            symbol_last <= 1'b0;
        end
    end

endmodule
