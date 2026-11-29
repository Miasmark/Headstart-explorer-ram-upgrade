#!/usr/bin/env python3
"""Copy file dates/times from a FAT12 disk image's root directory into a romdisk manifest.
Usage: manifest_dates.py <manifest.json> <disk.img> NAME.EXT [NAME.EXT ...]
Also drops any kept slack bytes for those files (their content changes)."""
import json, struct, sys
man_path, img_path, *names = sys.argv[1:]
man = json.load(open(man_path)); img = open(img_path, 'rb').read()
bps, spc, rsv, nf, nroot = struct.unpack_from('<HBHBH', img, 11); spf = struct.unpack_from('<H', img, 22)[0]
root = (rsv + nf * spf) * bps; disk = {}
for i in range(nroot):
    e = img[root + 32 * i: root + 32 * i + 32]
    if e[0] == 0: break
    if e[0] == 0xE5 or e[11] & 0x08: continue
    n = e[:8].decode('cp437').rstrip() + '.' + e[8:11].decode('cp437').rstrip()
    disk[n] = struct.unpack_from('<HH', e, 22)
for e in man['entries']:
    if e.get('file') in names:
        if e['file'] not in disk: sys.exit(f"{e['file']} not on {img_path}")
        e['time'], e['date'] = disk[e['file']]; e.pop('slack', None)
json.dump(man, open(man_path, 'w'), indent=1)
print(f"dates copied for {len(names)} files")
