# Software findings (Explorer system disks)

Source: the Explorer Master Disk v1.12, System Disk (#1), Programs Disk (#2) and
Tutorial Disk (#3) — 720K images, analysed in a scratch area only. The disk images are
**not** stored in this repo. Offsets below are file offsets, for anyone repeating the work.

## Summary

| Finding | Where |
|---|---|
| RAM Pac upper half is a **128K bank-switched buffer**: 8 banks x 16K, seen through a 16K window at **segment DC00 (DC000–DFFFF)** | `PBUFFER.SYS` |
| Bank select: **`OUT 208h, 80h + bank`** (bank 0–7, bit 7 always set) | `PBUFFER.SYS`, `TOOLKIT.CMD` |
| GUI "RAM Pac Installed" test: `OUT 208h,80h`, write `1234h` to `DC00:0000`, read back, restore | `TOOLKIT.CMD` @ 0x30D7 |
| "HeadStart BIOS extensions": `INT 15h AH=C0h` with `DI='VT'` (5654h) returns a pointer to a far-call table (CMOS read/write etc.) | all Explorer programs |
| Modem detection: COM1 modem status port 3FEh, bit 5 (DSR) | `TOOLKIT.CMD` @ 0x308C |
| Printer detection: LPT status port (from BIOS data 40:08) + 1, bit 5 (paper out) | `TOOLKIT.CMD` @ 0x309C |

Bulletin-board strings in `BB.EXP` list the accessories the GUI shows: external 5.25"
drive, joystick, modem, mouse, printer, **RAM Pac**, and an "AUTOMAGIC Hard Disk".

## Boot configuration (Master Disk)

```
CONFIG.SYS:   DEVICE=\MOUSE.SYS
              DEVICE=\PBUFFER.SYS
              FILES=20
              SHELL=\LAUNCH.CMD
```

`PBUFFER.SYS` ("Simple Printer Buffer Version 1.0", ©1989 The Software Toolworks)
loads on every boot.

## PBUFFER.SYS in detail

Init (0x327):

- Buffer segment hard-coded to **DC00h**.
- Hooks INT 17h (printer) only if the existing INT 17h vector points into segment
  F000h (i.e. the stock BIOS); also hooks INT 1Ch (timer tick) to drain the buffer.
- No memory test at init.

Writing a character (0x24D):

```
mov  es, [buf_seg]        ; DC00h
mov  di, [head_ofs]
mov  al, [head_bank]
or   al, 80h
mov  dx, 208h
cli
out  dx, al               ; select bank (bit 7 set)
mov  es:[di], char
```

Pointer advance (0x52): offset counts 0 … 3FFFh (16K); on wrap the bank increments,
and bank wraps at 8. **8 x 16K = 128K.**

Policy: if the buffer is empty, the driver checks CMOS byte 2 bit 0 (via the BIOS
extension, see below). If clear, it prints straight through the BIOS; if set, it
buffers. Probably a "print buffer on/off" setting.

Status API: `INT 17h AH=2, DX=0, BX='VT'` returns `BX=0DEADh` and fills ES:DI with the
buffer size and head/tail positions (as offset | bank<<14). That is how the Bulletin
Board's "Print Buffer / Clear Buffer" works. `AH=1` (printer init) empties the buffer.

## RAM Pac detection (TOOLKIT.CMD @ 0x30D7)

```
cli
mov  al, 80h
mov  dx, 208h
out  dx, al               ; bank 0
mov  si, DC00:[0]         ; save
mov  DC00:[0], 1234h      ; write pattern
mov  di, DC00:[0]         ; read back
mov  DC00:[0], si         ; restore
sti
cmp  di, 1234h            ; equal -> RAM Pac installed
```

So the GUI's "RAM Pac Installed" picture depends **only** on RAM responding at
DC000h after `OUT 208h,80h`. A clone must reproduce exactly this.

## HeadStart BIOS extensions

```
mov  ah, 0C0h
mov  di, 5654h            ; 'VT'  (VTech)
int  15h
jc   none
cmp  di, 5654h
je   none                 ; DI unchanged -> not an Explorer BIOS
sub  di, 3
mov  di, es:[di]          ; pointer to far-call table
```

Table entries seen so far (called with `CALL FAR ES:[DI+n]`):

| Offset | Use | Evidence |
|---|---|---|
| +08h | CMOS read: AH = index → BP = value | `HERCSET`, `PBUFFER`, `TOOLKIT` |
| +0Ch | CMOS write: AH = index, BP = value | `HERCSET`, `EROMINIT` |
| +10h, +14h, +18h | video-related (used around mode 7 / Hercules handling) | `TOOLKIT` |

`ES:[DI+0Ah]` = `'EX'` is checked by `TOOLKIT` as a further signature.

CMOS bits identified: byte 1 bit 1 = Hercules mode (`HERCSET`/`EMUSET`); byte 2
bit 0 = print buffer enable (likely); byte 2 bit 2 = printer-related flag.
`EROMINIT.COM` writes 0 to CMOS bytes 0–15 (the GUI's "CMOS RAM is corrupted. Run
EROMINIT" fix).

## Open questions

- ~~Is conventional memory 640K with the pack installed?~~ Yes: the pack is intended to
  give 640K conventional (512K base + 128K from the pack); the other 128K is the paged
  print buffer described above.
- Is port 208h decoded on the motherboard or on the pack? (See
  [memory-connector.md](memory-connector.md) — the unknown pins are the prime suspects.)
- Bit 7 of the bank register is always written as 1; its meaning (window enable?) is unknown.
- TOOLKIT also touches I/O 2E8h (read-then-access sequence near the video code) —
  probably chipset/video, not memory, but unconfirmed.
