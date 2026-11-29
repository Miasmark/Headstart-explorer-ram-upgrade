# Replacing the motherboard ROMs (repairability)

Status: idea stage, 2026-11-29. Background: [rom-findings.md](rom-findings.md). The chip
images are the owner's (EX105B set, board B) and are not stored in this repo.

## What the sockets carry

- Three 32-pin sockets, IC03 (bank 0 + BIOS), IC04 (bank 1), IC05 (bank 2), in a row.
- On board B they hold 28-pin 1 Mbit mask ROMs, bottom-aligned. Mask-ROM pins as read on
  the T56: pin 20 = /CE, pin 22 = A16, the rest as a 27C512. In socket numbering: /CE on
  22, A16 on 24, socket 1, 2, 31, 32 empty.
- Board B has jumpers JMP1 ("EPROM / MASK"), JMP2, JMP3 to rewire the sockets for 32-pin
  EPROMs. Board A instead uses EPROMs with A16 and /OE legs swapped.
- Only the window decode distinguishes the three chips: A0–A16 and D0–D7 are almost
  certainly common to all three sockets, and each socket has its own /CE (to confirm with
  a continuity check).
- The BIOS lives in IC03: if IC03 fails, the machine does not start at all.

## Option A: one EPROM or flash per socket (no new board)

- Program a 1 Mbit JEDEC part (27C010, or the 5 V flash SST39SF010A) with each 128K image.
- Board B: set the sockets to EPROM with JMP1–JMP3, after checking what they switch
  (pins 1, 2, 24, 30, 31, 32). For a flash part, /WE (pin 31) must sit high.
- Board A: as it is done now (A16/OE legs swapped), or through an adapter socket.
- Cheapest, and uses parts that are easy to program. Three chips to program.

## Option B: one miniboard for all three sockets

One 5 V flash holds all three images; the board plugs fully into one socket and needs only
the /CE pins of the other two.

```
SST39SF040 (512K x 8, 5 V)       IC03 socket: A0–A16, D0–D7, /CE03, VCC, GND
  A0–A16, D0–D7 <-------------- (common bus, taken from one socket)
  A17 <------------------------ /CE04   (from IC04's socket, one pin)
  A18 <------------------------ /CE05   (from IC05's socket, one pin)
  /CE <-- AND(/CE03,/CE04,/CE05)  one 3-input AND gate (74HC11 gate or 74LVC1G11 at 5 V)
  /OE <-- GND (or the socket's /OE in EPROM mode)
  /WE <-- VCC
```

No inverters are needed if the images are placed to match the /CE levels:

| Selected | /CE03 /CE04 /CE05 | A18 A17 | Flash offset | Image |
|---|---|---|---|---|
| bank 0 | 0 1 1 | 1 1 | 60000h | IC03 (BIOS + bank 0) |
| bank 1 | 1 0 1 | 1 0 | 40000h | IC04 |
| bank 2 | 1 1 0 | 0 1 | 20000h | IC05 |
| none | 1 1 1 | – | – | flash off |

(00000h is never selected; fill it with FF.)

- Pins into IC04/IC05: only their /CE are needed electrically. Extra pins on shared nets
  (address, data, GND) can be added purely for mechanical support.
- Fewer parts to fail, one chip to program, and the board can be made with a socket for
  the flash. PLCC-32 or TSOP-32 keeps it small.
- To check first: that the /CE lines really are separate per socket and A/D are shared;
  the pin numbers in the jumper setting used; the clearance above the sockets (case,
  keyboard, drives).

## What changed between the ROM (1989) and the Master Disk v1.12 (1990)

Method (2026-11-29): the ROM copies of `TOOLKIT.CMD` and the eight `.EXP` programs are
packed behind a Knowledge Dynamics loader stub. Each stub was run in a minimal x86/DOS
emulator (Unicorn; it only needs DOS version, memory resize, open/seek/read/close of its
own file) until the unpacked program made its first toolkit call (INT 66h) or, for the
toolkit, after unpacking; the memory image was then compared with the v1.12 file (code
bytes, and strings in the data segment). Work files stay in scratch.

