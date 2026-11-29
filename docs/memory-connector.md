# Motherboard memory connector (2 x 25)

Mapped by continuity from the motherboard's ISA slot. Source data:
[`data/Headstart_Explorer_memory_expansion.xlsx`](../data/Headstart_Explorer_memory_expansion.xlsx).
Row B entries in the spreadsheet that are plain numbers are ISA B-side pins
(e.g. `11` = ISA B11); `31A` etc. are ISA A-side pins.

| Pos | Row A | ISA pin | Row B | ISA pin |
|---|---|---|---|---|
| 1 | D7 | A2 | GND | — |
| 2 | D6 | A3 | +5V | — |
| 3 | D5 | A4 | RESET DRV | B2 |
| 4 | D4 | A5 | /SMEMW | B11 |
| 5 | D3 | A6 | /SMEMR | B12 |
| 6 | D2 | A7 | /IOW | B13 |
| 7 | D1 | A8 | /IOR | B14 |
| 8 | D0 | A9 | /DACK0 (refresh) | B19 |
| 9 | IOCHRDY | A10 | CLK | B20 |
| 10 | AEN | A11 | **unknown** | — |
| 11 | A19 | A12 | **unknown** | — |
| 12 | A18 | A13 | **unknown** | — |
| 13 | A17 | A14 | GND | — |
| 14 | A16 | A15 | **unknown** | — |
| 15 | A15 | A16 | **unknown** | — |
| 16 | A14 | A17 | **unknown** | — |
| 17 | A13 | A18 | **unknown** | — |
| 18 | A12 | A19 | **unknown** | — |
| 19 | A11 | A20 | A0 | A31 |
| 20 | A10 | A21 | A1 | A30 |
| 21 | A9 | A22 | A2 | A29 |
| 22 | A8 | A23 | A3 | A28 |
| 23 | A7 | A24 | A4 | A27 |
| 24 | A6 | A25 | +5V | — |
| 25 | A5 | A26 | GND | — |

Row A is ISA A2–A26 in order.

## Unknown pins (B10, B11, B12, B14–B18)

**Traced so far (RAM Pac side):**

| Pin | Card connection | Meaning |
|---|---|---|
| B10 | U7 (second 74LS158) pin 13 = input **4B** of multiplexer 4 [owner, 2026-11-29] | an address bit from the motherboard into the DRAM row/column multiplexing: most likely a bank bit for the DC000 window, which points to the motherboard holding the port 208h register |
| B11 | U4 (74LS240) pin 4 = input **1A2**; inverted output on pin 16 (1Y2) -> **RP3 pin 3**, out on RP3 pin 4 (33 Ω, pair 3–4) -> **pin 17 of U1 and U2** [owner, 2026-11-29] | **/CAS of both DRAMs** (KM44C256 pin 17 = /CAS, to confirm in the datasheet): the motherboard drives the pack's column strobe |
| B12 | not connected on the RAM Pac [owner, 2026-11-29] | unused by the pack; the clone leaves it open |
| B14 | not connected on the RAM Pac [owner, 2026-11-29] | unused by the pack; the clone leaves it open |
| B15 | U5 (the PAL) pin 13 [owner, 2026-11-29] | a PAL I/O pin: an input from the motherboard (16L8/16R4/GAL) or an output to it (combinational, or registered on a 16R6/16R8). Direction to settle: with the pack out, does the motherboard drive B15? |
| B16 | U4 (74LS240) pin 2 = input **1A1**; inverted output on pin 18 (1Y1) -> 33 Ω -> **pin 4 of U1 and U2** [owner, 2026-11-29] | **/RAS of both DRAMs**: the motherboard drives the pack's row strobe |
| B17 | U4 (74LS240) pin 15 = input **2A3**; inverted output on pin 5 (2Y3) -> **U9 (74LS74) pin 3 = CLK1** [owner, 2026-11-29] | a motherboard timing edge clocking the pack's first flip-flop; what it samples (D1, pin 2) and where Q1/Q̄1 (pins 5/6) go is still to trace |
| B18 | U7 (74LS158) pin 1 = **SELECT** of all four of U7's multiplexers [owner, 2026-11-29] | the motherboard switches U7 between its A and B inputs |

74LS240 pins: group 1 enable /1G = 1, inputs 2/4/6/8 -> outputs 18/16/14/12; group 2 enable
/2G = 19, inputs 11/13/15/17 -> outputs 9/7/5/3; GND 10, VCC 20.

**All eight unknown pins are now traced on the card side.**

