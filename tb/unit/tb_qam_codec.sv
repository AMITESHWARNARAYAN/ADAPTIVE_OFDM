// =============================================================================
// Project: Adaptive RTL-Based OFDM Transceiver
// File:    tb/unit/tb_qam_codec.sv
// Purpose: Unit testbench verifying back-to-back QAM Mapper -> QAM Demapper
//          across QPSK, 16-QAM, and 64-QAM modulations.
// =============================================================================

`timescale 1ns / 1ps
`include "ofdm_defines.svh"

module tb_qam_codec;

    logic        clk;
    logic        rst_n;
    mod_type_t   mod_sel;

    logic        map_in_valid, map_in_ready, map_in_last;
    logic [5:0]  map_in_bits;

    complex_t    map_out_sym;
    logic        map_out_valid, map_out_ready, map_out_last;

    logic        demap_out_valid, demap_out_ready, demap_out_last;
    logic [5:0]  demap_out_bits;

    int error_count = 0;
    int test_count  = 0;

    // Clock generation (50 MHz)
    initial clk = 0;
    always #10 clk = ~clk;

    // Instantiate Mapper
    qam_mapper u_mapper (
        .clk        (clk),
        .rst_n      (rst_n),
        .mod_sel    (mod_sel),
        .in_valid   (map_in_valid),
        .in_ready   (map_in_ready),
        .in_bits    (map_in_bits),
        .in_last    (map_in_last),
        .out_valid  (map_out_valid),
        .out_ready  (map_out_ready),
        .out_symbol (map_out_sym),
        .out_last   (map_out_last)
    );

    // Instantiate Demapper
    qam_demapper u_demapper (
        .clk              (clk),
        .rst_n            (rst_n),
        .mod_sel          (mod_sel),
        .in_valid         (map_out_valid),
        .in_ready         (map_out_ready),
        .in_equalized_sym (map_out_sym),
        .in_last          (map_out_last),
        .out_valid        (demap_out_valid),
        .out_ready        (1'b1),
        .out_bits         (demap_out_bits),
        .out_last         (demap_out_last)
    );

    task automatic test_constellation(input mod_type_t m, input int max_val, input string name);
        int val;
        begin
            $display("\n--- Testing %s Mapping/Demapping ---", name);
            mod_sel = m;
            @(negedge clk);

            for (val = 0; val <= max_val; val++) begin
                test_count++;
                map_in_valid = 1'b1;
                map_in_bits  = val[5:0];
                map_in_last  = (val == max_val);
                @(negedge clk);
                map_in_valid = 1'b0;

                // Wait for demapper output
                while (!demap_out_valid) @(posedge clk);
                #1; // Allow non-blocking assignments to settle

                // Check recovered bits
                if (m == MOD_QPSK) begin
                    if (demap_out_bits[1:0] == val[1:0]) begin
                        $display("[PASS] %s input=2'b%02b -> sym=(%d, %d) -> recovered=2'b%02b",
                            name, val[1:0], map_out_sym.re, map_out_sym.im, demap_out_bits[1:0]);
                    end else begin
                        $display("[FAIL] %s input=2'b%02b, recovered=2'b%02b", name, val[1:0], demap_out_bits[1:0]);
                        error_count++;
                    end
                end else if (m == MOD_16QAM) begin
                    if (demap_out_bits[3:0] == val[3:0]) begin
                        $display("[PASS] %s input=4'b%04b -> sym=(%d, %d) -> recovered=4'b%04b",
                            name, val[3:0], map_out_sym.re, map_out_sym.im, demap_out_bits[3:0]);
                    end else begin
                        $display("[FAIL] %s input=4'b%04b, recovered=4'b%04b", name, val[3:0], demap_out_bits[3:0]);
                        error_count++;
                    end
                end else if (m == MOD_64QAM) begin
                    if (demap_out_bits[5:0] == val[5:0]) begin
                        $display("[PASS] %s input=6'b%06b -> sym=(%d, %d) -> recovered=6'b%06b",
                            name, val[5:0], map_out_sym.re, map_out_sym.im, demap_out_bits[5:0]);
                    end else begin
                        $display("[FAIL] %s input=6'b%06b, recovered=6'b%06b", name, val[5:0], demap_out_bits[5:0]);
                        error_count++;
                    end
                end
                @(negedge clk);
            end
        end
    endtask

    initial begin
        $display("==================================================");
        $display("STARTING UNIT TEST: QAM CODEC (MAPPER + DEMAPPER)");
        $display("==================================================");

        rst_n        = 0;
        map_in_valid = 0;
        map_in_bits  = '0;
        map_in_last  = 0;
        mod_sel      = MOD_QPSK;

        repeat (4) @(posedge clk);
        rst_n = 1;
        repeat (2) @(posedge clk);

        // 1. Test QPSK (4 symbols: 0 to 3)
        test_constellation(MOD_QPSK, 3, "QPSK");

        // 2. Test 16-QAM (16 symbols: 0 to 15)
        test_constellation(MOD_16QAM, 15, "16-QAM");

        // 3. Test 64-QAM (16 representative symbols)
        test_constellation(MOD_64QAM, 15, "64-QAM");

        $display("==================================================");
        $display("QAM CODEC UNIT TEST SUMMARY: %0d Tests, %0d Failures", test_count, error_count);
        $display("==================================================");

        if (error_count == 0) $finish(0);
        else $finish(1);
    end

endmodule
