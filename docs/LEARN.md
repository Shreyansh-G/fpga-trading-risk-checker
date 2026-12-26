# Learn it module by module

For each module: read the idea, open the file in `rtl/`, then close it and write your own in `exercises/`. The same tests check your version:

```
simulation\run.bat exercises order_validator
```

Move on only when your version passes and you can answer the questions out loud. Answers are at the end.

| Step | Module | New idea |
|---|---|---|
| 1 | `order_validator` | Combinational logic |
| 2 | `position_tracker` | Registers, clock edges, signed numbers |
| 3 | `risk_controller` | State machine |
| 4 | `trading_top` | Connecting modules |

## Four ideas you need first

**1. Hardware runs all at once.** In C++, lines run one after another. Here, every block describes a circuit, and all the circuits work at the same time.

**2. `logic` is just a signal.** It isn't automatically a register. What decides is how you drive it: from `always_comb` or `assign` it is a wire, and from `always_ff` it is a register.

**3. Combinational or sequential.** Combinational logic has no memory, so the output follows the input. Sequential logic remembers, and changes only at the rising clock edge.

**4. `=` or `<=`.**
- `=` (blocking) takes effect straight away. Use it in `always_comb`.
- `<=` (non-blocking) reads all the right-hand sides first, then updates everything together at the edge. Use it in `always_ff`.

Example: `a <= b; b <= a;` swaps the two. With `=`, both end up equal to the old `b`.

## Module 1: order_validator

**Idea.** Three comparisons. No clock, because the answer depends only on the inputs right now.

**Lines to understand**
- `parameter int MAX_QTY = 100` is a constant you can change when you use the module. It becomes part of the circuit.
- `input logic [QTY_W-1:0] qty` is 8 wires, numbered 7 down to 0. It is unsigned, 0 to 255.
- `qty_high = (qty > MAX_QTY)` builds a comparator. The result is one bit.

**Do**
1. Run the test on `rtl`, then write your own.
2. Change `>` to `>=` in the quantity check. Predict which test fails before you run it.
3. Add a minimum price parameter, and a test for it.

**Questions**
- Q1. What is a latch, and how could you create one here by accident?
- Q2. Why is there no clock in this module?

## Module 2: position_tracker

**Idea.** One register holds the position. In front of it, combinational logic is always working out what the position would be.

**Edge by edge**

| Before the edge | `update_en` | `projected` | After the edge |
|---|---|---|---|
| position 0, buy 100 | 1 | 100 | position 100 |
| position 100, buy 100 | 0 | 200 | position 100 |
| position 100, sell 150 | 1 | -50 | position -50 |

**Lines to understand**
- `logic signed [POS_W-1:0]` stores negative numbers in two's complement.
- `$signed({1'b0, qty})` puts a 0 in front of the quantity. Without it, 200 would be read as -56.
- `else if (update_en)` has no final `else`. In `always_ff` that is fine: the register keeps its value.

**Do**
1. Write your own and pass the test.
2. Remove the `1'b0`. Which tests fail, and why?
3. Draw the circuit on paper: register, adder, comparator, enable.

**Questions**
- Q3. If one operand is unsigned, how does SystemVerilog treat the whole expression?
- Q4. Why does `projected` have one more bit than `position`?

## Module 3: risk_controller

**Idea.** A state machine is a register for "where am I" and logic for "where next". It has three parts: next-state logic, the state register and the outputs.

**Lines to understand**
- `typedef enum logic [1:0] {IDLE, CHECK, DONE}` gives names to 0, 1 and 2.
- `next_state = state;` at the top is the default. It means "stay here", and it prevents a latch.
- The `if / else if` chain is a priority circuit. The first match wins.
- `update_en` is 1 only in CHECK, and only when the reason is 0. That is what makes the position change only for accepted orders.

**Do**
1. Draw the three states before you write any code.
2. Write your own and pass the test.
3. Move `price_bad` below `pos_bad`. Which test catches it?

**Questions**
- Q5. How many cycles from taking an order to its result? How often can it take one?
- Q6. What happens if the kill switch turns on while an order is in CHECK?

## Module 4: trading_top

**Idea.** Store the order, then connect the three modules. Creating a module inside another is placing a chip on a board, not calling a function.

**Lines to understand**
- `.qty(qty_q)` connects the module's port `qty` to the local signal `qty_q`.
- `#(.MAX_QTY(MAX_QTY))` passes a parameter down.
- valid and ready: the order moves only on an edge where both are 1.

**Do**
1. Write your own and pass all 2,021 checks. All four of your files in `exercises/` are used.
2. Open `simulation\trading_top.vcd` in GTKWave. Find one accepted and one rejected order, and explain every signal.
3. **Make it yours:** add a quantity times price limit with its own reason code and tests. Use this as your "what did you add" answer in interviews.

**Questions**
- Q7. Why store the order instead of using the inputs directly?
- Q8. How would you take one order every cycle, and what goes wrong with the position?

## Answers

- **A1.** A latch is unwanted memory. You get one if some path through `always_comb` doesn't assign an output.
- **A2.** It has nothing to remember.
- **A3.** As unsigned. Negative numbers then look like large positive ones.
- **A4.** So that adding or subtracting can't overflow.
- **A5.** 2 cycles to the result, and one order every 3 cycles.
- **A6.** That order is rejected with reason 1, because the switch is read in CHECK.
- **A7.** The sender can change its inputs right after the handshake.
- **A8.** Use a pipeline. The next order arrives before the last one has updated the position, so the new position has to be used in the same cycle or passed forward.

When you finish, update the README.
