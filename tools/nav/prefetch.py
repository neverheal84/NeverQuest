import sys, time, struct, os
from concurrent.futures import ThreadPoolExecutor
import wow, geom
t0=time.time(); LIMIT=float(sys.argv[1]) if len(sys.argv)>1 else 520
def have(f): return os.path.exists(f'{wow.RAW}/{f}') or os.path.exists(f'{wow.RAW}/{f}.missing')
def fetch_all(ids,label):
    ids=[i for i in dict.fromkeys(ids) if i and not have(i)]
    print(label,'to fetch',len(ids),flush=True)
    done=0
    with ThreadPoolExecutor(24) as ex:
        for _ in ex.map(wow.get,ids):
            done+=1
            if time.time()-t0>LIMIT: ex.shutdown(wait=False,cancel_futures=True); print('time up at',done,flush=True); return False
    return True
adt=[]
for m in (0,1,2991):
    for k,t in geom.tiles(m).items(): adt+= [t['root'],t['obj0']]
if not fetch_all(adt,'adt'): sys.exit(1)
m2s=set(); wmos=set()
for m in (0,1,2991):
    for (tx,ty) in geom.tiles(m):
        dd,ww=geom.placements(m,tx,ty)
        m2s.update(d[0] for d in dd); wmos.update(w[0] for w in ww)
print('unique m2',len(m2s),'wmo',len(wmos),flush=True)
if not fetch_all(sorted(wmos),'wmo roots'): sys.exit(1)
groups=[]
for w in sorted(wmos):
    d=wow.get(w)
    if not d: continue
    ng=0; gf=[]
    for mg,o,s in wow.chunks(d):
        if mg=='MOHD': ng=struct.unpack_from('<I',d,o+4)[0]
        elif mg=='GFID': gf=list(struct.unpack_from('<%dI'%(s//4),d,o))
    groups+=gf[:ng]
if not fetch_all(groups,'wmo groups'): sys.exit(1)
if not fetch_all(sorted(m2s),'m2'): sys.exit(1)
print('ALL DONE',time.time()-t0)
