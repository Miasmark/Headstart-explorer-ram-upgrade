# RAM Pac clone in 74HCT logic + SRAM (compatible version)

Status 2026-11-29: netlist written and simulated (`hdl/rampac74/`); no schematic or PCB yet.
Scope: the original pack's functions only — 640K conventional memory and the 16K window
at DC000 banked by port 208h. No EMS (see "Adding EMS").

## Why this works with plain logic

The original pack is a slave of the motherboard's DRAM controller: /RAS (B16), /CAS (B11)
and a timing edge (B17) come from the motherboard ([memory-connector.md](memory-connector.md)).
With SRAM there are no strobes to follow and no address multiplexing, so the board only
needs to decode addresses, hold the 3-bit bank number, and steer three address lines.

## Parts

| Ref | Part | Job |
|---|---|---|
| U1 | 74HCT138 | A19–A17 decode: /Y4 = 80000–9FFFF, /Y6 = C0000–DFFFF |
| U2 | 74HCT20 | /X = NAND(A16, A15, A14, EN): the DC000–DFFFF part of C0000–DFFFF, only when enabled |
| U3 | 74HCT32 | /PB = /Y6 OR /X; 245 enable; A2 OR A1 OR A0 for the full port decode |
| U4 | 74HCT08 | /CE = /CONV AND /PB (either window); idle = /MEMR AND /MEMW |
| U5 | 74HCT245 | data buffer, DIR = /MEMR |
| U6 | 74HCT688 | port 208h: {A9..A3, AEN} = 1000001, 0, enabled by A2 = A1 = A0 = 0 |
| U7 | 74HCT173 | bank register {D7, D2, D1, D0} -> {EN, B2, B1, B0}, clocked at the end of /IOW, cleared by RESET DRV |
| U8 | 74HCT157 | SRAM A14–A17: window -> {1, B2, B1, B0}; otherwise {0, A16, A15, A14} |
| U9 | AS6C4008-55 | 512K x 8 SRAM, 5 V (256K used; A18 tied low) |
| C | 0.1 µF x 9, 10 µF x 1 | decoupling, bulk |

Logic family: **74HCT** (or 74AHCT), not LS: same TTL-compatible inputs, far lower power,
and still made. Every input is driven directly from the edge connector.

## Memory map

| CPU address | Condition | SRAM address |
|---|---|---|
| 80000–9FFFF | always | 00000–1FFFF (A17 = 0, A16–A14 = bus) |
| DC000–DFFFF | port 208h bit 7 = 1 | 20000–3FFFF: A17 = 1, A16–A14 = bank (bits 2–0), A13–A0 = bus |

Memory decode ignores AEN, so DMA (floppy) reaches the SRAM. The bank register is clear
(window off) after RESET DRV; warm boots (Ctrl-Alt-Del) keep it, as the software writes
208h before every use anyway.

## Netlist (pin numbers from the standard pinouts — check each datasheet)

```
U1 74HCT138  1 A=A17  2 B=A18  3 C=A19  4 /G2A=GND  5 /G2B=GND  6 G1=VCC
             11 /Y4=/CONV  9 /Y6=/C0DF   (other outputs unused)   8 GND  16 VCC
U2 74HCT20   1 1A=A16  2 1B=A15  4 1C=A14  5 1D=EN  6 1Y=/X
             9,10,12,13 (gate 2 inputs)=VCC  8 2Y=nc            7 GND  14 VCC
U3 74HCT32   1 1A=A2   2 1B=A1   3 1Y=A21
             4 2A=/C0DF 5 2B=/X  6 2Y=/PB
             9 3A=/CE  10 3B=IDLE 8 3Y=/G245
            12 4A=A21  13 4B=A0  11 4Y=/G688                     7 GND  14 VCC
U4 74HCT08   1 1A=/CONV 2 1B=/PB 3 1Y=/CE
             4 2A=/MEMR 5 2B=/MEMW 6 2Y=IDLE
             9,10,12,13 (gates 3,4 inputs)=GND                    7 GND  14 VCC
U5 74HCT245  1 DIR=/MEMR  19 /OE=/G245
             A1..A8 (2..9) = D0..D7 (edge)   B1..B8 (18..11) = SD0..SD7 (SRAM)   10 GND  20 VCC
U6 74HCT688  1 /G=/G688  19 /P=Q=/SEL208
             P0 2=AEN   Q0 3=GND     P1 4=A3  Q1 5=VCC    P2 6=A4  Q2 7=GND
             P3 8=A5    Q3 9=GND     P4 11=A6 Q4 12=GND   P5 13=A7 Q5 14=GND
             P6 15=A8   Q6 16=GND    P7 17=A9 Q7 18=VCC                    10 GND  20 VCC
U7 74HCT173  14 D0=D0  13 D1=D1  12 D2=D2  11 D3=D7    7 CP=/IOW
             9 /IE1=/SEL208  10 /IE2=GND  15 MR=RESET  1 M=GND  2 N=GND
             3 Q0=B0  4 Q1=B1  5 Q2=B2  6 Q3=EN                            8 GND  16 VCC
U8 74HCT157  1 S=/PB  15 /E=GND
             2 1I0=B0   3 1I1=A14  4 1Y=SA14
             5 2I0=B1   6 2I1=A15  7 2Y=SA15
            11 3I0=B2  10 3I1=A16  9 3Y=SA16
            14 4I0=VCC 13 4I1=GND 12 4Y=SA17                             8 GND  16 VCC
U9 AS6C4008  A0..A13 = bus A0..A13   A14..A17 = SA14..SA17   A18 (pin 1) = GND
             22 /CE=/CE  24 /OE=/MEMR  29 /WE=/MEMW  DQ0..DQ7 = SD0..SD7   16 VSS  32 VCC
Edge connector used: A0–A19, D0–D7, AEN, /SMEMR, /SMEMW, /IOW, RESET DRV, +5 V, GND.
Not used: /IOR, IOCHRDY, CLK, /DACK0, B10, B11, B15–B18 (B12, B14 unused on the original too).
```

