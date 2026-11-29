# SRAM + EMS RAM Pac — design draft

Status: **draft**. It depends on the measurements listed at the end. Nothing here has
been built or simulated yet.

## Goals

1. **Drop-in compatible** with the original RAM Pac. The Explorer must show
   "RAM Pac Installed", have 640K conventional memory, and run `PBUFFER.SYS`
   unchanged (see [software-findings.md](software-findings.md)).
2. **SRAM instead of DRAM**: no refresh, no address multiplexing, fewer parts.
3. **Extra memory as LIM EMS**, usable with an existing driver if possible.
4. **Fit the original cartridge.** Space is very tight, so the board must stay
   within the original PCB outline and component heights (see "Physical constraints").

## Block diagram

```
 edge connector                      CPLD (ATF1508AS / ATF1504AS, TQFP-100)
 ─────────────                       ──────────────────────────────────────
 A14–A19 ─────────────────────────►  memory decode ──► SA14–SA18 ─┐
 A0–A9, AEN, /IOW, RESET ─────────►  I/O decode + page registers  │
 D0–D7 (bus side) ────────────────►  register data in             │
 /MEMR, /MEMW ────────────────────►  /CE0–/CE3, '245 /G ──────────┤
                                                                  ▼
 A0–A13 ──────────────────────────────────────────────────►  SRAM x 2–4
 /MEMR ───────────────────────────────────────────────────►  /OE (AS6C4008,
 /MEMW ───────────────────────────────────────────────────►  /WE  512K x 8)
 D0–D7 ◄──► 74ACT245 ◄──► SRAM data                               │
            DIR = /MEMR, /G from CPLD ◄───────────────────────────┘
```

Unused connector signals: /IOR (registers are write-only), /DACK0 (no refresh),
IOCHRDY (55 ns SRAM needs no wait states), CLK, and the 8 unknown pins.

## Memory pool

SRAM is divided into 16K pages. With 4 x AS6C4008 (2 MB) there are 128 pages:

| Physical pages | Size | Used for | Window |
|---|---|---|---|
| 0–7 | 128K | conventional memory | 80000–9FFFF (fixed) |
| 8–15 | 128K | original RAM Pac print buffer | 16K at DC000, bank = port 208h bits 0–2 |
| 16–127 | 1792K | EMS | 64K frame, 4 x 16K pages |

With 2 chips (1 MB) the EMS pool is pages 16–63 (768K).

## Decode equations

Physical page `P[6:0]`. SRAM address = `{ P[4:0], A13..A0 }`, chip = `P[6:5]`.

```
; --- conventional 80000–9FFFF ---
CONV   = A19 & !A18
P_CONV = { 0, 0, 0, 0, A16, A15, A14 }            ; pages 0–7

; --- original RAM Pac window DC000–DFFFF ---
PB     = A19 & A18 & !A17 & A16 & A15 & A14 & R208[7]
P_PB   = { 0, 0, 0, 1, R208[2], R208[1], R208[0] }  ; pages 8–15

; --- EMS frame (FRAME = A19..A16 of the frame segment, e.g. 1110 for E000) ---
EF     = (A19..A16 == FRAME) & EMSEN
n      = { A15, A14 }                              ; which of the 4 frame pages
V      = EMS[n] (7 bits, from the page register)
EMS_OK = EF & (V < 112)                            ; 2 MB build
P_EMS  = V + 16

; --- select ---
HIT    = CONV | PB | EMS_OK          ; NOTE: no AEN term (see below)
P      = CONV ? P_CONV : PB ? P_PB : P_EMS
/CEk   = !(HIT & (P[6:5] == k))
/G245  = !(HIT & (!/MEMR | !/MEMW))
DIR245 = /MEMR                       ; bus <- SRAM while /MEMR is low
```

### I/O registers (write-only, latched on the rising edge of /IOW)

```
IO_208 = !AEN & (A9..A0 == 208h) & !/IOW   -> R208 <= D[7:0]
IO_EMS = !AEN & (A9..A2 == BASE>>2) & !/IOW -> EMS[A1:A0] <= D[6:0]
RESET  -> R208[7] = 0, all EMS[n] = "unmapped" (e.g. 7Fh)
```

