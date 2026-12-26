import re,sys
stacks={}   # base->(size, line)
L=open(sys.argv[1],errors='replace').read().split('\n')
# join unfinished/resumed
pend={}; ev=[]
for l in L:
    m=re.match(r'(\d+)\s+(.*)',l)
    if not m: continue
    t,x=m[1],m[2]
    if x.endswith('<unfinished ...>'): pend[t]=x[:-16]; continue
    r=re.match(r'<\.\.\. (\w+) resumed>(.*)',x)
    if r: x=pend.pop(t,r[1]+'(')+r[2]
    ev.append((t,x))
print(len(ev),'events'); n=0
regs={}  # all live mmaps base->size
for i,(t,x) in enumerate(ev):
    m=re.match(r'mmap\((\w+), (\d+), (\S+), (\S+), .*= (0x\w+)',x)
    if m:
        b=int(m[5],16); s=(int(m[2])+4095)&~4095
        if 'MAP_FIXED' in m[4]:
            for sb,(ss,j) in stacks.items():
                if b<sb+ss and sb<b+s and n<60: n+=1; print('FIXED over stack',hex(sb),ss,t,x[:160])
        if 'MAP_STACK' in m[4]: stacks[b]=(s,i)
        continue
    m=re.match(r'(munmap|madvise|mprotect|mremap)\((0x\w+), (\d+)(.*)',x)
    if m:
        b=int(m[2],16); s=int(m[3])
        for sb,(ss,j) in list(stacks.items()):
            if b<sb+ss and sb<b+s:
                if m[1]=='munmap' and b==sb and s>=ss: del stacks[sb]; continue
                if m[1]=='mprotect' and ('PROT_READ|PROT_WRITE' in x): continue
                if n<60: n+=1; print('OVER stack',hex(sb),ss,'by',t,x[:150]); print('    prev',ev[i-1][1][:120])
