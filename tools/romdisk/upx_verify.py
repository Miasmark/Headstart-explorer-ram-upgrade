#!/usr/bin/env python3
# Run a UPX-packed DOS EXE in Unicorn until it jumps to the original entry point (with the
# original SS:SP), then compare the memory image with the original EXE's load image
# (relocated for the same load segment). Usage: upx_verify.py <packed.exe> <original.exe>
# Exit 0 = IDENTICAL. Needs: pip install unicorn
import sys,struct
from unicorn import *
from unicorn.x86_const import *
packed,orig=sys.argv[1],sys.argv[2]
P=open(packed,'rb').read(); O=open(orig,'rb').read()
PSP=0x1000; LOAD=PSP+0x10; lin=lambda s,o:(s<<4)+o
def hdr(d):
    last,pages,nrel,h,mina,maxa,ss,sp,ck,ip,cs,relo=struct.unpack_from('<HHHHHHHHHHHH',d,2)
    return dict(end=(pages-1)*512+(last or 512),nrel=nrel,h=h,ss=ss,sp=sp,ip=ip,cs=cs,relo=relo)
hp,ho=hdr(P),hdr(O)
mu=Uc(UC_ARCH_X86,UC_MODE_16); mu.mem_map(0,0x110000)
img=P[hp['h']*16:hp['end']]; mu.mem_write(lin(LOAD,0),img)
for i in range(hp['nrel']):
    o,s=struct.unpack_from('<HH',P,hp['relo']+4*i); a=lin(LOAD+s,o); v=struct.unpack('<H',mu.mem_read(a,2))[0]
    mu.mem_write(a,struct.pack('<H',(v+LOAD)&0xFFFF))
psp=bytearray(256); psp[0:2]=b'\xcd\x20'; struct.pack_into('<H',psp,2,0x9FFF); mu.mem_write(lin(PSP,0),bytes(psp))
mu.reg_write(UC_X86_REG_CS,LOAD+hp['cs']); mu.reg_write(UC_X86_REG_IP,hp['ip'])
mu.reg_write(UC_X86_REG_SS,LOAD+hp['ss']); mu.reg_write(UC_X86_REG_SP,hp['sp'])
mu.reg_write(UC_X86_REG_DS,PSP); mu.reg_write(UC_X86_REG_ES,PSP)
entry=lin(LOAD+ho['cs'],ho['ip']); hit={}
def code(uc,addr,size,ud):
    hits=hit.setdefault('n',0); hit['n']=hits+1
    if addr==entry and uc.reg_read(UC_X86_REG_CS)==LOAD+ho['cs'] and uc.reg_read(UC_X86_REG_SS)==LOAD+ho['ss'] and uc.reg_read(UC_X86_REG_SP)==ho['sp']:
        hit['ss']=uc.reg_read(UC_X86_REG_SS)-LOAD; hit['sp']=uc.reg_read(UC_X86_REG_SP); uc.emu_stop()
def intr(uc,n,ud): hit['int']=n; uc.emu_stop()
mu.hook_add(UC_HOOK_CODE,code,begin=entry,end=entry)
mu.hook_add(UC_HOOK_INTR,intr)
mu.emu_start(lin(LOAD+hp['cs'],hp['ip']),0xFFFFF,count=50_000_000)
ref=bytearray(O[ho['h']*16:ho['end']])
for i in range(ho['nrel']):
    o,s=struct.unpack_from('<HH',O,ho['relo']+4*i); a=s*16+o; v=struct.unpack_from('<H',ref,a)[0]; struct.pack_into('<H',ref,a,(v+LOAD)&0xFFFF)
got=bytes(mu.mem_read(lin(LOAD,0),len(ref)))
diff=sum(x!=y for x,y in zip(got,ref))
ok = 'ss' in hit and diff==0 and hit['ss']==ho['ss'] and hit['sp']==ho['sp']
print(f"{orig.split('/')[-1]:13} reached original entry: {'ss' in hit}  image {len(ref)} bytes, differing {diff}  SS:SP {hit.get('ss',-1):04X}:{hit.get('sp',-1):04X} vs header {ho['ss']:04X}:{ho['sp']:04X}  -> {'IDENTICAL' if ok else 'MISMATCH'}")

sys.exit(0 if ok else 1)