## Simulation (`hdl/rampac74/`, `sh hdl/rampac74/run.sh`)

Each package is a Verilog model with estimated worst-case 74HCT delays (138/688/173:
35 ns, 157: 30 ns, gates: 25 ns, 245: 25 ns data / 35 ns enable) and the SRAM checks its
own read (tAA/tACE 55 ns, tOE 30 ns) and write (tDW 25 ns) timing. The bench (same style
as the FPGA one) has tests T1–T4, T6–T9 and a bus-contention monitor.

| Run | Result | Shows |
|---|---|---|
| main | **all tests pass** | |
| `MUT_688_NOAEN` (AEN ignored in the port decode) | fails T7 | the bench catches DMA cycles writing the register |
| `MUT_157_ALIAS` (bank bits B1 and B0 shorted) | fails T3, T4, T9 | banks that overlap are caught |
| `MUT_CONV_Y5` (conventional window decoded at A0000) | fails T1, T3, T4, T6, T8 | |
| `SLOW_SRAM` (250 ns SRAM) | fails T9 (10 MHz) | the timing checks work |

**Read timing margins** (data settled on the connector before the bench samples it, 2 bus
clocks after /MEMR falls): **309 ns at 4.77 MHz, 90 ns at 10 MHz**. A real 8088 also
needs its data set-up time and sees /MEMR some tens of ns into T2 [estimate], which leaves
several tens of ns at 10 MHz with these pessimistic figures. Using 74AHCT in the read path
(U3, U4, U5) would roughly halve the logic delays if more margin is wanted.

Bench details that came up:
- The 74HCT173's master reset must be modelled level-sensitive (it holds the register
  clear while MR is high).
- After power-on the bank register is random until RESET DRV; the bench asserts RESET
  after start-up, as the hardware does.
- Reversing the order of the bank bits is *not* a fault: software cannot tell which
  physical 16K holds which bank.

## Adding EMS later

Two 74HCT670 (4 x 4 register files) as page registers, a second 688 for 260h–263h, a frame
decode, a 74HCT257 to share SRAM A14 up, a 74HCT139 and more AS6C4008 chips: roughly
double the board. Or replace U1–U4 and U6 with an ATF22V10C (5 V, programmable on the
T56). Decide after the space measurements.

## Fit in the cartridge

Board area about 4,800 mm² ([ram-pac-board.md](ram-pac-board.md)). Through-hole, the nine
packages take about 2,650 mm² of footprint (4 x DIP-16, 3 x DIP-14, 2 x DIP-20, one
600-mil DIP-32), comparable to the original's nine DIPs: a 2-layer board as the original.
In SMD it needs about a third of that, which leaves room for the EMS add-on. Height:
about 8 mm above the board at the shell's thickest point [estimate], so DIPs soldered
directly (4.5–5 mm) are fine; DIPs in sockets (8–9 mm) only where the shell is deepest.
Nothing tall on the underside (about 3 mm).

## Open points

- **B15** (original PAL pin 13): if the motherboard expects the pack to drive it, this
  board must drive it too. Check with the pack removed whether the motherboard drives it.
- Check every pin number against the chosen manufacturers' datasheets before layout.
