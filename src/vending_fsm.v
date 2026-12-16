/*
 * Copyright (c) 2026 Syamm
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Inti FSM Mealy vending machine (persamaan Boolean hasil K-Map)
// Input harus sudah berupa pulsa 1 clock, hanya satu aktif per clock.
//
// State: 0 IDLE, 1 A/0K, 2 B/0K, 3 B/5K, 4 C/0K, 5 C/5K, 6 C/10K, 7 C/15K
// Harga: A = 5K, B = 10K, C = 20K. Uang: 5K, 10K, 20K, 50K.
module vending_fsm (
    input  wire clk,
    input  wire reset,                  // sinkron, aktif high
    input  wire pa, pb, pc,
    input  wire m5, m10, m20, m50,
    input  wire cancel,
    output wire da, db, dc,
    output wire k5, k10, k20a, k20b,
    output wire en,
    output wire [2:0] state             // untuk LED / debugging
);
    reg q2, q1, q0;
    wire d2, d1, d0;

    // N = tidak ada input, state ditahan
    wire n = ~(pa | pb | pc | m5 | m10 | m20 | m50 | cancel);

    // Next state
    assign d2 = (q2&q1 | q2&q0) & (pa|pb)
              | (q2 | ~q1 | ~q0) & pc
              | (q2&~q1 | q2&~q0) & m5
              | q2&~q1 & m10
              | n & q2;
    assign d1 = (q2&q1 | q1&q0) & (pa|pc)
              | (q1 | ~q2 | ~q0) & pb
              | (q2&~q1&q0 | q1&~q0) & m5
              | q2&~q1 & m10
              | n & q1;
    assign d0 = (q0 | ~q2 | ~q1) & pa
              | (q2&q0 | q1&q0) & (pb|pc)
              | (q2&~q0 | q1&~q0) & m5
              | q2&~q1&q0 & m10
              | n & q0;

    // D flip-flop
    always @(posedge clk) begin
        if (reset) {q2, q1, q0} <= 3'b000;
        else       {q2, q1, q0} <= {d2, d1, d0};
    end

    // Output (Mealy)
    assign da   = ~q2&~q1&q0 & (m5|m10|m20|m50);
    assign db   = ~q2&q1&q0 & m5 | ~q2&q1 & (m10|m20|m50);
    assign dc   = q2&q1&q0 & m5 | q2&q1 & m10 | q2 & (m20|m50);
    assign k20a = (q2 | q1 | q0) & m50;
    assign k20b = (q1 | ~q2&q0) & m50;
    assign k10  = (q1 | ~q2&q0) & m20 | q2&~q1 & m50 | q2&q1 & cancel;
    assign k5   = (q1&q0 | ~q2&q0) & m10 | q0 & (m20|m50) | (q2&q0 | q1&q0) & cancel;
    assign en   = q2 | q1 | q0;
    assign state = {q2, q1, q0};
endmodule
