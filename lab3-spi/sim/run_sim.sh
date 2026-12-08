#!/usr/bin/env sh
# Compiles and runs the self-checking testbench with Icarus Verilog and writes spi_master.vcd.
# Usage: sim/run_sim.sh [CLK_DIV]   (system clocks per half SCK period, 4 by default)
set -e
cd "$(dirname "$0")"
iverilog -g2005 -Wall -P"tb_spi_master.CLK_DIV=${1:-4}" -o tb_spi_master.vvp \
    ../tb/tb_spi_master.v ../rtl/spi_master.v ../rtl/spi_tx.v ../rtl/spi_rx.v
vvp -n tb_spi_master.vvp
