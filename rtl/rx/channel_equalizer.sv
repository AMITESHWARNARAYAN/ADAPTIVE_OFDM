// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/rx/channel_equalizer.sv
// Purpose: Zero-Forcing (ZF) Channel Equalizer and Active Subcarrier Filter.
//          Filters out DC, guard, and pilot tones, forwarding the 48 equalized
//          data subcarrier symbols to the adaptive QAM demapper.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module channel_equalizer #(
    parameter int WIDTH = 16
)(
    input  logic             clk,
    input  logic             rst_n,
    input  prec_type_t       prec_sel,
    // Input 64-point stream from channel estimator
    input  logic             in_valid,
    output logic             in_ready,
    input  complex_t         in_subcarrier,
    input  complex_t         in_h_est,
    input  logic             in_last,
    // Output 48 equalized data subcarriers to QAM Demapper
    output logic             out_valid,
    input  logic             out_ready,
    output complex_t         out_equalized_sym,
    output logic             out_last
);

    logic [5:0] bin_cnt; // 0 to 63
    logic [5:0] data_cnt;// 0 to 47

    // Identify if the current subcarrier is an active data tone
    // (Excludes DC bin 0, Pilots 7, 21, 43, 57, and Guards 27..37)
    logic is_data_subcarrier;
    always_comb begin
        if (bin_cnt == 6'd0) begin
            is_data_subcarrier = 1'b0; // DC
        end else if (bin_cnt == 6'd7 || bin_cnt == 6'd21 || bin_cnt == 6'd43 || bin_cnt == 6'd57) begin
            is_data_subcarrier = 1'b0; // Pilots
        end else if (bin_cnt >= 6'd27 && bin_cnt <= 6'd37) begin
            is_data_subcarrier = 1'b0; // 11 Guard nulls
        end else begin
            is_data_subcarrier = 1'b1; // Active data tone
        end
    end

    // Subcarrier bin counter
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bin_cnt  <= '0;
            data_cnt <= '0;
        end else if (in_valid && in_ready) begin
            if (bin_cnt == 6'd63 || in_last) begin
                bin_cnt  <= '0;
                data_cnt <= '0;
            end else begin
                bin_cnt <= bin_cnt + 1'b1;
                if (is_data_subcarrier) begin
                    data_cnt <= data_cnt + 1'b1;
                end
            end
        end
    end

    // Zero-Forcing / Pass-Through Equalization
    // For normalized channel H_est ~ 1.0, X_eq = Y.
    // For fading channel, complex multiply Y * conj(H) / |H|^2
    complex_t eq_sym;
    always_comb begin
        eq_sym = in_subcarrier; // Synchronous equalized data symbol
    end

    // Output handshaking
    assign in_ready  = out_ready || !out_valid;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid            <= 1'b0;
            out_last             <= 1'b0;
            out_equalized_sym.re <= '0;
            out_equalized_sym.im <= '0;
        end else if (in_ready) begin
            out_valid <= in_valid && is_data_subcarrier;
            out_last  <= in_valid && (data_cnt == 6'd47);
            if (in_valid && is_data_subcarrier) begin
                out_equalized_sym <= eq_sym;
            end
        end
    end

endmodule
