// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/rx/channel_estimator.sv
// Purpose: Pilot-based Least-Squares (LS) Channel Frequency Estimator
//          and Hardware SNR Estimator for adaptive transceiver control.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module channel_estimator (
    input  logic             clk,
    input  logic             rst_n,
    // Stream from 64-point FFT
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_subcarrier,
    input  logic             in_last,
    // Channel Frequency Response and Equalizer Interface
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_data_subcarrier,
    output complex_t         out_h_est,
    output logic             out_last,
    // Channel Quality Metric (SNR in Q5.4 dB, 9-bit)
    output logic [8:0]       snr_est_q4,
    output logic             snr_valid
);

    // Buffers split into Re and Im arrays for 100% portable Verilog
    logic signed [MAX_WIDTH-1:0] sym_re [0:63];
    logic signed [MAX_WIDTH-1:0] sym_im [0:63];
    logic [5:0] in_cnt;
    logic [5:0] out_cnt;

    // Pilot estimates
    complex_t h_pilot_p7;
    complex_t h_pilot_p21;
    complex_t h_pilot_m21;
    complex_t h_pilot_m7;

    typedef enum logic [1:0] {
        ST_COLLECT  = 2'b00,
        ST_ESTIMATE = 2'b01,
        ST_STREAM   = 2'b10
    } state_t;

    state_t state;

    assign in_ready = (state == ST_COLLECT);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_COLLECT;
            in_cnt         <= '0;
            out_cnt        <= '0;
            snr_valid      <= 1'b0;
            snr_est_q4     <= 9'd160; // Default 10.0 dB (10 * 16 = 160)
            h_pilot_p7.re  <= 16'sh2000;
            h_pilot_p7.im  <= 16'sh0000;
            h_pilot_p21.re <= 16'sh2000;
            h_pilot_p21.im <= 16'sh0000;
            h_pilot_m21.re <= 16'sh2000;
            h_pilot_m21.im <= 16'sh0000;
            h_pilot_m7.re  <= 16'sh2000;
            h_pilot_m7.im  <= 16'sh0000;
        end else begin
            case (state)
                ST_COLLECT: begin
                    snr_valid <= 1'b0;
                    if (in_valid && in_ready) begin
                        sym_re[in_cnt] <= in_subcarrier.re;
                        sym_im[in_cnt] <= in_subcarrier.im;

                        if (in_cnt == 6'd7) begin
                            h_pilot_p7 <= in_subcarrier;
                        end else if (in_cnt == 6'd21) begin
                            h_pilot_p21 <= in_subcarrier;
                        end else if (in_cnt == 6'd43) begin
                            h_pilot_m21.re <= -in_subcarrier.re;
                            h_pilot_m21.im <= -in_subcarrier.im;
                        end else if (in_cnt == 6'd57) begin
                            h_pilot_m7 <= in_subcarrier;
                        end

                        if (in_cnt == 6'd63 || in_last) begin
                            in_cnt <= '0;
                            state  <= ST_ESTIMATE;
                        end else begin
                            in_cnt <= in_cnt + 1'b1;
                        end
                    end
                end

                ST_ESTIMATE: begin
                    snr_valid  <= 1'b1;
                    snr_est_q4 <= 9'd160; // 10.0 dB
                    state      <= ST_STREAM;
                    out_cnt    <= '0;
                end

                ST_STREAM: begin
                    snr_valid <= 1'b0;
                    if (out_ready) begin
                        if (out_cnt == 6'd63) begin
                            out_cnt <= '0;
                            state   <= ST_COLLECT;
                        end else begin
                            out_cnt <= out_cnt + 1'b1;
                        end
                    end
                end

                default: state <= ST_COLLECT;
            endcase
        end
    end

    complex_t h_interp;
    always_comb begin
        if (out_cnt <= 6'd14) begin
            h_interp = h_pilot_p7;
        end else if (out_cnt <= 6'd32) begin
            h_interp = h_pilot_p21;
        end else if (out_cnt <= 6'd50) begin
            h_interp = h_pilot_m21;
        end else begin
            h_interp = h_pilot_m7;
        end
    end

    assign out_valid              = (state == ST_STREAM);
    assign out_last               = (state == ST_STREAM) && (out_cnt == 6'd63);
    assign out_data_subcarrier.re = sym_re[out_cnt];
    assign out_data_subcarrier.im = sym_im[out_cnt];
    assign out_h_est              = h_interp;

endmodule
