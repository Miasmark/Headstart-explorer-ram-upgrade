#!/usr/bin/env python3
"""Run EXPSCAN.COM in an emulated Explorer (Unicorn) and check what it does.

The machine: 1 MB of RAM; the ROMDOS/BIOS ROM window at E0000-FFFFF built from the
owner's own 128K dumps (bank 0 = IC03, 1 = IC04, 2 = IC05, switched by port 298h); the
RAM Pac window DC000-DFFFF banked by port 208h (bit 7 = on, 3 or 7 bank bits); a test
option ROM at C8000; optionally 16K of RAM at D4000; everything else in C0000-DFFFF
empty (reads FFh, ignores writes). DOS and BIOS services the program uses are emulated;
the BIOS's HeadStart settings read (far call to F000:99A1) is intercepted.

Checks: it exits normally; it touches no I/O port except 208h (and 298h with /R, ending
on bank 0); all memory and every window bank is unchanged afterwards (outside its own
segment); the report shows the expected window, bank count, ROMs and map.

Usage: test_expscan.py EXPSCAN.COM IC03.bin IC04.bin IC05.bin     (exit 0 = all pass)
Needs: pip install unicorn
"""
import sys, struct
from unicorn import *
from unicorn.x86_const import *

COM, IC03, IC04, IC05 = sys.argv[1:5]
prog = open(COM, 'rb').read()
banks_rom = [open(p, 'rb').read() for p in (IC03, IC04, IC05)]
PSP = 0x2000
SETTINGS = [0x0003, 0x0002, 0x0001] + [0] * 13          # made-up values for the test


def option_rom():
    r = bytearray(b'\xff' * 8192)
    r[0:3] = b'\x55\xaa\x10'
    r[3:6] = b'\xcb\x90\x90'
    name = b'TEST OPTION ROM v1'
    r[16:16 + len(name)] = name
    r[-1] = 0
    r[-1] = (-sum(r)) & 0xFF
    return bytes(r)


