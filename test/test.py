# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

# ui_in bit positions
PA, PB, PC, M5, M10, M20, M50, CANCEL = 7, 6, 5, 4, 3, 2, 1, 0
MONEY = {5: M5, 10: M10, 20: M20, 50: M50}
PRICE = {"A": 5, "B": 10, "C": 20}
SELECT = {"A": PA, "B": PB, "C": PC}
DISPENSE_BIT = {"A": 6, "B": 5, "C": 4}

FAST = 0x80  # uio_in[7] = 1: tick every clock (no debounce / hold delay)


def outputs(dut):
    v = int(dut.uo_out.value)
    disp = [p for p, b in DISPENSE_BIT.items() if (v >> b) & 1]
    change = 20 * ((v >> 3) & 1) + 20 * ((v >> 2) & 1) + 10 * ((v >> 1) & 1) + 5 * (v & 1)
    return disp, change, (v >> 7) & 1


def state(dut):
    return int(dut.uio_out.value) & 0x7


async def press(dut, bit):
    dut.ui_in.value = 1 << bit
    await ClockCycles(dut.clk, 8)
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, 8)


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = FAST
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)


async def transaction(dut, product, notes, cancel=False):
    await reset(dut)
    assert dut.uio_oe.value == 0b00000111
    assert state(dut) == 0
    await press(dut, SELECT[product])
    assert outputs(dut)[2] == 1, "EN should be high after selecting a product"
    for n in notes:
        await press(dut, MONEY[n])
    if cancel:
        await press(dut, CANCEL)
    return outputs(dut)


@cocotb.test()
async def test_project(dut):
    dut._log.info("Start")
    clock = Clock(dut.clk, 100, unit="ns")  # 10 MHz
    cocotb.start_soon(clock.start())

    cases = [
        # product, notes,         cancel, expected dispense, expected change
        ("A", [5],              False, ["A"], 0),
        ("A", [50],             False, ["A"], 45),
        ("A", [20],             False, ["A"], 15),
        ("B", [5, 5],           False, ["B"], 0),
        ("B", [5, 20],          False, ["B"], 15),
        ("B", [50],             False, ["B"], 40),
        ("C", [10, 10],         False, ["C"], 0),
        ("C", [5, 5, 5, 5],     False, ["C"], 0),
        ("C", [5, 10, 10],      False, ["C"], 5),
        ("C", [50],             False, ["C"], 30),
        ("C", [10, 5, 50],      False, ["C"], 45),
        ("C", [10, 5],          True,  [],    15),
        ("B", [5],              True,  [],    5),
    ]
    for product, notes, cancel, exp_disp, exp_change in cases:
        disp, change, en = await transaction(dut, product, notes, cancel)
        dut._log.info(f"{product} {notes} cancel={cancel}: dispense={disp} change={change}")
        assert disp == exp_disp, f"{product} {notes}: dispense {disp}, expected {exp_disp}"
        assert change == exp_change, f"{product} {notes}: change {change}, expected {exp_change}"
        assert en == 0, "EN should be low after the transaction ends"
        assert state(dut) == 0

    # Money before selecting a product is ignored
    await reset(dut)
    await press(dut, M20)
    assert state(dut) == 0 and outputs(dut) == ([], 0, 0)

    # Partial payment keeps the balance in the state register
    await reset(dut)
    await press(dut, PC)
    await press(dut, M5)
    await press(dut, M10)
    assert state(dut) == 7  # C selected, 15K paid
    assert outputs(dut)[2] == 1

    # Held outputs clear after the hold time (300 ticks; 1 tick per clock in FAST mode)
    await reset(dut)
    await press(dut, PA)
    await press(dut, M5)
    assert outputs(dut)[0] == ["A"]
    await ClockCycles(dut.clk, 320)
    assert outputs(dut) == ([], 0, 0)


@cocotb.test(skip=os.environ.get("GATES") == "yes")
async def test_debounce(dut):
    """Normal mode (FAST=0): a glitch seen by only one tick is rejected, a long press is accepted.

    Skipped in the gate-level run because it needs ~800k clock cycles.
    """
    clock = Clock(dut.clk, 100, unit="ns")
    cocotb.start_soon(clock.start())
    await reset(dut)
    dut.uio_in.value = 0
    tick = 1 << 16

    # glitch around the first tick: sampled once only
    await ClockCycles(dut.clk, tick - 200)
    dut.ui_in.value = 1 << PA
    await ClockCycles(dut.clk, 400)
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, 4 * tick)
    assert state(dut) == 0, "glitch was accepted as a key press"

    # real press held for 4 ticks
    dut.ui_in.value = 1 << PA
    await ClockCycles(dut.clk, 4 * tick)
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, 4 * tick)
    assert state(dut) == 1, "long press was not accepted"
