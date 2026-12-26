# Trading Order Risk Checker in SystemVerilog

A pre-trade risk checker in hardware. It takes buy and sell orders through a valid/ready interface, checks each one against quantity, price, position and kill-switch rules, and returns an accept or reject decision with a reason code in **2 clock cycles**. The latency is the same for every order.

I'm an Electronics and Communication student, and I built this to connect digital design with the low-latency side of trading. Before an order reaches an exchange, trading firms check it against risk limits, because one mistyped quantity can be very expensive. Those checks sit in the path of every order, so they need to be fast and deterministic. That is why they are often put in FPGAs instead of software.

| | |
|---|---|
| **Latency** | 2 clock cycles, deterministic |
| **Throughput** | 1 order every 3 cycles |
| **Verification** | 58 module checks, 21 directed checks, 2,000 random orders against a reference model, 3,050 more in cocotb, and the same tests on the gate-level netlist |
| **Area** | 95 LUT4s, 41 flip-flops and 62 carry cells on a Lattice iCE40 HX8K |
| **Fmax** | 65.2 to 75.4 MHz over 5 place-and-route seeds (nextpnr estimate) |
| **Tools** | SystemVerilog, Icarus Verilog, cocotb, Yosys, nextpnr, GTKWave |

Built with AI-assisted development. Verified in simulation and synthesised for the iCE40, but not yet run on a physical board.

---

## Risk rules

| Priority | An order is rejected if | `reason` | Default limit (parameter) |
|---|---|---|---|
| 1 | The kill switch is on | 1 | |
| 2 | The quantity is zero | 2 | |
| 3 | The quantity is too high | 3 | 100 (`MAX_QTY`) |
| 4 | The price is zero or too high | 4 | 1000 (`MAX_PRICE`) |
| 5 | The net position would pass the limit | 5 | ±250 (`MAX_POS`) |

An accepted order has reason 0. All five conditions are evaluated in parallel, and a priority encoder reports the highest-priority failure.

The position check works on the **projected** position, meaning the position if this order were filled. If I hold 200 and try to buy 51, the projected position is 251, so the order is rejected and the position stays at 200. Buying 50 reaches exactly 250, which is allowed. Only accepted orders change the position.

---

## Architecture

![Block diagram of the four modules](docs/architecture.png)

The design is split into a **datapath**, which computes facts about the order, and a **controller**, which makes the decision and sequences everything.

| Module | Logic type | Responsibility |
|---|---|---|
| [`order_validator`](rtl/order_validator.sv) | Combinational | Three comparators: quantity zero, quantity high, price out of range |
| [`position_tracker`](rtl/position_tracker.sv) | Register and combinational | Holds the signed position, computes the projected position and checks it against ±`MAX_POS` |
| [`risk_controller`](rtl/risk_controller.sv) | FSM | Accepts the order, encodes the reason by priority, generates the update enable, presents the result |
| [`trading_top`](rtl/trading_top.sv) | Registers and wiring | Captures the order on the handshake and connects the three modules |

### Interface

| Signal | Dir | Width | Meaning |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, and synchronous active-high reset |
| `order_valid` / `order_ready` | in / out | 1 | The order is transferred on a rising edge where both are 1 |
| `order_sell` | in | 1 | 0 buy, 1 sell |
| `order_qty` | in | 8 | Unsigned quantity |
| `order_price` | in | 16 | Unsigned price |
| `kill_switch` | in | 1 | Sampled in `CHECK`; rejects the order when 1 |
| `accepted` / `rejected` | out | 1 | Exactly one is high for one cycle per order |
| `reason` | out | 3 | Valid while `accepted` or `rejected` is high |
| `position` | out | 10 | Signed net position, two's complement |

### Control flow

![State machine: IDLE, CHECK, DONE](docs/fsm.png)

| Cycle | State | At the rising edge that ends this cycle |
|---|---|---|
| 0 | `IDLE` | `order_ready` is high. If `order_valid` is high, the order is captured into `sell_q`, `qty_q` and `price_q` |
| 1 | `CHECK` | The registered order drives the comparators and the adder. The reason is registered, and if it is 0 the position register loads the projected value |
| 2 | `DONE` | `accepted` or `rejected` is shown with the reason, then the FSM returns to `IDLE` |

The core of the control logic is one line:

```systemverilog
assign update_en = (state == CHECK) && (reason_next == R_NONE);
```

