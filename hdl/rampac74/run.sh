#!/bin/sh
# Runs the 74HCT RAM Pac bench and its negative controls (Icarus Verilog).
# Usage: sh hdl/rampac74/run.sh [work_dir]   (exit 0 = every run as expected)
set -u
here=$(cd "$(dirname "$0")" && pwd)
work=${1:-${TMPDIR:-/tmp}/rampac74_bench}
mkdir -p "$work"
bad=0
run() {
    label=$1; want=$2; shift 2
    if ! iverilog -g2012 "$@" -o "$work/$label.vvp" "$here/ttl74.v" "$here/rampac74_board.v" "$here/tb_rampac74.v" 2>"$work/$label.err"; then
        echo "$label: COMPILE ERROR"; cat "$work/$label.err"; bad=$((bad+1)); return
    fi
    vvp -n "$work/$label.vvp" >"$work/$label.log" 2>&1
    got=$(grep -o 'RESULT [A-Z]*' "$work/$label.log" | tail -1 | cut -d' ' -f2)
    tests=$(grep -E '^T[0-9] (PASS|FAIL)' "$work/$label.log" | tr '\n' ' ')
    margins=$(grep -o 'margin at [0-9.]* MHz: [0-9.]* ns' "$work/$label.log" | sed 's/margin at //' | tr '\n' ' ')
    if [ "$got" = "$want" ]; then v="as expected"; else v="NOT AS EXPECTED"; bad=$((bad+1)); fi
    echo "$label: RESULT ${got:-none} (want $want) -> $v | $tests| margins: $margins"
}
run main          PASS
run mut_688_noaen FAIL -DMUT_688_NOAEN
run mut_157_alias FAIL -DMUT_157_ALIAS
run mut_conv_y5   FAIL -DMUT_CONV_Y5
run slow_sram     FAIL -DSLOW_SRAM
echo "runs not as expected: $bad"
[ "$bad" -eq 0 ]
