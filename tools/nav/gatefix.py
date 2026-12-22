# Moves each way across (Data/Crossings.lua gates) onto ground that both zones' new grids can walk to.
import re, sys, math
sys.path.insert(0,'/home/claude/nm/lt')
from collections import Counter
GD=sys.argv[1]
Z={}
for l in open('/home/claude/nm/lt/zones.tsv'):
    c=l.split('\t'); Z[int(c[0])]=dict(cont=int(c[1]),minX=float(c[2]),minY=float(c[3]),maxX=float(c[4]),maxY=float(c[5]),w=int(c[6]),h=int(c[7]))
def grid(z):
    g=Z[z]
    if 'main' in g: return g
    w,h=g['w'],g['h']; L=open(f'{GD}/{z}.txt').read().split('\n')
    par=list(range(w*h))
    def f(a):
        while par[a]!=a: par[a]=par[par[a]]; a=par[a]
        return a
    for i in range(w*h):
        x,y=i%w,i//w
        for k,(dx,dy) in enumerate(((1,0),(1,1),(0,1),(-1,1))):
            if L[k+1][i]!='.' and 0<=x+dx<w and y+dy<h: par[f(i)]=f((y+dy)*w+x+dx)
    c=Counter(f(i) for i in range(w*h) if L[0][i]!='i')
    mr=c.most_common(1)[0][0]
    g['main']=[L[0][i]!='i' and (f(i)==mr or c[f(i)]>=150) for i in range(w*h)]
    return g
def toworld(z,x,y):
    g=Z[z]; return g['maxX']-y*(g['maxX']-g['minX']), g['maxY']-x*(g['maxY']-g['minY'])
def tomap(z,X,Y):
    g=Z[z]; return (g['maxY']-Y)/(g['maxY']-g['minY']), (g['maxX']-X)/(g['maxX']-g['minX'])
def ismain(z,x,y):
    g=grid(z)
    if not (0<=x<1 and 0<=y<1): return False
    return g['main'][int(y*g['h'])*g['w']+int(x*g['w'])]
def near_main(z,x,y,R,also=None):
    """nearest cell middle of z's main piece to (x,y), within R cells; `also`: a zone whose main piece must hold the same world spot"""
    g=grid(z); w,h=g['w'],g['h']
    cx,cy=min(max(int(x*w),0),w-1),min(max(int(y*h),0),h-1)
    best=None
    for dy in range(-R,R+1):
        for dx in range(-R,R+1):
            nx,ny=cx+dx,cy+dy
            if 0<=nx<w and 0<=ny<h and g['main'][ny*w+nx]:
                mx,my=(nx+0.5)/w,(ny+0.5)/h
                if also is not None:
                    ax,ay=tomap(also,*toworld(z,mx,my))
                    if not ismain(also,ax,ay): continue
                d=((mx-x)*w)**2+((my-y)*h)**2
                if best is None or d<best[0]: best=(d,mx,my)
    return best
if __name__=='__main__':
    src=open(sys.argv[2]).read()
    a=src.index('gates = {'); b=src.index('\n\t}',a)
    out=[]; stats=Counter(); pairs={}
    for line in src[a:b].split('\n'):
        m=re.match(r'^(\t\t)(\d+), (-?[\d.]+), (-?[\d.]+), (\d+), (-?[\d.]+), (-?[\d.]+), (\d+),(\s+-- (\d+) .*)$',line)
        if not m: out.append(line); continue
        za,xa,ya,zb,xb,yb,ln=int(m[2]),float(m[3])/100,float(m[4])/100,int(m[5]),float(m[6])/100,float(m[7])/100,int(m[8])
        key=tuple(sorted((za,zb))); pairs.setdefault(key,[0,0]); pairs[key][1]+=1
        if za not in Z or zb not in Z: stats['zone without a grid']+=1; out.append(line); continue
        ca=min(max(xa,0),0.9999),min(max(ya,0),0.9999); cb=min(max(xb,0),0.9999),min(max(yb,0),0.9999)
        if ln==0:
            if ismain(za,*ca) and ismain(zb,*cb): stats['fine as it is']+=1; pairs[key][0]+=1; out.append(line); continue
            r=near_main(za,ca[0],ca[1],18,zb)
            if not r: stats['no shared ground near']+=1; out.append(line); continue
            nxa,nya=r[1],r[2]; nxb,nyb=tomap(zb,*toworld(za,nxa,nya))
            stats['moved']+=1; pairs[key][0]+=1
        else:
            ra=(0,ca[0],ca[1]) if ismain(za,*ca) else near_main(za,ca[0],ca[1],6)
            rb=(0,cb[0],cb[1]) if ismain(zb,*cb) else near_main(zb,cb[0],cb[1],6)
            if not ra or not rb: stats['tunnel end with no ground near']+=1; out.append(line); continue
            if ra[0]==0 and rb[0]==0: stats['fine as it is']+=1; pairs[key][0]+=1; out.append(line); continue
            nxa,nya,nxb,nyb=ra[1],ra[2],rb[1],rb[2]
            if ra[0]==0: nxa,nya=xa,ya
            if rb[0]==0: nxb,nyb=xb,yb
            stats['tunnel end moved']+=1; pairs[key][0]+=1
        f=lambda v: ('%.2f'%(v*100)).rstrip('0').rstrip('.')
        out.append(f'{m[1]}{za}, {f(nxa)}, {f(nya)}, {zb}, {f(nxb)}, {f(nyb)}, {ln},{m[9]}')
    print(dict(stats))
    bad=[(k,v) for k,v in pairs.items() if v[0]==0]
    print('zone pairs with no usable way across:',bad)
    if len(sys.argv)>3: open(sys.argv[3],'w').write(src[:a]+'\n'.join(out)+src[b:])
