# HeadStart Explorer RAM Pac — reverse engineering & clone

Goal: document and reproduce the **HeadStart Explorer 256K RAM Pac (model EX-938-RP)**,
the memory expansion cartridge for the HeadStart Explorer XT-class computer.

Original RAM Pacs are effectively unobtainable — it took years to find one, and the
original Explorer manual already noted the expansion as "out of stock" while the
computers were still being sold. A faithful (or functionally equivalent) clone is the
only practical way to get more of them.

## Status

| Area | State |
|---|---|
| RAM Pac component identification | Done from photos — see [docs/ram-pac-board.md](docs/ram-pac-board.md) |
| Motherboard memory connector → ISA mapping | 42 of 50 pins identified; 8 unknown — see [docs/memory-connector.md](docs/memory-connector.md) |
| Hard drive connector | Strongly matches XTA — see [docs/hdd-connector-xta.md](docs/hdd-connector-xta.md) |
| Memory map / what the PAL decodes | Hypotheses only — see [docs/memory-map.md](docs/memory-map.md) |
| RAM Pac netlist (card side) | Not started |
| U5 PAL contents | Not read yet (label still on) |
| Clone PCB | Not started |

Next measurements are listed in [docs/test-checklist.md](docs/test-checklist.md).

## Repository layout

```
README.md                  this file
docs/
  ram-pac-board.md         parts on the RAM Pac and what each probably does
  memory-connector.md      motherboard memory connector pinout (2 x 25)
  hdd-connector-xta.md     motherboard hard drive connector vs. XTA pinout
  memory-map.md            512K base + 256K pack: where the pack's RAM can go
  test-checklist.md        continuity / probing / software tests still to do
data/
  Headstart_Explorer_memory_expansion.xlsx   original continuity map (motherboard side)
```

## Key facts so far

- Explorer base RAM: **512K**. The pack adds 256K → 768K total, which does not fit
  below the 640K conventional limit. Part of the pack must be mapped elsewhere
  (or banked), which is the most likely reason the card uses a PAL.
- The memory connector carries the full 8-bit XT bus subset a RAM card needs
  (A0–A19, D0–D7, AEN, /SMEMR, /SMEMW, /IOR, /IOW, /DACK0 refresh, RESET, CLK,
  IOCHRDY) plus 8 pins that do not go to ISA.
- The Explorer's GUI shows pictures of attached hardware, so some of those 8 pins are
  likely presence/ID lines standing in for the DIP switches other XT machines use.
- The HDD connector's data, IRQ5 and DRQ3 positions line up with the XTA (8-bit IDE)
  layout, plus 10 extra power/ground pins.
