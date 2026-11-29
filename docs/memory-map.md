# Memory map: 512K base + 256K pack

The Explorer has **512K** on the motherboard (00000–7FFFF). The RAM Pac adds 256K.
768K does not fit below the 640K conventional limit, and A0000–BFFFF is video, so the
pack has to split itself.

## What the software shows (see [software-findings.md](software-findings.md))

| Pack half | CPU address | How it is used | Status |
|---|---|---|---|
| 128K paged | 16K window at **DC000–DFFFF**, 8 banks selected by **`OUT 208h, 80h+bank`** | printer buffer (`PBUFFER.SYS`), RAM Pac detection | **confirmed by code** |
| 128K conventional | **80000–9FFFF** (brings DOS to 640K) | normal DOS memory | **confirmed** — the pack is intended to give 640K conventional memory |

256K on the pack = 128K conventional (512K → 640K) + 128K EMS-style print buffer.

The earlier "bank switched via I/O" and "128K in upper memory" hypotheses turn out to be
the same thing: the upper 128K is EMS-style bank switched through a 16K window.

## Address decode the hardware must do

Paged window (CPU A19–A14 = 1101 11):

```
DC000–DFFFF  ->  A19=1 A18=1 A17=0 A16=1 A15=1 A14=1
pack address = { bank[2:0], A13..A0 }   (17 bits = 128K)
```

Conventional half (80000–9FFFF):

```
80000–9FFFF  ->  A19=1 A18=0 A17=0
pack address = { A16..A0 }              (17 bits = 128K)
```

The DRAMs need 18 bits: one extra bit picks the half (paged vs conventional), so the
DRAM address is { half, 17 bits } with the 17 bits coming either from A16..A0 or from
bank[2:0] + A13..A0. That is exactly the kind of steering 3 x '158 plus a PAL can do.

## Where is the bank register?

A full decode of I/O 208h needs A0–A9 + AEN + /IOW — more than a PAL also handling
memory decode can comfortably take, and the pack has no obvious 3-bit latch
(the '74 only has 2 flip-flops). Two possibilities:

1. **Motherboard holds the bank register** (decodes 208h) and passes bank bits and/or a
   window select to the pack on the unknown connector pins. Fits the 8 unknown pins well.
2. **Pack holds it** in a registered PAL (16R4/R6/R8) clocked by /IOW with partial
   address decode.

Test: with the pack **removed**, run `O 208 80` … `O 208 87` in DEBUG and watch the
unknown pins. If they follow the low 3 bits, it is option 1. See
[test-checklist.md](test-checklist.md).

## Other upper-memory users (from the ROMs)

The Explorer banks its ROM disk (ROMDOS) through a 128K window at E0000–FFFFF
(confirmed by the BIOS dump), with the BIOS at F8000–FFFFF in bank 0; bank register at
port 298h. POST sizes memory by probing the first word of each 64K block up to 9xxxx. See
[rom-findings.md](rom-findings.md). So the free upper memory is at most C0000–DBFFF,
minus any option ROM found there.

## Implications for a larger pack

Bank switching makes a bigger pack attractive: the software already handles banks
through port 208h. `PBUFFER.SYS` hard-codes 8 banks, but the bank byte has spare bits
(3–6), so more banks are possible at the hardware level. Using them would need modified
software (a patched `PBUFFER.SYS`, or an EMS driver). First goal is still a faithful 256K clone.
