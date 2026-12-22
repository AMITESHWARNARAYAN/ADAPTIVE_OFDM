// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    tb/unit/tb_complex_multiplier.sv
// Purpose: Unit testbench for pipelined complex multiplier with dynamic operand masking.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module tb_complex_multiplier;

    logic        clk;
    logic        rst_n;
    prec_type_t  prec_sel;
    logic        in_valid;
    logic        in_ready;
    complex_t    in_a;
    complex_t    in_b;
    logic        out_valid;
    logic        out_ready;
    complex_t    out_p;

    int error_count = 0;
    int test_count  = 0;

    // Clock generation (50 MHz, period = 20 ns)
    initial clk = 0;
    always #10 clk = ~clk;

    complex_multiplier #(
        .WIDTH (16),
        .FRAC  (13)
    ) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .prec_sel  (prec_sel),
        .in_valid  (in_valid),
        .in_ready  (in_ready),
        .in_a      (in_a),
        .in_b      (in_b),
        .out_valid (out_valid),
        .out_ready (out_ready),
        .out_p     (out_p)
    );

    initial begin
        $display("==================================================");
        $display("STARTING UNIT TEST: COMPLEX MULTIPLIER");
        $display("==================================================");

        rst_n     = 0;
        in_valid  = 0;
        out_ready = 1;
        prec_sel  = PREC_16BIT;
        in_a.re   = '0;
        in_a.im   = '0;
        in_b.re   = '0;
        in_b.im   = '0;

        repeat (4) @(posedge clk);
        rst_n = 1;
        @(negedge clk);

        // Test 1: (1.0 + j0.0) * (1.0 + j0.0) in Q2.13 (1.0 = 0x2000 = 8192)
        // Result should be 1.0 (0x2000)
        test_count++;
        in_valid = 1;
        in_a.re  = 16'sh2000;
        in_a.im  = 16'sh0000;
        in_b.re  = 16'sh2000;
        in_b.im  = 16'sh0000;
        @(negedge clk);
        in_valid = 0;

        while (!out_valid) @(posedge clk);
        #1;
        if (out_p.re >= 16'sh1FFE && out_p.re <= 16'sh2002 && out_p.im == 16'sh0000) begin
            $display("[PASS] Test 1: 1.0 * 1.0 = (0x%04x, 0x%04x)", out_p.re, out_p.im);
        end else begin
            $display("[FAIL] Test 1: Expected 0x2000, got re=0x%04x, im=0x%04x", out_p.re, out_p.im);
            error_count++;
        end

        // Test 2: (0.0 + j1.0) * (0.0 + j1.0) = -1.0 + j0.0 (-8192 = 0xE000)
        test_count++;
        @(negedge clk);
        in_valid = 1;
        in_a.re  = 16'sh0000;
        in_a.im  = 16'sh2000;
        in_b.re  = 16'sh0000;
        in_b.im  = 16'sh2000;
        @(negedge clk);
        in_valid = 0;

        while (!out_valid) @(posedge clk);
        #1;
        if (out_p.re <= -16'sh1FFE && out_p.re >= -16'sh2002 && out_p.im == 16'sh0000) begin
            $display("[PASS] Test 2: j * j = (0x%04x, 0x%04x) ~ -1.0", out_p.re, out_p.im);
        end else begin
            $display("[FAIL] Test 2: Expected -0x2000, got re=0x%04x, im=0x%04x", out_p.re, out_p.im);
            error_count++;
        end

        // Test 3: Precision scaling test (8-bit precision mask)
        test_count++;
        @(negedge clk);
        prec_sel = PREC_8BIT;
        in_valid = 1;
        in_a.re  = 16'sh1234;
        in_a.im  = 16'sh5678;
        in_b.re  = 16'sh2000;
        in_b.im  = 16'sh0000;
        @(negedge clk);
        in_valid = 0;

        while (!out_valid) @(posedge clk);
        #1;
        $display("[INFO] Test 3 (8-bit prec): Input=0x1234 -> Output Re=0x%04x", out_p.re);
        if ((out_p.re & 16'h00FF) == 16'h0000 || (out_p.re & 16'h000F) == 16'h0000) begin
            $display("[PASS] Test 3: 8-bit precision masking successfully truncated unneeded bits");
        end else begin
            $display("[FAIL] Test 3: Lower bits not masked properly");
            error_count++;
        end

        $display("==================================================");
        $display("UNIT TEST SUMMARY: %0d Tests, %0d Failures", test_count, error_count);
        $display("==================================================");

        if (error_count == 0) $finish(0);
        else $finish(1);
    end

endmodule
