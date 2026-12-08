#!/usr/bin/env sh
# Synthesis, placement and routing of spi_master for iCE40 HX8K (ct256) with the OSS CAD Suite.
# Prints the cell report of Yosys, the device utilisation and the post-route Fmax from nextpnr.
set -e
cd "$(dirname "$0")"
yosys -q -l yosys.log synth.ys
nextpnr-ice40 --hx8k --package ct256 --json spi_master.json --pcf-allow-unconstrained \
    --freq 100 --report nextpnr_report.json --log nextpnr.log --quiet
cat spi_master_stat.txt
echo "nextpnr-ice40, device utilisation:"
grep -E "ICESTORM_LC:|ICESTORM_RAM:|SB_IO:|SB_GB:" nextpnr.log
echo "nextpnr-ice40, timing after routing:"
grep "Max frequency" nextpnr.log | tail -n 1
