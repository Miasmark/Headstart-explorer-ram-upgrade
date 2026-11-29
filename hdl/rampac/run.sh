#!/bin/sh
# Runs the RAM Pac bench and its negative controls with Icarus Verilog.
# Usage: sh hdl/rampac/run.sh [work_dir]   (exit 0 = every run as expected)
set -u
here=$(cd "$(dirname "$0")" && pwd)
work=${1:-${TMPDIR:-/tmp}/rampac_bench}
mkdir -p "$work"
bad=0
run() {  # label, expected (PASS|FAIL), defines...
    label=$1; want=$2; shift 2
    if ! iverilog -g2012 -DSIM "$@" -o "$work/$label.vvp" "$here/rampac_top.v" "$here/tb_rampac.v" 2>"$work/$label.err"; then
        echo "$label: COMPILE ERROR"; cat "$work/$label.err"; bad=$((bad+1)); return
    fi
    vvp -n "$work/$label.vvp" >"$work/$label.log" 2>&1
    got=$(grep -o 'RESULT [A-Z]*' "$work/$label.log" | tail -1 | cut -d' ' -f2)
    tests=$(grep -E '^T[0-9] (PASS|FAIL)' "$work/$label.log" | tr '\n' ' ')
    if [ "$got" = "$want" ]; then verdict="as expected"; else verdict="NOT AS EXPECTED"; bad=$((bad+1)); fi
    echo "$label: RESULT ${got:-none} (want $want) -> $verdict | $tests"
}
run main         PASS
run mut_aen_mem  FAIL -DMUT_AEN_MEM
run mut_pb_noen  FAIL -DMUT_PB_NOEN
run mut_conv_wide FAIL -DMUT_CONV_WIDE
run frame_e      FAIL "-DTB_FRAME=4'hE"
echo "runs not as expected: $bad"
[ "$bad" -eq 0 ]
