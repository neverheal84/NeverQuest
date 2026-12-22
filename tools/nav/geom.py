import struct, math, os, csv, numpy as np
import wow
T=1600.0/3; C=T/16; U=C/8
WDT={0:775971,1:782779,2991:7198644}
_tiles={}
def tiles(m):
    if m not in _tiles: _tiles[m]=wow.wdt_tiles(WDT[m])
    return _tiles[m]
LAVA=set()
try:
    for r in csv.DictReader(open('/home/claude/nm/LiquidType.csv')):
        if r.get('SoundBank') in ('2','3'): LAVA.add(int(r['ID']))
except Exception: pass
GROUND,SWIM,HOT,OBJ=1,2,3,4
def terrain(m,tx,ty):
    t=tiles(m).get((tx,ty))
    if not t: return None
    d=wow.get(t['root'])
    if not d: return None
    V=[];F=[];A=[]
    mh2o=None; mcnks=[]
    for mg,o,s in wow.chunks(d):
        if mg=='MH2O': mh2o=o
        elif mg=='MCNK': mcnks.append((o,s))
    for o,s in mcnks:
        flags,ix,iy=struct.unpack_from('<3I',d,o)
        holes_lo=struct.unpack_from('<H',d,o+0x3C)[0]
        holes_hi=struct.unpack_from('<Q',d,o+0x14)[0] if flags&0x10000 else None
        pos=struct.unpack_from('<3f',d,o+0x68)
        ox=(32-ty)*T-iy*C; oy=(32-tx)*T-ix*C
        zb=pos[2]
        h=None
        p=o+128; e=o+s
        while p+8<=e:
            mg=d[p:p+4][::-1]; sz=struct.unpack_from('<I',d,p+4)[0]
            if mg==b'MCVT': h=np.frombuffer(d,'<f4',145,p+8)+zb; break
            p+=8+sz
        if h is None: continue
        # water per cell
        wl=np.full((8,8),-1e9); wt=np.zeros((8,8),int)
        if mh2o is not None:
            k=iy*16+ix
            oi,lc,oa=struct.unpack_from('<3I',d,mh2o+k*12)
            for L in range(lc):
                q=mh2o+oi+L*24
                lt,lvf,mn,mx,xo,yo,w,hh,oe,ov=struct.unpack_from('<HHffBBBBII',d,q)
                hs=None
                if ov and lvf in (0,1,3): hs=np.frombuffer(d,'<f4',(w+1)*(hh+1),mh2o+ov).reshape(hh+1,w+1)
                for r in range(hh):
                    for c in range(w):
                        if oe:
                            b=r*w+c
                            if not (d[mh2o+oe+b//8]>>(b%8))&1: continue
                        lv=float(hs[r:r+2,c:c+2].mean()) if hs is not None else mn
                        if lv>wl[yo+r,xo+c]: wl[yo+r,xo+c]=lv; wt[yo+r,xo+c]=lt
        def outer(i,j): return h[i*17+j]
        def inner(i,j): return h[i*17+9+j]
        for i in range(8):
            for j in range(8):
                if holes_hi is not None:
                    if (holes_hi>>(i*8+j))&1: continue
                elif (holes_lo>>((i//2)*4+j//2))&1: continue
                zs=[outer(i,j),outer(i,j+1),outer(i+1,j+1),outer(i+1,j)]; zc=inner(i,j)
                x0=ox-i*U; y0=oy-j*U
                lv=wl[i,j]; area=GROUND
                if lv-max(max(zs),zc)>1.3:
                    area=HOT if wt[i,j] in LAVA else SWIM
                    zs=[lv]*4; zc=lv
                elif lv>-1e8 and wt[i,j] in LAVA and lv>min(zs): area=HOT
                b=len(V)
                V+=[(x0,y0,zs[0]),(x0,y0-U,zs[1]),(x0-U,y0-U,zs[2]),(x0-U,y0,zs[3]),(x0-U/2,y0-U/2,zc)]
                F+=[(b,b+4,b+1),(b+1,b+4,b+2),(b+2,b+4,b+3),(b+3,b+4,b)]; A+=[area]*4
    V=np.array(V,'f4').reshape(-1,3); F=np.array(F,'i4').reshape(-1,3); A=np.array(A,'u1')
    if len(F):
        a=V[F[:,0]];b=V[F[:,1]];c=V[F[:,2]]
        nz=np.cross(b-a,c-a)[:,2]; fl=nz<0; F[fl]=F[fl][:,::-1]
    return V,F,A
def placements(m,tx,ty):
    t=tiles(m).get((tx,ty)); dd=[];ww=[]
    if not t or not t.get('obj0'): return dd,ww
    d=wow.get(t['obj0'])
    if not d: return dd,ww
    for mg,o,s in wow.chunks(d):
        if mg=='MDDF':
            for k in range(s//36):
                nid,uid,px,py,pz,rx,ry,rz,sc,fl=struct.unpack_from('<II6fHH',d,o+k*36)
                if fl&0x40: dd.append((nid,uid,(px,py,pz),(rx,ry,rz),sc/1024.0))
        elif mg=='MODF':
            for k in range(s//64):
                nid,uid,px,py,pz,rx,ry,rz=struct.unpack_from('<II6f',d,o+k*64)
                ext=struct.unpack_from('<6f',d,o+k*64+32); fl,ds,ns,sc=struct.unpack_from('<4H',d,o+k*64+56)
                if fl&0x8: ww.append((nid,uid,(px,py,pz),(rx,ry,rz),(sc/1024.0 if fl&0x4 else 1.0),ext))
    return dd,ww
def matrix(pos,rot,scale):
    rz=math.radians(rot[1]+180); ry=math.radians(rot[0]); rx=math.radians(rot[2])
    cz,sz=math.cos(rz),math.sin(rz); cy,sy=math.cos(ry),math.sin(ry); cx,sx=math.cos(rx),math.sin(rx)
    Rz=np.array([[cz,-sz,0],[sz,cz,0],[0,0,1]]); Ry=np.array([[cy,0,sy],[0,1,0],[-sy,0,cy]]); Rx=np.array([[1,0,0],[0,cx,-sx],[0,sx,cx]])
    R=Rz@Ry@Rx*scale
    tr=np.array([32*T-pos[2],32*T-pos[0],pos[1]])
    return R,tr
_m2={};_wmo={}
def m2(fdid):
    if fdid in _m2: return _m2[fdid]
    r=None; d=wow.get(fdid)
    if d:
        b=8 if d[:4]==b'MD21' else 0
        if d[b:b+4]==b'MD20':
            nt,ot,nv,ov=struct.unpack_from('<4I',d,b+0xD8)
            if nt>=3 and nv>=3 and b+ov+nv*12<=len(d):
                V=np.frombuffer(d,'<f4',nv*3,b+ov).reshape(-1,3).copy()
                F=np.frombuffer(d,'<u2',nt-nt%3,b+ot).reshape(-1,3).astype('i4')
                r=(V,F)
    _m2[fdid]=r; return r
def wmo(fdid):
    if fdid in _wmo: return _wmo[fdid]
    r=None; d=wow.get(fdid)
    if d:
        ng=0; gf=[]
        for mg,o,s in wow.chunks(d):
            if mg=='MOHD': ng=struct.unpack_from('<I',d,o+4)[0]
            elif mg=='GFID': gf=list(struct.unpack_from('<%dI'%(s//4),d,o))
        Vs=[];Fs=[];base=0
        for g in gf[:ng]:
            gd=wow.get(g) if g else None
            if not gd: continue
            for mg,o,s in wow.chunks(gd):
                if mg!='MOGP': continue
                p=o+68; e=o+s; fl=None; idx=None; vt=None
                while p+8<=e:
                    m2g=gd[p:p+4][::-1]; sz=struct.unpack_from('<I',gd,p+4)[0]
                    if m2g==b'MOPY': fl=np.frombuffer(gd,'u1',sz,p+8).reshape(-1,2)[:,0].astype('u2')
                    elif m2g==b'MPY2': fl=np.frombuffer(gd,'<u2',sz//2,p+8).reshape(-1,2)[:,0]
                    elif m2g==b'MOVI': idx=np.frombuffer(gd,'<u2',sz//2,p+8).astype('i4')
                    elif m2g==b'MOVX': idx=np.frombuffer(gd,'<u4',sz//4,p+8).astype('i4')
                    elif m2g==b'MOVT': vt=np.frombuffer(gd,'<f4',sz//4,p+8).reshape(-1,3)
                    p+=8+sz
                if fl is None or idx is None or vt is None: continue
                F=idx[:len(idx)-len(idx)%3].reshape(-1,3); n=min(len(F),len(fl)); F=F[:n]; fl=fl[:n]
                keep=((fl&0x08)!=0)|(((fl&0x20)!=0)&((fl&0x04)==0))
                Vs.append(vt); Fs.append(F[keep]+base); base+=len(vt)
        if Vs: r=(np.concatenate(Vs),np.concatenate(Fs))
    _wmo[fdid]=r; return r
def objects(m,tx,ty,seen):
    Vs=[];Fs=[];base=0
    dd,ww=placements(m,tx,ty)
    for nid,uid,pos,rot,sc in dd:
        if ('d',uid) in seen: continue
        seen.add(('d',uid)); g=m2(nid)
        if not g: continue
        R,tr=matrix(pos,rot,sc); V=g[0]@R.T+tr; F=g[1].copy()
        a=V[F[:,0]];b=V[F[:,1]];c=V[F[:,2]]; fl=np.cross(b-a,c-a)[:,2]<0; F[fl]=F[fl][:,::-1]
        Vs.append(V.astype('f4')); Fs.append(F+base); base+=len(V)
    for nid,uid,pos,rot,sc,ext in ww:
        if ('w',uid) in seen: continue
        seen.add(('w',uid)); g=wmo(nid)
        if not g: continue
        R,tr=matrix(pos,rot,sc); V=g[0]@R.T+tr
        Vs.append(V.astype('f4')); Fs.append(g[1]+base); base+=len(V)
    if not Vs: return np.zeros((0,3),'f4'),np.zeros((0,3),'i4')
    return np.concatenate(Vs),np.concatenate(Fs)