- `BASE` defaults to **260h** (Lo-tech layout: 4 registers at 260h–263h).
- R208 bit 7 is treated as "window enable". The software always writes it as 1, and the
  GUI writes `80h` before its detection test, so clearing it at reset is safe.
- Port 208h is latched on the card. That works whether or not the motherboard also
  latches it, because the software only ever *writes* 208h.

### Why memory decode must not use AEN

AEN is high during DMA cycles. The floppy controller can DMA directly into
80000–9FFFF (or into the EMS frame), so the card must respond to /MEMR and /MEMW even
while AEN is high. AEN belongs in the I/O decode only. During refresh (/DACK0) the card
just sees a harmless memory read.

## Choosing the EMS frame

- **Not D0000–DFFFF**: it overlaps the DC000 RAM Pac window.
- **E0000–EFFFF** is the Lo-tech recommended frame. Use it only if the Explorer has no ROM there.
- Other candidates: C0000, C8000 (watch for an XTA hard-disk ROM), D0000 is out.
- Decide after the upper-memory survey (see [test-checklist.md](test-checklist.md)).

Make FRAME and BASE CPLD constants (re-program to change), not jumpers. That saves board space.

## EMS driver

- [LTEMM.EXE](https://www.lo-tech.co.uk/wiki/LTEMM.EXE) is a LIM 4.0 driver for the
  [Lo-tech 2MB EMS board](https://lo-tech.co.uk/wiki/2MB-EMS-Board). It expects 4
  write-only page registers at consecutive ports and page numbers 0–127.
- **Open issue:** with the 2 MB build only 112 pages are free for EMS. Check how LTEMM
  sizes memory. If it probes pages, pages 112–127 read as empty (no chip selected), which
  should stop the count. If it assumes 128, it needs a size option, a patch, or a 5th
  SRAM (2 MB EMS + 256K for the original functions).
- References: [hkzlab ISA_EMS_2Mb](https://github.com/hkzlab/ISA_EMS_2Mb) /
  [ISA_EMS_4Mb](https://github.com/hkzlab/ISA_EMS_4Mb) re-implement the Lo-tech board.
  Check their licences before reusing anything.

## Parts (candidate)

| Part | Qty | Package | Notes |
|---|---|---|---|
| AS6C4008-55 | 2–4 | SOP-32 or TSOP-II-32 | 5V 512K x 8 SRAM; check which small packages are stocked |
| ATF1508AS (or ATF1504AS) | 1 | TQFP-100 | 5V CPLD. About 38 I/O are needed, which is too many for the 44-pin parts once JTAG is reserved |
| 74ACT245 / 74HCT245 | 1 | SOIC-20 / TSSOP-20 | data buffer |
| 0.1 µF | ~6 | 0603 | decoupling |
| bulk 10 µF | 1 | 0805 | |
| JTAG | 1 | pads / Tag-Connect footprint | avoids a pin header if height is tight |

CPLD I/O budget: A0–A9 and A14–A19 (16), D0–D6 (+D7 if bit 7 of 208h is kept) (7–8),
AEN, /IOW, /MEMR, /MEMW, RESET (5), SA14–SA18 (5), /CE0–3 (4), /G245 (1) → about 38–39.

## Physical constraints (to measure)

The cartridge has very little free space, so this design stays inside the **original
PCB outline**. The SMD parts above take much less area than the original 9 DIPs, which
may free room on the same board for later additions.

Measure:

- [ ] PCB outline (including the notches), thickness, mounting-hole positions.
- [ ] Edge-contact pitch, width, and distance from the board edge; chamfer.
- [ ] Maximum component height on each side inside the closed cartridge shell.
- [ ] Free space inside the Explorer **with the RAM Pac plugged in**: where it is, and
      whether anything could extend beyond the original shell (for a ROM socket,
      CompactFlash, etc.).

## Possible later additions (only if space allows)

- Flash option-ROM window (e.g. SST39SF010) for the XT-IDE Universal BIOS → polled
  CompactFlash storage. Needs a free 8–16K ROM window and space for a CF socket.
- AdLib (OPL2 at 388h): needs no IRQ or DMA, but needs analog parts and an audio jack.

These can share the same CPLD. Leave spare CPLD pins and, if possible, a footprint area
for them.