The position register is enabled only in `CHECK` and only when no rule fails, so a rejected order cannot change the position. The FSM uses a default `next_state = state` assignment and a `default` branch, so there are no inferred latches and illegal states recover to `IDLE`.

---

## Waveform

![Waveform of five orders](results/waveform.png)

The first order (buy 60 at 500) is transferred when `order_valid` and `order_ready` are both high. The state moves `IDLE` → `CHECK` → `DONE`, `accepted` pulses, and the position goes from 0 to 60. The third order has a quantity of 101: `rejected` pulses with reason 3 and the position stays at 40. The orders with prices of 1001 and 0 are both rejected with reason 4.

Immediately after each handshake, the testbench drives the inputs to garbage values (255 and 65535). If the design read the live inputs instead of its captured copy, every following check would fail.

---

## Design decisions and trade-offs

**Registering the order at the handshake.** The sender may change its inputs on the cycle after the transfer. Capturing the order into `sell_q`, `qty_q` and `price_q` decouples the checks from the input bus, so the same values feed every check and the result stays consistent with the order that was accepted.

**Mixing signed and unsigned arithmetic.** The quantity is unsigned (0 to 255), but the position is signed. In SystemVerilog, an expression with any unsigned operand is evaluated as unsigned. Applying `$signed()` directly to an 8-bit quantity would turn 200 into −56, so a sell of 200 would increase the position. Zero-extending first makes the quantity a positive 9-bit signed value:

```systemverilog
qty_signed = $signed({1'b0, qty});
```

**Guarding against overflow.** `position` is 10 bits (−512 to +511), and the projected position is computed at 11 bits. The sum of any 10-bit position and any 8-bit quantity therefore fits, so the limit compare cannot be fooled by wrap-around. Within the ±250 limit, 10 bits would be enough: the most extreme case, a sell of 255 at a position of −250, gives −505. The extra bit keeps the compare safe if the limit is raised.

**Inclusive limits.** The checks use `>`, so a quantity of exactly 100 or a position of exactly ±250 is accepted. Using `>=` would reject valid orders at the limit. The tests cover the values at the limit and one past it for quantity, price and both sides of the position.

**Fixed priority for the reason code.** Several rules can fail at once. An `if / else if` chain synthesises to a priority encoder and gives one deterministic reason per order. The kill switch has the highest priority because it is an emergency stop.

**Sequential orders instead of a pipeline.** Each order needs the position left by the previous accepted order. Completing one order before taking the next removes this read-after-write hazard completely, at the cost of throughput: one order every 3 cycles.

**Why the `capture` enable is not needed for correctness.** If the order registers loaded on every cycle, `CHECK` would still see the correct order, because new values only arrive at the edge that ends `CHECK`. The enable keeps the stored order stable during `DONE` and avoids unnecessary switching. Removing it was one of the planted bugs, and no test changed result, which this explains.

---

## Verification

**Unit tests.** Each module has a self-checking SystemVerilog testbench: 12 checks for `order_validator`, 13 for `position_tracker` and 33 for `risk_controller`. They cover every reason code, priority when several rules fail, the boundary on each limit, signed wrap-around, and reset.

**Directed system tests.** 21 hand-written cases for `trading_top` cover accepted buys and sells, every rejection reason, each limit and the value just past it, the kill switch on and off again, the position crossing zero, consecutive orders, and a reset during an order.

**Constrained-random tests against a reference model.** The top-level testbench contains a behavioural model of the rules. It sends 2,000 random orders with quantities from 0 to 115, prices from 0 to 1100 and the kill switch on about 5% of the time. For every order, `accepted`, `rejected`, `reason` and `position` must all match the model. The ranges are chosen so that every reason code appears:

| Result | Count |
|---|---|
| Accepted | 1,348 |
| Kill switch | 103 |
| Quantity zero | 14 |
| Quantity high | 245 |
| Price | 151 |
| Position | 158 |

The testbench also measures latency on every order (minimum and maximum 2 cycles) and has a watchdog that fails the run if the design stops responding.

**A second testbench in Python.** A cocotb test drives the same design from a Python reference model: one boundary test and one random test, 3,050 orders in total.

**Gate-level simulation.** The design is synthesised with Yosys to iCE40 primitives, and the same 2,021-check top-level testbench is run on the netlist. All checks pass, which confirms that synthesis preserved the behaviour.

**Mutation testing.** To measure test quality, 14 bugs were planted in the RTL one at a time. The tests caught 13 of them. Of these, the signed-quantity bug is caught by the `position_tracker` unit test but hidden at the top level, because the quantity limit of 100 keeps the quantity below 128. The remaining mutation, removing `capture`, is functionally equivalent, as explained above.

