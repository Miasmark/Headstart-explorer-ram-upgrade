#!/usr/bin/env python3
"""Build HeadStart Explorer ROM-disk images (ROMDOS 1.0, EX105 ROM layout).

The Explorer's three 128K ROMs form a 128K window at E0000-FFFFF, banked through I/O port
298h (docs/rom-findings.md). Every bank starts with the same ROMDOS header and code
(offsets 0-5FFh); ROM-disk sectors start at offset 600h of each bank:

    bank 0 (IC03): 189 sectors, then the BIOS at 18000h-1FFFFh (F8000-FFFFF)
    bank 1 (IC04): 253 sectors
    bank 2 (IC05): 253 sectors

This script contains no ROM content. The ROMDOS code and the BIOS are always taken from
the owner's own dumps, given on the command line.

    extract   dumps -> files + manifest.json
    build     dumps (code, BIOS) + files dir + manifest.json -> chip images, flash image,
              disk image
    selftest  extract then build, and require byte-identical chips

Outputs of build:
    IC03.bin, IC04.bin, IC05.bin   128K each, chip address order (for 27C010 / SST39SF010A)
    SST39SF040_miniboard.bin       512K for the one-flash miniboard (docs/rom-replacement.md):
                                   00000h unused (FF), 20000h IC05, 40000h IC04, 60000h IC03
    romdisk.img                    the FAT12 ROM disk on its own
"""
import argparse
import json
import os
import struct
import sys
import tempfile

BANK_SIZE = 0x20000
DISK_OFF = 0x600              # disk sectors start here in every bank
SEC = 512
BANK_SECTORS = (189, 253, 253)
CAPACITY = sum(BANK_SECTORS)  # 695
BIOS_OFF = 0x18000            # in bank 0
CKSUM_BYTE = 0x5FF            # bank 0: makes the first 64K sum to 0 (option-ROM checksum)
# Geometry used by the ROMDOS INT 13h handler: 8 sectors/track, 1 head, cylinder <= 56h.
SPT, HEADS, MAX_CYL = 8, 1, 0x56
CHIPS = ("IC03", "IC04", "IC05")


def read_dumps(paths):
    banks = []
    for p in paths:
        d = open(p, "rb").read()
        if len(d) != BANK_SIZE:
            sys.exit(f"{p}: expected {BANK_SIZE} bytes, got {len(d)}")
        if d[:2] != b"\x55\xaa" or b"ROMDOS" not in d[:0x20]:
            sys.exit(f"{p}: no ROMDOS option-ROM header at offset 0")
        banks.append(d)
    return banks


def disk_from_banks(banks):
    return b"".join(b[DISK_OFF:DISK_OFF + n * SEC] for b, n in zip(banks, BANK_SECTORS))


def bpb(disk):
    (bps, spc, rsv, nfats, nroot, total, media, spf, spt, heads,
     hidden) = struct.unpack_from("<HBHBHHBHHHH", disk, 11)
    return dict(bps=bps, spc=spc, rsv=rsv, nfats=nfats, nroot=nroot, total=total,
                media=media, spf=spf, spt=spt, heads=heads, hidden=hidden)


def layout(p):
    root = p["rsv"] + p["nfats"] * p["spf"]
    data = root + p["nroot"] * 32 // SEC
    return root, data


def fat12_get(fat, c):
    o = c * 3 // 2
    v = fat[o] | fat[o + 1] << 8
    return v >> 4 if c & 1 else v & 0xFFF


def fat12_set(fat, c, v):
    o = c * 3 // 2
    if c & 1:
        fat[o] = (fat[o] & 0x0F) | ((v << 4) & 0xF0)
        fat[o + 1] = (v >> 4) & 0xFF
    else:
        fat[o] = v & 0xFF
        fat[o + 1] = (fat[o + 1] & 0xF0) | ((v >> 8) & 0x0F)


