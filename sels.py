# selectors an app sends (x86_64) that neither it nor scion implements: a small Mach-O reader
import struct,sys,glob,os,bisect
class M:
    def __init__(s,p):
        d=open(p,'rb').read()
        if d[:4]==b'\xca\xfe\xba\xbe':
            n=struct.unpack('>I',d[4:8])[0]
            for i in range(n):
                c,_,o,z,_=struct.unpack('>5I',d[8+20*i:28+20*i])
                if c==0x1000007: d=d[o:o+z]; break
            else: raise SystemExit('no x86_64')
        s.d=d; s.segs=[]; s.sec={}; s.chained=False
        ncmd=struct.unpack('<I',d[16:20])[0]; o=32
        for _ in range(ncmd):
            c,z=struct.unpack('<2I',d[o:o+8])
            if c==0x19:
                va,vs,fo,fs=struct.unpack('<4Q',d[o+24:o+56]); ns=struct.unpack('<I',d[o+64:o+68])[0]; s.segs.append((va,vs,fo,fs))
                if d[o+8:o+24].rstrip(b'\0')==b'__TEXT': s.base=va
                for i in range(ns):
                    q=o+72+80*i; nm=d[q:q+16].rstrip(b'\0').decode(); a,l,f=struct.unpack('<2QI',d[q+32:q+52]); s.sec.setdefault(nm,[]).append((a,l,f))
            if c==0x80000034: s.chained=True
            o+=z
    def off(s,a):
        for va,vs,fo,fs in s.segs:
            if va<=a<va+fs: return fo+a-va
        return None
    def ptr(s,a):
        o=s.off(a)
        if o is None: return 0
        v=struct.unpack('<Q',s.d[o:o+8])[0]
        if not s.chained: return v
        if v>>63: return 0
        t=v&0xfffffffff
        return t if t>=s.base else t+s.base if t else 0
    def u32(s,a): o=s.off(a); return struct.unpack('<I',s.d[o:o+4])[0]
    def st(s,a):
        o=s.off(a)
        if o is None: return ''
        return s.d[o:s.d.index(b'\0',o)].decode('utf8','replace')
    def refs(s): return {s.st(s.ptr(a+i)) for a,l,_ in s.sec.get('__objc_selrefs',[]) for i in range(0,l,8)}
    def ml(s,a):
        if not a: return
        e=s.u32(a); n=s.u32(a+4)
        if e&0x80000000:
            for i in range(n):
                q=a+8+12*i; r=s.u32(q); r-= (r>>31)<<32; yield s.st(s.ptr(q+r)) if not e&0x40000000 else s.st(q+r)
        else:
            for i in range(n): yield s.st(s.ptr(a+8+24*i))
    def impl(s):
        out={}
        for a,l,_ in s.sec.get('__objc_classlist',[]):
            for i in range(0,l,8):
                c=s.ptr(a+i)
                for k in (c,s.ptr(c)):
                    if not k: continue
                    ro=s.ptr(k+32)&~7
                    if ro and s.off(ro):
                        nm=s.st(s.ptr(ro+24))
                        for m in s.ml(s.ptr(ro+32)): out.setdefault(m,[]).append(nm)
        for a,l,_ in s.sec.get('__objc_catlist',[]):
            for i in range(0,l,8):
                c=s.ptr(a+i)
                for m in list(s.ml(s.ptr(c+16)))+list(s.ml(s.ptr(c+24))): out.setdefault(m,[]).append('cat')
        for a,l,_ in s.sec.get('__objc_protolist',[]):   # optional/required protocol methods of the app's own protocols
            for i in range(0,l,8):
                p=s.ptr(a+i); nm=s.st(s.ptr(p+8))
                if nm.startswith('NS') : continue
                for k in (24,32,40,48):
                    for m in s.ml(s.ptr(p+k)): out.setdefault(m,[]).append('proto')
        return out
if __name__=='__main__':
    ours=set()
    for f in glob.glob(''+__import__('os').environ.get('SCION_LIB','/home/claude/scion/bin/lib')+'/*.dylib'):
        try: ours|=set(M(f).impl())
        except SystemExit: pass
    import itertools
    app=set(); own=set()
    for p in sys.argv[1:]:
        m=M(p); app|=m.refs(); own|=set(m.impl())
    left=sorted(x for x in app-own-ours if x and x[0]!='.')
    print(len(app),len(own),len(ours),len(left)); open('/tmp/sels.txt','w').write('\n'.join(left))
