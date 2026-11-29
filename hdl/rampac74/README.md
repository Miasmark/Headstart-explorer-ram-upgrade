# hdl/rampac74 — RAM Pac clone in 74HCT logic + SRAM

Chip-level netlist and bench. Design notes: [docs/rampac74-design.md](../../docs/rampac74-design.md).

| File | What |
|---|---|
| `ttl74.v` | models of 74HCT138/688/173/157/245/20/32/08 and the AS6C4008 SRAM, with estimated worst-case delays; the SRAM checks its own read and write timing |
| `rampac74_board.v` | the board: one instance per package, U1–U9 |
| `tb_rampac74.v` | bench: tests T1–T4, T6–T9, contention monitor, read-timing margin at 4.77 and 10 MHz |
| `run.sh` | main run plus four negative controls (`sh hdl/rampac74/run.sh [work_dir]`; exit 0 = all as expected) |
| `runs.log` | latest results |
