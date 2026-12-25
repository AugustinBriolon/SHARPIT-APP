"""What the skin does beyond its bones. Two passes: the weights that follow the elastic skin best and the few shapes
that make up the rest (skin.pkl), then how much of each shape every frame of every movement asks for (coef.pkl)."""
import os; os.environ['VECLIB_MAXIMUM_THREADS']='1'
import sys,pickle,time,numpy as np
from multiprocessing import Pool
import solve
from flesh import *
from export import hands
PARTS={'L':16,'R':16,'Lleg':5,'Rleg':5}; SHIP=[b for b in SB if not b.startswith('pit')]; db=None; model=None
def carried(Rw,bi,bw):
    q=quat(Rw); Q=q[bi]; sg=np.sign((Q*Q[:,:1]).sum(-1,keepdims=True)); sg[sg==0]=1; Q=(Q*bw[...,None]*sg).sum(1); return Q/np.linalg.norm(Q,axis=1,keepdims=True)
def unspin(Q,p): w,v=Q[:,:1],-Q[:,1:]; return p+2*np.cross(v,np.cross(v,p)+w*p)
def spin(Q,p): return unspin(Q*[1,-1,-1,-1],p)
def frames(who,n,every):   # the elastic skin of a movement, frame by frame
    m=solve.Move(n,solve.BODIES[who]); S=db[who][n][1]; P,Nn,_=mesh(who); bi,bw=skinw(); kd=hands(m); last={}
    for k,t in enumerate(range(0,m.N,every)):
        S1={a:b[t:t+1] for a,b in S.items()}; F=m.b.fk(S1); Rw,T=allbones(m.b,S1,F,kd); v,_=dqs(P,Nn,Rw,T,bi,bw); o={}; Q=carried(Rw,bi,bw)   # what was found just before starts the next, turned with the body
        for p in PARTS:
            i=SX[('thighA' if p[1:] else 'upperArmA')+p[0]]; r=setup(who,p)['r']; x=elastic(who,p,v,lambda q:q@Rw[i].T+T[i],it=(12 if k==0 else 4) if p[1:] else (20 if k==0 else 6),x0=v[r]+spin(Q[r],last[p]) if p in last else None); last[p]=unspin(Q[r],x[r]-v[r]); o[p]=x[r]
        yield Rw,T,o
def first(job): who,n,every=job; return who,[(Rw.astype('f4'),T.astype('f4'),{p:x.astype('f4') for p,x in o.items()}) for Rw,T,o in frames(who,n,every)]
def fitted(part,fr):   # weights on at most four bones, all positive, one in all
    r=region(part); s=part[0]; bi,bw=skinw(); cand=[SX[b] for b in((['hips','spine','chest','thigh'+s,'thighA'+s,'hipH'+s]) if part[1:] else ['spine','chest','neck','clav'+s,'deltH'+s,'upperArmA'+s,'upperArm'+s,'elbowH'+s,'foreArmA'+s])]; c=len(cand)
    W0=np.zeros((len(r),len(SB))); np.put_along_axis(W0,bi[r],bw[r],1); old=W0[:,cand]; H=np.zeros((len(r),c,c)); g=np.zeros((len(r),c)); tr=trust(part)[0]
    for who,Rw,T,o in fr:
        P=mesh(who)[0][r]; Y=np.einsum('bij,nj->nbi',Rw[cand],P)+T[cand]; H+=np.einsum('nbi,nci->nbc',Y-o[part][:,None],Y-o[part][:,None])
    H/=len(fr); H+=np.eye(c)*2e-5; keep=np.ones((len(r),c),bool)
    def solve_(keep):   # min w'Hw, sum w = 1, w >= 0
        on=keep.copy(); 
        for _ in range(c):
            A=H*(on[:,:,None]&on[:,None,:])+np.eye(c)*(~on)[:,None,:]; w=np.linalg.solve(A,(on*1.)[...,None])[...,0]*on; w/=w.sum(1,keepdims=True); bad=w<-1e-9
            if not bad.any(): break
            worst=np.where(bad,w,0).argmin(1); hit=bad.any(1); on[np.where(hit)[0],worst[hit]]=False
        return np.maximum(w,0)
    w=solve_(keep); top=np.argsort(-w,1)[:,:4]; keep[:]=False; np.put_along_axis(keep,top,True,1); w=solve_(keep&(w>0)); return r,cand,w/w.sum(1,keepdims=True)
def shipped():
    return model['bi'],model['bw']
