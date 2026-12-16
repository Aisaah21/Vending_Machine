/*
 * Copyright (c) 2026 Syamm
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Tiny Tapeout top level: vending machine 3 produk (A 5K, B 10K, C 20K).
// Diadaptasi dari vending_top.v (versi Quartus/DE2-115):
//  - debounce memakai satu prescaler bersama (hemat area, muat 1 tile)
//  - output ditahan ~2 detik supaya terlihat di LED / 7-segment
//  - driver LCD dihapus (khusus board DE2-115)
//
// ui_in  : [7]=PA [6]=PB [5]=PC [4]=M5 [3]=M10 [2]=M20 [1]=M50 [0]=CANCEL
// uo_out : [7]=EN [6]=DA [5]=DB [4]=DC [3]=K20A [2]=K20B [1]=K10 [0]=K5
// uio    : [2:0]=STATE (output), [7]=FAST (input, mode tes: debounce/tahan dipercepat)
module tt_um_aisaah21_vending_machine #(
    parameter PRESCALE_BITS = 16,   // 10 MHz / 2^16 -> tick ~6.5 ms
    parameter HOLD_TICKS    = 300   // ~2 detik @ 10 MHz
) (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);
    wire reset = ~rst_n;
    wire fast  = uio_in[7];

    // ---------- tick bersama untuk debounce & timer tahan ----------
    reg [PRESCALE_BITS-1:0] pre;
    always @(posedge clk) begin
        if (reset) pre <= 0;
        else       pre <= pre + 1'b1;
    end
    wire tick = fast | (&pre);

    // ---------- sinkronisasi + debounce (3 sampel sama berturut-turut) ----------
    reg [7:0] s0, s1, h0, h1, h2, clean, prev;
    always @(posedge clk) begin
        if (reset) begin
            s0 <= 0; s1 <= 0; h0 <= 0; h1 <= 0; h2 <= 0; clean <= 0; prev <= 0;
        end else begin
            s0   <= ui_in;
            s1   <= s0;
            prev <= clean;
            if (tick) begin
                h0 <= s1;
                h1 <= h0;
                h2 <= h1;
                clean <= (h0 & h1 & h2) | (clean & (h0 | h1 | h2));
            end
        end
    end

    // satu pulsa per penekanan; jika bersamaan, hanya satu yang diteruskan
    wire [7:0] edges = clean & ~prev;
    wire [7:0] p     = edges & (~edges + 8'd1);

    // ---------- FSM ----------
    wire da, db, dc, k5, k10, k20a, k20b, en;
    wire [2:0] state;

    vending_fsm fsm (
        .clk(clk), .reset(reset),
        .pa(p[7]), .pb(p[6]), .pc(p[5]),
        .m5(p[4]), .m10(p[3]), .m20(p[2]), .m50(p[1]),
        .cancel(p[0]),
        .da(da), .db(db), .dc(dc),
        .k5(k5), .k10(k10), .k20a(k20a), .k20b(k20b),
        .en(en), .state(state)
    );

    // ---------- penahan output ----------
    wire [6:0] out = {da, db, dc, k20a, k20b, k10, k5};
    reg  [6:0] held;
    reg  [8:0] timer;

    always @(posedge clk) begin
        if (reset) begin
            held <= 0; timer <= 0;
        end else if (|out) begin
            held <= out; timer <= HOLD_TICKS[8:0];
        end else if (tick) begin
            if (timer != 0) timer <= timer - 1'b1;
            else            held  <= 0;
        end
    end

    assign uo_out  = {en, held};
    assign uio_out = {5'b0, state};
    assign uio_oe  = 8'b0000_0111;

    // List all unused inputs to prevent warnings
    wire _unused = &{ena, uio_in[6:0], 1'b0};

endmodule
