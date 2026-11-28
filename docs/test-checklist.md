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

## Motherboard HDD connector (see hdd-connector-xta.md)

- [ ] Pos 25: inverted RESET DRV? (scope/logic probe at power-on)
- [ ] Pos 15 AEN, 14 /IOW, 13 /IOR, 12 /DACK3, 9 A1, 8 A0 — direct or via a buffer?
- [ ] Pos 7: pulses low on I/O access to 320h–323h? (e.g. `DEBUG`: `I 320` repeatedly)
- [ ] Pos 6: drive activity LED?

## Software / system

- [ ] Memory reported with and without the pack (BIOS, GUI, `MEM`, `CHKDSK`).
- [ ] `DEBUG` write/read test of segments 8000, 9000, C000–E000 with and without the pack.
- [ ] Manual: printer caching section — any driver name or segment address?
- [ ] Does the GUI's hardware picture change with the pack in/out? (identifies the
      presence line once the unknown pins are probed)

## Later

- [ ] Read / reverse-engineer U5 equations (programmer read if unprotected, otherwise
      exhaustive input sweep, e.g. DuPAL).
- [ ] Draw the schematic and the PCB (KiCad).
- [ ] Decide: faithful DRAM clone vs. SRAM (e.g. AS6C4008) + GAL16V8 version.
