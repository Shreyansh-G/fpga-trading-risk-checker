# Design reference

## Modules

| Module | Kind | Job |
|---|---|---|
| `order_validator` | Combinational | Flags a bad quantity or price |
| `position_tracker` | Register and combinational | Holds the position, checks the projected position |
| `risk_controller` | State machine | Takes an order, picks the reason, times the result |
| `trading_top` | Registers and wiring | Stores the order and connects the rest |

The first two are the datapath. `risk_controller` is the control logic.

## Signals of `trading_top`

| Signal | Direction | Width | Meaning |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, and synchronous active-high reset |
| `kill_switch` | in | 1 | Read in the CHECK state. 1 rejects the order |
| `order_valid`, `order_ready` | in, out | 1 | The order is taken on a rising edge where both are 1 |
| `order_sell` | in | 1 | 0 buy, 1 sell |
| `order_qty` | in | 8 | Unsigned |
| `order_price` | in | 16 | Unsigned |
| `accepted`, `rejected` | out | 1 | One of them is 1 for one cycle |
| `reason` | out | 3 | See the README. Read it while `accepted` or `rejected` is 1 |
| `position` | out | 10 | Signed net position |

## State machine

![State machine](fsm.png)

| Cycle | State | What happens at the rising edge that ends it |
|---|---|---|
| 0 | IDLE | The order goes into registers |
| 1 | CHECK | The reason is stored. If accepted, the position updates |
| 2 | DONE | Nothing is stored. The result is visible during this cycle |

## Design choices

- **Why a state machine?** One order is finished before the next is taken, so each order always sees the correct position. The cost is one order every 3 cycles.
- **Why is `projected` 11 bits?** `position` is 10 bits signed (-512 to 511). Adding a quantity up to 255 to the limit of 250 fits, but the extra bit makes overflow impossible for any 10-bit position.
- **Why a priority order?** Several checks can fail together. Fixed priority gives one clear reason.
- **Is `capture` needed?** Not for correctness here. If the registers loaded every cycle, CHECK would still read the right order, because new values only arrive at the edge that ends CHECK. The enable avoids needless switching and keeps the stored order stable in DONE.

## Verification

The testbench has a small software model that works out the expected answer for every order. As a check on the tests themselves, 14 bugs were planted, one at a time:

- 12 were caught by the full-design test.
- One (reading quantity as signed) is caught by the `position_tracker` test. In the full design the quantity limit hides it.
- One (removing `capture`) doesn't change any result, as explained above.

## Limits of this design

- Simulation, synthesis and timing estimates only. No board.
- One trading symbol and one account.
- Limits are fixed when the design is built, not changed while it runs.
- Only accepted orders are counted. Real systems also track fills, cancels and open orders.
- No network or PCIe interface.

## What could come next

1. A quantity times price (notional) limit.
2. Limits held in registers that can be written while running.
3. A pipeline that takes one order every cycle. The hard part is that each order needs the position left by the one just before it.