Working interpretation [estimate], revised after the B11 -> /CAS trace: the motherboard's
memory controller (most likely the Acer M1101 chipset) generates the pack's **DRAM
timing**. B11 is the pack's /CAS and B16 its /RAS (both inverted on the card by U4,
confirmed by tracing to DRAM pins 17 and 4). B17, the third U4 input, clocks the pack's 74LS74 (U9 pin 3): a timing edge from the
motherboard. B18, on U7's SELECT, is likely the
controller's row/column switch. The pack would then be an extension of the motherboard's
DRAM array (muxes, buffers, two DRAMs), refreshed by the chipset, with the port 208h
register and the window decode on the motherboard. An alternative reading of U7 (a bank
*substitution* multiplexer whose B inputs come from the connector) is still open until
U7's A and B inputs are traced.

Clone impact: none for the SRAM clone, which decodes everything from the bus and has no
DRAM timing to follow: B10, B11, B16, B17 and B18 stay unconnected. **B15** must still be
settled: if it is an output the motherboard expects from the pack, the clone must drive it.
A faithful DRAM copy would have to pass these strobes through as the original does.

U9 pin 2 (D1) and U4 input 2A1 (pin 11) are **A3** from the edge connector (row B pos 22)
[owner, 2026-11-29]: flip-flop 1 latches A3 on B17's edge. Still to trace: U4 pin 9 (2Y1,
inverted A3), U4's other inputs (pins 6, 8, 13, 17), U9 pins 5/6 (Q1, /Q1),
1/4 (/CLR1, /PRE1); 74LS74 pins: 1 /CLR1,
2 D1, 3 CLK1, 4 /PRE1, 5 Q1, 6 /Q1, 7 GND, 8 /Q2, 9 Q2, 10 /PRE2, 11 CLK2, 12 D2, 13 /CLR2,
14 VCC; U7's A and B inputs carry low/high CPU address bits (row/column pairs).

74LS158 pins: 1 = SELECT, 2/3 -> 4 (1A/1B -> 1Y), 5/6 -> 7, 11/10 -> 9, 14/13 -> 12,
15 = /G, 8 = GND, 16 = VCC.

Next to trace: U4 outputs 16, 18 and 5 (to U7's B inputs 3, 6, 10, or to the PAL?); U7's A
inputs 2, 5, 11, 14 (A14–A16, A17?) and outputs 4, 7, 9, 12 (into U6/U8 or straight to the
DRAMs?); U4 pins 1 and 19; U4 pins 1 and 19; U7 pins 14 (4A, the paired input), 12 (4Y, to which DRAM
pin), 1 (select) and 15 (enable); the remaining unknown pins on the card side; and on the motherboard, where
B10 comes from (74LS173 output?) and whether it follows `O 208 80/81` in DEBUG.

The known pins already include everything a RAM card needs. The 8 unknown pins are
therefore most likely **motherboard-generated** signals, not bus signals. Hypotheses,
roughly in order of likelihood:

0. **Bank-select bits / window select (new, strongest lead).** The software banks the
   pack's upper 128K through a 16K window at DC000h using `OUT 208h, 80h+bank`
   (see [software-findings.md](software-findings.md)). If the motherboard decodes port
   208h and the DC000–DFFFF window, the pack needs 3 bank bits plus one or two selects
   from the motherboard — that would account for most of the unknown pins. Note that the
   GUI's "RAM Pac Installed" test is a memory write/read at DC000h, so no presence pin
   is *required* for the GUI.
1. **Presence / ID lines.** The card grounds (or strap-codes) one or more pins so the
   BIOS/GUI knows the pack is installed. The Explorer GUI depicts attached hardware, so
   these likely replace the memory-size / equipment DIP switches that other XT machines
   read through the 8255 PPI (ports 60h/62h). Expect pull-ups on the motherboard side.
2. **Decode / control from motherboard logic** — e.g. a select for the pack's window,
   a line that disables onboard RAM or parity checking for that range, or a printer-
   buffer window select.
3. **Reserved for other modules.** /IOR and /IOW on a pure RAM connector hint that the
   connector may be generic.

## Notes

- /IOR, /IOW and IOCHRDY: check whether the RAM Pac uses them at all. If /IOW reaches
  U5 pin 1, the pack may be bank-switched (see [memory-map.md](memory-map.md)).
- /DACK0 is the XT refresh indicator; the pack almost certainly uses it for DRAM refresh.

See [test-checklist.md](test-checklist.md) for how to identify the unknown pins.
