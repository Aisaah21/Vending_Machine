<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A simple banknote vending machine with three products, built around a 3-bit Mealy FSM whose next-state and output
equations were derived by hand with Karnaugh maps.

| Product | Price     |
|---------|-----------|
| A       | Rp5.000   |
| B       | Rp10.000  |
| C       | Rp20.000  |

Accepted notes: Rp5.000, Rp10.000, Rp20.000 and Rp50.000 (a Rp50.000 note is accepted for any product).

Flow: select a product first, then insert notes. One product per transaction. When the inserted amount reaches the
price, the product is dispensed and any change is returned. CANCEL returns the inserted balance. Notes inserted
before a product is selected are ignored, and the product can only be changed while the balance is still zero.

FSM states (`uio[2:0]`):

| State | Meaning            |
|-------|--------------------|
| 0     | Idle               |
| 1     | A selected, 0 paid |
| 2     | B selected, 0 paid |
| 3     | B selected, 5K paid |
| 4     | C selected, 0 paid |
| 5     | C selected, 5K paid |
| 6     | C selected, 10K paid |
| 7     | C selected, 15K paid |

Change is given as separate outputs: K5 (5K), K10 (10K), K20A and K20B (20K each). The total change is
5·K5 + 10·K10 + 20·K20A + 20·K20B.

Every input is synchronised and debounced (three equal samples on a shared ~6.5 ms tick at 10 MHz), then turned into
a single one-clock pulse; if several buttons are pressed at once only one is passed on. The dispense and change
outputs are held for about 2 seconds so they are visible on LEDs. EN (`uo[7]`) is high while a transaction is in
progress.

## How to test

1. Run the clock at 10 MHz and reset the design (`rst_n` low, then high).
2. Keep `uio[7]` (FAST) low for normal use with buttons/switches. Setting it high removes the debounce and hold
   delays, which is only useful for simulation or automated testing.
3. Press one product button (`ui[7]` PA, `ui[6]` PB or `ui[5]` PC). EN turns on and the state changes.
4. Press note buttons (`ui[4]` 5K, `ui[3]` 10K, `ui[2]` 20K, `ui[1]` 50K) until the price is reached.
5. Watch the dispense output (`uo[6]` DA, `uo[5]` DB, `uo[4]` DC) and the change outputs (`uo[3:0]`).
6. Press CANCEL (`ui[0]`) at any time to get the inserted balance back.

Examples: product C + Rp50.000 → DC, K20A and K10 (change Rp30.000). Product A + Rp50.000 → DA, K20A, K20B and K5
(change Rp45.000).

## External hardware

None required. Buttons or DIP switches on `ui_in` and LEDs on `uo_out` are enough; on the Tiny Tapeout demo board
the outputs also appear on the 7-segment display segments.