---

## Implementation results

Target: Lattice iCE40 HX8K (ct256), synthesised with Yosys `synth_ice40` and placed and routed with nextpnr at a 60 MHz constraint.

| Resource | Used |
|---|---|
| LUT4 | 95 |
| Flip-flops | 41 |
| Carry cells | 62 |

The carry cells come from the 11-bit adder and the magnitude comparators. Most of the flip-flops hold the captured order (25 bits), the position (10), the reason (3) and the FSM state (3, because Yosys re-encodes the three states as one-hot).

| Seed | Fmax |
|---|---|
| 1 | 68.93 MHz |
| 2 | 67.88 MHz |
| 3 | 75.09 MHz |
| 4 | 65.16 MHz |
| 5 | 75.44 MHz |

All seeds meet the 60 MHz constraint. At the lowest estimate of 65 MHz, the 2-cycle latency is about 31 ns, and the throughput is about 21 million orders per second. These are tool estimates for the circuit alone, not measurements on a board, and they exclude any network or host interface.

Full logs are in [`results/`](results).

---

## What I learned

**Fixed latency is a design property.** A software risk check can take a different time on every call, depending on caches and branches. Here, every order takes exactly 2 cycles because the control path has no data-dependent loops or waits. The testbench measures this, and it is the main reason firms put these checks in hardware.

**The bottleneck is the dependency, not the logic.** The five checks are independent and already evaluated in parallel, so making them "more parallel" gains nothing. Throughput is limited by the dependency on the position: order N+1 cannot be checked until order N has decided whether to update it. To accept one order per cycle, I would pipeline the design and forward the projected position of the order in `CHECK` to the order behind it. If two "buy 50" orders arrive back to back at a position of 200, the second must see 250 and be rejected. Without forwarding, both would see 200 and both would be accepted.

**Arithmetic width and signedness are real sources of bugs.** One missing zero bit turns a sell into a buy for quantities of 128 and above. It also shows that a top-level test can hide a bug that a unit test exposes, so testing each module alone matters.

**Boundaries need their own tests.** Changing `>` to `>=` in the quantity check only matters at exactly 100. The random orders happen to reach that value, but directed tests hit each limit, and the value just past it, every time.

**A passing test suite doesn't prove the tests are good.** Mutation testing checks the tests themselves. A mutation that survives is either a gap in the tests or, like `capture`, logic that does not affect behaviour, and each one has to be explained.

**Synthesis has to be verified too.** Running the RTL testbench on the gate-level netlist checks that the circuit Yosys produced still behaves like the RTL. The synthesis report also confirms that the design maps to flip-flops only, with no latches.

---

## Running it

**Windows**, with [Icarus Verilog](https://bleyer.org/icarus/) installed and on the PATH:

```
simulation\run.bat                       all modules
simulation\run.bat rtl risk_controller   one module
gtkwave simulation\trading_top.vcd       view the waveform
```

**Linux or WSL** (synthesis also needs Yosys and nextpnr-ice40):

```
sh simulation/run.sh      simulation
sh simulation/synth.sh    synthesis, gate-level simulation and timing
```

**cocotb:**

```
pip install cocotb
python testbench/cocotb/test_trading_top.py
```

| Folder | Contents |
|---|---|
| [`rtl/`](rtl) | The design |
| [`testbench/`](testbench) | Self-checking SystemVerilog and cocotb tests |
| [`simulation/`](simulation) | Scripts for simulation, synthesis and timing |
| [`results/`](results) | Logs and the waveform |
| [`docs/`](docs) | [Design notes](docs/DESIGN.md) and a [module-by-module guide](docs/LEARN.md) |
| [`exercises/`](exercises) | A second copy of the modules from working through the guide |

---

## Limitations and next steps

This is a single-symbol, single-account model. It counts only accepted orders, while a production system also tracks fills, cancels and open orders. It has no network interface.

Next, I plan to add:

1. **A notional limit**: reject orders where quantity × price exceeds a limit. The multiplier will lengthen the critical path, so it may need its own pipeline stage.
2. **Runtime-configurable limits** in registers, writable through a simple bus instead of fixed parameters.
3. **A pipelined version** that accepts one order per cycle, with position forwarding to resolve the dependency between consecutive orders.
4. **Board bring-up** on an iCE40 development board, to measure the real latency.
