#!/bin/sh
# Open-flow fit of rampac_top: yosys (synth_lattice -family xo2) + nextpnr-machxo2.
# Usage: YOWASP=<venv with yowasp-yosys and yowasp-nextpnr-machxo2> sh hdl/rampac/fit.sh <work_dir>
# The open flow has no LCMXO2-2000HC database, so this fits the -1200HC in the same
# TQFP-100 package as a stand-in (the -2000HC has more of every resource). The real
# -2000HC build is a Diamond job. No pin constraints yet (--lpf-allow-unconstrained).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=${1:?work dir}
bin=${YOWASP:+$YOWASP/bin/}
mkdir -p "$work"; cd "$work"
"${bin}yowasp-yosys" -p "read_verilog $here/rampac_top.v; synth_lattice -family xo2 -top rampac_top -json rampac.json; tee -o stat.txt stat" > yosys.log 2>&1
"${bin}yowasp-nextpnr-machxo2" --device LCMXO2-1200HC-4TG100C --json rampac.json --textcfg rampac.cfg \
    --report report.json --freq 53.2 --lpf-allow-unconstrained > pnr.log 2>&1
grep -E '^\s+[0-9]+ +(LUT4|TRELLIS_FF|OSCH|CCU2D)' stat.txt
grep -E 'TRELLIS_(FF|IO|COMB):|DP8KC:' pnr.log
grep -E 'Max frequency' pnr.log | tail -1
