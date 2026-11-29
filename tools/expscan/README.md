# EXPSCAN — HeadStart Explorer hardware scan

A small DOS program (8086, DOS 3.0+, 2.9 KB `.COM`) that writes a plain-text report of
what the Explorer's software and the RAM Pac work need to know. Redirect it to a file,
e.g. on the PicoMEM 2's SD-card drive:

```
EXPSCAN > A:\SCAN.TXT
EXPSCAN /W /R > A:\SCAN2.TXT
```

| Switch | Effect |
|---|---|
| (none) | DOS, BIOS date, memory, equipment; HeadStart BIOS extensions (banner, table, settings 0–F read through the BIOS); upper memory C000–FFFF in 2K blocks (option ROMs with size, checksum, name; empty; data), free 64K frames and free 16K areas; RAM Pac window test (port 208h) and the number of banks decoded; EMS driver |
| `/W` | also write-test upper-memory blocks to tell RAM from data (each byte restored, interrupts off) |
| `/R` | also check the ROMDOS ROM banks 0–7 through port 298h (bank 0 re-selected at once; interrupts off) |
| `/N` | skip the port 208h window test |

Safety: it uses I/O port 208h (window test) and, with `/R`, 298h — no other port is read or
written. Memory it writes (window test, `/W`) is restored with interrupts disabled. The
RAM Pac window DC000–DFFFF is shown as `W` in the map and never offered as free space.

Source: `expscan.asm`, `CPU 8086` on its first line. Build: `nasm -f bin -o EXPSCAN.COM
expscan.asm` (NASM 2.16.01, Ubuntu). The `.COM` is committed for convenience (sha256
`b5c1f24bd63bef5106cb9a9804b45b15b1c4bef6b021a29dd137b85b2cc4344b`). Techniques follow
InfoPlus 1.58 (public domain, [third_party/infoplus-1.58](../../third_party/infoplus-1.58/ORIGIN.md))
where they overlap; the code is new.

## Test (emulator, no Explorer needed)

`test_expscan.py EXPSCAN.COM IC03.bin IC04.bin IC05.bin` (pip `unicorn`; the ROM dumps are
the owner's and stay out of the repo) runs the program in an emulated Explorer built from
the real ROM dumps: ROMDOS/BIOS window at E0000 banked by port 298h, the RAM Pac window
banked by port 208h, a test option ROM at C8000, optional RAM at D4000; the BIOS settings
read is intercepted. Three configurations — original pack (8 banks), extended clone
(128 banks) with `/W /R` and RAM at D400, and no RAM Pac — all pass (2026-11-29):

- exits normally; touches only port 208h (and 298h with `/R`, ending on bank 0); never
  reads a port;
- all memory and every window bank unchanged afterwards;
- finds the HeadStart banner and settings, the test option ROM (checksum ok), the ROMDOS
  ROM at E000, the window and the right bank count (8 / 128), "no window" without a pack,
  RAM at D400 with `/W`, ROMDOS headers in banks 0–2 only.

The test caught one bug before release (the `/R` header check was overwritten when
switching back to bank 0) and one design issue (the window blocks could have been offered
as a free EMS frame). Machine code checked: 665 instructions, no non-8086 opcodes.

Not yet run on a real Explorer.
