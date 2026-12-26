"""The second judge: the skin itself, point by point, against the floor, the equipment and the rest of the body."""
import os; os.environ['VECLIB_MAXIMUM_THREADS']='1'
import sys,pickle,solve,collections
from multiprocessing import Pool
from scipy.spatial import cKDTree
from skin import *
from export import hands
from grip import worn
db=None
PARTS=None
def parts():
    global PARTS
    if PARTS is None:
        b,w=skinw(); d=b[:,0]; g={}
        name=lambda s:'arm' if s.startswith(('upperArm','elbowH')) and not s.startswith('upperArmA') else 'fore' if s.startswith('fore') else 'hand' if s.startswith(('hand','fing','thumb')) else 'thigh' if s.startswith('thigh') and not s.startswith('thighA') else 'shin' if s.startswith('shin') else 'foot' if s.startswith(('foot','toes','ankle')) else 'head' if s=='head' else 'trunk' if s in('hips','spine','chest') else None
        for i,s in enumerate(SB):
            n=name(s)
            if n: k=n+(s[-1] if n not in('head','trunk') else ''); g.setdefault(k,[]).append(i)
        PARTS={k:np.where(np.isin(d,v)&(w[:,0]>.6))[0] for k,v in g.items()}
    return PARTS
NEAR={('arm','fore'),('fore','hand'),('thigh','shin'),('shin','foot'),('arm','trunk'),('trunk','thigh'),('head','trunk')}
SOFT={('fore','arm'):.03,('shin','thigh'):.035,('thigh','trunk'):.03,('trunk','arm'):.03,('thigh','thigh'):.02}
def inside(P,Q,Nq,tree):   # how deep points P are under the surface Q
    d,i=tree.query(P,distance_upper_bound=.09); ok=np.isfinite(d); o=np.zeros(len(P)); v=P[ok]-Q[i[ok]]; s=(v*Nq[i[ok]]).sum(1); lat=np.linalg.norm(v-s[:,None]*Nq[i[ok]],axis=1); o[ok]=np.where((s<0)&(lat<.012),-s,0); return o
def one(n): return n,measure(solve.Move(n,solve.BODY),db[n][1])
LIM={'floor':.022,'gym ball':.06}
def limit(k): return round(1000*LIM.get(k,.03 if k[:-1] in('mat','bench','block') else .025 if k=='kettlebell' else .02))
def measure(m,S):
    P,Nn=worn(m); bi,bw=skinw(); g=parts(); o={}; kd=hands(m)
    def worst(k,v):
        if v>o.get(k,0): o[k]=v
    for t in range(0,m.N,max(1,m.N//12)):
        S1={k:v[t:t+1] for k,v in S.items()}; F=m.b.fk(S1); Rw,T=allbones(m.b,S1,F,kd); v,no=dqs(P,Nn,Rw,T,bi,bw)
        worst('floor',float(-v[:,1].min()))
        for i,bx in enumerate(m.box): worst(f'{bx[3]}{i}',float(-boxsd_(v,bx).min()))
        hand=np.concatenate([g['handL'],g['handR']]); out=np.ones(len(v),bool); out[np.isin(bi[:,0],[SX[b] for b in SB if b.startswith(('hand','fing','thumb'))])]=False; w=v[out]
        G=m.held(F); hl,hr=G['L'][0][0],G['R'][0][0]; K_=m.kinds
        def rod(k,a,c,r,q=w): d=c-a; tt=np.clip(((q-a)@d)/(d@d),0,1); worst(k,float(r-np.linalg.norm(q-a-tt[:,None]*d,axis=1).min()))
        firm=v[~np.isin(bi[:,0],[SX['pitL'],SX['pitR']])]
        def disc(k,c,ax,r,h): q=firm-c; y=np.abs(q@ax); rr=np.linalg.norm(q-(q@ax)[:,None]*ax,axis=1); worst(k,float(np.minimum(r-rr,h-y).max()))
        if ('barbell' in K_ and K_['barbell'].get('grip')!='landmine') or 'pullUpBar' in K_:
            c=(hl+hr)/2;ax=nz(hr-hl); rod('bar',c-ax*.85,c+ax*.85,.02)
            if 'barbell' in K_:
                for s in(-.66,.66): disc('plate',c+ax*s,ax,.2,.05)
        if 'barbellOnBack' in K_: c=m.backbar(F)[0];ax=F[0][0,IX['chest']]@np.array([0,0,1.]); rod('back bar',c-ax*.85,c+ax*.85,.02)
        if 'dumbbells' in K_:
            for q in 'LR':
                if m.hands[q]['kind']=='grip':
                    for s in(-.12,.12): disc('dumbbell',G[q][0][0]+G[q][1][0]*s,G[q][1][0],.085,.045)
        if 'kettlebell' in K_: c=m.bell(F,[q for q in 'LR' if m.hands[q]['kind']=='grip'])[0]; worst('kettlebell',float(.1-np.linalg.norm(w-c,axis=1).min()))
        if 'medicineBall' in K_: worst('ball held',float(.12-np.linalg.norm(w-(hl+hr)/2,axis=1).min()))
        for p in m.m['props']:
            if p['kind']=='ball' and p.get('grip')!='feet': r=(p.get('size') or [.65])[0]/2; worst('gym ball',float(r-np.linalg.norm(v-np.array(p.get('at') or [0,r,0]),axis=1).min()))
        if 'footplate' in K_: worst('foot plate',float(-boxsd_(v,(*plate(K_['footplate'],F),'plate')).min()))
        tr={k:cKDTree(v[i]) for k,i in g.items()}
        for a in g:
            for b in g:
                if a==b: continue
                pa,pb=a.rstrip('LR'),b.rstrip('LR'); same=a[-1]==b[-1] or pa in('head','trunk') or pb in('head','trunk')
                if same and ((pa,pb) in NEAR or (pb,pa) in NEAR): continue
                q=v[g[a]][::4]; lo,hi=v[g[b]].min(0)-.01,v[g[b]].max(0)+.01; q=q[((q>lo)&(q<hi)).all(1)]
                if len(q): 
                    e=inside(q,v[g[b]],no[g[b]],tr[b]); al=SOFT.get((pa,pb),SOFT.get((pb,pa),0)); worst('x'.join(sorted((a,b))),float(np.sort(e)[-6 if len(e)>6 else 0]-al))
    return {k:round(x*1000) for k,x in o.items() if x*1000>limit(k)}
def boxsd_(x,bx): at,Rb,h,_=bx; q=np.abs((x-at)@Rb)-h; return np.where((q<0).all(1),q.max(1),0.)
def init(p):
    global db; db=pickle.load(open(p,'rb'))
if __name__=='__main__':
    init(sys.argv[1]); names=sys.argv[2:] or sorted(db)
    with Pool(8,init,(sys.argv[1],)) as p: R_=dict(p.imap_unordered(one,names))
    bad={k:v for k,v in R_.items() if v}; print(len(names),'checked',len(bad),'with faults'); print(collections.Counter(x for r in bad.values() for x in r).most_common(30))
    for k in sorted(bad): print(k,bad[k])
