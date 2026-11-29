# Motherboard hard drive connector — XTA hypothesis

The hard drive connector is 2 x 25. Row B is ground on every position. Row A was
partly mapped by continuity to the ISA slot (see
[`data/Headstart_Explorer_memory_expansion.xlsx`](../data/Headstart_Explorer_memory_expansion.xlsx)).

## Why XTA

XTA (the 8-bit "XT Attachment" forerunner of ATA) uses a 40-pin connector with signals
on the odd pins and ground on (almost all) even pins, IRQ5, DMA channel 3 and I/O port
320h — the same resources as the IBM XT hard disk controller.

The Explorer connector's row A lines up with the XTA odd pins if

```
XTA pin = 2 x (25 - pos) + 1
```

| Pos | XTA pin | XTA signal | Measured on Explorer | Match |
|---|---|---|---|---|
| 25 | 1 | /RESET | ? | predicted — likely an inverted RESET DRV, so no direct ISA continuity |
| 24 | 3 | D7 | ISA A2 (D7) | ✅ |
| 23 | 5 | D6 | ISA A3 (D6) | ✅ |
| 22 | 7 | D5 | ISA A4 (D5) | ✅ |
| 21 | 9 | D4 | ISA A5 (D4) | ✅ |
| 20 | 11 | D3 | ISA A6 (D3) | ✅ |
| 19 | 13 | D2 | ISA A7 (D2) | ✅ |
| 18 | 15 | D1 | ISA A8 (D1) | ✅ |
| 17 | 17 | D0 | ISA A9 (D0) | ✅ |
| 16 | 19 | GND | GND | ✅ |
| 15 | 21 | AEN | ? | predicted |
| 14 | 23 | /IOW | ? | predicted |
| 13 | 25 | /IOR | ? | predicted |
| 12 | 27 | /DACK3 | ? | predicted |
| 11 | 29 | DRQ3 | ISA B16 (DRQ3) | ✅ |
| 10 | 31 | IRQ5 | ISA B23 (IRQ5) | ✅ |
| 9 | 33 | A1 | ? | predicted |
| 8 | 35 | A0 | ? | predicted |
| 7 | 37 | /CS (port 320h decode) | ? | predicted — from decode logic, no ISA continuity expected |
| 6 | 39 | drive activity (LED) | ? | predicted |
| 5 | — | — | +5V | extra power beyond XTA's 40 pins |
| 4 | — | — | +5V | extra power |
| 3 | — | — | +12V | extra power |
| 2 | — | — | +12V | extra power |
| 1 | — | — | +12V | extra power |

So the connector looks like **the XTA 40-pin signal layout plus 5 power pins (and their
5 grounds)**. The drive would get power through the same connector.

## Confirmation from the BIOS

The Explorer BIOS uses port 322h (XT hard-disk controller status, base 320h) and contains
a Miniscribe low-level formatter for the M8225/M8450 XT-interface drives
([rom-findings.md](rom-findings.md)). That supports the XTA reading of this connector.

## Caveats

- XTA pins 21 (AEN), 27 (/DACK3), 29 (DRQ3), 31 (IRQ5) and the data pins 3–17 are
  confirmed by [DOS Days — XT-IDE vs IDE](https://www.dosdays.co.uk/topics/xt_ide_vs_ide.php).
  The /RESET, /IOW, /IOR, A0, A1, /CS and LED assignments are from memory and should be
  checked against a primary XTA reference (e.g. a drive manual or XTA controller schematic).
- If AEN, /IOR, /IOW, /DACK3, A0 and A1 do not beep through to ISA, look for a
  74LS244/245 buffer near the connector; they are probably buffered.
- Position 25: test for an inverted copy of RESET DRV (ISA B2) — low while RESET DRV is high.
