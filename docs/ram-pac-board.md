# RAM Pac board (EX-938-RP, PCB rev. A)

Identified from photographs of both sides. PCB part number is printed on the solder
side near the edge connector (partly legible: `P/N 9916504200`-ish — needs confirming).

## Components

| Ref | Part | Probable function |
|---|---|---|
| U1, U2 | Samsung KM44C256AP-10 | 256K x 4 DRAM, 100 ns, 20-pin DIP. Two chips = 256K x 8 = 256 KB. 9 multiplexed address pins (18 address bits). |
| U3 | GoldStar GD74LS245 | 8-bit bidirectional data buffer between the card and D0–D7. |
| U4 | GoldStar GD74LS240 | Inverting octal buffer for the motherboard's extra signals: B16 -> 1A1 (out pin 18 -> 33 Ω -> DRAM pin 4 = /RAS), B11 -> 1A2 (out pin 16 -> RP3 3–4 -> DRAM pin 17 = /CAS), B17 -> 2A3 (out pin 5 -> U9 pin 3, CLK1) [owner, 2026-11-29]. |
| U5 | 20-pin DIP under a "RAM PACK" label | Almost certainly a PAL (16L8 / 16R4 / 16R6 / 16R8) or GAL16V8. Likely: address decode, RAS/CAS generation, '245 enable/direction, possibly address remapping (see [memory-map.md](memory-map.md)). |
| U6, U7, U8 | GoldStar GD74LS158 | Quad 2:1 multiplexers (inverting). Switch row/column halves of the address onto the DRAM address pins. 3 x 4 = 12 channels; 256K x 4 DRAM needs only 9. |
| U9 | GoldStar GD74LS74A | Dual D flip-flop. Not the RAS/CAS chain: /RAS and /CAS come from the motherboard (B16, B11). Flip-flop 1 is clocked by B17 (inverted, via U4 pin 5); its D input (pin 2) is **A3** from the edge connector (row B pos 22 = ISA A28), the same net as U4 input 2A1 (pin 11) [owner, 2026-11-29]. So flip-flop 1 latches A3 on the motherboard's B17 edge; **Q1 (pin 5) goes to U5 pin 11** [owner, 2026-11-29]. Q̄1 (pin 6) is unused [owner, 2026-11-29]. U4 pin 9 (inverted A3) and flip-flop 2 still to trace. |
| RP1, RP2, RP3 | DRA330J8 (all three) | 33 Ω, 5 %, 8-pin SIP resistor networks, **isolated**: 4 resistors on pins 1–2, 3–4, 5–6, 7–8 (measured on RP3; megohms between pairs) [owner, 2026-11-29] — series damping on DRAM lines. RP3 carries U4 pin 16 (B11, inverted) [owner, 2026-11-29]. |
| C1–C9 | ceramic | Supply decoupling, one per IC. |
| P1 | card edge | 2 x 25 contacts. Silkscreen marks pin 1 and 25 on the component side. |

Date codes: logic 8930 / 8935, DRAM "943" → built around late 1989.

## Physical (owner's measurements, 2026-11-29)

- PCB about **103 x 54 mm**, with a **30 x 25 mm** piece cut out, not counting the edge
  fingers. Usable area about 4,800 mm².
- Edge fingers: 25 per side at the **ISA pitch (2.54 mm)**, although there are fewer
  contacts than ISA.
- Shell: **15 mm** deep at its thickest point; the PCB sits about **5 mm** in. So roughly
  10 mm above the component side and 5 mm below the board, minus the shell walls
  [estimate: about 8 mm and 3 mm usable]. The shell tapers, so tall parts go where it is
  deepest.
- The cavity in the Explorer extends **8 cm past the back** of the pack, getting lower
  further back: room for a longer board in a new shell, for flat parts only.
- From the shell photos: three screws match the board's three holes (two along the narrow
  strip next to the fingers, one in the main body by the cut-out); the cut-out is the
  corner diagonally opposite the fingers' start, with an angled shell edge; the shell is
  **stepped** — the strip next to the fingers is thinner, the main body taller — so tall
  parts belong in the main body; the board is clamped between the two shell halves at the
  parting line, so its edges must stay clear.
