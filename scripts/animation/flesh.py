"""The skin as a sheet that resists stretching: it corrects what bones alone get wrong around the shoulder."""
import os; os.environ['VECLIB_MAXIMUM_THREADS']='1'
import numpy as np
from scipy.sparse import coo_matrix,diags,identity
from scipy.sparse.linalg import splu
import skin
from skin import *
_f={}
def region(s):
    """points free to move around one shoulder, in the man's file axes"""
    p=load('SteelMan')[0]; q=p*[1 if s[0]=='L' else -1,1,1]
    if s[1:]=='leg': return np.where((q[:,0]>.012)&(q[:,1]>.70)&(q[:,1]<1.04)&~armpart())[0]
    a=np.array(J0['shoulder']);e=np.array(J0['elbow']); arm=armpart()&(q[:,0]>0); u=((q-a)@(e-a))/((e-a)@(e-a))
    side_=q[:,0]>.055
    free=side_&(q[:,1]>1.02)&(q[:,1]<1.475)&~(arm&(u>.95)); free&=~((~arm)&(q[:,1]<1.2)&(q[:,0]>.2)); return np.where(free)[0]
from body import J0
def setup(who,s):
    k=(who,s)
    if k in _f: return _f[k]
    P,_,F=mesh(who); r=region(s); n=len(P); T=F; W=np.zeros(0)
    v=[P[T[:,i]] for i in range(3)]; I=[];Jj=[];V=[]
    for a,b,c in((0,1,2),(1,2,0),(2,0,1)):
        x=v[a]-v[c];y=v[b]-v[c]; ct=(x*y).sum(1)/np.maximum(np.linalg.norm(np.cross(x,y),axis=1),1e-9); ct=np.clip(ct,.05,4)/2; I+=[T[:,a],T[:,b]];Jj+=[T[:,b],T[:,a]];V+=[ct,ct]
    A=coo_matrix((np.concatenate(V),(np.concatenate(I),np.concatenate(Jj))),shape=(n,n)).tocsr()
    B=A[r]; near=np.unique(np.r_[r,B.indices]); loc=-np.ones(n,int); loc[near]=np.arange(len(near)); fr=loc[r]
    Al=A[near][:,near].tocoo(); L=diags(np.asarray(Al.tocsr().sum(1)).ravel())-Al.tocsr()
    _f[k]=dict(r=r,near=near,free=fr,fix=np.setdiff1d(np.arange(len(near)),fr),i=Al.row,j=Al.col,w=Al.data,L=L.tocsr(),P=P[near],n=len(near)); return _f[k]
def polar(M):
    U,_,V=np.linalg.svd(M); d=np.sign(np.linalg.det(U@V)); U=U.copy(); U[...,:,2]*=d[...,None]; return U@V
def trust(s):
    """how much each point of the region believes its bones: fully at the edges, hardly in the armpit"""
    p=load('SteelMan')[0]; q=(p*[1 if s[0]=='L' else -1,1,1])[region(s)]
    if s[1:]=='leg':
        a=np.array(J0['hip']);e=np.array(J0['knee']); u=((q-a)@(e-a))/((e-a)@(e-a)); d=a+np.clip(u,0,1)[:,None]*(e-a)
        return np.maximum.reduce([st((.80-q[:,1])/.09),st((q[:,1]-.95)/.08),st((.09-q[:,0])/.05),st((.005-q[:,2])/.05)]),0*u,None
    a=np.array(J0['shoulder']);e=np.array(J0['elbow']); arm=armpart()[region(s)]; u=((q-a)@(e-a))/((e-a)@(e-a))
    d=a+np.clip(u,0,1)[:,None]*(e-a); out=st((q[:,0]-d[:,0]+.035)/.05); ua=np.where(arm|((q[:,0]>.17)&(u>.3)),st((u-(.68-.22*out))/.28),0); tor=np.where(arm,0,np.maximum(st((.125-q[:,0])/.07),st((1.13-q[:,1])/.10))); up_=st((q[:,1]-1.41)/.05)*st((.15-q[:,0])/.05)
    c=st((q[:,0]-d[:,0]+.03)/.03)*st((u+.05)/.2)*np.where(arm,1,q[:,0]>.12); return np.maximum.reduce([ua,tor,up_]),c,d*[1 if s=='L' else -1,1,1]
