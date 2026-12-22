import re, os, sys
P='/home/claude/neverquest/PathData.lua'; G='/home/claude/nm/grid3'
def rle(s):
    out=[]; i=0
    while i<len(s):
        j=i
        while j<len(s) and s[j]==s[i]: j+=1
        n=j-i; out.append((str(n) if n>1 else '')+s[i]); i=j
    return ''.join(out)
src=open(P).read(); done=0
import math
PEN=float(os.environ.get('PEN','4')); PENS=0
def unrle(t):
    return ''.join(ch*(int(n) if n else 1) for n,ch in re.findall(r'(\d*)(\D)',t))
OLD={}
for m in re.finditer(r'^\t\[(\d+)\] = \{ w = (\d+), h = (\d+), yw = ([\d.]+), yh = ([\d.]+), "([^"]*)", "([^"]*)", "([^"]*)", "([^"]*)", "([^"]*)" \},$',open('/home/claude/nm/PathData.old.lua').read(),flags=re.M):
    OLD[m.group(1)]=[unrle(m.group(i)) for i in range(6,11)]
def rep(m):
    global done
    z=m.group(1); f=f'{G}/{z}.txt'
    if not os.path.exists(f): return m.group(0)
    L=open(f).read().split('\n'); w,h=int(m.group(2)),int(m.group(3))
    assert all(len(L[i])==w*h for i in range(5)), z
    # Where the mesh grid has no walk between two neighbouring cells that both have ground, and the
    # older terrain grid had one, a dear link is kept (PEN times the flat): a cliff or a wall is a
    # long way round, not the end of the world, and a path the mesh grid lost at a cell's corner
    # stays a path. Without it one lost cell cut whole valleys off.
    o=OLD.get(z)
    if o and PEN:
        for k,base in ((1,1.0),(2,2**0.5),(3,1.0),(4,2**0.5)):
            dx,dy=((1,0),(1,1),(0,1),(-1,1))[k-1]
            row=list(L[k]); oe=o[k]; n=0
            pl=chr(97+min(25,round(4*math.log2(PEN*base)+4)))
            for i in range(w*h):
                if row[i]=='.' and oe[i]!='.':
                    x,y=i%w,i//w
                    if 0<=x+dx<w and y+dy<h and L[0][i]!='i' and L[0][(y+dy)*w+x+dx]!='i': row[i]=pl; n+=1
            L[k]=''.join(row); global PENS; PENS+=n
    # cells of small loose pieces (a ledge, a rock's top, a pocket behind a cliff) count as no ground:
    # a spot on one is moved to the nearest real ground instead of having no way anywhere
    par=list(range(w*h))
    def f(a):
        while par[a]!=a: par[a]=par[par[a]]; a=par[a]
        return a
    for i in range(w*h):
        x,y=i%w,i//w
        for k,(dx,dy) in enumerate(((1,0),(1,1),(0,1),(-1,1))):
            if L[k+1][i]!='.' and 0<=x+dx<w and y+dy<h: par[f(i)]=f((y+dy)*w+x+dx)
    from collections import Counter
    c=Counter(f(i) for i in range(w*h) if L[0][i]!='i')
    big=max(c.values())
    L[0]=''.join(ch if ch=='i' or c[f(i)]>=min(150,big) else 'i' for i,ch in enumerate(L[0]))
    done+=1
    if os.environ.get('OUTG'): open(os.environ['OUTG']+'/'+z+'.txt','w').write('\n'.join(L[:5]))
    return f'\t[{z}] = {{ w = {w}, h = {h}, yw = {m.group(4)}, yh = {m.group(5)}, v = 2, '+', '.join('"'+rle(L[i])+'"' for i in range(5))+' },'
new=re.sub(r'^\t\[(\d+)\] = \{ w = (\d+), h = (\d+), yw = ([\d.]+), yh = ([\d.]+),(?: v = 2,)? "[^\n]*\},$',rep,src,flags=re.M)
open(P,'w').write(new); print('old zones',len(OLD),'dear links kept',PENS,'zones replaced',done,'size',len(src),'->',len(new))