# ------------------------------------------------------------------ extract
def cmd_extract(a):
    banks = read_dumps([a.ic03, a.ic04, a.ic05])
    disk = disk_from_banks(banks)
    p = bpb(disk)
    if p["bps"] != SEC or p["spc"] != 1:
        sys.exit("unexpected boot sector (bank 0 offset 600h)")
    root, data = layout(p)
    fat = disk[p["rsv"] * SEC:(p["rsv"] + p["spf"]) * SEC]
    os.makedirs(a.out, exist_ok=True)
    entries = []
    for i in range(p["nroot"]):
        e = disk[root * SEC + 32 * i: root * SEC + 32 * i + 32]
        if e[0] == 0:
            break
        name = e[:8].decode("cp437").rstrip()
        ext = e[8:11].decode("cp437").rstrip()
        attr = e[11]
        t, dt, cl, size = struct.unpack_from("<HHHI", e, 22)
        ent = dict(raw_name=e[:11].hex(), attr=attr, time=t, date=dt, reserved=e[12:22].hex())
        if attr & 0x08:
            ent["label"] = True
        else:
            fname = name + ("." + ext if ext else "")
            chain, c = [], cl
            while 2 <= c < 0xFF8:
                chain.append(c)
                c = fat12_get(fat, c)
            raw = b"".join(disk[(data + c - 2) * SEC:(data + c - 1) * SEC] for c in chain)
            open(os.path.join(a.out, fname), "wb").write(raw[:size])
            slack = raw[size:]
            ent["file"] = fname
            if slack and set(slack) != {0xFF}:
                ent["slack"] = slack.hex()   # kept only when it is not plain FF fill
        entries.append(ent)
    man = dict(total_sectors=p["total"], entries=entries)
    json.dump(man, open(os.path.join(a.out, "manifest.json"), "w"), indent=1)
    print(f"extracted {sum('file' in e for e in entries)} files, total_sectors={p['total']}")


