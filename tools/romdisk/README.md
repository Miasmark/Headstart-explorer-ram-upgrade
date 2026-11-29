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
