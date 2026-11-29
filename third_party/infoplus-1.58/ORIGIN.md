# InfoPlus 1.58 (third-party, public domain)

Unmodified copy, kept as the starting point for an Explorer hardware-scan tool
([docs/scan-tools.md](../../docs/scan-tools.md)). Changes we make go elsewhere or are
marked as ours.

- Author: Andrew Rossmann, 9/17/1993 ("1.58 alpha", the last version). Based on Steve
  Grant's SYSID 4.44.
- Licence, from INFOPLUS.DOC: "Version 1.58 alpha Released to the public domain." From
  Steve Grant (SYSID): "Both the source and object code of SYSID are hereby released into
  the public domain. Neither version carries any warranty, expressed or implied, of
  merchantability or fitness for a particular purpose." The author's change history:
  "All of my versions WILL ALWAYS continue to contain the source code, and WILL ALWAYS be
  public domain!!"
- Archives (supplied by the owner, 2026-11-29):

  | Archive | Contents | sha256 |
  |---|---|---|
  | `ifp1s158.zip` | source (`source/`, 58 files) | `6a935825dc439b9b229a34a30c8243fd9ab155d7835cdfa4630b6d3abfecb6e1` |
  | `ifp1p158.zip` | program and docs (`program/`, 10 files) | `d73299456e5e443e3f08664bedb0898dbb0fde4def99900e3994d37130b1a8b7` |

## Notes for the Explorer (2026-11-29, from reading the source; not run yet)

- Built with Turbo Pascal 6.0 + Turbo Assembler 2.0. No `{$G+}`: compiled as 8086 code.
  `INFOPLUS.ASM` has 286/386 sections that are used after CPU detection only.
- Runs on "PC/XT/AT- and PS/2-class machines … DOS versions 3.0 and later".
- Report to a file: `INFOPLUS NV AP:A:\INFOPLUS.TXT` (all pages; `NV` skips VGA chipset
  probing).
- **Caution:** page 8 (sound) writes to ports 216h–266h (Sound Blaster / GUS probes) and
  page 7 to the joystick port 201h. The Explorer's own ports include 208h, 213h, 24Fh,
  25Ch/25Dh, 298h, 29Eh/29Fh, 2C0h, 2E8h; how fully they are decoded is unknown, so skip
  page 8 until a switch to do so exists (AutoPrint runs every page).
- Rebuilding: Turbo Pascal 6 (not free); Free Pascal's i8086-msdos target in TP mode may
  work with changes (4 inline `asm` blocks, the OMF `INFOPLUS.OBJ`, the Graph unit on one
  page); or reuse its techniques in a small Open Watcom C tool.
