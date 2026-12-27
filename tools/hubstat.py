import sys, csv, glob, collections
titles={}
for l in open('dumps/v1117-Orc.tsv',encoding='utf-8',errors='replace'):
    c=l.split('\t'); titles[c[0]]=c[1].strip() if len(c)>1 else ''
zn={}
try:
    for l in open('/home/claude/nm/lt/zones.tsv'): c=l.rstrip('\n').split('\t'); zn[c[0]]=c[-1] if not c[-1].replace('.','').isdigit() else c[0]
except Exception: pass
rows=[]
for f in (sys.argv[1:] or glob.glob('hubs/*.tsv')):
    for l in open(f,encoding='utf-8',errors='replace'):
        c=l.rstrip('\n').split('\t')
        if len(c)<19: c+=['']*(19-len(c))
        rows.append(c)
def sk(s):
    out=[]
    for t in s.split():
        p=t.split(':')
        if len(p)>=5: out.append(dict(id=p[0],near=float(p[1]),work=float(p[2]),value=float(p[3]),kind=p[4],detour=float(p[5]) if len(p)>5 else -1,rate=float(p[6]) if len(p)>6 else -1))
    return out
fixed=collections.OrderedDict(); left=[]
for c in rows:
    if c[7]=='ERR' or c[13]=='ERR': continue
    old={x['id']:x for x in sk(c[12])}; new={x['id']:x for x in sk(c[18])}
    for i,x in old.items():
        if i not in new: fixed.setdefault((c[1],i),[]).append(c)
    for i,x in new.items():
        left.append((c,x))
print('cases',len(rows),'errors',sum(1 for c in rows if c[7]=='ERR' or c[13]=='ERR'))
print('quests the old route left out and the new one takes along (zone, quest):',len(fixed))
if '-v' in sys.argv or True:
    byz=collections.defaultdict(set)
    for (z,i),cs in fixed.items(): byz[z].add(i)
    for z in sorted(byz): print('  ',z,len(byz[z]),'; '.join(sorted(titles.get(i,i) for i in byz[z]))[:400])
# still left out: classify
cl=collections.Counter(); sus=collections.OrderedDict()
for c,x in left:
    secs=float(c[14] or 0)
    bar=float(c[16] or 0)
    if x['detour']>=3000: k='far: over 3000 yards of extra walking, or another zone'
    elif secs>=1500: k='half hour full'
    elif x['rate']<bar*0.3: k='too little XP for its time'
    else: k='near, time to spare'; sus.setdefault((c[1],x['id']),[]).append((c,x))
    cl[k]+=1
print('still left out, by reason (case counts):',dict(cl))
print('near with time to spare (distinct zone/quest):',len(sus))
for (z,i),v in list(sus.items())[:60]:
    c,x=v[0]
    print('  ',c[0],z,'L'+c[4],titles.get(i,i)[:34],'detour %.0f yd rate %.2f (bar %s) work %.0f s value %.0f %s; route %s s'%(x['detour'],x['rate'],c[16],x['work'],x['value'],x['kind'],c[14]))
