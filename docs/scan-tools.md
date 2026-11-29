# Hardware-scan tools for the Explorer (survey, 2026-11-29)

Goal: a DOS program that records the Explorer's upper-memory map, ROMs, BIOS data and
HeadStart settings to a file (e.g. on the PicoMEM 2's SD-card drive), to settle where an
EMS frame or an XT-IDE ROM can go. Checked for an existing free tool before writing one.

| Tool | Licence | Fit |
|---|---|---|
| **InfoPlus 1.58** (Andrew Rossmann, 9/17/1993; based on Steve Grant's public-domain SYSID 4.44) | **Public domain** — changelog: "All of my versions WILL ALWAYS continue to contain the source code, and WILL ALWAYS be public domain!!" [snippet; exact 1.58 wording to confirm from INFOPLUS.DOC] | **Best starting point.** Option-ROM scan at 2K boundaries with sizes; memory (conventional, EMS, XMS, UMB); CMOS; serial ports; drives, partitions, boot record; video; DOS internals. `AP <file>` writes all pages to a file. Source: Turbo Pascal 6 + MASM (`IFP1S158.ZIP`); program: `IFP1P158.ZIP`. 8088 support not stated (detailed machine info "only on an AT or better"). |
| SYSLORE (dd86k, 2023, github.com/dd86k/syslore) | Clear BSD | CPU/FPU identification only (8086–486). Not a scanner. |
| HWiNFO16 | closed freeware | Supports 8088; `HWINFO -r` writes `HWiNFO.LOG`. Run-only. |
| MSD (Microsoft Diagnostics) | proprietary | Upper-memory map, report file. Run-only. |
| CTMAP | not stated | Upper-memory map. |

Missing everywhere (to add to InfoPlus as an Explorer page): HeadStart settings via the
INT 15h "VT" interface, the port 208h / DC000 window test, the ROMDOS window and bank
count, a free-space verdict for an EMS frame, the PicoMEM's ROM and ports, and a list of
ports known to be unsafe to read (2E8h/25Dh sequence).

Status: the InfoPlus archives could not be fetched from this session (the mirrors'
connections were dropped by the session's network proxy); the owner will upload them.
Then: confirm the licence text, add the source here with its origin, try building with
Free Pascal's i8086 DOS target (Turbo Pascal 6 is not free), add the Explorer page.
