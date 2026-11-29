# SRAM + EMS RAM Pac — design draft

Status: **draft**. It depends on the measurements listed at the end. Nothing here has
been built or simulated yet.

## Goals

1. **Drop-in compatible** with the original RAM Pac. The Explorer must show
   "RAM Pac Installed", have 640K conventional memory, and run `PBUFFER.SYS`
   unchanged (see [software-findings.md](software-findings.md)).
2. **SRAM instead of DRAM**: no refresh, no address multiplexing.
3. **Extra memory as LIM EMS**, usable with an existing driver if possible.
4. **Fit the original cartridge.** Space is very tight, so the board must stay
   within the original PCB outline and component heights (see "Physical constraints").

## Approach: small flash FPGA, 3.3 V, behind LVC buffers

This uses the same topology as the owner's other two FPGA designs:

- the **7800 SRAM multicart** (GW1N-UV9, single 3.3 V rail, 74LVC244 x3 + 74LVC245,
  CY62167EV30 2 MB SRAM in x8 mode, data-buffer /OE pulled up during configuration);
- the **Trackstar clone** (MachXO2-HC on an 8-bit ISA bus, 3.3 V board, LVC buffers,
  async SRAM), whose ISA decode test bench (exhaustive over SA9–SA0, AEN, /IOR, /IOW)
  is a good model for verifying this card's decode.

A 5 V CPLD (ATF1508AS) remains the fallback; the decode equations below work the same
in either.

```
 edge connector (5 V)        3.3 V side
 ────────────────────        ──────────────────────────────────────────────
 A0–A19, AEN, /IOW,   ──►  74LVC244 x3–4 ──┬──► FPGA (decode, registers)
 /MEMR, /MEMW, RESET       (5 V-tolerant    └──► SRAM A0–A13 (A0–A13 only)
                            inputs)
                                              FPGA ──► SRAM A14–A20, /CE, /OE, /WE
 D0–D7  ◄──────────────►  74LVC245  ◄────────┬──► SRAM D0–D7
                          DIR, /OE from FPGA └──► FPGA (register writes)
                          /OE pulled up (off) until the FPGA is configured
 +5V ──► LDO ──► 3.3 V (FPGA, SRAM, LVC buffers)
```

- **Levels:** LVC inputs at 3.3 V accept 5 V. Their 3.3 V outputs meet TTL input levels;
  the original card drove the bus from a 74LS245, so the motherboard must accept TTL levels.
- **Buffers in 20-pin TSSOP** (6.5 x 4.4 mm each) as on the 7800 cart. Two 74LVC16244
  (TSSOP-48) are an alternative if routing works out smaller.
- Unused connector signals: /IOR (registers are write-only), /DACK0 (no refresh),
  IOCHRDY (no wait states), CLK, and the motherboard's DRAM-timing pins (B10, B11 = the
  pack's /CAS, B16 = its /RAS, B17, B18; B12 and B14 are unused on the original too). **B15** (the
  original's PAL pin 13) is still open: if it is an output the motherboard expects, the
  clone must drive it. Route the unknown pins to spare
  FPGA inputs through a buffer if space allows, in case they turn out to be useful.

## Startup timing (important)

The BIOS sizes conventional memory at power-on by probing the first word of each 64K
block (80000h and 90000h for the pack; [rom-findings.md](rom-findings.md)). If the FPGA is
still configuring, the BIOS sees no RAM there and reports 512K.

