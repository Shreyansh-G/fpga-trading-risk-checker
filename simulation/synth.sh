#!/bin/sh
# Synthesis, gate-level test, and place-and-route for a Lattice iCE40 HX8K.
# Needs yosys, nextpnr-ice40 and iverilog (Linux or WSL). No board needed.
set -e
cd "$(dirname "$0")/.."
B=simulation/build; mkdir -p $B
yosys -q -p "read_verilog -sv rtl/*.sv; synth_ice40 -top trading_top -json $B/top.json; tee -o results/synthesis.txt stat; write_verilog -noattr $B/netlist.v"
CELLS=${CELLS:-/usr/share/yosys/ice40/cells_sim.v}
iverilog -g2012 -o $B/gate.vvp testbench/tb_trading_top.sv $B/netlist.v "$CELLS"
echo "Same testbench, run on the synthesised netlist:" > results/gate_level.txt
vvp -n $B/gate.vvp | grep -E "tests:|random|latency|trading_top:|FAIL" >> results/gate_level.txt
rm -f simulation/trading_top.vcd   # that file came from the netlist; run.sh makes the normal one
echo "nextpnr estimates for iCE40 HX8K, ct256, target 60 MHz. Not measured on a board." > results/timing.txt
for S in 1 2 3 4 5; do
  nextpnr-ice40 --hx8k --package ct256 --json $B/top.json --pcf-allow-unconstrained --freq 60 --seed $S --asc $B/top.asc > $B/pnr$S.log 2>&1
  echo "seed $S: $(grep 'Max frequency' $B/pnr$S.log | tail -1 | sed "s/.*glb_clk': //")" >> results/timing.txt
done
cat results/synthesis.txt results/gate_level.txt results/timing.txt
