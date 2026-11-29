# Expansion options: what each idea would take

Status 2026-11-29. "Measured" means run in this repo (bench or fit), "estimate" means
inference, "snippet" means search-result text only, not yet checked against a primary
source.

## Summary

| Idea | Where | Cost | Verdict |
|---|---|---|---|
| RAM Pac clone: 640K + DC000 window (port 208h) | RAM Pac FPGA | **measured: 53 LUT4, 92 FF** incl. EMS registers | Do it — bench passes, fits with lots of room |
| LIM EMS, zero wait states | RAM Pac FPGA + 2 MB SRAM | included above; 1792K EMS with one CY62167 | Do it |
| Option ROM (XT-IDE Universal BIOS) in block RAM | RAM Pac FPGA | 8 KB = all 8 EBR of the -2000HC; the -1200HC has only 7 | Drop — the free ISA slot is the better place |
| CompactFlash / XT-IDE glue | RAM Pac | small logic, but a CF socket needs space the cartridge does not have | Drop — use the ISA slot |
| OPL2 (AdLib) | RAM Pac FPGA | **measured before LUT mapping: about 2,020 FF + about 3,100 gates**; the -2000HC has 2,112 FF in total | Does not fit the -2000HC with the RAM Pac logic; needs a larger device or shift registers moved into EBR, plus an audio path out of the cartridge. Not recommended here |
| RP2350 instead of FPGA + SRAM | RAM Pac | firmware-heavy; see below | Possible and possibly smaller, but riskier; keep as plan B |
| Disk, network, sound | **free 8-bit ISA slot** | a PicoMEM 2 (owned) or an XT-IDE card | Recommended — see "The ISA slot" |

## RAM Pac FPGA (measured)

Source: `hdl/rampac/` — `rampac_top.v`, bench `tb_rampac.v`, `run.sh`, `fit.sh`,
results in `hdl/rampac/runs.log`.

- Bench: 9 tests (reset state, the GUI's detection sequence, the 8 print-buffer banks,
  conventional memory, EMS mapping, DMA with AEN high, all 1024 I/O ports x AEN, no
  answer outside the windows, a 10 MHz bus pass) with a bus-contention monitor.
  **All pass**; 3 negative controls fail as they must.
- The bench caught a real decode bug in the first draft: `A19 & !A18` also covers
  A0000–BFFFF (video). The conventional window is `A19 & !A18 & !A17`. Fixed in the
  HDL and in the design docs; the third negative control keeps it caught.
- Fit (open flow, **LCMXO2-1200HC-4TG100C as a stand-in**: the open flow has no -2000HC
  database): 54 of 1,280 LUT (4%), 92 FF, 45 I/O, internal oscillator at 53.2 MHz
  (Fmax 134.8–150.6 MHz). On the -2000HC that is under 3% of the logic.
- Address-to-SRAM-page path inside the FPGA: 10.4–12.0 ns depending on placement (nextpnr). With buffers and a
  45 ns SRAM a read completes in well under 100 ns [estimate], against /MEMR low for
  about 400 ns at 4.77 MHz and about 200 ns at 10 MHz.
- Not done yet: a Diamond build on the real -2000HC, a pin plan (LPF), and timing with
  real pins.

## OPL2 in the FPGA (measured, partial)

- Core: jtopl (jotego, GPL-3.0), commit `da13e94820d037d5818ee9e7701556f9371581b6`,
  cloned to scratch only (not in this repo).
- yosys `synth_lattice -family xo2` up to LUT mapping: about 2,023 flip-flops,
  about 3,100 two-input gates and muxes, 130 CCU2D, 2 DP8KC. The LUT mapper (ABC9)
  in the YoWASP build stopped without a result on a design this size, so there is no
  final LUT count.
- The -2000HC has 2,112 flip-flops; with the RAM Pac's 92 the total is just over.
  The owner's 7800 cart moved the jt51 core's long shift registers into block RAM and
  cut its flip-flops by more than half; the same trick would probably apply to jtopl
  [estimate].
- It also needs an audio DAC or PWM output, a filter, and a jack or cable out of the
  cartridge. Given the space, sound belongs in the ISA slot (PicoMEM 2, below).

## RP2350 instead of FPGA + SRAM

