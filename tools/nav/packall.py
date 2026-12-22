import os, sys, glob, pack, geom
D=sys.argv[1]; os.makedirs(D,exist_ok=True)
for f in glob.glob(D+'/Nav*.lua'): os.remove(f)
files=[]; tot=0
for m in (0,1,2991):
    blobs,st=pack.pack(m,list(geom.tiles(m).keys()))
    z=sum(len(b) for b in blobs.values()); tot+=z
    print(m,st,'tiles',len(blobs),'zlib',z,flush=True)
    files+=pack.write(m,blobs,D)
print('total zlib',tot,'files',len(files))
