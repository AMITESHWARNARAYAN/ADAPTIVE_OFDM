// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/channel/channel_emulator.sv
// Purpose: Configurable Hardware Channel Emulator with loopback and AWGN noise
//          injection for RTL self-checking verification and hardware emulation.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module channel_emulator (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             bypass,           // 1: Ideal clean loopback
    input  logic [8:0]       snr_setting_q4,   // Configurable channel SNR in Q5.4
    // Transmitter input stream
    input  logic             tx_valid,
    output logic             tx_ready,
    input  complex_t         tx_sample,
    input  logic             tx_last,
    // Receiver output stream
    output logic             rx_valid,
    input  logic             rx_ready,
    output complex_t         rx_sample,
    output logic             rx_last
);

    // 16-bit LFSR for pseudo-random noise generation
    logic [15:0] noise_lfsr;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            noise_lfsr <= 16'hACE1;
        end else if (tx_valid && tx_ready) begin
            noise_lfsr <= {noise_lfsr[14:0], noise_lfsr[15] ^ noise_lfsr[14] ^ noise_lfsr[12] ^ noise_lfsr[3]};
        end
    end

    // Scaled noise based on snr_setting in Q5.4 (1 dB = 16)
    // High SNR (>= 15 dB -> 240) -> 0 noise
    // Medium SNR (>= 12 dB -> 192) -> small noise
    // Low SNR (>= 9 dB -> 144) -> medium noise
    // Severe SNR (< 9 dB) -> high noise
    logic signed [15:0] noise_val;
    always_comb begin
        if (bypass || snr_setting_q4 >= 9'd240) begin
            noise_val = 16'sh0000;
        end else if (snr_setting_q4 >= 9'd192) begin
            noise_val = $signed(noise_lfsr[7:0]);  // Small noise (~12-15 dB)
        end else if (snr_setting_q4 >= 9'd144) begin
            noise_val = $signed(noise_lfsr[9:0]);  // Medium noise (~9-12 dB)
        end else begin
            noise_val = $signed(noise_lfsr[11:0]); // High noise (< 9 dB)
        end
    end

    // Direct loopback or noisy sum
    assign tx_ready = rx_ready;
    assign rx_valid = tx_valid;
    assign rx_last  = tx_last;

    always_comb begin
        if (bypass) begin
            rx_sample = tx_sample;
        end else begin
            rx_sample.re = tx_sample.re + noise_val;
            rx_sample.im = tx_sample.im + noise_val;
        end
    end

endmodule