# ------------------------------------------------------------------ build
def build(banks_in, files_dir, man, total=None):
    disk_in = disk_from_banks(banks_in)
    p = bpb(disk_in)
    root, data = layout(p)
    nroot = p["nroot"]

    # lay the files out contiguously, in manifest order
    contents, need = [], 0
    for e in man["entries"]:
        if e.get("label"):
            contents.append(None)
            continue
        d = open(os.path.join(files_dir, e["file"]), "rb").read()
        contents.append(d)
        need += max(1, -(-len(d) // SEC))
    used = data + need
    if total is None:
        total = man.get("total_sectors") or used
        total = max(total, used)
    if total > CAPACITY:
        sys.exit(f"needs {total} sectors, the three banks hold {CAPACITY} "
                 f"({total - CAPACITY} too many)")
    if total > (MAX_CYL + 1) * SPT * HEADS:
        sys.exit("beyond the cylinder range ROMDOS accepts")
    names = [e.get("file") for e in man["entries"] if not e.get("label")]
    if names[:2] != ["IO.SYS", "MSDOS.SYS"]:
        print("warning: IO.SYS and MSDOS.SYS should be the first two files (DOS 3.x boot)")

    disk = bytearray(b"\xFF" * (CAPACITY * SEC))
    boot = bytearray(disk_in[:SEC])
    struct.pack_into("<H", boot, 19, total)
    disk[:SEC] = boot
    fat = bytearray(p["spf"] * SEC)
    fat[0], fat[1], fat[2] = p["media"], 0xFF, 0xFF
    rootdir = bytearray(nroot * 32)
    cl = 2
    for i, (e, d) in enumerate(zip(man["entries"], contents)):
        ent = bytearray(32)
        ent[:11] = bytes.fromhex(e["raw_name"])
        ent[11] = e["attr"]
        ent[12:22] = bytes.fromhex(e.get("reserved", "00" * 10))
        if d is None:
            struct.pack_into("<HHHI", ent, 22, e["time"], e["date"], 0, 0)
        else:
            n = max(1, -(-len(d) // SEC))
            struct.pack_into("<HHHI", ent, 22, e["time"], e["date"], cl if d else 0, len(d))
            for k in range(n):
                fat12_set(fat, cl + k, cl + k + 1 if k < n - 1 else 0xFFF)
            sec = data + cl - 2
            blob = bytearray(d)
            slack = bytes.fromhex(e["slack"]) if "slack" in e else b""
            pad = n * SEC - len(blob)
            blob += (slack if len(slack) == pad else b"\xFF" * pad)
            disk[sec * SEC:(sec + n) * SEC] = blob
            cl += n
        rootdir[32 * i:32 * i + 32] = ent
    for k in range(p["nfats"]):
        o = (p["rsv"] + k * p["spf"]) * SEC
        disk[o:o + len(fat)] = fat
    disk[root * SEC:root * SEC + len(rootdir)] = rootdir

    # split into banks: code/header from the dumps, disk sectors, BIOS in bank 0
    banks, s = [], 0
    for b_in, n in zip(banks_in, BANK_SECTORS):
        b = bytearray(b"\xFF" * BANK_SIZE)
        b[:DISK_OFF] = b_in[:DISK_OFF]
        b[DISK_OFF:DISK_OFF + n * SEC] = disk[s * SEC:(s + n) * SEC]
        s += n
        banks.append(b)
    banks[0][BIOS_OFF:] = banks_in[0][BIOS_OFF:]
    banks[0][CKSUM_BYTE] = 0
    banks[0][CKSUM_BYTE] = (-sum(banks[0][:0x10000])) & 0xFF
    return [bytes(b) for b in banks], bytes(disk[:total * SEC]), (total, used)


def verify(banks, files_dir, man):
    """Read the files back through the bank rule and the FAT and compare."""
    disk = disk_from_banks(banks)
    p = bpb(disk)
    root, data = layout(p)
    fat = disk[p["rsv"] * SEC:(p["rsv"] + p["spf"]) * SEC]
    bad = 0
    for i, e in enumerate(man["entries"]):
        if e.get("label"):
            continue
        ent = disk[root * SEC + 32 * i: root * SEC + 32 * i + 32]
        cl, size = struct.unpack_from("<HI", ent, 26)
        raw, c = b"", cl
        while 2 <= c < 0xFF8:
            raw += disk[(data + c - 2) * SEC:(data + c - 1) * SEC]
            c = fat12_get(fat, c)
        want = open(os.path.join(files_dir, e["file"]), "rb").read()
        if raw[:size] != want:
            print("  MISMATCH", e["file"])
            bad += 1
    if sum(banks[0][:0x10000]) & 0xFF:
        print("  bank 0 checksum not zero")
        bad += 1
    return bad


def cmd_build(a):
    banks_in = read_dumps([a.ic03, a.ic04, a.ic05])
    man = json.load(open(a.manifest))
    banks, disk, (total, used) = build(banks_in, a.files, man, a.total)
    if verify(banks, a.files, man):
        sys.exit("verification failed")
    os.makedirs(a.out, exist_ok=True)
    for name, b in zip(CHIPS, banks):
        open(os.path.join(a.out, name + ".bin"), "wb").write(b)
    flash = b"\xFF" * BANK_SIZE + banks[2] + banks[1] + banks[0]
    open(os.path.join(a.out, "SST39SF040_miniboard.bin"), "wb").write(flash)
    open(os.path.join(a.out, "romdisk.img"), "wb").write(disk)
    print(f"built: files and directory use {used} of {CAPACITY} sectors ({CAPACITY - used} free); "
          f"boot sector size {total}; files verified; bank 0 checksum fixed")


def cmd_selftest(a):
    banks_in = read_dumps([a.ic03, a.ic04, a.ic05])
    with tempfile.TemporaryDirectory() as t:
        ns = argparse.Namespace(ic03=a.ic03, ic04=a.ic04, ic05=a.ic05, out=t)
        cmd_extract(ns)
        man = json.load(open(os.path.join(t, "manifest.json")))
        banks, _, _ = build(banks_in, t, man, None)
        ok = True
        for name, b, b_in in zip(CHIPS, banks, banks_in):
            diff = [i for i in range(BANK_SIZE) if b[i] != b_in[i]]
            print(f"{name}: {'identical' if not diff else f'{len(diff)} bytes differ, first at {diff[0]:05X}h'}")
            ok &= not diff
        ok &= verify(banks, t, man) == 0
    print("SELFTEST PASS" if ok else "SELFTEST FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("extract", "build", "selftest"):
        s = sub.add_parser(name)
        s.add_argument("--ic03", required=True, help="128K dump of IC03 (bank 0 + BIOS)")
        s.add_argument("--ic04", required=True, help="128K dump of IC04 (bank 1)")
        s.add_argument("--ic05", required=True, help="128K dump of IC05 (bank 2)")
        if name == "extract":
            s.add_argument("--out", required=True, help="directory for the files and manifest.json")
        if name == "build":
            s.add_argument("--files", required=True, help="directory with the files to place")
            s.add_argument("--manifest", required=True, help="manifest.json (order, attributes, dates)")
            s.add_argument("--out", required=True, help="output directory")
            s.add_argument("--total", type=int, help="total sectors (default: as in the manifest, or what is needed)")
    a = ap.parse_args()
    if a.cmd == "extract":
        cmd_extract(a)
    elif a.cmd == "build":
        cmd_build(a)
    else:
        sys.exit(cmd_selftest(a))


if __name__ == "__main__":
    main()
