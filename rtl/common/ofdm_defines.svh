// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/common/ofdm_defines.svh
// Purpose: Global parameters, enumeration types, and constants.
// =============================================================================

`ifndef OFDM_DEFINES_SVH
`define OFDM_DEFINES_SVH

// -----------------------------------------------------------------------------
// Constellation & Modulation Definitions
// -----------------------------------------------------------------------------
typedef enum logic [1:0] {
    MOD_QPSK   = 2'b00,  // 2 bits/symbol (k=2)
    MOD_16QAM  = 2'b01,  // 4 bits/symbol (k=4)
    MOD_64QAM  = 2'b10,  // 6 bits/symbol (k=6)
    MOD_RSVD   = 2'b11
} mod_type_t;

// -----------------------------------------------------------------------------
// Datapath Precision Definitions
// -----------------------------------------------------------------------------
typedef enum logic [2:0] {
    PREC_8BIT  = 3'b000, // 8-bit word-length  (Q2.5 / Q1.6)
    PREC_10BIT = 3'b001, // 10-bit word-length (Q2.7 / Q1.8)
    PREC_12BIT = 3'b010, // 12-bit word-length (Q2.9 / Q1.10)
    PREC_14BIT = 3'b011, // 14-bit word-length (Q2.11 / Q1.12)
    PREC_16BIT = 3'b100  // 16-bit word-length (Q2.13 / Q1.14)
} prec_type_t;

// -----------------------------------------------------------------------------
// FFT Hardware Configuration Definitions
// -----------------------------------------------------------------------------
typedef enum logic {
    FFT_CFG_STREAMING = 1'b0, // Pipelined continuous streaming mode
    FFT_CFG_TRUNCATED = 1'b1  // Aggressive energy-saving mode (masked bit-planes)
} fft_cfg_t;

// -----------------------------------------------------------------------------
// OFDM Framing & Dimensional Constants
// -----------------------------------------------------------------------------
localparam int N_FFT            = 64;  // FFT transform size
localparam int N_CP             = 16;  // Cyclic Prefix length
localparam int N_OFDM_SYM       = 80;  // Total symbol samples (64 + 16)
localparam int N_DATA_SUBCARR   = 48;  // Active data subcarriers
localparam int N_PILOT_SUBCARR  = 4;   // Active pilot subcarriers (+-7, +-21)
localparam int N_ACTIVE_SUBCARR = 52;  // Data + Pilots
localparam int N_GUARD_SUBCARR  = 11;  // Spectral guard bands
localparam int N_DC_SUBCARR     = 1;   // DC null subcarrier (bin 0)

// Fixed-point maximum width
localparam int MAX_WIDTH        = 16;

// -----------------------------------------------------------------------------
// Complex Fixed-Point Type
// -----------------------------------------------------------------------------
typedef struct packed {
    logic signed [MAX_WIDTH-1:0] re;
    logic signed [MAX_WIDTH-1:0] im;
} complex_t;

`endif // OFDM_DEFINES_SVH