def elastic(who,s,v,bone,it=25,x0=None,firm=1.2,core=.5,ease=1.):
    """v: skinned points of the whole body; bone(p): where the upper arm carries p. The region comes to rest between its edges, round its bone."""
    f=setup(who,s); P=f['P']; i,j,w=f['i'],f['j'],f['w']; n=f['n']; e0=P[i]-P[j]; fr,fx=f['free'],f['fix']
    if 'lu' not in f:
        t,c,_=trust(s); deg=np.bincount(i,w,n); h=(t**2*firm+2e-3)*deg[fr]; k=c*core*(1-t)*deg[fr]; f['h'],f['k']=h,k; J=joints(who); a,e=[side(J[z],s[0]) for z in(('hip','knee') if s[1:] else ('shoulder','elbow'))]; q=f['P'][fr]; u=np.clip(((q-a)@(e-a))/((e-a)@(e-a)),0.,1); f['ax']=a+u[:,None]*(e-a); f['rad']=np.linalg.norm(q-f['ax'],axis=1)
        f['lu']=splu((f['L'][fr][:,fr]+diags(h+k)).tocsc()); f['Lx']=f['L'][fr][:,fx]; f['deg']=deg; f['A']=coo_matrix((w,(i,j)),shape=(n,n)).tocsr(); f['sum']=coo_matrix((np.ones(len(i)),(i,np.arange(len(i)))),shape=(n,len(i))).tocsr()
    x=v[f['near']].copy(); y=x[fr].copy(); h,k=f['h'],f['k']; c=bone(f['ax'])
    if x0 is not None: x[fr]=x0
    for t in range(it):
        d=x[i]-x[j]; S=(f['sum']@(w[:,None,None]*d[:,:,None]*e0[:,None,:]).reshape(-1,9)); R_=polar(S.reshape(-1,3,3)).reshape(-1,9)
        for _ in range(2): R_=.4*R_+.6*(f['A']@R_)/f['deg'][:,None]
        R_=R_.reshape(-1,3,3); b=f['sum']@(.5*w[:,None]*np.einsum('nij,nj->ni',R_[i]+R_[j],e0)); r=x[fr]-c; r=c+r*np.maximum(1,.93*f['rad']/np.maximum(np.linalg.norm(r,axis=1),1e-6))[:,None]
        x[fr]=f['lu'].solve(b[fr]-f['Lx']@x[fx]+h[:,None]*y+k[:,None]*r)
    if ease>0 and not s[1:]:   # the fold of the scan opens: what is left of it is ironed
        if 'fold' not in f:
            q=load('SteelMan')[0][f['r']]*[1 if s=='L' else -1,1,1]; a_,c_=np.array([.158,1.205,.05]),np.array([.166,1.20,-.09]); u=np.clip(((q-a_)@(c_-a_))/((c_-a_)@(c_-a_)),0,1); f['fold']=np.exp(-(np.linalg.norm((q-a_-u[:,None]*(c_-a_))*[1,.8,1],axis=1)/.055)**2)[:,None]
            o_=(f['A']>0).astype(float); f['mean']=diags(1/np.maximum(1,np.asarray(o_.sum(1)).ravel()))@o_
        for _ in range(10): x[fr]+=ease*.8*f['fold']*((f['mean']@x)[fr]-x[fr])
    o=v.copy(); o[f['near'][fr]]=x[fr]; return o
def normals(v,F):
    n=np.cross(v[F[:,1]]-v[F[:,0]],v[F[:,2]]-v[F[:,0]]); o=np.zeros_like(v)
    for c in range(3): 
        for k in range(3): o[:,c]+=np.bincount(F[:,k],n[:,c],len(v))
    return nz(o)
if __name__=='__main__':
    import pickle,sys,solve,time
    db=pickle.load(open('man.pkl','rb')); Z=400; todo=[a.split('@') for a in sys.argv[2:]]; o=Image.new('RGB',(Z*4,Z*len(todo))); views=[(1.6,.3,.5),(.4,.3,1.6),(-1.5,.4,.9),(-1.6,.2,-.2)]
    for r_,(n,t) in enumerate(todo):
        m=solve.Move(n,solve.BODY); k=int(float(t)*m.N); S1={a:b[k:k+1] for a,b in db[n][1].items()}; F=m.b.fk(S1); Rw,T=allbones(m.b,S1,F,hands_(m)) if 0 else allbones(m.b,S1,F,{'L':'closed','R':'closed'}); P,Nn,Fc=mesh('SteelMan'); bi,bw=skinw(); v,_=dqs(P,Nn,Rw,T,bi,bw)
        t0=time.time()
        
        for s in('L','R','Lleg','Rleg'): i_=SX[('thighA' if s[1:] else 'upperArmA')+s[0]]; v=elastic('SteelMan',s,v,lambda p:p@Rw[i_].T+T[i_],it=int(os.environ.get('IT',25)))
        print(n,round(time.time()-t0,2),'s',len(setup('SteelMan','L')['r'])); nn=normals(v,Fc)
        for c,vw in enumerate(views):
            vd=nz(np.array(vw)); rr=nz(np.cross([0,1.,0],vd)); im=raster(v[Fc],lit(nn,vd,rr)[Fc],np.tile([214.,215,221],(len(Fc),1)),Z,vw,F[1][0,IX[os.environ.get('AT','upperArmL')]],.32); o.paste(Image.fromarray(np.clip(im,0,255).astype('u1')),(c*Z,r_*Z))
    o.save(sys.argv[1])
