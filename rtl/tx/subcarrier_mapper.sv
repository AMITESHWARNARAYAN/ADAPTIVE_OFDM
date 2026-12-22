// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/tx/subcarrier_mapper.sv
// Purpose: Subcarrier multiplexer mapping 48 data symbols, 4 BPSK pilots,
//          1 DC null, and 11 guard nulls into a 64-point IFFT frame.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module subcarrier_mapper (
    input  logic             clk,
    input  logic             rst_n,
    // Input data from QAM Mapper (48 data symbols per OFDM symbol)
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_data,
    input  logic             in_last,
    // Output 64-point vector stream to IFFT
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_subcarrier,
    output logic             out_last
);

    localparam logic signed [15:0] PILOT_POS = 16'sh2000;
    localparam logic signed [15:0] PILOT_NEG = -16'sh2000;

    // Buffer split into Re and Im for 100% portable Verilog
    logic signed [15:0] data_re [0:47];
    logic signed [15:0] data_im [0:47];

    logic [5:0] in_cnt;
    logic [5:0] out_bin_cnt;

    typedef enum logic [1:0] {
        ST_COLLECT = 2'b00,
        ST_TRANSMIT= 2'b01
    } state_t;

    state_t state;

    assign in_ready = (state == ST_COLLECT);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= ST_COLLECT;
            in_cnt      <= '0;
            out_bin_cnt <= '0;
        end else begin
            case (state)
                ST_COLLECT: begin
                    if (in_valid && in_ready) begin
                        data_re[in_cnt] <= in_data.re;
                        data_im[in_cnt] <= in_data.im;
                        if (in_cnt == 6'd47 || in_last) begin
                            in_cnt      <= '0;
                            state       <= ST_TRANSMIT;
                            out_bin_cnt <= '0;
                        end else begin
                            in_cnt <= in_cnt + 1'b1;
                        end
                    end
                end

                ST_TRANSMIT: begin
                    if (out_ready) begin
                        if (out_bin_cnt == 6'd63) begin
                            out_bin_cnt <= '0;
                            state       <= ST_COLLECT;
                        end else begin
                            out_bin_cnt <= out_bin_cnt + 1'b1;
                        end
                    end
                end

                default: state <= ST_COLLECT;
            endcase
        end
    end

    // Subcarrier bin multiplexer
    logic signed [15:0] mux_re, mux_im;

    always_comb begin
        mux_re = 16'sh0000;
        mux_im = 16'sh0000;

        case (out_bin_cnt)
            6'd0: begin mux_re = 16'sh0000; mux_im = 16'sh0000; end // DC null
            6'd1:  begin mux_re = data_re[0];  mux_im = data_im[0];  end
            6'd2:  begin mux_re = data_re[1];  mux_im = data_im[1];  end
            6'd3:  begin mux_re = data_re[2];  mux_im = data_im[2];  end
            6'd4:  begin mux_re = data_re[3];  mux_im = data_im[3];  end
            6'd5:  begin mux_re = data_re[4];  mux_im = data_im[4];  end
            6'd6:  begin mux_re = data_re[5];  mux_im = data_im[5];  end
            6'd7:  begin mux_re = PILOT_POS;   mux_im = 16'sh0000;   end // Pilot +1
            6'd8:  begin mux_re = data_re[6];  mux_im = data_im[6];  end
            6'd9:  begin mux_re = data_re[7];  mux_im = data_im[7];  end
            6'd10: begin mux_re = data_re[8];  mux_im = data_im[8];  end
            6'd11: begin mux_re = data_re[9];  mux_im = data_im[9];  end
            6'd12: begin mux_re = data_re[10]; mux_im = data_im[10]; end
            6'd13: begin mux_re = data_re[11]; mux_im = data_im[11]; end
            6'd14: begin mux_re = data_re[12]; mux_im = data_im[12]; end
            6'd15: begin mux_re = data_re[13]; mux_im = data_im[13]; end
            6'd16: begin mux_re = data_re[14]; mux_im = data_im[14]; end
            6'd17: begin mux_re = data_re[15]; mux_im = data_im[15]; end
            6'd18: begin mux_re = data_re[16]; mux_im = data_im[16]; end
            6'd19: begin mux_re = data_re[17]; mux_im = data_im[17]; end
            6'd20: begin mux_re = data_re[18]; mux_im = data_im[18]; end
            6'd21: begin mux_re = PILOT_POS;   mux_im = 16'sh0000;   end // Pilot +1
            6'd22: begin mux_re = data_re[19]; mux_im = data_im[19]; end
            6'd23: begin mux_re = data_re[20]; mux_im = data_im[20]; end
            6'd24: begin mux_re = data_re[21]; mux_im = data_im[21]; end
            6'd25: begin mux_re = data_re[22]; mux_im = data_im[22]; end
            6'd26: begin mux_re = data_re[23]; mux_im = data_im[23]; end
            // 27..37: 11 Guards
            6'd27, 6'd28, 6'd29, 6'd30, 6'd31, 6'd32, 6'd33, 6'd34, 6'd35, 6'd36, 6'd37: begin
                mux_re = 16'sh0000; mux_im = 16'sh0000;
            end
            6'd38: begin mux_re = data_re[24]; mux_im = data_im[24]; end
            6'd39: begin mux_re = data_re[25]; mux_im = data_im[25]; end
            6'd40: begin mux_re = data_re[26]; mux_im = data_im[26]; end
            6'd41: begin mux_re = data_re[27]; mux_im = data_im[27]; end
            6'd42: begin mux_re = data_re[28]; mux_im = data_im[28]; end
            6'd43: begin mux_re = PILOT_NEG;   mux_im = 16'sh0000;   end // Pilot -1
            6'd44: begin mux_re = data_re[29]; mux_im = data_im[29]; end
            6'd45: begin mux_re = data_re[30]; mux_im = data_im[30]; end
            6'd46: begin mux_re = data_re[31]; mux_im = data_im[31]; end
            6'd47: begin mux_re = data_re[32]; mux_im = data_im[32]; end
            6'd48: begin mux_re = data_re[33]; mux_im = data_im[33]; end
            6'd49: begin mux_re = data_re[34]; mux_im = data_im[34]; end
            6'd50: begin mux_re = data_re[35]; mux_im = data_im[35]; end
            6'd51: begin mux_re = data_re[36]; mux_im = data_im[36]; end
            6'd52: begin mux_re = data_re[37]; mux_im = data_im[37]; end
            6'd53: begin mux_re = data_re[38]; mux_im = data_im[38]; end
            6'd54: begin mux_re = data_re[39]; mux_im = data_im[39]; end
            6'd55: begin mux_re = data_re[40]; mux_im = data_im[40]; end
            6'd56: begin mux_re = data_re[41]; mux_im = data_im[41]; end
            6'd57: begin mux_re = PILOT_POS;   mux_im = 16'sh0000;   end // Pilot +1
            6'd58: begin mux_re = data_re[42]; mux_im = data_im[42]; end
            6'd59: begin mux_re = data_re[43]; mux_im = data_im[43]; end
            6'd60: begin mux_re = data_re[44]; mux_im = data_im[44]; end
            6'd61: begin mux_re = data_re[45]; mux_im = data_im[45]; end
            6'd62: begin mux_re = data_re[46]; mux_im = data_im[46]; end
            6'd63: begin mux_re = data_re[47]; mux_im = data_im[47]; end
            default: begin mux_re = 16'sh0000; mux_im = 16'sh0000; end
        endcase
    end

    assign out_valid         = (state == ST_TRANSMIT);
    assign out_last          = (state == ST_TRANSMIT) && (out_bin_cnt == 6'd63);
    assign out_subcarrier.re = mux_re;
    assign out_subcarrier.im = mux_im;

endmodule
