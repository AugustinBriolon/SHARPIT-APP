"""Finds, frame by frame, the pose the real body can hold for what a movement intends."""
import json,sys,numpy as np
from body import *
from solids import fit
rng=np.random.default_rng(0)
def ex(v):  # exp map, (...,3)->(...,3,3)
    a=np.linalg.norm(v,axis=-1,keepdims=True)[...,None]; K_=np.zeros(v.shape[:-1]+(3,3)); x,y,z=v[...,0],v[...,1],v[...,2]
    K_[...,0,1]=-z;K_[...,0,2]=y;K_[...,1,0]=z;K_[...,1,2]=-x;K_[...,2,0]=-y;K_[...,2,1]=x
    a2=np.maximum(a,1e-9); return np.eye(3)+np.where(a<1e-6,1,np.sin(a2)/a2)*K_+np.where(a<1e-6,.5,(1-np.cos(a2))/a2**2)*(K_@K_)
def axrot(ax,t): return ex(ax*np.asarray(t)[...,None])
nz=lambda v:v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)
mv=lambda R_,v:np.einsum('...ij,...j->...i',R_,v)
def swing(a,b):
    a,b=np.broadcast_arrays(nz(a),nz(b)); v=np.cross(a,b); c=(a*b).sum(-1); s=np.linalg.norm(v,axis=-1); ang=np.arctan2(s,c)
    alt=np.cross(a,np.where(abs(a[...,1:2])<.9,[0,1.,0],[1.,0,0])); ax=np.where(s[...,None]>1e-6,v,alt); return ex(nz(ax)*ang[...,None])