def rest(part,who,Rw,T,x):
    r=model[part]['points']; P,Nn,_=mesh(who); bi,bw=shipped(); 
    if part[1:]: v,_=dqs(P[r],Nn[r],Rw,T,bi[r],bw[r])
    else: v=(bw[r][...,None]*(np.einsum('nkij,nj->nki',Rw[bi[r]],P[r])+T[bi[r]])).sum(1)   # plain blending: it was fitted for it
    return unspin(quat(Rw[[SX[('hipH' if part[1:] else 'deltH')+part[0]]]]).repeat(len(r),0),x-v)   # told along the bone that folds the joint
def second(job):
    who,n,every=job; C={p:[] for p in PARTS}; E={p:[] for p in PARTS}
    for Rw,T,o in frames(who,n,every):
        for p in PARTS: d=rest(p,who,Rw,T,o[p]).reshape(-1); c=model[p]['inv']@d; C[p].append(c); E[p].append(np.linalg.norm((d-c@model[p]['flat']).reshape(-1,3),axis=1))
    return who,n,{p:np.array(c) for p,c in C.items()},{p:(np.mean(e),np.percentile(e,99),np.max(e)) for p,e in E.items()}
def init(a,b=None):
    global db,model; db,model=a,b
if __name__=='__main__':
    stage=sys.argv[1]; names=sys.argv[4:]; t=time.time(); D=dict(SteelMan=pickle.load(open(sys.argv[2],'rb')),SteelWoman=pickle.load(open(sys.argv[3],'rb'))); names=names or sorted(D['SteelMan']); every=int(os.environ.get('EVERY',2)); J_=int(os.environ.get('JOBS',8))
    if stage=='fit':
        if os.path.exists('fr.pkl') and os.environ.get('SAME'): fr=pickle.load(open('fr.pkl','rb'))
        else:
          with Pool(J_,init,(D,)) as p: fr=[(w,)+x for w,l in p.imap_unordered(first,[(w,n,every) for n in names for w in D]) for x in l]
        pickle.dump(fr,open('fr.pkl','wb')); print('elastic',len(fr),'frames',round(time.time()-t),'s'); bi,bw=skinw(); W=np.zeros((len(bi),len(SB))); np.put_along_axis(W,bi,bw,1)
        for s in 'LR': W[:,SX['chest']]+=W[:,SX['pit'+s]]; W[:,SX['pit'+s]]=0
        for part in PARTS:
            if part[1:]: continue
            r,cand,w=fitted(part,fr); W[r]=0; W[np.ix_(r,cand)]=w
        b=np.argsort(-W,1)[:,:4]; w=np.take_along_axis(W,b,1); k=np.round(w/w.sum(1,keepdims=True)*255).astype(int); k[:,0]+=255-k.sum(1); model=dict(bi=b,bw=k/255.)
        for part,K_ in PARTS.items():
            model[part]=dict(points=region(part)); A=np.array([rest(part,w_,Rw,T,o[part]).reshape(-1) for w_,Rw,T,o in fr],'f4'); G=(A@A.T).astype(float); ev,U=np.linalg.eigh(G); ev,U=ev[::-1][:K_],U[:,::-1][:,:K_]; B=(U/np.sqrt(np.maximum(ev,1e-14))).T@A; B/=np.abs(B).max(1,keepdims=True); q=np.round(B*127); B=q/127; inv=np.linalg.solve(B@B.T,B); C=A@inv.T; E=np.linalg.norm((A-C@B).reshape(len(A),-1,3),axis=2); raw=np.linalg.norm(A.reshape(len(A),-1,3),axis=2)
            print(part,A.shape[1]//3,'points, corrected by mean',(raw.mean()*1000).round(1),'max',(raw.max()*1000).round(),'mm; left mean',(E.mean()*1000).round(2),'p99',(np.percentile(E,99)*1000).round(1),'max',(E.max()*1000).round(1),'mm; coef',np.abs(C).max().round(3)); model[part].update(shapes=q.astype('i1').reshape(K_,-1,3),flat=B,inv=inv)
        pickle.dump(model,open('skin.pkl','wb')); print(round(time.time()-t),'s')
    else:
        model=pickle.load(open('skin.pkl','rb')); err=[]; out=pickle.load(open('coef.pkl','rb')) if sys.argv[4:] and os.path.exists('coef.pkl') else {}   # names given: the others stay as they were
        with Pool(J_,init,(D,model)) as p:
            for w,n,c,e in p.imap_unordered(second,[(w,n,every) for n in names for w in D]): out[w,n]=c; err.append((max(e[q][1] for q in PARTS),w,n,{q:[round(float(z)*1000,1) for z in e[q]] for q in PARTS}))
        pickle.dump(out,open('coef.pkl','wb')); err.sort(key=lambda e:-e[0]); print(len(out),'loops',round(time.time()-t),'s; the furthest:'); [print(' ',*e[1:]) for e in err[:8]]