- MachXO2: configures from internal flash in about a millisecond (instant-on).
- GW1N-9: 178 ms at the default 2.5 MHz loading rate, about 14–17 ms at 25–40 MHz
  (from the 7800 project's power-and-boot notes). **Set the fastest loading rate.**
  A smaller GW1N device has a shorter bitstream and boots faster.
- Either should then be ready while RESET DRV is still asserted, but measure the
  Explorer's RESET DRV length and keep the data buffer off (pull-up on /OE) until the
  FPGA is ready.

## Memory pool

One **CY62167EV30** (16 Mbit, 2.2–3.6 V, x8 mode) = 2 MB = 128 pages of 16K:

| Physical pages | Size | Used for | Window |
|---|---|---|---|
| 0–7 | 128K | conventional memory | 80000–9FFFF (fixed) |
| 8–15 | 128K | original RAM Pac print buffer | 16K at DC000, bank = port 208h bits 0–2 |
| 16–127 | 1792K | EMS | 64K frame, 4 x 16K pages |

## Decode equations

Physical page `P[6:0]`. SRAM address = `{ P[6:0], A13..A0 }` (A0–A13 straight from the
buffered bus, A14–A20 from the FPGA).

```
; --- conventional 80000–9FFFF ---
CONV   = A19 & !A18 & !A17
P_CONV = { 0, 0, 0, 0, A16, A15, A14 }            ; pages 0–7

; --- original RAM Pac window DC000–DFFFF ---
PB     = A19 & A18 & !A17 & A16 & A15 & A14 & R208[7]
P_PB   = { 0, 0, 0, 1, R208[2], R208[1], R208[0] }  ; pages 8–15

; --- EMS frame (FRAME = A19..A16 of the frame segment, default 1100 for C000) ---
EF     = (A19..A16 == FRAME) & EMSEN
n      = { A15, A14 }                              ; which of the 4 frame pages
V      = EMS[n] (7 bits, from the page register)
EMS_OK = EF & (V < 112)
P_EMS  = V + 16

; --- select ---
HIT    = CONV | PB | EMS_OK          ; NOTE: no AEN term (see below)
P      = CONV ? P_CONV : PB ? P_PB : P_EMS
/CE    = !(HIT & (!/MEMR | !/MEMW))
/OE    = /MEMR
/WE    = /MEMW
/BUFOE = !(HIT & (!/MEMR | !/MEMW))   ; pulled up on the board until configured
BUFDIR = card -> bus while /MEMR is low
```

### I/O registers (write-only, latched at the end of /IOW)

```
IO_208 = !AEN & (A9..A0 == 208h) & !/IOW   -> R208 <= D[7:0]
IO_EMS = !AEN & (A9..A2 == BASE>>2) & !/IOW -> EMS[A1:A0] <= D[6:0]
RESET  -> R208[7] = 0, all EMS[n] = "unmapped" (e.g. 7Fh)
```

- `BASE` defaults to **260h** (Lo-tech layout: 4 registers at 260h–263h). Ports 208h
  (pack bank) and 298h (Explorer ROM bank) are taken.
- During an I/O write the data buffer must pass bus → card so the FPGA sees D0–D7:
  enable it (DIR = bus → card) for IO_208 and IO_EMS too.
- R208 bit 7 is treated as "window enable". The software always writes it as 1, and the
  GUI writes `80h` before its detection test, so clearing it at reset is safe.
- Port 208h is latched on the card. That works whether or not the motherboard also
  latches it, because the software only ever *writes* 208h.
- The Trackstar clone takes its write strobes from a clock (synchronous) rather than
  from /IOW directly. The same approach suits an FPGA here, using the bus CLK or a local
  oscillator; check the Explorer's bus timing first.

### Why memory decode must not use AEN

AEN is high during DMA cycles. The floppy controller can DMA directly into
80000–9FFFF (or into the EMS frame), so the card must respond to /MEMR and /MEMW even
while AEN is high. AEN belongs in the I/O decode only. During refresh (/DACK0) the card
just sees a harmless memory read.

## Choosing the EMS frame

- **Not D0000–DFFFF**: it overlaps the DC000 RAM Pac window.
- **Not E0000–EFFFF**: the Explorer's banked ROMDOS window occupies E0000–FFFFF
  ([rom-findings.md](rom-findings.md)), although E000 is Lo-tech's usual frame.
- **Default now C0000–CFFFF** (`FRAME = 4'hC`). C8000 may hold an XTA hard-disk ROM;
  the upper-memory survey decides. A frame that is not 64K-aligned (e.g. C8000–D7FFF)
  would need the decode widened from A19–A16 to A19–A14.
- Decide after the upper-memory survey (see [test-checklist.md](test-checklist.md)).

FRAME and BASE are constants in the FPGA image (no jumpers, to save space).

## EMS driver

- [LTEMM.EXE](https://www.lo-tech.co.uk/wiki/LTEMM.EXE) is a LIM 4.0 driver for the
  [Lo-tech 2MB EMS board](https://lo-tech.co.uk/wiki/2MB-EMS-Board). It expects 4
  write-only page registers at consecutive ports and page numbers 0–127.
- **Open issue:** only 112 pages are free for EMS. Check how LTEMM sizes memory. If it
  probes pages, pages 112–127 read as empty (no chip select), which should stop the
  count. If it assumes 128, it needs a size option or a patch, or the EMS pool needs
  another 256K.
- References: [hkzlab ISA_EMS_2Mb](https://github.com/hkzlab/ISA_EMS_2Mb) /
  [ISA_EMS_4Mb](https://github.com/hkzlab/ISA_EMS_4Mb) re-implement the Lo-tech board.
  Check their licences before reusing anything.

## FPGA choice

**Selected (owner, 2026-11-29): LCMXO2-2000HC-4TG100C.** It is the most plentiful
part at a decent price, and it fits easily:

| Resource | Needed (estimate) | LCMXO2-2000HC TQFP-100 |
|---|---|---|
| User I/O | about 41 | 79 (datasheet figure, to confirm) |
| LUT4 | decode, 5 registers, 7-bit page adder: roughly 100–200 | 2,112 |
| EBR (9 Kbit each) | 0 for the base design | 8 (about 8 KB as 1K x 8 blocks) |
| Supply | single 3.3 V | HC = internal core regulator |
| Configuration | ready before the BIOS sizes memory | instant-on from internal flash |

- It is the same family as the Trackstar clone's -2000HC (TQFP-144), so the Diamond
  setup, the open flow and the ISA bench style carry over.
- **Not 5 V tolerant**: the LVC buffers stay.
- 8 EBR are just enough for an 8 KB option ROM (e.g. the XT build of the XT-IDE
  Universal BIOS), using all of them. A larger ROM would need the -4000HC or an
  external flash.
- TQFP-100 body 14 x 14 mm (16 x 16 mm over the leads), 0.5 mm pitch: hand-solderable,
  but it is the largest part on the board. Check it against the space measurements.

Other options considered:

| Option | Package | Notes |
|---|---|---|
| GW1N-UV9 | LQ100 (16 x 16 mm, 0.5 mm) | Same part, pin data and open toolchain (yosys + Apicula) as the 7800 cart; far more logic than needed; set fast boot |
| GW1N-9 | QN88 (10 x 10 mm, 0.4 mm) | Same die, much smaller footprint; machine assembly only |
| Smaller GW1N or MachXO2-HC | QFN | Smallest; check I/O count (about 41 needed) and single-supply availability |
| MachXO2-HC (as Trackstar clone) | TQFP | Instant-on; Diamond toolchain already set up |

FPGA I/O budget: A0–A9 and A14–A19 (16), AEN, /IOW, /MEMR, /MEMW, RESET (5),
D0–D7 (8), SRAM A14–A20 (7), SRAM /CE, /OE, /WE (3), buffer DIR and /OE (2) → **about 41**.

Extra logic is available for later: block RAM could hold an option ROM (e.g. the
XT-IDE Universal BIOS) without a separate flash chip.

## Parts (candidate)

| Part | Qty | Package | Notes |
|---|---|---|---|
| CY62167EV30 | 1 | TSOP-I 48 | 2 MB SRAM, x8 mode (as the 7800 cart) |
| LCMXO2-2000HC-4TG100C | 1 | TQFP-100 | see "FPGA choice" |
| 74LVC244 | 3–4 | TSSOP-20 | address and control inputs |
| 74LVC245 | 1 | TSSOP-20 | data bus; /OE pull-up |
| 3.3 V LDO | 1 | SOT-23-5 / SOT-223 | from the bus +5 V |
| 0.1 µF, 10 µF | ~8 | 0603 / 0805 | decoupling, bulk |
| JTAG | 1 | pads / Tag-Connect footprint | avoids a pin header if height is tight |

## Physical constraints (to measure)

The cartridge has very little free space, so this design stays inside the **original
PCB outline**. The SMD parts above take less area than the original 9 DIPs.

Measure:

- [ ] PCB outline (including the notches), thickness, mounting-hole positions.
- [ ] Edge-contact pitch, width, and distance from the board edge; chamfer.
- [ ] Maximum component height on each side inside the closed cartridge shell.
- [ ] Free space inside the Explorer **with the RAM Pac plugged in**: where it is, and
      whether anything could extend beyond the original shell.
- [ ] Length of RESET DRV after power-on (scope), for the FPGA boot-time budget.

## Possible later additions (only if space allows)

- Option ROM in FPGA block RAM: XT-IDE Universal BIOS → polled CompactFlash storage
  (needs a CF socket, which needs space) or other ROM utilities.
- AdLib (OPL2 at 388h): needs no IRQ or DMA; an FPGA OPL2 core is possible, but it
  needs an audio output and jack.

## Fallback: 5 V CPLD

An ATF1508AS (TQFP-100) needs no level shifting or LDO. It would use 2–4 x AS6C4008
(5 V, 512K x 8) with a 74ACT245. That suits a plain compatible clone, but it leaves no
room for the additions above and the toolchain is dated.
