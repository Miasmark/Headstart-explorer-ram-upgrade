# Test checklist

Tick items off and record results in the relevant doc (or the spreadsheet in `data/`).

## RAM Pac (card side, unpowered)

- [ ] Determine card orientation: which card side mates with motherboard row A and
      which with row B. GND/+5V contacts (row B pos 1, 2, 24, 25) should beep to
      U3 pin 10 (GND) / pin 20 (+5V).
- [ ] For each of the 50 contacts: is it connected? To which chip pin(s)?
- [ ] Specifically: are row B pos 10–12 and 14–18 (the unknown motherboard pins) used?
      Is any of them shorted to GND or +5V on the card (presence/ID strap)?
- [ ] Are /IOR, /IOW and IOCHRDY used by the card?
- [ ] Every U5 pin: what it connects to. Note pin 1 and pin 11 especially.
- [ ] U1/U2 pin 5: connected to anything?
- [ ] U6–U8: which A-lines feed each mux input, which outputs go to which DRAM pin,
      and which 3 channels are spare.
- [ ] U4 ('240): inputs and outputs.
- [ ] U9 ('74): clock, D, preset/clear sources, Q/Q̅ destinations.
- [ ] RP1–RP3: which nets they sit in series with.
- [ ] Peel U5 label carefully; photograph the markings.
- [ ] Measure PCB thickness, contact pitch, and board outline / mounting holes.

## Motherboard memory connector (unknown pins B10–B12, B14–B18)

- [ ] Unpowered: resistance of each to GND and to +5V (pull-up → input sense line).
- [ ] Powered, pack removed: logic level of each (high / low / toggling; scope if toggling).
- [ ] Powered, pack installed: which levels change.
- [ ] Follow the trace on the motherboard to the chip and pin each lands on
      (8255 PPI? chipset? buffer? PAL?).
- [ ] **Port 208h test (pack removed):** in DEBUG run `O 208 80`, `O 208 81`, `O 208 82`,
      `O 208 84`, `O 208 87`, `O 208 00`, checking the level of each unknown pin after
      each command. Pins that follow bits 0–2 (or bit 7) are bank/enable outputs from
      the motherboard.
- [ ] **Window select (pack removed):** scope/logic-probe the unknown pins while a
      DEBUG loop or `D DC00:0` reads the DC000–DFFFF window; compare with `D D800:0`
      and `D 8000:0`. A pin that pulses only for DC000–DFFFF (or 80000–9FFFF) is a
      motherboard-generated select.

## Motherboard HDD connector (see hdd-connector-xta.md)

- [ ] Pos 25: inverted RESET DRV? (scope/logic probe at power-on)
- [ ] Pos 15 AEN, 14 /IOW, 13 /IOR, 12 /DACK3, 9 A1, 8 A0 — direct or via a buffer?
- [ ] Pos 7: pulses low on I/O access to 320h–323h? (e.g. `DEBUG`: `I 320` repeatedly)
- [ ] Pos 6: drive activity LED?

## Software / system

- [ ] Memory reported with and without the pack (BIOS, GUI, `MEM`, `CHKDSK`).
- [ ] With the pack installed, reproduce the GUI's detection and bank switching in DEBUG:
      ```
      O 208 80
      E DC00:0 34 12
      D DC00:0 L2        -> 34 12
      O 208 81
      D DC00:0 L2        -> different (bank 1)
      O 208 80
      D DC00:0 L2        -> 34 12 again
      ```
      Repeat without the pack (expect FF FF).
- [ ] Does `O 208 00` (bit 7 clear) make the window disappear?
- [x] Other 128K is conventional memory: the pack is intended to give 640K.
- [ ] Optional sanity check: `MEM`/`CHKDSK` reports 640K with the pack, 512K without.
- [ ] Manual: printer caching section — any driver name or segment address?
- [ ] Does the GUI's hardware picture change with the pack in/out? (identifies the
      presence line once the unknown pins are probed)

## For the SRAM + EMS design (see sram-ems-design.md)

- [ ] Upper-memory survey: in DEBUG, `D C000:0`, `C800:0`, `D000:0`, `D800:0`,
      `E000:0`, `E800:0`, `F000:0`. `55 AA` at offset 0 = option ROM; all `FF` = empty.
      Do it with and without the pack, and with the hard disk attached if available.
- [ ] Free I/O ports: `I 260` … `I 263` (default EMS registers) and `I 388` should
      read `FF`.
- [ ] Physical space inside the Explorer with the RAM Pac plugged in: where, and how much.
- [ ] Maximum component height inside the closed cartridge shell.
- [ ] Scope RESET DRV (connector row B pos 3) at power-on: how long it stays high
      (FPGA boot-time budget).
- [ ] Bus CLK frequency (row B pos 9).

## ROMs (see rom-findings.md)

- [ ] `D E000:0` in DEBUG shows the ROMDOS header (`55 AA 80 ... ROMDOS 1.0`).
- [x] Upper 64K of IC05.
- [ ] Both halves of IC04 (27C512 type, pin 22 low then high).
- [ ] BIOS EPROM (IC03) dump.

## Later

- [ ] Read / reverse-engineer U5 equations (programmer read if unprotected, otherwise
      exhaustive input sweep, e.g. DuPAL).
- [ ] Draw the schematic and the PCB (KiCad).
- [ ] Decide: faithful DRAM clone vs. SRAM (e.g. AS6C4008) + GAL16V8 version.