def run(args, nbanks, pack=True, ram_d4=False):
    mu = Uc(UC_ARCH_X86, UC_MODE_16)
    mu.mem_map(0, 0x100000)
    mem = bytearray(0x100000)
    mem[0xC0000:0xE0000] = b'\xff' * 0x20000
    mem[0xC8000:0xCA000] = option_rom()
    if ram_d4:
        mem[0xD4000:0xD8000] = bytes((i * 7) & 0xFF for i in range(0x4000))
    mem[0xE0000:0x100000] = banks_rom[0]
    # IVT: every vector points at an IRET in F000:FF53 (a plain location in the BIOS image)
    for n in range(256):
        mem[4 * n:4 * n + 4] = struct.pack('<HH', 0xFF53, 0xF000)
    psp = bytearray(256); psp[0:2] = b'\xcd\x20'; struct.pack_into('<H', psp, 2, 0xA000)
    tail = (' ' + args).encode('ascii')
    psp[0x80] = len(tail); psp[0x81:0x81 + len(tail)] = tail; psp[0x81 + len(tail)] = 13
    mem[PSP * 16:PSP * 16 + 256] = psp
    mem[PSP * 16 + 0x100:PSP * 16 + 0x100 + len(prog)] = prog
    # window banks
    wstore = [bytes(((b * 31 + i) * 13) & 0xFF for i in range(0x4000)) for b in range(nbanks)]
    st = {'win': None, 'rbank': 0, 'out': [], 'ports': [], 'exit': None, 'pending': []}
    mem[0xDC000:0xE0000] = b'\xff' * 0x4000
    mu.mem_write(0, bytes(mem))
    golden = bytearray(mem)                                # contents of write-protected areas
    initial = bytes(mem); initial_store = [bytes(b) for b in wstore]

    def protected(a):
        if 0xC0000 <= a < 0xDC000:
            return not (ram_d4 and 0xD4000 <= a < 0xD8000)
        if 0xDC000 <= a < 0xE0000:
            return st['win'] is None
        return a >= 0xE0000

    def on_write(uc, access, addr, size, value, ud):
        if protected(addr):
            st['pending'].append((addr, size))

    def on_code(uc, addr, size, ud):
        if st['pending']:
            for a, s in st['pending']:
                uc.mem_write(a, bytes(golden[a:a + s]))
            st['pending'].clear()
        if addr == 0xF99A1:                                 # HeadStart settings read
            idx = uc.reg_read(UC_X86_REG_AX) >> 8
            uc.reg_write(UC_X86_REG_BP, SETTINGS[idx] if idx < 16 else 0)
            uc.reg_write(UC_X86_REG_FLAGS, uc.reg_read(UC_X86_REG_FLAGS) | 0x40)   # ZF=1
            sp = uc.reg_read(UC_X86_REG_SP); ss = uc.reg_read(UC_X86_REG_SS)
            ip, cs = struct.unpack('<HH', uc.mem_read(ss * 16 + sp, 4))
            uc.reg_write(UC_X86_REG_SP, sp + 4)
            uc.reg_write(UC_X86_REG_CS, cs); uc.reg_write(UC_X86_REG_IP, ip)

    def set_window(v):
        if st['win'] is not None:
            wstore[st['win']] = bytes(mu.mem_read(0xDC000, 0x4000))
        new = (v & (nbanks - 1)) if (pack and v & 0x80) else None
        mu.mem_write(0xDC000, wstore[new] if new is not None else b'\xff' * 0x4000)
        golden[0xDC000:0xE0000] = b'\xff' * 0x4000
        st['win'] = new

    def set_rombank(v):
        st['rbank'] = v
        img = banks_rom[v] if v < 3 else b'\xff' * 0x20000
        mu.mem_write(0xE0000, img); golden[0xE0000:0x100000] = img

    def on_out(uc, port, size, value, ud):
        st['ports'].append(('OUT', port, value))
        if port == 0x208: set_window(value)
        elif port == 0x298: set_rombank(value)

    def on_in(uc, port, size, ud):
        st['ports'].append(('IN', port, None))
        return 0xFF

    def on_int(uc, n, ud):
        ax = uc.reg_read(UC_X86_REG_AX); ah = ax >> 8
        fl = uc.reg_read(UC_X86_REG_FLAGS)
        if n == 0x21:
            if ah == 0x02: st['out'].append(uc.reg_read(UC_X86_REG_DX) & 0xFF)
            elif ah == 0x30: uc.reg_write(UC_X86_REG_AX, 0x1F03)
            elif ah == 0x35:
                v = ax & 0xFF; off, seg = struct.unpack('<HH', uc.mem_read(4 * v, 4))
                uc.reg_write(UC_X86_REG_ES, seg); uc.reg_write(UC_X86_REG_BX, off)
            elif ah == 0x4C: st['exit'] = ax & 0xFF; uc.emu_stop()
            else: raise RuntimeError(f'INT 21h AH={ah:02X}')
        elif n == 0x11: uc.reg_write(UC_X86_REG_AX, 0x4061)
        elif n == 0x12: uc.reg_write(UC_X86_REG_AX, 640)
        elif n == 0x15:
            if ah == 0xC0 and uc.reg_read(UC_X86_REG_DI) == 0x5654:
                uc.reg_write(UC_X86_REG_ES, 0xF000); uc.reg_write(UC_X86_REG_DI, 0xE0C1)
                uc.reg_write(UC_X86_REG_BX, 0xE6F5); uc.reg_write(UC_X86_REG_FLAGS, fl & ~1)
            else: uc.reg_write(UC_X86_REG_FLAGS, fl | 1)
        else: raise RuntimeError(f'INT {n:02X}')

    mu.hook_add(UC_HOOK_MEM_WRITE, on_write)
    mu.hook_add(UC_HOOK_CODE, on_code)
    mu.hook_add(UC_HOOK_INSN, on_out, None, 1, 0, UC_X86_INS_OUT)
    mu.hook_add(UC_HOOK_INSN, on_in, None, 1, 0, UC_X86_INS_IN)
    mu.hook_add(UC_HOOK_INTR, on_int)
    for r, v in ((UC_X86_REG_CS, PSP), (UC_X86_REG_DS, PSP), (UC_X86_REG_ES, PSP),
                 (UC_X86_REG_SS, PSP), (UC_X86_REG_SP, 0xFFFE), (UC_X86_REG_IP, 0x100)):
        mu.reg_write(r, v)
    mu.emu_start(PSP * 16 + 0x100, 0xFFFFF, count=20_000_000)
    for a, s in st['pending']:
        mu.mem_write(a, bytes(golden[a:a + s]))
    if st['win'] is not None:
        wstore[st['win']] = bytes(mu.mem_read(0xDC000, 0x4000))
    final = bytes(mu.mem_read(0, 0x100000))
    if st['rbank'] == 0:
        changed = [a for a in range(0x100000) if final[a] != initial[a]
                   and not (PSP * 16 <= a < PSP * 16 + 0x10000) and not (0xDC000 <= a < 0xE0000)]
    else:
        changed = ['ROM bank left switched']
    bank_changed = [b for b in range(nbanks) if wstore[b] != initial_store[b]] if pack else []
    return bytes(st['out']).decode('latin1'), st, changed, bank_changed


