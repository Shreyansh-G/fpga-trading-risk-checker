"""cocotb test of trading_top against a Python model.

Run it with:  python testbench/cocotb/test_trading_top.py
Needs:        pip install cocotb   (and Icarus Verilog)
"""
import random
import sys
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge

MAX_QTY, MAX_PRICE, MAX_POS = 100, 1000, 250


class Model:
    def __init__(self):
        self.pos = 0

    def order(self, kill, sell, qty, price):
        new = self.pos - qty if sell else self.pos + qty
        if kill:
            return 1
        if qty == 0:
            return 2
        if qty > MAX_QTY:
            return 3
        if not 1 <= price <= MAX_PRICE:
            return 4
        if abs(new) > MAX_POS:
            return 5
        self.pos = new
        return 0


async def setup(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    for s in (dut.kill_switch, dut.order_valid, dut.order_sell, dut.order_qty, dut.order_price):
        s.value = 0
    dut.rst.value = 1
    for _ in range(2):
        await FallingEdge(dut.clk)
    dut.rst.value = 0


async def send(dut, model, kill, sell, qty, price):
    while not int(dut.order_ready.value):
        await FallingEdge(dut.clk)
    dut.kill_switch.value, dut.order_sell.value = kill, sell
    dut.order_qty.value, dut.order_price.value = qty, price
    dut.order_valid.value = 1
    await FallingEdge(dut.clk)
    dut.order_valid.value = 0
    await FallingEdge(dut.clk)          # the result shows exactly 2 cycles later
    want = model.order(kill, sell, qty, price)
    got = (int(dut.accepted.value), int(dut.rejected.value),
           int(dut.reason.value), dut.position.value.to_signed())
    assert got == (int(want == 0), int(want != 0), want, model.pos), \
        f"order {(kill, sell, qty, price)}: got {got}, want reason {want}, position {model.pos}"


@cocotb.test()
async def boundaries(dut):
    await setup(dut)
    m = Model()
    for q in (0, 1, 100, 101, 255):
        for p in (0, 1, 1000, 1001, 65535):
            for sell in (0, 1):
                await send(dut, m, 0, sell, q, p)


@cocotb.test()
async def random_orders(dut):
    await setup(dut)
    m, r = Model(), random.Random(1)
    for _ in range(3000):
        await send(dut, m, int(r.random() < 0.05), r.randint(0, 1),
                   r.randint(0, 115), r.randint(0, 1100))


if __name__ == "__main__":
    from cocotb_tools.runner import get_results, get_runner
    root = Path(__file__).resolve().parents[2]
    sim = get_runner("icarus")
    build = root / "simulation" / "cocotb_build"
    sim.build(sources=sorted((root / "rtl").glob("*.sv")), hdl_toplevel="trading_top",
              build_dir=build, always=True, timescale=("1ns", "1ps"))
    results = sim.test(hdl_toplevel="trading_top", test_module="test_trading_top", build_dir=build,
             test_dir=Path(__file__).parent, results_xml=str(build / "results.xml"))
    total, failed = get_results(results)
    print(f"cocotb: {total - failed} passed, {failed} failed")
    sys.exit(1 if failed or not total else 0)
