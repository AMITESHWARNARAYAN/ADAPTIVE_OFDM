// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    rtl/compute/twiddle_rom_64.sv
// Purpose: Precomputed twiddle factor ROM for 64-point FFT:
//          W_64^k = cos(2*pi*k/64) - j*sin(2*pi*k/64) in Q2.13 (16-bit).
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module twiddle_rom_64 (
    input  logic        clk,      // Maintained for synchronous interface compatibility
    input  logic [4:0]  addr,     // 0 to 31
    output complex_t    twiddle   // W_64^k
);

    // Q2.13 representation: 1.0 = 8192 (0x2000), 0.7071 = 5793 (0x16A1)
    always_comb begin
        case (addr)
            5'd0:  begin twiddle.re = 16'sh2000; twiddle.im = 16'sh0000; end // k=0:  1.0000 - j*0.0000
            5'd1:  begin twiddle.re = 16'sh1FD8; twiddle.im = 16'shFD18; end // k=1:  0.9952 - j*0.0980
            5'd2:  begin twiddle.re = 16'sh1F62; twiddle.im = 16'shFA37; end // k=2:  0.9808 - j*0.1951
            5'd3:  begin twiddle.re = 16'sh1E9F; twiddle.im = 16'shF765; end // k=3:  0.9569 - j*0.2903
            5'd4:  begin twiddle.re = 16'sh1D90; twiddle.im = 16'shF4A5; end // k=4:  0.9239 - j*0.3827
            5'd5:  begin twiddle.re = 16'sh1C38; twiddle.im = 16'shF1FC; end // k=5:  0.8819 - j*0.4714
            5'd6:  begin twiddle.re = 16'sh1A9B; twiddle.im = 16'shEF6F; end // k=6:  0.8315 - j*0.5556
            5'd7:  begin twiddle.re = 16'sh18BC; twiddle.im = 16'shED00; end // k=7:  0.7730 - j*0.6344
            5'd8:  begin twiddle.re = 16'sh16A1; twiddle.im = 16'shEAB3; end // k=8:  0.7071 - j*0.7071
            5'd9:  begin twiddle.re = 16'sh1450; twiddle.im = 16'shE891; end // k=9:  0.6344 - j*0.7730
            5'd10: begin twiddle.re = 16'sh11D0; twiddle.im = 16'shE697; end // k=10: 0.5556 - j*0.8315
            5'd11: begin twiddle.re = 16'sh0F24; twiddle.im = 16'shE4C8; end // k=11: 0.4714 - j*0.8819
            5'd12: begin twiddle.re = 16'sh0C5B; twiddle.im = 16'shE330; end // k=12: 0.3827 - j*0.9239
            5'd13: begin twiddle.re = 16'sh0977; twiddle.im = 16'shE1DF; end // k=13: 0.2903 - j*0.9569
            5'd14: begin twiddle.re = 16'sh0679; twiddle.im = 16'shE0D7; end // k=14: 0.1951 - j*0.9808
            5'd15: begin twiddle.re = 16'sh0368; twiddle.im = 16'shE035; end // k=15: 0.0980 - j*0.9952
            5'd16: begin twiddle.re = 16'sh0000; twiddle.im = 16'shE000; end // k=16: 0.0000 - j*1.0000
            5'd17: begin twiddle.re = 16'shFC98; twiddle.im = 16'shE035; end // k=17: -0.0980 - j*0.9952
            5'd18: begin twiddle.re = 16'shF987; twiddle.im = 16'shE0D7; end // k=18: -0.1951 - j*0.9808
            5'd19: begin twiddle.re = 16'shF689; twiddle.im = 16'shE1DF; end // k=19: -0.2903 - j*0.9569
            5'd20: begin twiddle.re = 16'shF3A5; twiddle.im = 16'shE330; end // k=20: -0.3827 - j*0.9239
            5'd21: begin twiddle.re = 16'shF0DC; twiddle.im = 16'shE4C8; end // k=21: -0.4714 - j*0.8819
            5'd22: begin twiddle.re = 16'shEE30; twiddle.im = 16'shE697; end // k=22: -0.5556 - j*0.8315
            5'd23: begin twiddle.re = 16'shEBB0; twiddle.im = 16'shE891; end // k=23: -0.6344 - j*0.7730
            5'd24: begin twiddle.re = 16'shE95F; twiddle.im = 16'shEAB3; end // k=24: -0.7071 - j*0.7071
            5'd25: begin twiddle.re = 16'shE744; twiddle.im = 16'shED00; end // k=25: -0.7730 - j*0.6344
            5'd26: begin twiddle.re = 16'shE565; twiddle.im = 16'shEF6F; end // k=26: -0.8315 - j*0.5556
            5'd27: begin twiddle.re = 16'shE3C8; twiddle.im = 16'shF1FC; end // k=27: -0.8819 - j*0.4714
            5'd28: begin twiddle.re = 16'shE270; twiddle.im = 16'shF4A5; end // k=28: -0.9239 - j*0.3827
            5'd29: begin twiddle.re = 16'shE161; twiddle.im = 16'shF765; end // k=29: -0.9569 - j*0.2903
            5'd30: begin twiddle.re = 16'shE09E; twiddle.im = 16'shFA37; end // k=30: -0.9808 - j*0.1951
            5'd31: begin twiddle.re = 16'shE028; twiddle.im = 16'shFD18; end // k=31: -0.9952 - j*0.0980
            default: begin twiddle.re = 16'sh2000; twiddle.im = 16'sh0000; end
        endcase
    end

endmodule
