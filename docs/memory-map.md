# Memory map: 512K base + 256K pack

The Explorer has **512K** on the motherboard (00000–7FFFF). The RAM Pac adds 256K,
for 768K total — more than the 640K conventional limit (00000–9FFFF), and A0000–BFFFF
is video. So the pack **cannot** be one contiguous 256K block above the base RAM.

The connector carries A0–A19 and AEN, so the card can see the whole 1 MB space and
decide for itself where to respond. The DRAM itself only needs 18 address bits; the
PAL (U5) must translate the CPU address into a pack address.

## Hypotheses for where the 256K goes

### A. 128K conventional + 128K upper memory (most likely)

| Pack half | CPU address | Use |
|---|---|---|
| 1st 128K | 80000–9FFFF | brings conventional memory to 640K |
| 2nd 128K | somewhere in C0000–EFFFF (e.g. C0000–DFFFF or D0000–EFFFF) | printer buffer / RAM disk / driver use |

With 128K-aligned windows the decode is small:

- 80000–9FFFF → A19=1, A18=0
- C0000–DFFFF → A19=1, A18=1, A17=0

The PAL would select the pack from A19/A18/A17 (+ AEN, /SMEMR, /SMEMW) and produce the
pack's "bank" address bit, plus RAS/CAS enables and '245 control. This fits a single
16L8 nicely.

The manual mentions using some memory for **printer caching**. That could be a TSR
using conventional memory, but it would also be a natural use for a 128K upper-memory
window that DOS can't otherwise use.

### B. Bank switched via I/O

/IOR and /IOW are on the connector. If U5 is a registered PAL (16R4/R6/R8) with pin 1
(CLK) driven by /IOW (or a decode of it), the pack might be a small EMS-style
bank-switched memory. Check U5 pin 1 first.

### C. Only 128K usable

128K mapped at 80000–9FFFF and the rest unused. Unlikely given the cost, but possible.

## Tests that decide between these

1. With and without the pack: what does the BIOS / `MEM` / `CHKDSK` report? (512K → 640K?)
2. With the pack installed, in `DEBUG`, try writing and reading back in each 64K
   segment from C000 to E000 (`E C000:0 55 AA`, then `D C000:0 L2`), avoiding any
   segment that holds ROM. Repeat without the pack. RAM that only appears with the
   pack installed shows where the second half is.
3. Netlist which address lines reach U5, and which of its outputs feed the DRAM
   address muxes.
4. Read the printer-caching section of the manual for any address/segment or driver
   name (a `.SYS` or TSR that takes a segment address would give it away).

## Implications for a larger pack

Even a 1M x 4 DRAM swap could only use free address space: 80000–9FFFF plus whatever
upper-memory blocks the Explorer leaves free. Anything beyond that would need bank
switching (EMS-style), which means new logic and a driver. A straight clone of the
256K pack should come first.
