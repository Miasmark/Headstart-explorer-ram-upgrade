# HeadStart Explorer RAM Pac — reverse engineering & clone

Goal: document and reproduce the **HeadStart Explorer 256K RAM Pac (model EX-938-RP)**,
the memory expansion cartridge for the HeadStart Explorer XT-class computer.

Original RAM Pacs are effectively unobtainable — it took years to find one, and the
original Explorer manual already had a handwritten note stating the expansion as "out of stock" while the
computers were still being sold. A faithful (or functionally equivalent) clone is the
only practical way to get more of them.

## Status

| Area | State |
|---|---|
| RAM Pac component identification | Done from photos — see [docs/ram-pac-board.md](docs/ram-pac-board.md) |
| Motherboard memory connector → ISA mapping | 42 of 50 pins identified; 8 unknown — see [docs/memory-connector.md](docs/memory-connector.md) |
| Hard drive connector | Strongly matches XTA — see [docs/hdd-connector-xta.md](docs/hdd-connector-xta.md) |
| Software side (system disks) | Analysed — see [docs/software-findings.md](docs/software-findings.md) |
| Memory map | Confirmed: 128K conventional + 128K paged — see [docs/memory-map.md](docs/memory-map.md) |
| What the PAL decodes / where the bank register lives | Open — next: probe unknown pins during `OUT 208h` |
| RAM Pac netlist (card side) | Not started |
| U5 PAL contents | Not read yet (label still on) |
| SRAM + EMS clone design | Draft — see [docs/sram-ems-design.md](docs/sram-ems-design.md) |
| Clone FPGA logic | Written and verified in simulation (bench all pass); open-flow fit 53 LUT4 — see [hdl/rampac/](hdl/rampac/) |
| Clone in 74HCT + SRAM (no EMS) | Netlist written and simulated, all tests pass, margins 309 ns / 90 ns at 4.77 / 10 MHz — see [docs/rampac74-design.md](docs/rampac74-design.md) |
| Other expansion ideas | Sized — see [docs/expansion-options.md](docs/expansion-options.md) |
| Motherboard ROMs | All three read: ROM disk (3 banks, MS-DOS 3.31 + GUI), window E0000–FFFFF via port 298h, BIOS analysed (memory sizing, VT table, ports) — see [docs/rom-findings.md](docs/rom-findings.md) — see [docs/rom-findings.md](docs/rom-findings.md) |
| Clone PCB | Not started — waiting on physical measurements |

Next measurements are listed in [docs/test-checklist.md](docs/test-checklist.md).

## Repository layout

```
README.md                  this file
docs/
  ram-pac-board.md         parts on the RAM Pac and what each probably does
  memory-connector.md      motherboard memory connector pinout (2 x 25)
  hdd-connector-xta.md     motherboard hard drive connector vs. XTA pinout
  memory-map.md            512K base + 256K pack: where the pack's RAM goes
  software-findings.md     what the Explorer system software expects of the pack
  sram-ems-design.md       draft design: SRAM + FPGA clone with LIM EMS (CPLD fallback)
  expansion-options.md     what each further idea would take (ROM, OPL2, RP2350, ISA slot)
  rom-findings.md          motherboard ROMs: ROMDOS, the banked ROM window, how they were read
  rom-replacement.md       repair options for the ROM sockets; ROM vs disk software versions
  rampac74-design.md       74HCT + SRAM clone: parts, netlist with pin numbers, timing
  scan-tools.md            survey of existing DOS hardware-scan tools (InfoPlus as base)
  test-checklist.md        continuity / probing / software tests still to do
hdl/rampac/                FPGA logic for the clone, bench and fit scripts
hdl/rampac74/              74HCT + SRAM clone: chip-level netlist and bench
tools/expscan/              EXPSCAN.COM: Explorer hardware scan (8086), with an emulator test
third_party/infoplus-1.58/ InfoPlus 1.58 (public domain) source and program, starting point for a scan tool
tools/romdisk/             builds ROM-disk / replacement ROM images from your own dumps (incl. "ROM D" with v1.12 programs)
data/
  Headstart_Explorer_memory_expansion.xlsx   original continuity map (motherboard side)
```

## Key facts so far

- Explorer base RAM: **512K**. The pack adds 256K → 768K total, which does not fit
  below the 640K conventional limit.
- The system software (`PBUFFER.SYS`, the GUI) uses **128K of the pack as 8 banks of
  16K, seen through a window at DC000–DFFFF, bank selected with `OUT 208h, 80h+bank`**.
  The GUI's "RAM Pac Installed" check is a write/read of `1234h` at `DC00:0000` after
  `OUT 208h,80h`. The other 128K is conventional memory at 80000–9FFFF, bringing the
  machine to 640K — so the pack's 256K = 128K conventional + 128K paged print buffer.
- The memory connector carries the full 8-bit XT bus subset a RAM card needs
  (A0–A19, D0–D7, AEN, /SMEMR, /SMEMW, /IOR, /IOW, /DACK0 refresh, RESET, CLK,
  IOCHRDY) plus 8 pins that do not go to ISA.
- The Explorer's GUI shows pictures of attached hardware, so some of those 8 pins are
  likely presence/ID lines standing in for the DIP switches other XT machines use.
- The HDD connector's data, IRQ5 and DRQ3 positions line up with the XTA (8-bit IDE)
  layout, plus 10 extra power/ground pins.
