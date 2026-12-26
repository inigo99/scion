import sys,struct,subprocess
f=open(sys.argv[1],'rb').read(); wt=int(sys.argv[2],16)
off=0
if f[:4]==b'\xca\xfe\xba\xbe':
    n,=struct.unpack('>I',f[4:8])
    for i in range(n):
        c,_,o,s,_=struct.unpack('>5I',f[8+20*i:28+20*i])
        if c==0x1000007: off=o
segs=[]; p=off+32
for _ in range(struct.unpack('<I',f[off+16:off+20])[0]):
    c,s=struct.unpack('<2I',f[p:p+8])
    if c==0x19: name=f[p+8:p+24].strip(b'\0'); va,vs,fo,fs=struct.unpack('<4Q',f[p+24:p+56]); segs.append((va,vs,fo,name))
    p+=s
def at(v):
    for va,vs,fo,_ in segs:
        if va<=v<va+vs: return off+fo+v-va
i32=lambda v: struct.unpack('<i',f[at(v):at(v)+4])[0]
for n in range(0,200):
    h=wt-4-8*n
    if i32(h)==n: break
print('witnesses',n); gots=[]
for i in range(n):
    a=h+4+8*i; r=i32(a); t=a+(r&~1); print(hex(a),'indirect' if r&1 else 'direct',hex(t)); gots.append(t)
o=subprocess.run(['llvm-objdump-18','--macho','--arch=x86_64','--bind','--weak-bind','--dyld-info',sys.argv[1]],capture_output=True,text=True); t=o.stdout.split('\n'); print(len(t),o.stderr[:300])
for g in gots:
    k='0x%08X'%g; print(k,[l for l in t if k in l or hex(g)[2:].upper() in l.upper()][:3])