SC=['sp_f','sp_s','sp_t','ch_f','ch_s','ch_t','nk_f','nk_s','nk_t']+[n+s for s in 'LR' for n in('cl_e','cl_p','elbow','pron','wr_f','wr_d','knee','an_f','an_i','toe')]
SI={n:i for i,n in enumerate(SC)}; NS=len(SC)
D=np.pi/180
LIM=dict(sp_f=(-22,48),sp_s=(-22,22),sp_t=(-14,14),ch_f=(-18,38),ch_s=(-20,20),ch_t=(-32,32),nk_f=(-40,38),nk_s=(-35,35),nk_t=(-45,45),cl_e=(-6,28),cl_p=(-16,18),elbow=(0,148),pron=(0,172),wr_f=(-88,80),wr_d=(-24,32),knee=(0,152),an_f=(-62,34),an_i=(-22,22),toe=(-38,68))
LO=np.array([LIM[n if n in LIM else n[:-1]][0] for n in SC])*D; HI=np.array([LIM[n if n in LIM else n[:-1]][1] for n in SC])*D
NP=3+3*5+NS   # root move, root turn, shoulders, hips, scalars
class Body:
    def __init__(s,who):
        s.who=who; s.J=joints(who); s.piv=pivots(s.J); s.caps=fit(who); J=s.J
        s.h={};s.u={}
        for q in 'LR':
            g=lambda n:side(J[n],q)
            s.u[q]=(nz(g('elbow')-g('shoulder')),nz(g('wrist')-g('elbow'))); z=np.array([0,0,1.]); s.h[q]=nz(z-(z@s.u[q][0])*s.u[q][0])
        s.capb=np.array([IX[c[1]] for c in s.caps]); s.ca=np.array([c[2] for c in s.caps]); s.cb=np.array([c[3] for c in s.caps]); s.cr=np.array([c[4] for c in s.caps]); s.cn=[c[0] for c in s.caps]
        s.pairs=s.mkpairs()
        w,k=J['wrist'],J['knuckle']; d=nz(k-w); a=np.array([0,0,1.]); n=nz(np.cross(d,a)); n=n*np.sign(n[0])
        s.palm={}
        for q in 'LR': s.palm[q]=dict(p=side(w+(k-w)*.80,q),g=side(w+(k-w)*.96,q),d=side(d,q),n=side(n,q),a=np.array([0,0,1.]))
    def mkpairs(s):
        part=lambda n:n.rstrip('LR').rstrip('0123456789'); sd=lambda n:n[-1] if n[-1] in 'LR' else ''
        o=[]
        ok_adj={('thigh','shin'),('upperArm','foreArm'),('foreArm','palmA'),('foreArm','palmB'),('palmA','palmB'),('palmA','fing'),('palmB','fing'),('foreArm','fing'),('shin','heel'),('shin','toes'),('heel','toes'),('neck','skull'),('neck','jaw'),('skull','jaw'),('trunk','neck'),('trunk','trunk')}
        N=len(s.cn)
        for i in range(N):
            for j in range(i+1,N):
                a,b=s.cn[i],s.cn[j]; pa,pb=part(a),part(b); same=sd(a)==sd(b)
                if pa==pb and same: continue
                if ((pa,pb) in ok_adj or (pb,pa) in ok_adj) and (same or not sd(a) or not sd(b)): continue
                if pa=='trunk' and pb=='upperArm' and not(b[8]=='1' and int(a[5]) in(2,3,4)): continue
                if pa=='trunk' and pb=='thigh' and not(b[5]=='1' and int(a[5])>=3): continue
                if {pa,pb}=={'thigh'} and a[5]=='0' and b[5]=='0': continue
                if pa in('neck','skull','jaw') and pb in('upperArm',) and b[8]=='0': continue
                o.append((i,j))
        return np.array(o)
    def fk(s,S):
        """S: root(B,3) Rr(B,3,3) sh{L,R} hp{L,R} q(B,NS) -> R(B,nb,3,3) t(B,nb,3) with point = R p + t"""
        B=S['root'].shape[0]; Rw=np.zeros((B,len(BONES),3,3)); X=np.zeros((B,len(BONES),3)); q=S['q']; z=np.array([0,0,1.])
        g=lambda n:q[:,SI[n]]
        def put(b,Rl):
            p=PARENT[b]; i=IX[b]; k=IX[p]; Rw[:,i]=Rw[:,k]@Rl; X[:,i]=X[:,k]+mv(Rw[:,k],s.piv[i]-s.piv[k])
        Rw[:,0]=S['Rr']; X[:,0]=S['root']
        rv=lambda f,sd,t:ex(np.stack([-sd,t,-f],-1))    # forward flex about -z, side bend about x, turn about y
        put('spine',rv(g('sp_f'),g('sp_s'),g('sp_t'))); put('chest',rv(g('ch_f'),g('ch_s'),g('ch_t'))); nk=(g('nk_f'),g('nk_s'),g('nk_t'))
        put('neck',rv(*[v*.5 for v in nk])); put('head',rv(*[v*.5 for v in nk]))
        for q_ in 'LR':
            m=-1. if q_=='L' else 1.; h=s.h[q_]; uf=s.u[q_][1]
            put('clav'+q_,ex(np.stack([-m*g('cl_e'+q_)*-1*-1,m*g('cl_p'+q_),0*g('cl_e'+q_)],-1)))
            i=IX['upperArm'+q_]; c=IX['clav'+q_]; ch=IX['chest']; Rw[:,i]=Rw[:,ch]@S['sh'+q_]; X[:,i]=X[:,c]+mv(Rw[:,c],s.piv[i]-s.piv[c])
            E=axrot(h,g('elbow'+q_)); put('foreArm'+q_,E@axrot(-m*uf*1.,g('pron'+q_)*.0))
            f=IX['foreArm'+q_]; i=IX['hand'+q_]; dn=s.palm[q_]
            Rh=axrot(-m*uf,g('pron'+q_))@axrot(np.array([0,0,1.]),g('wr_f'+q_))@axrot(dn['n'],-m*g('wr_d'+q_))
            Rw[:,i]=Rw[:,f]@Rh; X[:,i]=X[:,f]+mv(Rw[:,f],s.piv[i]-s.piv[f])
            for b in('fingers1','fingers2','thumb'): put(b+q_,np.broadcast_to(np.eye(3),(B,3,3)))
            i=IX['thigh'+q_]; Rw[:,i]=Rw[:,0]@S['hp'+q_]; X[:,i]=X[:,0]+mv(Rw[:,0],s.piv[i]-s.piv[0])
            put('shin'+q_,axrot(-z,g('knee'+q_))); put('foot'+q_,axrot(z,g('an_f'+q_))@axrot(np.array([1.,0,0]),m*g('an_i'+q_))); put('toes'+q_,axrot(z,g('toe'+q_)))
        return Rw,X
    def at(s,F,b,p): Rw,X=F; i=IX[b]; return X[:,i]+mv(Rw[:,i],p-s.piv[i])
    def caps_at(s,F):
        Rw,X=F; R_=Rw[:,s.capb]; x=X[:,s.capb]; pv=s.piv[s.capb]; return x+mv(R_,s.ca-pv),x+mv(R_,s.cb-pv)
def step(S,d):
    o={k:v.copy() for k,v in S.items()}; o['root']=o['root']+d[:,0:3]
    for i,k in enumerate(['Rr','shL','shR','hpL','hpR']): o[k]=o[k]@ex(d[:,3+3*i:6+3*i])
    o['q']=o['q']+d[:,18:]; return o
def rep(S,n): return {k:np.repeat(v,n,0) for k,v in S.items()}
def segseg(p1,q1,p2,q2):
    d1,d2,r=q1-p1,q2-p2,p1-p2; a=(d1*d1).sum(-1);e=(d2*d2).sum(-1);f=(d2*r).sum(-1);c=(d1*r).sum(-1);b=(d1*d2).sum(-1);dn=a*e-b*b
    s=np.where(dn>1e-9,np.clip((b*f-c*e)/np.maximum(dn,1e-9),0,1),0.); t=(b*s+f)/np.maximum(e,1e-9); tc=np.clip(t,0,1); s=np.where(tc!=t,np.clip((b*tc-c)/np.maximum(a,1e-9),0,1),s)
    return np.linalg.norm(p1+d1*s[...,None]-p2-d2*tc[...,None],axis=-1)
