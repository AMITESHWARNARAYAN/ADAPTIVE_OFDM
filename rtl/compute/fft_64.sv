// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/compute/fft_64.sv
// Purpose: 64-Point Radix-2 Decimation-in-Time (DIT) FFT / IFFT Processor
//          with dynamic precision selection and stage scaling.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module fft_64 #(
    parameter int WIDTH = 16
)(
    input  logic                     clk,
    input  logic                     rst_n,
    input  prec_type_t               prec_sel,    // Dynamic word-length
    input  logic                     ifft_mode,   // 0: Forward FFT, 1: Inverse FFT (IFFT)
    input  logic                     scale_en,    // Enable stage scaling by 1/2
    // Streaming Input
    input  logic                     in_valid,
    output logic                     in_ready,
    input  complex_t                 in_data,
    input  logic                     in_last,     // Marks sample 63
    // Streaming Output
    output logic                     out_valid,
    input  logic                     out_ready,
    output complex_t                 out_data,
    output logic                     out_last     // Marks sample 63 of output
);

    typedef enum logic [1:0] {
        ST_LOAD    = 2'b00,
        ST_COMPUTE = 2'b01,
        ST_UNLOAD  = 2'b10
    } state_t;

    state_t state;

    // Internal memory: 64 complex words split into Real and Imag arrays
    logic signed [WIDTH-1:0] mem_re [0:63];
    logic signed [WIDTH-1:0] mem_im [0:63];

    // Counters and Indices
    logic [5:0] in_cnt;
    logic [5:0] out_cnt;
    logic [2:0] stage_cnt;    // Stages 1 to 6
    logic [5:0] group_cnt;    // Group within stage (0 to 31)
    logic [5:0] butterfly_cnt;// Butterfly index within group (0 to 31)
    logic [5:0] pair_u_idx, pair_t_idx;
    logic [4:0] twiddle_addr;

    // Bit-reversal function for 6 bits
    function automatic [5:0] bit_reverse_6b(input [5:0] in_idx);
        bit_reverse_6b = {in_idx[0], in_idx[1], in_idx[2], in_idx[3], in_idx[4], in_idx[5]};
    endfunction

    // -------------------------------------------------------------------------
    // Submodules: Twiddle ROM
    // -------------------------------------------------------------------------
    complex_t twiddle_w;
    twiddle_rom_64 u_twiddle_rom (
        .clk     (clk),
        .addr    (twiddle_addr),
        .twiddle (twiddle_w)
    );

    // Dynamic operand mask based on prec_sel
    logic [WIDTH-1:0] mask;
    always_comb begin
        case (prec_sel)
            PREC_8BIT:  mask = 16'hFF00;
            PREC_10BIT: mask = 16'hFFC0;
            PREC_12BIT: mask = 16'hFFF0;
            PREC_14BIT: mask = 16'hFFFC;
            PREC_16BIT: mask = 16'hFFFF;
            default:    mask = 16'hFFFF;
        endcase
    end

    // -------------------------------------------------------------------------
    // Computation Scheduling
    // -------------------------------------------------------------------------
    logic [6:0] sub_n;       // 2, 4, 8, 16, 32, 64 (needs 7 bits for 64)
    logic [5:0] half_sub_n;  // 1, 2, 4, 8, 16, 32
    logic [5:0] twiddle_step;// 32, 16, 8, 4, 2, 1
    logic [5:0] max_group;   // 31, 15, 7, 3, 1, 0
    logic [5:0] max_bfly;    // 0, 1, 3, 7, 15, 31

    always_comb begin
        sub_n        = 7'd1 << stage_cnt;
        half_sub_n   = sub_n[6:1];
        twiddle_step = 6'd32 >> (stage_cnt - 1'b1);
        twiddle_addr = butterfly_cnt[4:0] * twiddle_step[4:0];

        max_group    = (6'd32 >> (stage_cnt - 1'b1)) - 1'b1;
        max_bfly     = (6'd1 << (stage_cnt - 1'b1)) - 1'b1;

        pair_u_idx   = (group_cnt * sub_n[5:0]) + butterfly_cnt;
        pair_t_idx   = pair_u_idx + half_sub_n;
    end

    // Twiddle Rotation for bottom branch
    complex_t bfly_in_u, bfly_in_t_rot;
    logic signed [31:0] prod_rr, prod_ii, prod_ri, prod_ir;
    logic signed [32:0] t_rot_re_full, t_rot_im_full;

    always_comb begin
        bfly_in_u.re = mem_re[pair_u_idx] & mask;
        bfly_in_u.im = mem_im[pair_u_idx] & mask;

        prod_rr = (mem_re[pair_t_idx] & mask) * (twiddle_w.re & mask);
        prod_ii = (mem_im[pair_t_idx] & mask) * (twiddle_w.im & mask);
        prod_ri = (mem_re[pair_t_idx] & mask) * (twiddle_w.im & mask);
        prod_ir = (mem_im[pair_t_idx] & mask) * (twiddle_w.re & mask);

        t_rot_re_full = (prod_rr - prod_ii) >>> 13;
        t_rot_im_full = (prod_ri + prod_ir) >>> 13;

        // Saturate to 16 bits
        if (t_rot_re_full > 33'sd32767)       bfly_in_t_rot.re = 16'sd32767;
        else if (t_rot_re_full < -33'sd32768) bfly_in_t_rot.re = -16'sd32768;
        else                                  bfly_in_t_rot.re = t_rot_re_full[15:0];

        if (t_rot_im_full > 33'sd32767)       bfly_in_t_rot.im = 16'sd32767;
        else if (t_rot_im_full < -33'sd32768) bfly_in_t_rot.im = -16'sd32768;
        else                                  bfly_in_t_rot.im = t_rot_im_full[15:0];
    end

    // Butterfly Unit
    complex_t bfly_out_top, bfly_out_bot;

    butterfly_unit #(
        .WIDTH (WIDTH)
    ) u_bfly (
        .clk       (clk),
        .rst_n     (rst_n),
        .prec_sel  (prec_sel),
        .scale_en  (scale_en || ifft_mode),
        .in_valid  (state == ST_COMPUTE),
        .in_ready  (),
        .in_u      (bfly_in_u),
        .in_t      (bfly_in_t_rot),
        .out_valid (),
        .out_ready (1'b1),
        .out_top   (bfly_out_top),
        .out_bot   (bfly_out_bot)
    );

    // FSM State transitions
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= ST_LOAD;
            in_cnt       <= '0;
            out_cnt      <= '0;
            stage_cnt    <= 3'd1;
            group_cnt    <= '0;
            butterfly_cnt<= '0;
        end else begin
            case (state)
                ST_LOAD: begin
                    if (in_valid && in_ready) begin
                        mem_re[bit_reverse_6b(in_cnt)] <= in_data.re;
                        mem_im[bit_reverse_6b(in_cnt)] <= ifft_mode ? -in_data.im : in_data.im;

                        if (in_cnt == 6'd63 || in_last) begin
                            state         <= ST_COMPUTE;
                            in_cnt        <= '0;
                            stage_cnt     <= 3'd1;
                            group_cnt     <= '0;
                            butterfly_cnt <= '0;
                        end else begin
                            in_cnt <= in_cnt + 1'b1;
                        end
                    end
                end

                ST_COMPUTE: begin
                    // In-place write back of butterfly outputs
                    mem_re[pair_u_idx] <= bfly_out_top.re;
                    mem_im[pair_u_idx] <= bfly_out_top.im;
                    mem_re[pair_t_idx] <= bfly_out_bot.re;
                    mem_im[pair_t_idx] <= bfly_out_bot.im;

                    if (butterfly_cnt == max_bfly) begin
                        butterfly_cnt <= '0;
                        if (group_cnt == max_group) begin
                            group_cnt <= '0;
                            if (stage_cnt == 3'd6) begin
                                state   <= ST_UNLOAD;
                                out_cnt <= '0;
                            end else begin
                                stage_cnt <= stage_cnt + 1'b1;
                            end
                        end else begin
                            group_cnt <= group_cnt + 1'b1;
                        end
                    end else begin
                        butterfly_cnt <= butterfly_cnt + 1'b1;
                    end
                end

                ST_UNLOAD: begin
                    if (out_ready) begin
                        if (out_cnt == 6'd63) begin
                            state   <= ST_LOAD;
                            out_cnt <= '0;
                        end else begin
                            out_cnt <= out_cnt + 1'b1;
                        end
                    end
                end

                default: state <= ST_LOAD;
            endcase
        end
    end

    assign in_ready = (state == ST_LOAD);

    always_comb begin
        out_valid = (state == ST_UNLOAD);
        out_last  = (state == ST_UNLOAD) && (out_cnt == 6'd63);
        if (state == ST_UNLOAD) begin
            out_data.re = mem_re[out_cnt];
            out_data.im = ifft_mode ? -mem_im[out_cnt] : mem_im[out_cnt];
        end else begin
            out_data.re = '0;
            out_data.im = '0;
        end
    end

endmodule
