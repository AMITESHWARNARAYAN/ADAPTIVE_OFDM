// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/tx/cyclic_prefix_insert.sv
// Purpose: Cyclic Prefix Inserter prepending the last 16 samples of the 64-point
//          IFFT output to produce an 80-sample OFDM time-domain symbol.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module cyclic_prefix_insert (
    input  logic             clk,
    input  logic             rst_n,
    // Input 64-point stream from IFFT
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_sample,
    input  logic             in_last,
    // Output 80-point stream to DAC / Channel
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_sample,
    output logic             out_last,
    output logic             frame_boundary
);

    // Buffer split into Re and Im arrays for 100% portable Verilog
    logic signed [MAX_WIDTH-1:0] sample_re [0:63];
    logic signed [MAX_WIDTH-1:0] sample_im [0:63];

    logic [5:0] in_cnt;
    logic [6:0] out_cnt;

    typedef enum logic [1:0] {
        ST_LOAD   = 2'b00,
        ST_STREAM = 2'b01
    } state_t;

    state_t state;

    assign in_ready = (state == ST_LOAD);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_LOAD;
            in_cnt         <= '0;
            out_cnt        <= '0;
            frame_boundary <= 1'b0;
        end else begin
            frame_boundary <= 1'b0;

            case (state)
                ST_LOAD: begin
                    if (in_valid && in_ready) begin
                        sample_re[in_cnt] <= in_sample.re;
                        sample_im[in_cnt] <= in_sample.im;
                        if (in_cnt == 6'd63 || in_last) begin
                            in_cnt  <= '0;
                            state   <= ST_STREAM;
                            out_cnt <= '0;
                        end else begin
                            in_cnt <= in_cnt + 1'b1;
                        end
                    end
                end

                ST_STREAM: begin
                    if (out_ready) begin
                        if (out_cnt == 7'd79) begin
                            out_cnt        <= '0;
                            state          <= ST_LOAD;
                            frame_boundary <= 1'b1;
                        end else begin
                            out_cnt <= out_cnt + 1'b1;
                        end
                    end
                end

                default: state <= ST_LOAD;
            endcase
        end
    end

    logic [5:0] read_addr;
    always_comb begin
        if (out_cnt < 7'd16) begin
            read_addr = 6'd48 + out_cnt[5:0];
        end else begin
            read_addr = out_cnt[5:0] - 6'd16;
        end
    end

    assign out_valid     = (state == ST_STREAM);
    assign out_last      = (state == ST_STREAM) && (out_cnt == 7'd79);
    assign out_sample.re = sample_re[read_addr];
    assign out_sample.im = sample_im[read_addr];

endmodule
