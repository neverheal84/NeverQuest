import os, struct, urllib.request, time
RAW='/home/claude/nm/raw'; BUILD='1.60.1.70245'
def get(fdid, retries=4):
    p=f'{RAW}/{fdid}'
    if os.path.exists(p): return open(p,'rb').read()
    if os.path.exists(p+'.missing'): return None
    for a in range(retries):
        try:
            req=urllib.request.Request(f'https://wago.tools/api/casc/{fdid}?version={BUILD}',headers={'User-Agent':'curl/8'})
            d=urllib.request.urlopen(req,timeout=60).read()
            open(p+'.tmp','wb').write(d); os.rename(p+'.tmp',p); return d
        except urllib.error.HTTPError as e:
            if e.code==404: open(p+'.missing','w').close(); return None
            time.sleep(2+3*a)
        except Exception: time.sleep(2+3*a)
    return None
def chunks(d):
    i=0; n=len(d)
    while i+8<=n:
        magic=d[i:i+4][::-1].decode('latin1'); size=struct.unpack_from('<I',d,i+4)[0]
        yield magic, i+8, size
        i+=8+size
def wdt_tiles(fdid):
    d=get(fdid); out={}
    for m,o,s in chunks(d):
        if m=='MAID':
            for k in range(4096):
                v=struct.unpack_from('<8I',d,o+k*32)
                if v[0]: out[(k%64,k//64)]=dict(root=v[0],obj0=v[1],obj1=v[2],tex0=v[3],lod=v[4])
    return out
