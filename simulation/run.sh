#!/bin/sh
# Usage: simulation/run.sh [rtl|exercises] [module]
cd "$(dirname "$0")/.." || exit 1
SRC=${1:-rtl}
MODS=${2:-"order_validator position_tracker risk_controller trading_top"}
for M in $MODS; do
  echo "=== $M ($SRC)"
  if [ "$M" = trading_top ]; then FILES="$SRC/*.sv"; else FILES="$SRC/$M.sv"; fi
  iverilog -g2012 -o simulation/$M.vvp testbench/tb_$M.sv $FILES || exit 1
  vvp -n simulation/$M.vvp || { echo "STOPPED: $M failed"; exit 1; }
done
echo "ALL PASSED"
