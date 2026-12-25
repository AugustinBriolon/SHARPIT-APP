import pickle,solve
from check import *
db=pickle.load(open('man.pkl','rb'))
for n in sorted(solve.MO):
    m=solve.Move(n,solve.BODY); c=m.kinds.get('cable'); pl=[p for p in m.m['props'] if p['kind']=='pole']
    if not c and not pl: continue
    P,Nn,_=mesh(m.b.who); bi,bw=skinw(); bad=0; B_=[]
    if c:
        a=np.array(c['at'],float); at=[a] if a[2]==0 or c.get('grip')=='bar' else [a,a*[1,1,-1]]
        for x in at: h=(max(x[1],.3)+.15)/2; B_.append((np.array([x[0]+(.08 if x[0]>=0 else -.08)*(1 if not c.get('size') else c['size'][0]/.08),h,x[2]]),np.eye(3),np.array([.04,h,.04]),'col'))
    for p in pl: a=np.array(p.get('at') or [0,0,0],float); h=(p.get('size') or [0,2.4])[1]/2; B_.append((np.array([a[0],h,a[2]]),np.eye(3),np.array([.03,h,.03]),'pole'))
    S=db[n][1]; out=0
    for t in range(0,m.N,4):
        S1={k:v[t:t+1] for k,v in S.items()}; F=m.b.fk(S1); Rw,T=allbones(m.b,S1,F,hands(m)); v,_=dqs(P[::3],Nn[::3],Rw,T,bi[::3],bw[::3]); keep=~np.isin(bi[::3][:,0],[SX[b] for b in SB if b.startswith(('hand','fing','thumb'))]) if pl else np.ones(len(v),bool)
        out=max(out,max(float(-boxsd_(v[keep],b).min()) for b in B_))
    seat=[bx[3] for bx in m.box for b in B_ if (np.abs(bx[0]-b[0])<bx[2]+b[2]).all() and bx[3]!='mat']
    if out>.004 or seat: print(n,round(out*1000),'mm in the body',seat,c or pl)