| Program | Code size ROM -> v1.12 | Byte similarity (code) | Larger changed regions | Visible change |
|---|---|---|---|---|
| TOOLKIT.CMD | 64,624 -> 64,624 | 0.950 | 17 | none (only data tables differ) |
| BB.EXP | 21,184 -> 21,536 (+352) | 0.950 | 8 | adds the credit "Walt Bilofsky" |
| NAVIGATE.EXP | 17,744 -> 18,320 (+576) | 0.861 | 18 | largest code growth (the Disk Navigator) |
| CALC.EXP | 13,344 -> 13,360 (+16) | 0.919 | 2 | none |
| CONTROL.EXP | 10,176 -> 10,160 (−16) | 0.932 | 10 | none |
| DATEBOOK.EXP | 33,536 -> 33,552 (+16) | 0.896 | 9 | none |
| FILE.EXP | 22,592 -> 22,640 (+48) | 0.929 | 6 | none |
| PHONE.EXP | 17,264 -> 17,408 (+144) | 0.893 | 23 | new graphics/table data |
| WORD.EXP | 51,184 -> 51,312 (+128) | 0.886 | 13 | **new "The file … already exists. Do you want to overwrite it?" prompt; typo "Find This Teyt" fixed to "Text"** |
| LAUNCH.CMD | 2,632 -> 3,702 | – | – | V1.05 -> V1.12; adds a built-in glyph set; `\PATCHES\` was already in V1.05 |
| PBUFFER.SYS | 825 -> 927 | 0.758 | 7 | **drives the printer port directly** (data out, busy-wait with timeout, strobe) instead of relying on the BIOS printer call; same buffer design |

Reading [estimate]: v1.12 is a maintenance release of the same programs (same compiler
output, 86–95 % identical code), with one user-visible feature (WORD's overwrite check),
a typo fix, a faster print path, and fixes without new messages elsewhere. The
similarity figures include shifted addresses, so they understate how much is identical.
Nothing here was run on the Explorer.

### NAVIGATE (the Disk Navigator) in detail

Function-level comparison (code split at `push bp / mov bp,sp`, instructions compared with
addresses and constants masked): **83 of 104 functions are identical**; the changes are
concentrated in a few areas.

1. **Diskette-change robustness (new).** A new function runs before the navigator's main
   loop. Guarded by a toolkit query (INT 66h function 79h) and a counter taken modulo a
   setting, it calls `int86` (new in this build: the C runtime's int86 and DOS-error
   translation are linked in) to:
   - `INT 13h AH=00h, DL=01h` — reset the floppy controller for **drive B:** (the external
     drive), and
   - `INT 21h AH=0Dh` — DOS disk reset (flush buffers).
   Reading [estimate]: this makes DOS notice a swapped diskette in the external drive
   (5.25-inch drives often lack disk-change detection, which leaves DOS showing a stale
   directory). It fits the "That is not the correct diskette" handling in the main loop.
2. **File-list scrolling reworked.** The list shows 17 lines (11h). v1.12 has new or larger
   routines for line up/down, page up/down (17 lines) and home/end that keep the
   selection visible and scroll by one line at the edges, plus a **new full-list redraw**
   that saves the toolkit's drawing state (INT 66h functions 91h/90h, 4-byte value),
   sets it, redraws the 17 rows and restores it. ROM routines that did this arithmetic
   inline are smaller in v1.12 (code moved into the new functions).
3. **List-item drawing** now also saves, sets and restores that toolkit state around each
   item (likely a clip region or origin [estimate]): a drawing fix.
4. The event dispatcher changed slightly (jump tables make the exact change hard to read).

None of this was run on the Explorer; the toolkit function numbers are known only by
their use here.

## Building replacement images

`tools/romdisk/romdisk.py` builds the three chip images and the 512K miniboard image from
the owner's dumps plus a folder of files ([tools/romdisk/README.md](../tools/romdisk/README.md)).
Its self-test reproduces the original EX105B chips byte for byte. Capacity is 695 sectors;
the unpacked v1.12 programs need 832, so they must be packed with a DOS EXE packer first.

## Version of the ROM set (EX105B) vs the disks

The ROM software is **older** than the owner's Master Disk v1.12:

| | ROM disk (EX105B) | Master Disk v1.12 |
|---|---|---|
| `LAUNCH.CMD` | V1.05, 2,632 bytes, 1989-09-24 (already has the `\PATCHES\` mechanism) | V1.12, 3,702 bytes, 1990-09-26 (adds a built-in glyph set) |
| GUI programs (`TOOLKIT.CMD`, `*.EXP`) | 1989-09-24, compressed (Knowledge Dynamics loader) | 1990-09-26, larger |
| `PBUFFER.SYS` | 825 bytes, 1989-09-24 | 927 bytes, 1990-09-25 |
| `AUTOEXEC.BAT` | `ver B` | `ver D` |
| `COMMAND.COM`, `MSDOS.SYS`, `MOUSE.SYS`, `CONFIG.SYS` | identical | identical |
| `IO.SYS` | 23,095 bytes, 1989-06-20 (ROM-boot build) | 23,581 bytes, 1989-06-14 |
| BIOS | "HEADSTART EXPLORER ver. 1.1", 09/15/89 | – |

- The `ver B` / `ver D` lines look like release markers: B matches the EX105**B** ROM set
  [estimate].
- The GUI looks for updated programs on disk first and falls back to the ROM copies
  ("Using internal version"), so the floppy carried the updates.
- Board A's EX105**A** set is presumably older still; reading it would show the progression.
- Likely history [owner hint 2026-11-29; consistent with the dates]: the mask ROMs froze
  the software available at manufacture (files 1989-09-24, BIOS 09/15/89, board date
  codes 8930–8935), while floppies could be reissued during the product's life (Programs
  and Tutorial disks 1989-09, Master Disk v1.12 1990-09). The update path was designed in:
  `BB.EXP` asks for an "Explorer Update disk", the apps fall back to the "internal version",
  and `LAUNCH.CMD` (already V1.05 in ROM) looks in a `\PATCHES\` folder, with an "unpatched version" fallback.
- The v1.12 files are larger, full replacements and do not fit unpacked (832 sectors), but
  packed with UPX they fit easily: **"ROM D"** (unofficial) uses 528 of 695 sectors. Recipe
  and checks: [tools/romdisk/README.md](../tools/romdisk/README.md). Not tested on hardware.
