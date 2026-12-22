# Assemble built tiles into the addon's data: link tiles, drop unreachable islands, write packed Lua.
import sys, os, zlib, struct, math, numpy as np, collections
import geom, build
T=geom.T; CS=build.CS; OUT='/home/claude/nm/out4'
OPP={0:2,2:0,1:3,3:1}
DROPS_PER_PAIR=1; DROP_SPACING=160   # (half cells)
def neighbour(tx,ty,s): return {0:(tx+1,ty),2:(tx-1,ty),1:(tx,ty-1),3:(tx,ty+1)}[s]
def load(m,tx,ty,make=False):
    f=f'{OUT}/{m}_{tx}_{ty}.npz'
    if not os.path.exists(f):
        if not make: return None
        r=build.build(m,tx,ty,'_p')
        if r is None or r['np']==0: np.savez(f,n=0)
        else: np.savez_compressed(f,n=r['np'],verts=r['verts'],polys=r['polys'],areas=r['areas'],bmin=np.array(r['bmin']),drops=r['drops'])
    z=np.load(f)
    if int(z['n'])==0: return None
    v=z['verts'].astype(np.int64); P=z['polys']; bmin=z['bmin']
    X0=(31-ty)*T; Y0=(31-tx)*T
    t=dict(tx=tx,ty=ty,vx=v[:,0],vz=v[:,2],X=X0+v[:,2]*CS,Y=Y0+v[:,0]*CS,H=bmin[1]+v[:,1]*build.CH,areas=z['areas'],polys=[])
    t['drops']=z['drops'] if 'drops' in z.files else np.zeros((0,7),'i4')
    for p in P:
        idx=[int(i) for i in p[0] if i!=0xffff]; nei=[int(p[1][j]) for j in range(len(idx))]
        t['polys'].append((idx,nei))
    return t
def border(t):
    b={0:[],1:[],2:[],3:[]}
    for pi,(idx,nei) in enumerate(t['polys']):
        n=len(idx)
        for j in range(n):
            e=nei[j]
            if e!=0xffff and e&0x8000:
                s=e&0xf; a=idx[j]; c=idx[(j+1)%n]
                al=(t['X'],) if s in (0,2) else (t['Y'],)
                A=al[0][a]; B=al[0][c]; ha=t['H'][a]; hb=t['H'][c]
                if A>B: A,B,ha,hb=B,A,hb,ha
                b[s].append((A,B,ha,hb,pi,j))
    return b
def hat(e,x):
    A,B,ha,hb=e[:4]
    return ha if B<=A else ha+(hb-ha)*(x-A)/(B-A)
def matches(ea,lb):
    out=[]
    for eb in lb:
        lo=max(ea[0],eb[0]); hi=min(ea[1],eb[1])
        if hi-lo>0.25:
            mid=(lo+hi)/2
            if abs(hat(ea,mid)-hat(eb,mid))<2.5: out.append(eb)
    return out