fails = 0
def check(cond, what):
    global fails
    print(('  PASS ' if cond else '  FAIL ') + what)
    if not cond: fails += 1

for name, args, nb, pack, ram in (('original pack (8 banks), default switches', '', 8, True, False),
                                  ('extended clone (128 banks), /W /R, RAM at D400', '/W /R', 128, True, True),
                                  ('no RAM Pac', '', 8, False, False)):
    out, st, changed, bch = run(args, nb, pack, ram)
    ports = sorted({p for _, p, _ in st['ports']})
    print(f'=== {name}')
    check(st['exit'] == 0, 'exits with code 0')
    allowed = {0x208, 0x298} if '/R' in args else {0x208}
    check(set(ports) <= allowed, f'ports touched {[hex(p) for p in ports]} within {[hex(p) for p in sorted(allowed)]}')
    check(not any(d == 'IN' for d, _, _ in st['ports']), 'never reads an I/O port')
    if '/R' in args:
        last298 = [v for d, p, v in st['ports'] if p == 0x298][-1]
        check(last298 == 0, 'ends on ROM bank 0')
    check(not changed, f'memory outside its own segment unchanged ({len(changed)} bytes differ)')
    check(not bch, f'all window banks unchanged ({len(bch)} differ)')
    check('HEADSTART EXPLORER' in out, 'finds the HeadStart BIOS extensions banner')
    check('Settings 0-F: 0003 0002 0001 0000' in out, 'reads the settings through the BIOS table')
    check('ROM at C800  size 8 KB  checksum 00 ok' in out, 'lists the test option ROM with a good checksum')
    check('ROM at E000  size 64 KB' in out, 'lists the ROMDOS ROM at E000')
    if pack:
        check('window present' in out, 'reports the window present')
        check(f'Distinct banks decoded (of 128 tried)   : {nb}\r' in out, f'counts {nb} banks')
    else:
        check('no window' in out, 'reports no window')
    check('DC00 WWWWWWWW' in out.replace('\r', ''), 'marks DC000-DFFFF as the RAM Pac window')
    if ram:
        check('D400 MMMMMMMM' in out.replace('\r', ''), 'finds the RAM at D400 with /W')
    if '/R' in args:
        check('0:Y 1:Y 2:Y 3:-' in out, 'finds ROMDOS headers in banks 0-2 only')
    if name.startswith('original'):
        print('\n' + out)
print('RESULT', 'PASS' if fails == 0 else f'FAIL {fails}')
sys.exit(1 if fails else 0)
