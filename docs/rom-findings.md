# Motherboard ROMs: ROMDOS and the banked ROM window

Status 2026-11-29. The ROM dumps are **not** stored in this repo (owner uploads stay in
scratch); this note records findings and quotes only a few instruction lines.

## The chips

| Socket | Board "A" (blue-wire mod) | Board "B" (CADAC PCB1) |
|---|---|---|
| IC03 | "XT BIOS © Award" EPROM, label EX105A0 | **mask ROM EX105B-0** under an "XT BIOS © Award" label |
| IC04 | EX105A1 on OKI 1 Mbit OTP EPROM, two legs lifted and crossed | EX105B-1, Ricoh RP231026E mask ROM, 28 pins |
| IC05 | EX105A2 on OKI 1 Mbit OTP EPROM, two legs lifted and crossed | EX105B-2, Ricoh RP231026E mask ROM, 28 pins |

- The sockets are 32-pin. The 28-pin mask ROMs sit bottom-aligned, so socket pins
  1, 2, 31 and 32 are empty. Board B has jumpers JMP1 ("EPROM / MASK"), JMP2 and JMP3
  next to IC03 to switch the sockets between the two pinouts.
- On board A, the leg swap adapts 32-pin EPROMs to the mask-ROM wiring: mask-ROM pin 22
  (A16) sits in socket position 24 (the EPROM's /OE) [owner, from the datasheet].
- A and B are probably different firmware revisions (EX105A vs EX105B).

## How the mask ROMs were read (XGecu T56)

- Device type **27C512** (28 pins), with the pin check turned off. The contact check
  flagged most address inputs but passed GND, +5 V, all data pins and /CE, which means
  the chip is seated correctly [owner's screenshot].
- In that mode pin 22 (A16 on the mask ROM) is held low, so the read gives the **lower
  64K** of the 128K chip.
- The **upper 64K** still needs pin 22 held high (spare socket with pin 22 bent out and
  wired to pin 28), then a second 27C512 read.
- Check of the IC05 lower-half dump: no address line aliases (toggling any of A0–A15
  changes 93–99 % of bytes), the code disassembles cleanly, and the text is intact.

## IC05 (EX105B-2), lower 64K

| Offset | Contents |
|---|---|
| 0000 | option-ROM header `55 AA 80` (80h x 512 = 64K), `JMP`, "ROMDOS 1.0" |
| 0003–03FF | ROMDOS code |
| 0400–05FF | zero padding |
| 0600– | ROM-disk sectors (512 bytes each): compressed program files, each behind a "Copyright(C) 1989 Knowledge Dynamics Corp." loader stub: DATEBOOK.EXE at 2000h, FILE.EXE at 9600h, PHONE.EXE at F000h |

These match the GUI applications on the Master Disk (`DATEBOOK.EXP`, `FILE.EXP`,
`PHONE.EXP`): the Explorer's built-in programs live on this ROM disk ("Using internal
version" in the GUI's messages).

## IC05 (EX105B-2), whole chip

The two halves joined (lower, then upper) give a 128K image. File hashes, for matching
future reads (the files stay in scratch):

| File | sha256 |
|---|---|
| lower 64K | `7b8b365b648a1dd0fdb2ae5e272f971e3fae74d23f152e55d9008466f075b3f9` |
| upper 64K | `b52598a60241631338279e58b03ed31d6c829404c5d4925a3fb8dc534b136b71` |
| joined 128K | `60138b62243d42f4719abd865d069917a25874b10fec913222e7949328124646` |

ROM-disk contents found (each a 1,689-byte loader stub with compressed data appended):

| Program | ROM range | Compressed | Master Disk `.EXP` | Ratio |
|---|---|---|---|---|
| DATEBOOK | 1E00h–93FFh | about 30.0K | 38,416 | 0.78 |
| FILE | 9400h–EDFFh | about 22.5K | 32,314 | 0.70 |
| PHONE | EE00h–12FFFh (across the join) | about 16.5K | 21,738 | 0.78 |
| WORD | 13000h–1CDB5h | about 39.4K | 60,738 | 0.66 |

- Every file starts on a 512-byte sector boundary counted from 600h.
- PHONE spans the join with a ratio in line with the others, which supports the order and
  the integrity of the two reads [estimate].
- 1CDB6h–1FFFFh is blank (FF): IC05 is probably the **last** bank, partly filled.
- The other programs (bulletin board, calculator, control panel, navigator, the toolkit,
  DOS itself) are presumably in IC04.

## IC04 (EX105B-1), lower 64K

sha256 `19759716ac24cd370328716d26f456e98ba11936f70887bfa1508e37ec990d63`.

- Offsets 0–3FFh are **byte-identical to IC05's** ROMDOS header and code, as the bank
  switching requires (the copy routine runs from the window while it switches).
- 600h is **not** a boot sector here either. The chip continues the ROM disk with the
  boot-time files: Microsoft Mouse Driver 6.24 (`MOUSE.SYS`), `PBUFFER.SYS`, `LAUNCH.CMD`,
  then a compressed program at 2400h.
- So IC04 and IC05 are middle and last banks (probably 1 and 2). **Bank 0, with the boot
  sector, FAT, root directory and DOS, is most likely IC03, the "XT BIOS" EPROM**
  [estimate]: a 128K EPROM holding the ROMDOS header plus 189 disk sectors (96K) and the
  Award BIOS in its top 32K (F8000–FFFFF), which is exactly bank 0's 189-sector limit.

## IC04 (EX105B-1), whole chip

| File | sha256 |
|---|---|
| upper 64K | `316f563b04350bf297e56667b752525cbd2db176fea269d7a860278a40d8ea6b` |
| joined 128K | `e7adc9638723a7c13badc00119a52efd5e9252774b9cc66e1d3b184baf302495` |

| Program | ROM range | Compressed | Master Disk file | Ratio |
|---|---|---|---|---|
| boot files: `MOUSE.SYS`, `PBUFFER.SYS`, `LAUNCH.CMD` | about 0400h–23FFh | | | |
| `X.EXE` (name in its loader) | 2400h–115FFh (across the join) | about 61K | probably `TOOLKIT.CMD`, 81,266 [estimate] | 0.75 |
| BB | 11600h–16DFFh | about 22.5K | `BB.EXP` 29,660 | 0.76 |
| NAVIGATE | 16E00h–1B7FFh | about 18.5K | `NAVIGATE.EXP` 24,722 | 0.75 |
| CALC | 1B800h–1EBFFh | about 13K | `CALC.EXP` 16,018 | 0.81 |
| CONTROL | 1EC00h–1FFFFh, **continued in IC05 600h–1DFFh** | about 5K + 6K | `CONTROL.EXP` 12,954 | about 0.85 |

- IC04 is full to its last byte; CONTROL runs on into IC05, whose disk area starts with no
  file header and has DATEBOOK at 1E00h. That supports **IC04 = bank 1, IC05 = bank 2**.

## IC03 (EX105B-0): bank 0 — the ROM disk confirmed

IC03 on board B is also a mask ROM (EX105B-0 under the "XT BIOS" label), read the same way.
Lower 64K sha256 `20196e518b71e32be17b5a598e14cf5535bf717d3f3b46bc42803a5019997b5d`.

- Offsets 0–3FFh: the same ROMDOS header and code, except the word at 14h (00A5h in
  bank 0, 0000h in banks 1 and 2; the INT 13h code compares the bank number with it).
- 600h: boot sector "IBM  3.3": 512 bytes/sector, 1 sector/cluster, 1 reserved, 2 FATs of
  3 sectors, 32 root entries, **670 sectors**, media FEh, 8 sectors/track, 1 head.
  Volume label "EXPLORER I". DOS is MS-DOS 3.31.
- 670 = 189 (bank 0) + 253 (bank 1) + 228 (bank 2); bank 2 then ends at 1CE00h, matching
  the end of IC05's data.

Every file of the root directory, mapped through the FAT and the bank rule, lands where it
was found in the dumps (all files contiguous):

| File | Size | Date | Bank:offset |
|---|---|---|---|
| IO.SYS | 23,095 | 1989-06-20 | 0:01800–073FF |
| MSDOS.SYS | 30,672 | 1989-06-11 | 0:07400–0EBFF |
| COMMAND.COM | 25,276 | 1989-06-01 | 0:0EC00–14FFF |
| CONFIG.SYS | 256 | 1989-09-19 | 0:15000 |
| AUTOEXEC.BAT | 20 | 1989-09-24 | 0:15200 |
| MOUSE.SYS | 14,511 | 1989-08-09 | 0:15400 – 1:013FF |
| PBUFFER.SYS | 825 | 1989-09-24 | 1:01400 |
| LAUNCH.CMD | 2,632 | 1989-09-24 | 1:01800 |
| TOOLKIT.CMD | 61,746 | 1989-09-24 | 1:02400–115FF (loader name `X.EXE`) |
| BB.EXP | 22,207 | 1989-09-24 | 1:11600–16DFF |
| NAVIGATE.EXP | 18,931 | 1989-09-24 | 1:16E00–1B7FF |
| CALC.EXP | 12,931 | 1989-09-24 | 1:1B800–1EBFF |
| CONTROL.EXP | 11,080 | 1989-09-24 | 1:1EC00 – 2:01DFF |
| DATEBOOK.EXP | 29,791 | 1989-09-24 | 2:01E00–093FF |
| FILE.EXP | 22,953 | 1989-09-24 | 2:09400–0EDFF |
| PHONE.EXP | 16,619 | 1989-09-24 | 2:0EE00–12FFF |
| WORD.EXP | 40,374 | 1989-09-24 | 2:13000–1CDFF |

**Bank order confirmed: IC03 = bank 0, IC04 = bank 1, IC05 = bank 2.** The ROM copies are
dated 1989-09; the Master Disk v1.12 files are 1990-09 (newer versions on floppy).

IC03 upper 64K sha256 `a4e51ff79412563f14ac7718755e87452557ef06733c42eea62b98846beb92e8`
(an earlier upload of "the upper half" was the lower half again, same hash as the lower
read: pin 22 had not gone high). Joined 128K sha256
`cb426943c21953992ed057a06de06248cfe8d885c0e14a53909154b4a23f4d9b`.

ROM-disk boot files:

```
CONFIG.SYS:   DEVICE=\MOUSE.SYS
              DEVICE=\PBUFFER.SYS
              FILES=20
              SHELL=\LAUNCH.CMD
AUTOEXEC.BAT: @echo off
              ver B
```

## The BIOS (IC03 18000h–1FFFFh = F8000–FFFFF)

- Reset vector at FFFF0: `JMP F000:E05B`, date 09/15/89. Since the BIOS is the top 32K of
  the bank-0 chip, **the 128K ROM window is E0000–FFFFF** (bank 0: ROMDOS header at E0000,
  disk to F7FFF, BIOS F8000–FFFFF). This replaces the earlier estimate.
- "Award 8088/86 Modular BIOS Version 3.0F 12/18/87", "HEADSTART EXPLORER ver. 1.1 -
  HEADSTART TECHNOLOGIES CO. 1989".
- F8000–FDFFF holds the HeadStart additions: floppy drive set-up ("INTERNAL/EXTERNAL
  FLOPPY DRIVE", 1.44 MB question), and a **Miniscribe low-level hard-disk formatter**
  (M8225 / M8450, native and translate modes): XT-interface (XTA) drives.

### Floppy support

- The BIOS reads the **disk-change line**: F000:8B52 reads port 3F7h (controller input
  register), keeps bit 7 and inverts it — the AT/PS/2 style change line on drive pin 34,
  as standard 3.5-inch drives provide. A plain XT BIOS has no such support.
- It also writes the data-rate register (3F7h) and keeps the AT-style diskette state in
  40:8B / 40:8F, consistent with the "HIGH CAPACITY (1.44Mbyte) 3.5" DRIVE?" set-up question.
- NAVIGATE v1.12's new diskette-reset code targets **drive B:** only
  ([rom-replacement.md](rom-replacement.md)): consistent with the internal drive (A:)
  reporting changes and an external drive (typically 5.25-inch) not doing so [estimate].

### Memory sizing (POST) — what the RAM Pac must satisfy

```
F643: mov dx, 40h          ; 64K counted
      mov bx, 1000h        ; first segment probed
loop: es:[0] = 5A5Ah, compare, stop if different
      es:[0] = A5A5h, compare (result not checked)
      dx += 40h, bx += 1000h
      cmp bh, 0A0h / jne loop   ; stop at A000h
F678: mov [0413h], dx      ; memory size in KB
```

- POST probes **the first word of each 64K block**, from 10000h up to 90000h. Without the
  pack it stops at 80000h (512K); with the pack, 80000h and 90000h answer (640K).
- A full memory test then writes every word up to that size.
- The BIOS **never touches port 208h or 298h**: 208h is set by `PBUFFER.SYS` and the GUI,
  298h by ROMDOS. So the RAM Pac's window state at reset does not matter to the BIOS.
- NMI handler: the standard XT one (port 62h bit 7 = on-board parity, "ON-BOARD MEMORY
  BAD"; bit 6 = I/O channel check, "OFF-BOARD MEMORY BAD"). The pack has no parity.

### HeadStart extensions ("VT" interface)

INT 15h AH=C0h at F000:F8B4: `ES = F000`, `BX = E6F5h` (standard configuration table);
if `DI = 'VT'` (5654h) the BIOS returns `DI = E0C1h`, the start of the "HEADSTART
EXPLORER" banner (so the callers' `'EX'` check at DI+0Ah hits "EXPLORER"). The word at
DI−3 (F000:E0BE) points to the far-call table at **F000:F814**:

| Offset | Entry | Use |
|---|---|---|
| +00 | F000:E826 | ? |
| +04 | F000:C52B | ? |
| +08 | F000:99A1 | read a HeadStart setting (AH = index → BP) |
| +0C | F000:B85E | write a HeadStart setting (AH = index, BP = value) |
| +10 / +14 / +18 | F000:B6FD / B76B / B7AC | video |

### I/O ports the BIOS uses (outside the standard PC set)

| Port(s) | Use |
|---|---|
| 213h | written 0 at POST (IBM expansion-unit port, standard Award code) |
| 24Fh, 25Ch/25Dh, 2C0h, 2E8h | HeadStart hardware (video mode / switches; ROMDOS reads 2E8h then 25Dh) |
| 29Eh/29Fh | index/data pair returning 4-bit values: probably a 4-bit RTC chip [estimate] |
| 300h | used in a POST/diagnostic path |
| 322h | XT hard-disk controller (base 320h) — consistent with XTA |
| 201h | joystick |

## What ROMDOS does

## What ROMDOS does

- **Init** points INT 19h (bootstrap) at its own handler.
- **Boot handler:** reads HeadStart CMOS settings through the INT 15h "VT" interface;
  re-syncs CMOS byte 1 bit 1 (Hercules) with ports 2E8h/25Dh and reboots if they differ;
  reads the keyboard shift state; CMOS byte 0 bit 0 (toggled by a held shift-type key)
  picks ROM boot or disk boot.
- **ROM boot:** hooks INT 13h for **BIOS drive 7Fh**, copies the ROM disk's boot sector
  to 0:7C00 and jumps into DOS at 0070:0000. Otherwise it tries floppy A:, B: and the
  hard disk.
- **Sector read** (the routine at offset 16h, quoted):
  ```
  mov  dx, 298h
  mov  cx, cs:[60Bh]   ; bytes per sector
  shr  cx, 1
  cli
  out  dx, al          ; select ROM bank
  rep  movsw           ; copy the sector out of the window
  xor  al, al
  out  dx, al          ; back to bank 0
  sti
  ```

## The banked ROM window (important for the clone)

- **Bank register: I/O port 298h**, bank number in AL; 0 is the normal state.
- **The window is 128K wide.** A sector's source segment is CS + 60h + 20h x (sector in
  bank), up to CS + 1FE0h paragraphs.
- **Bank 0 holds 189 sectors (BDh)**, ending at 18000h, 32K short of the top;
  **every other bank holds 253 sectors (FDh)**, filling the window.
- Every bank must carry the same code at offset 0–2Ah, because that routine runs from the
  window while it switches banks. IC05's lower half starts with the ROMDOS header and
  code, so it is the start of a bank.
- Layout (confirmed by the BIOS dump): the window is **E0000–FFFFF**; in bank 0 the top
  32K (F8000–FFFFF) is the BIOS, inside the same mask ROM (IC03, EX105B-0).

**Consequences for the RAM Pac clone:**

- **E0000–FFFFF is not free**: the EMS frame cannot be at E000. The design default is now
  C000 (C0000–CFFFF), pending the upper-memory survey.
- Port **298h** is taken.
- The clone must never answer in E0000–FFFFF; the bench checks this (T8), and the
  `frame_e` control shows a frame at E000 would be caught.

## To check

- [ ] DEBUG on the running Explorer: `D E000:0` should show `55 AA 80 EB 25 90 0B`
      "ROMDOS 1.0". If ROMDOS appears at another segment, the window position changes.
- [x] Upper 64K of IC05 (pin 22 high).
- [x] IC04 lower half: a middle bank, not bank 0.
- [x] IC04 upper half (whole chip read).
- [x] IC03 lower half: bank 0 confirmed (it is a mask ROM, EX105B-0).
- [x] IC03 upper half: rest of bank 0 and the BIOS.
- [x] Bank order IC03 = 0, IC04 = 1, IC05 = 2, confirmed from the FAT.
- [x] The BIOS: memory sizing, ports 208h/298h (not used by the BIOS), the "VT" table.
- [ ] The A set (OKI EPROMs) for comparison.
