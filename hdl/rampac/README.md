# hdl/rampac — RAM Pac clone glue logic

Target: LCMXO2-2000HC-4TG100C. Design: [docs/sram-ems-design.md](../../docs/sram-ems-design.md).

| File | What |
|---|---|
| `rampac_top.v` | the FPGA design: memory decode (80000–9FFFF, DC000 window, EMS frame), port 208h and EMS page registers, SRAM and '245 control |
| `tb_rampac.v` | bench: 8088-style bus master, LVC buffer and SRAM models, contention monitor, tests T1–T9 |
| `run.sh` | runs the bench and the negative controls (`sh hdl/rampac/run.sh [work_dir]`; exit 0 = all as expected) |
| `fit.sh` | open-flow fit (yosys + nextpnr-machxo2) on the -1200HC TQFP-100 stand-in |
| `runs.log` | latest results |

Needs Icarus Verilog 12 for the bench, and `yowasp-yosys` plus `yowasp-nextpnr-machxo2`
(pip) for the fit: `YOWASP=<venv> sh hdl/rampac/fit.sh <work_dir>`.

Parameters (`FRAME`, `EMSBASE`, `PBPORT`, `EMS_PAGES`) set the EMS frame (default C000;
E000 is the Explorer's ROM window), the EMS register base, the original pack's port and
the EMS pool size. The bench takes the frame from `-DTB_FRAME=4'hX`.
