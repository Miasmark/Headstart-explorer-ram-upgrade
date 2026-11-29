# tools/romdisk — build Explorer ROM-disk images

`romdisk.py` rebuilds the three EX105 ROM images (and a one-chip image for the ROM
miniboard) with a chosen set of files on the ROMDOS ROM disk. It contains no ROM content:
the ROMDOS code and the BIOS are taken from your own 128K dumps at build time.

```
# 1. files + manifest from your dumps
python3 tools/romdisk/romdisk.py extract --ic03 IC03.bin --ic04 IC04.bin --ic05 IC05.bin --out work
# 2. replace files in work/ (e.g. packed v1.12 programs); edit work/manifest.json for order,
#    attributes or dates if needed
# 3. build
python3 tools/romdisk/romdisk.py build --ic03 IC03.bin --ic04 IC04.bin --ic05 IC05.bin \
        --files work --manifest work/manifest.json --out build
# check: extract + rebuild must reproduce your dumps byte for byte
python3 tools/romdisk/romdisk.py selftest --ic03 IC03.bin --ic04 IC04.bin --ic05 IC05.bin
```

Outputs: `IC03.bin`, `IC04.bin`, `IC05.bin` (128K, for 27C010 / SST39SF010A),
`SST39SF040_miniboard.bin` (512K, layout in [docs/rom-replacement.md](../../docs/rom-replacement.md)),
`romdisk.img`.

Rules it applies (from [docs/rom-findings.md](../../docs/rom-findings.md)):

- banks hold 189 / 253 / 253 sectors: **695 sectors at most**; it refuses larger sets;
- each bank keeps its own ROMDOS header and code (offsets 0–5FFh) from the dumps;
- the BIOS (bank 0, 18000h–1FFFFh) is copied unchanged;
- files are placed contiguously in manifest order; IO.SYS and MSDOS.SYS must come first;
- bank 0's byte 5FFh is set so its first 64K sums to 0 (option-ROM checksum);
- the result is read back through the bank rule and the FAT and compared with the inputs.

Results (2026-11-29, owner's EX105B dumps, in scratch): `selftest` gives all three chips
identical. A build with the v1.12 `LAUNCH.CMD` fits (672 of 695 sectors) and verifies; the
full unpacked v1.12 program set needs 832 sectors and is refused, so those programs must
be packed first (see docs/rom-replacement.md). Not tested on hardware.

## ROM D (unofficial): the v1.12 programs in ROM

`make_rom_d.sh` builds the EX105B ROM set with the Master Disk v1.12 software on the ROM
disk: `TOOLKIT.CMD` and the eight `.EXP` programs packed with UPX (`--8086 --best`) instead
of the original Knowledge Dynamics loader, plus `LAUNCH.CMD` V1.12, `PBUFFER.SYS` v1.12 and
`AUTOEXEC.BAT` (`ver D`), with the Master Disk's file dates. BIOS, ROMDOS code, IO.SYS,
DOS, CONFIG.SYS and MOUSE.SYS are unchanged.

```
sh tools/romdisk/make_rom_d.sh IC03.bin IC04.bin IC05.bin <masterdisk files dir> <masterdisk.img> <work dir>
```

- `upx_verify.py` runs each packed program (Unicorn) until it jumps to the original entry
  point with the original SS:SP and requires the memory image to be **byte-identical** to
  the v1.12 program. All nine pass (2026-11-29, UPX 4.2.2 from Ubuntu `upx-ucl`).
- `manifest_dates.py` copies the file dates from the Master Disk image.
- Result: files and directory use **528 of 695 sectors** (original ROM B: 670), 167 free;
  the boot sector keeps the 670-sector size.
- Not tested on an Explorer. Memory needs stay about the same (UPX's larger minimum
  allocation is offset by the smaller file). After the hand-off, three programs (CALC,
  FILE, WORD) end up with one different byte in their data area once their C start-up has
  run in the emulator — run-time state, not code; not traced further.
- The images are not stored in this repo; the owner keeps them.
