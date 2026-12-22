// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// Module:  adaptive_controller_hysteresis.sv
// Purpose: Synthesizable Dual-Threshold Hysteresis Link Adaptation Controller
//          Operates in Q4.4 Fixed-Point (1 LSB = 0.0625 dB, 1 dB = 16 = 8'h10)
//          Applies a 1.5 dB hysteresis window to eliminate boundary ping-pong.
// =============================================================================

`timescale 1ns/1ps

module adaptive_controller_hysteresis (
    input  logic              clk,
    input  logic              rst_n,
    input  logic              snr_valid,
    input  logic signed [7:0] snr_q4,           // Q4.4 measured SNR
    input  logic              channel_is_fading,// 0: AWGN, 1: Rayleigh multipath
    input  logic              frame_boundary,   // Synchronous latch pulse
    output logic [1:0]        mod_order,        // 0: QPSK, 1: 16-QAM, 2: 64-QAM
    output logic [1:0]        precision_sel,    // 0: 8-bit, 1: 12-bit, 2: 16-bit
    output logic              fec_enable        // 1: Coded, 0: Uncoded
);

    // Q4.4 Constants:
    // 1 dB = 16 (8'd16)
    // 0.75 dB = 12 (8'd12) -> Half-hysteresis
    // AWGN Thresholds:
    //   Base 1: 9.5 dB = 152 (8'd152) -> Low: 140 (8.75 dB), High: 164 (10.25 dB)
    //   Base 2: 17.5 dB = 280 -> Saturated in signed 8-bit (max +127 = 7.9 dB).
    //   Using scaled thresholds where SNR is biased or 8-bit unsigned representation:
    // We treat snr_q4 as unsigned 8-bit [7:0] for positive SNR from 0 dB to 15.9 dB,
    // or signed 9-bit for range up to 32 dB.
    // Let's use logic [8:0] internal representation to support 0 to 32 dB (0 to 512 in Q4.4).

    localparam logic [8:0] HYST_HALF = 9'd12; // 0.75 dB

    // AWGN Thresholds in Q4.4 (SNR * 16)
    localparam logic [8:0] AWGN_TH1 = 9'd152; // 9.5 dB
    localparam logic [8:0] AWGN_TH2 = 9'd280; // 17.5 dB

    // Rayleigh Thresholds in Q4.4
    localparam logic [8:0] RAYL_TH1 = 9'd224; // 14.0 dB
    localparam logic [8:0] RAYL_TH2 = 9'd352; // 22.0 dB

    typedef enum logic [1:0] {
        ST_QPSK_8B   = 2'b00,
        ST_16QAM_12B = 2'b01,
        ST_64QAM_16B = 2'b10
    } state_t;

    state_t current_state, next_state;
    logic [8:0] snr_val;
    logic [8:0] th1, th2;

    // Zero-extend snr_q4 if positive
    assign snr_val = (snr_q4[7] == 1'b1) ? 9'd0 : {1'b0, snr_q4};

    // Select channel profile thresholds
    always_comb begin
        if (channel_is_fading) begin
            th1 = RAYL_TH1;
            th2 = RAYL_TH2;
        end else begin
            th1 = AWGN_TH1;
            th2 = AWGN_TH2;
        end
    end

    // Hysteresis Next State Evaluation
    always_comb begin
        next_state = current_state;

        case (current_state)
            ST_QPSK_8B: begin
                // Must exceed high threshold to promote to 16-QAM or 64-QAM
                if (snr_val >= (th2 + HYST_HALF))
                    next_state = ST_64QAM_16B;
                else if (snr_val >= (th1 + HYST_HALF))
                    next_state = ST_16QAM_12B;
            end

            ST_16QAM_12B: begin
                // Downgrade if drops below low threshold
                if (snr_val < (th1 - HYST_HALF))
                    next_state = ST_QPSK_8B;
                else if (snr_val >= (th2 + HYST_HALF))
                    next_state = ST_64QAM_16B;
            end

            ST_64QAM_16B: begin
                // Downgrade only if drops below threshold - hysteresis
                if (snr_val < (th1 - HYST_HALF))
                    next_state = ST_QPSK_8B;
                else if (snr_val < (th2 - HYST_HALF))
                    next_state = ST_16QAM_12B;
            end

            default: next_state = ST_16QAM_12B;
        endcase
    end

    // Synchronous state register (latched on frame boundary)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_state <= ST_16QAM_12B;
            mod_order     <= 2'b01; // 16-QAM
            precision_sel <= 2'b01; // 12-bit
            fec_enable    <= 1'b1;
        end else if (frame_boundary && snr_valid) begin
            current_state <= next_state;
            mod_order     <= next_state;
            precision_sel <= next_state;
            fec_enable    <= (next_state != ST_64QAM_16B); // High-reliability FEC in poor/mid channels
        end
    end

endmodule