The PicoMEM approach: an RP2350 watches the bus with PIO and answers from its own memory.

| | FPGA + SRAM (current design) | RP2350B (+ QSPI PSRAM) |
|---|---|---|
| 256K original functions | SRAM, zero wait states | RP2350 internal SRAM (520 KB): PicoMEM serves 128K from the RP2040's internal SRAM with no wait states [snippet], and 256K is reported on a Pico Plus 2 [snippet] |
| EMS | SRAM, zero wait states | QSPI PSRAM: the PicoMEM README says at least 6 wait states [snippet], one forum post says 1 or none on some PCs [snippet]; needs IOCHRDY (on the connector) |
| Inputs at 5 V | 74LVC244 buffers | RP2350 GPIO are 5 V tolerant, hard 5.5 V ceiling, no clamp; the Trackstar E1 design fits 33 Ω series resistors [source: trackstar-clone notes/expansion/E1_universal_rp2350.md:80] |
| Data bus | 74LVC245 | a '245 still advisable for drive strength and protection [estimate] |
| Pins | FPGA: about 45 | about 36 GPIO of the RP2350B's 48 [estimate] |
| Parts | FPGA, SRAM, 4–5 LVC, LDO | RP2350B (or RP2354B with flash inside), PSRAM, crystal, core regulator inductor, 1 LVC245, LDO |
| Size | TQFP-100 (16 x 16) + TSOP-48 (12 x 18) | QFN-80 (10 x 10) + SOIC/USON PSRAM: probably smaller [estimate] |
| Risk | logic is simple and already passes the bench | correctness depends on PIO/DMA response time per bus cycle; must be ready before the BIOS sizes memory |
| Extras | fixed by the FPGA size | firmware-defined (sound, etc.), within pins and space |
| Reuse | Trackstar's MachXO2 flow | the owner's PicoMEM 2 knowledge; FreddyV's PicoMEM code (check its licence before reusing anything) |

Verdict: the FPGA design is the safer first build and is already verified in simulation.
An RP2350 version is plan B, worth it if the space measurements are very tight or if
firmware-defined extras become important. A PicoMEM 2 in the ISA slot can show
what the RP2350 approach does on this exact machine before committing to it.

## The ISA slot

Using the one free 8-bit slot for disk, network and sound, and the RAM Pac connector for
memory, uses both slots fully.

**PicoMEM 2 (owned)** — features reported for PicoMEM: BIOS-level disk emulation from
image files on SD (two floppies, up to four hard disks) [snippet], EMS through the Lo-tech
driver [snippet], 128K zero-wait RAM [snippet], AdLib/Tandy/CMS (PicoMEM 1 needs an I2S
PCM5102 DAC) [snippet], NE2000 over WiFi [snippet]. Check the PicoMEM 2 README itself
before relying on any of this.

**Or a dedicated XT-IDE / XT-CF card** with the XT-IDE Universal BIOS.

**Conflicts to rule out (UMA and I/O survey in test-checklist.md):**

| Resource | Explorer / RAM Pac uses | Slot card must avoid |
|---|---|---|
| Memory | DC000–DFFFF (pack window), E0000–FFFFF (ROMDOS window + BIOS), EMS frame (C0000 planned), video, any XTA ROM | its option ROM segment |
| I/O | 208h, 298h (ROM bank), 29Eh/29Fh, 24Fh, 25Ch/25Dh, 2C0h, 2E8h, 213h, 300h (BIOS diagnostic path), XT hard disk 320h–323h (BIOS uses 322h), EMS registers (260h–263h planned) | its base port — avoid 300h, the usual XT-IDE default |
| IRQ / DMA | XTA uses IRQ5 / DMA3 (XTA convention); serial, printer, mouse | NE2000 IRQ, disk IRQ (XT-IDE can poll) |
| EMS | only one LIM driver can run | use the RAM Pac's EMS (zero wait) **or** the PicoMEM's, not both; never put both on 260h |

## Next steps

1. Owner: upper-memory and I/O survey (DEBUG), space measurements, RESET DRV length.
2. Pin plan and Diamond build for the -2000HC (the owner has Diamond for the Trackstar clone).
3. Check LTEMM's page-count handling with a 112-page pool.
4. Schematic and board outline once the measurements are in.
