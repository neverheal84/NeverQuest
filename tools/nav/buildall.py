import sys, os, numpy as np, time
import build, geom
part,parts=int(sys.argv[1]),int(sys.argv[2]); tag=f'_{part}'
OUT='/home/claude/nm/out4'
todo=[]
for m in (0,1,2991):
    for (tx,ty) in sorted(geom.tiles(m), key=lambda k:(k[1],k[0])):
        if ty%parts==part: todo.append((m,tx,ty))
for m,tx,ty in todo:
    f=f'{OUT}/{m}_{tx}_{ty}.npz'
    if os.path.exists(f): continue
    try:
        r=build.build(m,tx,ty,tag)
        if r is None or r['np']==0: np.savez(f,n=0)
        else: np.savez_compressed(f,n=r['np'],verts=r['verts'],polys=r['polys'],areas=r['areas'],bmin=np.array(r['bmin']),drops=r['drops'])
    except Exception as e:
        print('ERR',m,tx,ty,e,flush=True)
print('PART DONE',flush=True)
