#!/usr/bin/env python3
# DEX-Scanner: python3 dexrefs.py name <regex> <dateien...>  -> Methoden mit passendem Namen disassemblieren
#              python3 dexrefs.py refs <regex> <dateien...>  -> Methoden auflisten, deren Code den Begriff referenziert
import sys, struct, re
def uleb(b, o):
    r=s=0
    while True:
        x=b[o]; o+=1; r|=(x&0x7f)<<s; s+=7
        if x<0x80: return r,o
def dexes(data):
    for m in re.finditer(rb'dex\n0[0-9]{2}\x00', data):
        off=m.start(); size=struct.unpack_from('<I',data,off+0x20)[0]
        if 0x70<size<=len(data)-off: yield data[off:off+size]
class Dex:
    def __init__(s,b):
        s.b=b; u=lambda o: struct.unpack_from('<I',b,o)[0]
        s.nstr,s.ostr=u(0x38),u(0x3c); s.ntype,s.otype=u(0x40),u(0x44)
        s.nproto,s.oproto=u(0x48),u(0x4c); s.nfield,s.ofield=u(0x50),u(0x54)
        s.nmeth,s.ometh=u(0x58),u(0x5c); s.ncls,s.ocls=u(0x60),u(0x64)
    def str(s,i):
        o=struct.unpack_from('<I',s.b,s.ostr+4*i)[0]; n,o=uleb(s.b,o)
        e=s.b.index(b'\0',o); return s.b[o:e].decode('utf8','replace')
    def type(s,i): return s.str(struct.unpack_from('<I',s.b,s.otype+4*i)[0])
    def meth(s,i):
        c,p,n=struct.unpack_from('<HHI',s.b,s.ometh+8*i); return s.type(c)+'->'+s.str(n)
    def field(s,i):
        c,t,n=struct.unpack_from('<HHI',s.b,s.ofield+8*i); return s.type(c)+'->'+s.str(n)
    def methods(s):
        for c in range(s.ncls):
            co=s.ocls+32*c; cdo=struct.unpack_from('<I',s.b,co+24)[0]
            if not cdo: continue
            o=cdo; sf,o=uleb(s.b,o); inf,o=uleb(s.b,o); dm,o=uleb(s.b,o); vm,o=uleb(s.b,o)
            for _ in range(sf+inf): _,o=uleb(s.b,o); _,o=uleb(s.b,o)
            idx=0
            for k in range(dm+vm):
                if k==dm: idx=0
                d,o=uleb(s.b,o); idx+=d; _,o=uleb(s.b,o); code,o=uleb(s.b,o)
                if code: yield idx, code
    def insns(s,code):
        n=struct.unpack_from('<I',s.b,code+12)[0]; return code+16, n
SZ=[1]*256
def st(a,b,v):
    for i in range(a,b+1): SZ[i]=v
st(0x02,0x02,2);st(0x03,0x03,3);st(0x05,0x05,2);st(0x06,0x06,3);st(0x08,0x08,2);st(0x09,0x09,3)
st(0x13,0x13,2);st(0x14,0x14,3);st(0x15,0x16,2);st(0x17,0x17,3);st(0x18,0x18,5);st(0x19,0x19,2)
st(0x1a,0x1a,2);st(0x1b,0x1b,3);st(0x1c,0x1c,2);st(0x1f,0x20,2);st(0x22,0x23,2);st(0x24,0x26,3)
st(0x29,0x29,2);st(0x2a,0x2c,3);st(0x2d,0x3d,2);st(0x44,0x6d,2);st(0x6e,0x72,3);st(0x74,0x78,3)
st(0x90,0xaf,2);st(0xd0,0xe2,2);st(0xe3,0xe8,2);st(0xe9,0xea,3);st(0xeb,0xf2,2);st(0xfa,0xfb,4);st(0xfc,0xfd,3)
OPN={0x38:'if-eqz',0x39:'if-nez',0x32:'if-eq',0x33:'if-ne',0x0f:'return',0x0e:'return-void',0x12:'const/4',0x28:'goto'}
def disasm(d,code):
    o,n=d.insns(code); b=d.b; i=0; out=[]
    while i<n:
        u=struct.unpack_from('<H',b,o+2*i)[0]; op=u&0xff
        if op==0 and u>>8 in (1,2,3):
            t=u>>8
            if t==1: sz=struct.unpack_from('<H',b,o+2*i+2)[0]; L=sz*2+4
            elif t==2: sz=struct.unpack_from('<H',b,o+2*i+2)[0]; L=sz*4+2
            else:
                w=struct.unpack_from('<H',b,o+2*i+2)[0]; sz=struct.unpack_from('<I',b,o+2*i+4)[0]; L=(sz*w+1)//2+4
            i+=L; continue
        a1=struct.unpack_from('<H',b,o+2*i+2)[0] if i+1<n else 0
        txt=None
        try:
            if op==0x1a: txt='const-string "%s"'%d.str(a1)
            elif op==0x1b: txt='const-string "%s"'%d.str(struct.unpack_from('<I',b,o+2*i+2)[0])
            elif 0x6e<=op<=0x72 or 0x74<=op<=0x78: txt='invoke '+d.meth(a1)
            elif 0x52<=op<=0x6d: txt=('sget ' if op>=0x60 else 'iget ')+d.field(a1)
            elif op in OPN: txt=OPN[op]+(' v%d'%((u>>8)&0xf) if op in(0x38,0x39,0x0f) else '')
        except Exception: txt='?%02x'%op
        if txt: out.append('%04x: %s'%(i,txt))
        i+=SZ[op]
    return out
if __name__=='__main__':
    mode=sys.argv[1]; pat=re.compile(sys.argv[2]); files=sys.argv[3:]
    for f in files:
        data=open(f,'rb').read()
        for di,db in enumerate(dexes(data)):
            d=Dex(db)
            for mi,code in d.methods():
                name=d.meth(mi)
                if mode=='name':
                    if pat.search(name): print('==',f,di,name); print('\n'.join(disasm(d,code)))
                else:
                    lines=disasm(d,code)
                    if any(pat.search(l) for l in lines): print('==',f,di,name)
