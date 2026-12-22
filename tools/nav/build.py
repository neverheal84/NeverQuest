import struct, subprocess, os, sys, numpy as np, collections
import geom
T=geom.T; CELLS=1024; CS=T/CELLS; CH=0.25
P=dict(slope=50.0,wh=2.0,wc=1.25,simp=2.0,minreg=48,mergereg=400)
_tc=collections.OrderedDict()
def tgeo(m,tx,ty):
    k=(m,tx,ty)
    if k in _tc: _tc.move_to_end(k); return _tc[k]
    ter=geom.terrain(m,tx,ty)
    seen=set(); ob=geom.objects(m,tx,ty,seen) if ter is not None or geom.tiles(m).get((tx,ty)) else (np.zeros((0,3),'f4'),np.zeros((0,3),'i4'))
    _tc[k]=(ter,ob)
    if len(_tc)>40: _tc.popitem(last=False)
    return _tc[k]
def clip(V,F,A,lo,hi):
    if len(F)==0: return V[:0],F,A
    a=V[F[:,0]];b=V[F[:,1]];c=V[F[:,2]]
    mn=np.minimum(np.minimum(a,b),c)[:,:2]; mx=np.maximum(np.maximum(a,b),c)[:,:2]
    keep=(mx[:,0]>=lo[0])&(mn[:,0]<=hi[0])&(mx[:,1]>=lo[1])&(mn[:,1]<=hi[1])
    F=F[keep]; A=A[keep]
    used=np.unique(F); remap=np.full(len(V),-1,'i4'); remap[used]=np.arange(len(used),dtype='i4')
    return V[used],remap[F],A
def build(m,tx,ty,tag=''):
    if (tx,ty) not in geom.tiles(m): return None
    X0=(31-ty)*T; Y0=(31-tx)*T; mar=8.0
    lo=(X0-mar,Y0-mar); hi=(X0+T+mar,Y0+T+mar)
    Vs=[];Fs=[];As=[];base=0
    for dx in (-1,0,1):
        for dy in (-1,0,1):
            ter,ob=tgeo(m,tx+dx,ty+dy)
            parts=[]
            if ter is not None: parts.append(ter)
            if len(ob[1]): parts.append((ob[0],ob[1],np.full(len(ob[1]),geom.OBJ,'u1')))
            for V,F,A in parts:
                V,F,A=clip(V,F,A,lo,hi)
                if len(F): Vs.append(V);Fs.append(F+base);As.append(A);base+=len(V)
    if not Fs: return None
    V=np.concatenate(Vs);F=np.concatenate(Fs);A=np.concatenate(As)
    R=np.stack([V[:,1],V[:,2],V[:,0]],1).astype('<f4')
    bmin=(Y0,float(R[:,1].min())-2,X0); bmax=(Y0+T,float(R[:,1].max())+6,X0+T)
    fin=f'/home/claude/nm/tmp/in{tag}.bin'; fout=f'/home/claude/nm/tmp/out{tag}.bin'
    with open(fin,'wb') as f:
        f.write(struct.pack('<6f',*bmin,*bmax)); f.write(struct.pack('<ffi',CS,CH,CELLS))
        f.write(struct.pack('<ffffii',P['slope'],P['wh'],P['wc'],P['simp'],P['minreg'],P['mergereg']))
        f.write(struct.pack('<ii',len(R),len(F))); f.write(R.tobytes()); f.write(F.astype('<i4').tobytes()); f.write(A.tobytes())
    r=subprocess.run(['/home/claude/nm/nmbuild',fin,fout])
    if r.returncode: raise RuntimeError('nmbuild %d'%r.returncode)
    d=open(fout,'rb').read()
    nv,np_=struct.unpack_from('<ii',d,0)
    if nv==0: return dict(nv=0,np=0)
    nvp=struct.unpack_from('<i',d,8)[0]; bm=struct.unpack_from('<3f',d,12)
    verts=np.frombuffer(d,'<u2',nv*3,24).reshape(-1,3)
    polys=np.frombuffer(d,'<u2',np_*nvp*2,24+nv*6).reshape(np_,2,nvp)
    areas=np.frombuffer(d,'u1',np_,24+nv*6+np_*nvp*4)
    off=24+nv*6+np_*nvp*4+np_
    nd=struct.unpack_from('<i',d,off)[0]
    dr=np.frombuffer(d,'<i2',nd*6,off+4).reshape(-1,6).astype(np.int64) if nd else np.zeros((0,6),np.int64)
    return dict(nv=nv,np=np_,verts=verts,polys=polys,areas=areas,bmin=bm,X0=X0,Y0=Y0,drops=droplinks(verts,polys,dr))
def droplinks(verts,polys,dr):
    """Raw cell-to-cell drops -> a few links per pair of polygons: [src, dst, 2*sx, 2*sz, 2*dx, 2*dz, yards]"""
    if len(dr)==0: return np.zeros((0,7),'i4')
    v=verts.astype(float); B=64; cell=1024/B; grid={}; P=[]; PH=[]
    for n,p in enumerate(polys):
        idx=[i for i in p[0] if i!=0xffff]; q=v[idx][:,[0,2]]; P.append(q); PH.append(v[idx][:,1].mean())
        lo=(q.min(0)/cell).astype(int).clip(0,B-1); hi=(q.max(0)/cell).astype(int).clip(0,B-1)
        for i in range(lo[0],hi[0]+1):
            for j in range(lo[1],hi[1]+1): grid.setdefault((i,j),[]).append(n)
    def find(x,z,y):
        best=None;bd=None
        for n in grid.get((min(B-1,int(x/cell)),min(B-1,int(z/cell))),()):
            q=P[n]; e=np.roll(q,-1,0)-q; cr=e[:,0]*(z-q[:,1])-e[:,1]*(x-q[:,0])
            if (cr>=-1e-6).all() or (cr<=1e-6).all():
                dd=abs(PH[n]-y)
                if bd is None or dd<bd: best,bd=n,dd
        return best if bd is not None and bd<24 else None
    pairs={}
    for x1,z1,y1,x2,z2,y2 in dr:
        a=find(x1+.5,z1+.5,y1); b=find(x2+.5,z2+.5,y2)
        if a is None or b is None or a==b: continue
        pairs.setdefault((a,b),[]).append((x1,z1,x2,z2,y1-y2))
    out=[]
    for (a,b),l in pairs.items():
        kept=[]
        for x1,z1,x2,z2,h in sorted(l,key=lambda t:t[4]):
            if all((x1-k[0])**2+(z1-k[1])**2>=30*30 for k in kept) and len(kept)<4:
                kept.append((x1,z1,x2,z2,h)); out.append((a,b,2*x1+1,2*z1+1,2*x2+1,2*z2+1,int(round(h*CH))))
    return np.array(out,'i4').reshape(-1,7)
if __name__=='__main__':
    import time; t0=time.time()
    r=build(int(sys.argv[1]),int(sys.argv[2]),int(sys.argv[3]))
    print(r['nv'],r['np'],r['verts'].max(0),np.bincount(r['areas']),r['bmin'],time.time()-t0)