- Best way to get the outline: a flatbed scan of the bare board (both sides, 300–600 dpi,
  ruler on the glass), scale checked against the 2.54 mm finger pitch.
- **Draft outline from a photo** (solder side, 2026-11-29): [img/pcb-outline-draft.svg](img/pcb-outline-draft.svg).
  Scale from the finger pitch (61.4 mm measured over 24 pitches vs 60.96 mm: <1 % along
  the fingers); across the board the photo is foreshortened (height 49.5 vs the owner's
  about 54 mm). Coordinates in mm, origin bottom-left, y up, as photographed:

  Heights below are scaled to the owner's 54 mm full height (x1.09); the owner measured
  the cut-out as **15 mm tall at its tallest point** [owner, 2026-11-29] (draft: 13.7).

  | Point | x, y |
  |---|---|
  | bottom-left corner | 0, 0.0 |
  | left edge top (cut-out starts) | 1.6, 40.3 |
  | cut-out inner corner | 23.5, 41.9 |
  | top of the diagonal | 30.0, 54.0 |
  | top edge, before a small step | 85.3, 53.2 |
  | small step down | 85.9, 49.3 |
  | step end | 98.2, 49.0 |
  | top-right corner | 99.2, 48.1 |
  | bottom-right corner | 99.8, 0.0 |
  | holes (rim about 4.6 mm, may include the shell boss) | (6.1, 5.2), (34.2, 46.7), (93.1, 4.0) |
  | fingers: 25 at 2.54 mm, first / last centre | x = 27.1 / 88.1 |

  On the component side the outline is mirrored.
- Still needed for a PCB outline (calipers): which corner the cut-out is in (measured from the finger
  edge), the three mounting holes (positions, diameters), finger offset and length, board
  thickness, and where the shell is deepest.

## Observations relevant to upgrading / cloning

- **Inversions:** '240 (inverting) feeding '158 (inverting) may cancel out. For DRAM the
  address polarity does not matter as long as it is consistent, but it does matter for
  refresh coverage (see below) and for any address bits the PAL decodes.
- **Spare mux channels:** 12 mux channels vs. 9 used. 1M x 4 DRAMs in 20-pin DIP use
  pin 5 as A9 (it is NC on 256K x 4) — *verify against both datasheets*. Whether this
  helps depends on where the extra RAM could be mapped; see [memory-map.md](memory-map.md).
- **Refresh:** the connector carries /DACK0 (XT refresh). The card most likely performs
  RAS-only refresh during the DMA ch0 refresh cycle, using the incrementing low address
  bits as the DRAM row. KM44C256 needs 512 rows / 8 ms; XT refresh at ~15 µs per cycle
  covers 512 rows in ~7.7 ms, so the row address must come from the *lowest* address
  bits (A0–A8). A clone must keep that arrangement (or use SRAM).
- **Possible second footprint:** the solder side under U1/U2 shows an offset row of
  holes that might be an alternate footprint (ZIP?) — unconfirmed.

## To determine

- Which edge contacts are actually used by the card (several have no visible traces).
- Which card side mates with motherboard row A vs. row B. Easiest check: the GND and
  +5V contacts (row B positions 1, 2, 24, 25) will have continuity to U3 pins 10 and 20.
- Full netlist, especially every U5 pin, U1/U2 pin 5, and the 3 spare '158 channels.
- U9 clock source and how its outputs feed RAS/CAS/mux select.
- U5 type: peel the label, photograph markings. Evidence so far points to a
  **16L8-type combinational PAL** [estimate]: pin 11 is driven by U9's Q1 (latched A3),
  which would be an odd use of the /OE pin of a registered PAL (16R4/R6/R8, or a GAL16V8
  in registered mode). A combinational PAL can be read back completely by stepping
  through all input combinations (e.g. DuPAL), even with the security fuse blown.
- What U5 drives: trace pins 12 and 14–19 (13 is B15).
