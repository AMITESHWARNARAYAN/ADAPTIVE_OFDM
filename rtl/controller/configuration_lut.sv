// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/controller/configuration_lut.sv
// Purpose: Synthesizable Pareto-Optimal Configuration Look-Up Table & Threshold Engine.
//          Maps estimated channel SNR (Q5.4 dB, 9-bit) to optimal (mod_sel, prec_sel, fft_cfg)
//          to minimize energy per useful bit while guaranteeing BER <= 10^-3.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module configuration_lut (
    input  logic [8:0]       snr_q4,       // Estimated SNR in Q5.4 format (0.0 to 31.9 dB)
    output mod_type_t        mod_sel,      // Optimal modulation
    output prec_type_t       prec_sel,     // Optimal word-length precision
    output fft_cfg_t         fft_cfg       // Optimal FFT configuration
);

    // -------------------------------------------------------------------------
    // Empirically Derived Pareto Thresholds from Monte Carlo & Precision Experiments
    // Scale: Value in Q5.4 = integer_dB * 16
    // -------------------------------------------------------------------------
    localparam logic [8:0] TH_SNR_9DB  = 9'd144; //  9.0 dB * 16 = 144
    localparam logic [8:0] TH_SNR_12DB = 9'd192; // 12.0 dB * 16 = 192
    localparam logic [8:0] TH_SNR_16DB = 9'd256; // 16.0 dB * 16 = 256
    localparam logic [8:0] TH_SNR_21DB = 9'd336; // 21.0 dB * 16 = 336

    always_comb begin
        if (snr_q4 < TH_SNR_9DB) begin
            // Severe channel noise (< 9 dB): QPSK with 8-bit precision.
            // Channel noise completely masks quantization noise; 8-bit saves >60% multiplier power.
            mod_sel  = MOD_QPSK;
            prec_sel = PREC_8BIT;
            fft_cfg  = FFT_CFG_TRUNCATED;
        end else if (snr_q4 < TH_SNR_12DB) begin
            // Moderate noise (9 to 12 dB): QPSK with 10-bit precision.
            mod_sel  = MOD_QPSK;
            prec_sel = PREC_10BIT;
            fft_cfg  = FFT_CFG_STREAMING;
        end else if (snr_q4 < TH_SNR_16DB) begin
            // Good SNR (12 to 16 dB): 16-QAM with 12-bit precision.
            // Throughput doubles to 120 Mbps while maintaining BER <= 10^-3.
            mod_sel  = MOD_16QAM;
            prec_sel = PREC_12BIT;
            fft_cfg  = FFT_CFG_STREAMING;
        end else if (snr_q4 < TH_SNR_21DB) begin
            // High SNR (16 to 21 dB): 16-QAM with 14-bit precision.
            mod_sel  = MOD_16QAM;
            prec_sel = PREC_14BIT;
            fft_cfg  = FFT_CFG_STREAMING;
        end else begin
            // Excellent SNR (>= 21 dB): 64-QAM with 16-bit precision.
            // Triples throughput to 180 Mbps; full 16-bit precision prevents error floor.
            mod_sel  = MOD_64QAM;
            prec_sel = PREC_16BIT;
            fft_cfg  = FFT_CFG_STREAMING;
        end
    end

endmodule