def pack(m,tilekeys,make=False,minarea=1500.0):
    tiles={}
    for (tx,ty) in tilekeys:
        t=load(m,tx,ty,make)
        if t: tiles[(tx,ty)]=t; t['b']=border(t)
    ids={}; parent=[]; area=[]
    def find(a):
        while parent[a]!=a: parent[a]=parent[parent[a]]; a=parent[a]
        return a
    for k,t in tiles.items():
        for pi,(idx,nei) in enumerate(t['polys']):
            ids[(k,pi)]=len(parent); parent.append(len(parent))
            x=t['X'][idx]; y=t['Y'][idx]; area.append(0.5*abs(float(np.dot(x,np.roll(y,-1))-np.dot(y,np.roll(x,-1)))))
    for k,t in tiles.items():
        for pi,(idx,nei) in enumerate(t['polys']):
            for e in nei:
                if e!=0xffff and not e&0x8000:
                    a=find(ids[(k,pi)]); b=find(ids[(k,e)])
                    if a!=b: parent[a]=b
        for s in (0,1):
            nk=neighbour(k[0],k[1],s); nt=tiles.get(nk)
            if not nt: continue
            for ea in t['b'][s]:
                for eb in matches(ea,nt['b'][OPP[s]]):
                    a=find(ids[(k,ea[4])]); b=find(ids[(nk,eb[4])])
                    if a!=b: parent[a]=b
    tot=collections.Counter()
    for i in range(len(parent)): tot[find(i)]+=area[i]
    big={c for c,a in tot.items() if a>=minarea}
    kept_flag=[find(i) in big for i in range(len(parent))]
    # the piece you can walk all over, numbered biggest first; then (below) the group of pieces that jumps down join
    walk=[find(i) for i in range(len(parent))]
    wnum={c:n+1 for n,(c,a) in enumerate(sorted(((c,a) for c,a in tot.items() if c in big),key=lambda x:-x[1]))}
    assert len(wnum)<65535
    # pieces a jump down joins count as one piece of the world (one way, but the search may try)
    for k,t in tiles.items():
        for d in t['drops']:
            ia=ids[(k,int(d[0]))]; ib=ids[(k,int(d[1]))]
            if kept_flag[ia] and kept_flag[ib]:
                a=find(ia); b=find(ib)
                if a!=b: parent[a]=b
    roots=collections.Counter()
    for i in range(len(parent)):
        if kept_flag[i]: roots[find(i)]+=area[i]
    keepc={c:n+1 for n,(c,a) in enumerate(sorted(roots.items(),key=lambda x:-x[1]))}
    assert len(keepc)<65535
    blobs={}; stats=dict(polys=0,kept=0,comps=len(keepc),walks=len(wnum),raw=0)
    for k,t in tiles.items():
        remap={}; kept=[]
        for pi in range(len(t['polys'])):
            c=keepc.get(find(ids[(k,pi)])) if kept_flag[ids[(k,pi)]] else None
            stats['polys']+=1
            if c: remap[pi]=len(kept); kept.append((pi,c))
        if not kept: continue
        stats['kept']+=len(kept)
        used=sorted({i for pi,c in kept for i in t['polys'][pi][0]}); vmap={v:i for i,v in enumerate(used)}
        nv=len(used); n=len(kept)
        hq=np.clip(np.round((t['H'][used]+1000)*8),0,65535).astype('<u2')
        b=struct.pack('<HH',nv,n)+t['vx'][used].astype('<u2').tobytes()+t['vz'][used].astype('<u2').tobytes()+hq.tobytes()
        cnt=bytearray(); ar=bytearray(); comp=[]; grp=[]; vs=[]; ns_=[]
        for pi,c in kept:
            idx,nei=t['polys'][pi]; cnt.append(len(idx)); ar.append(int(t['areas'][pi])); comp.append(wnum[walk[ids[(k,pi)]]]); grp.append(c)
            vs+=[vmap[i] for i in idx]
            for e in nei:
                if e==0xffff: ns_.append(0xffff)
                elif e&0x8000: ns_.append(0x8000|(e&0xf))
                else: ns_.append(remap[e])
        b+=bytes(cnt)+bytes(ar)+np.array(comp,'<u2').tobytes()+np.array(grp,'<u2').tobytes()+np.array(vs,'<u2').tobytes()+np.array(ns_,'<u2').tobytes()
        dl=[]; per={}
        # a jump is kept only where it's a real shortcut: walking round (in this tile) is over 25 yards and 3 times as far
        cen={pi:(float(t['X'][t['polys'][pi][0]].mean()),float(t['Y'][t['polys'][pi][0]].mean())) for pi in remap}
        def walkround(a,b,limit):
            import heapq
            best={a:0.0}; hq=[(0.0,a)]
            while hq:
                d,u=heapq.heappop(hq)
                if u==b: return True
                if d>best.get(u,1e18): continue
                for e in t['polys'][u][1]:
                    if e==0xffff or e&0x8000 or e not in remap: continue
                    nd=d+math.hypot(cen[u][0]-cen[e][0],cen[u][1]-cen[e][1])
                    if nd<=limit and nd<best.get(e,1e18): best[e]=nd; heapq.heappush(hq,(nd,e))
            return False
        for d in sorted((d for d in t['drops'] if int(d[0]) in remap and int(d[1]) in remap),key=lambda d:int(d[6])):
            l=per.setdefault((int(d[0]),int(d[1])),[])
            a_,b_=int(d[0]),int(d[1])
            span=math.hypot(int(d[2])-int(d[4]),int(d[3])-int(d[5]))*CS/2
            if walkround(a_,b_,max(25.0,3*span)+math.hypot(cen[a_][0]-cen[b_][0],cen[a_][1]-cen[b_][1])): continue
            if len(l)<DROPS_PER_PAIR and all((int(d[2])-int(k[2]))**2+(int(d[3])-int(k[3]))**2>=DROP_SPACING**2 for k in l): l.append(d); dl.append(d)
        b+=struct.pack('<H',len(dl))
        for d in dl: b+=struct.pack('<6HB',remap[int(d[0])],remap[int(d[1])],int(d[2]),int(d[3]),int(d[4]),int(d[5]),max(0,min(255,int(d[6]))))
        stats['drops']=stats.get('drops',0)+len(dl)
        stats['raw']+=len(b)
        blobs[k[0]*64+k[1]]=zlib.compress(b,9)
    return blobs,stats
ESC={0:'\\000',10:'\\010',13:'\\013',26:'\\026',34:'\\034',92:'\\092'}
def lua_str(b):
    out=bytearray(b'"')
    for c in b:
        e=ESC.get(c)
        if e: out+=e.encode()
        else: out.append(c)
    out+=b'"'; return bytes(out)
def write(m,blobs,dirpath,limit=1400000):
    files=[]; cur=None; size=0; n=0
    for key in sorted(blobs):
        s=lua_str(blobs[key])
        if cur is None or size+len(s)>limit:
            if cur: cur.close()
            n+=1; name=f'Nav{m}_{n}.lua'; files.append(name)
            cur=open(os.path.join(dirpath,name),'wb'); cur.write(b'NeverQuestNav = NeverQuestNav or {}\nlocal t = NeverQuestNav[%d] or {}\nNeverQuestNav[%d] = t\n'%(m,m)); size=0
        cur.write(b't[%d] = '%key+s+b'\n'); size+=len(s)
    if cur: cur.close()
    return files
if __name__=='__main__':
    # test: a block of tiles
    m=int(sys.argv[1]); x0,x1,y0,y1=map(int,sys.argv[2:6]); d=sys.argv[6]
    os.makedirs(d,exist_ok=True)
    blobs,st=pack(m,[(x,y) for x in range(x0,x1+1) for y in range(y0,y1+1)],make=True)
    print(st,'zlib total',sum(len(b) for b in blobs.values())); print(write(m,blobs,d))
