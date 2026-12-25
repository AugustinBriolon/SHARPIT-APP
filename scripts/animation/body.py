"""The body: its points, bones, weights and the solids its parts are measured by. World: x ahead, y up, z the athlete's RIGHT."""
import struct, numpy as np
from scipy.sparse import coo_matrix, diags
import os
R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../SHARPIT-APP/')
K=1.06
SOFT0,SOFTN=1.22,12
def load(who):
    d=open(R+f'Steel/Body/{who}.bin','rb').read(); c,f=struct.unpack('<II',d[:8])
    q=np.frombuffer(d,dtype=[('p','<i2',3),('m','u1'),('w','u1'),('n','i1',4)],count=c,offset=8)
    F=np.frombuffer(d,'<u2',offset=8+c*12,count=f).reshape(-1,3).astype(int)
    p=q['p']*3e-5+[0,.858,0]; n=q['n'][:,:3]/127.
    return p,n,F,q['m'].astype(int),q['w']/255.
to=lambda p:np.stack([p[...,2],p[...,1],-p[...,0]],-1)   # file (left, up, ahead) -> world (ahead, up, right)
# joints on the man in file axes, left side
J0=dict(pelvis=(0,.86,-.005),spine=(0,1.0,-.03),chest=(0,1.17,-.035),neck=(0,1.45,-.035),head=(0,1.545,-.005),clav=(.03,1.41,-.01),shoulder=(.178,1.39,-.03),
 elbow=(.225,1.10,-.03),wrist=(.262,.862,.02),knuckle=(.265,.803,.043),pip=(.268,.768,.068),thumb=(.292,.838,.032),thumbTip=(.33,.797,.075),
 hip=(.09,.86,-.005),knee=(.078,.475,-.012),ankle=(.078,.085,-.045),ball=(.103,.022,.07),toe=(.115,.02,.135),crown=(0,1.71,-.01),fingerTip=(.268,.735,.098))
def joints(who):
    m,_,_,_,_=load('SteelMan'); o={}
    if who=='SteelMan': o={k:np.array(v,float) for k,v in J0.items()}
    else:
        w=load(who)[0]
        for k,j in J0.items():
            j=np.array(j,float); d=np.linalg.norm(m-j,axis=1); mid=j[0]==0
            s=np.where((abs(m[:,1]-j[1])<.02)&(abs(m[:,0])<.16))[0] if mid else np.argsort(d)[:200 if j[1]<.86 and j[0]>.25 else 600]
            b=w[s].mean(0)+j-m[s].mean(0); b[0]*= (not mid); o[k]=b
    return {k:to(v)*K for k,v in o.items()}
MID=['hips','spine','chest','neck','head']; ARM=['clav','upperArm','foreArm','hand','fingers1','fingers2','thumb']; LEG=['thigh','shin','foot','toes']
BONES=MID+[b+s for s in 'LR' for b in ARM+LEG]; IX={b:i for i,b in enumerate(BONES)}
PARENT={'hips':None,'spine':'hips','chest':'spine','neck':'chest','head':'neck'}
for s in 'LR':
    for a,b in zip(ARM,['chest','clav'+s,'upperArm'+s,'foreArm'+s,'hand'+s,'fingers1'+s,'hand'+s]): PARENT[a+s]=b
    for a,b in zip(LEG,['hips','thigh'+s,'shin'+s,'foot'+s]): PARENT[a+s]=b
PIVOT=dict(hips='pelvis',spine='spine',chest='chest',neck='neck',head='head',clav='clav',upperArm='shoulder',foreArm='elbow',hand='wrist',fingers1='knuckle',fingers2='pip',thumb='thumb',thigh='hip',shin='knee',foot='ankle',toes='ball')
def side(j,s): return j*np.array([1,1,1.]) if s=='L' else j*np.array([1,1,-1.])   # to() of a left point has z<0
def pivots(J): return np.array([J[PIVOT[b]] if b in MID else side(J[PIVOT[b[:-1]]],b[-1]) for b in BONES])
st=lambda t:np.clip(t,0,1)**2*(3-2*np.clip(t,0,1))
def armpart():   # below the armpit the arm is a surface of its own
    from scipy.sparse.csgraph import connected_components
    p,_,F,_,_=load('SteelMan'); e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]; ok=p[:,1]<1.2; k=ok[e].all(1); l=connected_components(coo_matrix((np.ones(k.sum()),(e[k,0],e[k,1])),shape=(len(p),)*2),False)[1]; o=np.zeros(len(p),bool)
    for sg in(1,-1): o|=(l==l[np.argmin(np.linalg.norm(p-[.24*sg,1.1,-.06],axis=1))])&ok
    return o
def weights():
    p,_,F,_,_=load('SteelMan'); left,out,up,ah=p[:,0]>0,np.abs(p[:,0]),p[:,1],p[:,2]; n=len(p); W=np.zeros((n,len(BONES)))
    seam=np.interp(up,[.5,.83,.98,1.08,1.18,1.25,1.47],[.2,.19,.172,.165,.158,.156,.176])
    AP=armpart(); wide=np.interp(up,[1.2,1.3,1.36],[.02,.06,.08]); arm=np.where(up<1.2,AP*1.,st((out-seam)/wide+.5))
    elbow,wrist=st((1.10-up)/.09+.5),st((.862-up)/.035+.5)
    # hand: along its own line
    kn=st((.803-(up-(ah-.043)*.5)+.0)/.022+.5); pi=st((.768-(up-(ah-.068)*.45))/.02+.5)
    q_=np.stack([out,up,ah],1)
    def sg(a,c): a,c=np.array(a),np.array(c); d=c-a; t=np.clip(((q_-a)@d)/(d@d),0,1); return np.linalg.norm(q_-a-t[:,None]*d,axis=1)
    dt=sg((.294,.842,.034),(.331,.797,.077)); di=np.minimum(sg((.294,.806,.040),(.302,.770,.066)),sg((.302,.770,.066),(.314,.742,.098))); dm=sg((.262,.862,.02),(.27,.80,.043)); th=((dt<di-.001)&(dt<.021)&(dt<dm))*1.
    thigh=st((.905+(.09-np.minimum(out,.17))*-.35-up)/.15+.5)*(1-arm)
    knee,ankle=st((.475-up)/.11+.5),st((.085+np.clip(ah,-.06,.06)*.3-up)/.05+.5); toes=st((ah-.07)/.035+.5)*(up<.09)
    sp,ch=st((up-1.0)/.16+.5),st((up-1.17)/.18+.5); nk,hd=st((up-1.455)/.07+.5),st((up-1.545+.25*np.clip(ah,-.1,.1))/.07+.5)
    tr=(1-arm)*(1-thigh)
    W[:,0]=tr*(1-sp);W[:,1]=tr*sp*(1-ch); c=tr*ch*(1-nk)
    cl=st((out-.03)/.1)*st((up-1.24)/.14)*.75; W[:,3]=tr*nk*(1-hd);W[:,4]=tr*nk*hd; W[:,2]=c*(1-cl)
    for s,me in(('L',left),('R',~left)):
        W[:,IX['clav'+s]]=c*cl*me
        h=arm*elbow*wrist
        for b,v in(('upperArm',arm*(1-elbow)),('foreArm',arm*elbow*(1-wrist)),('thumb',h*th),('hand',h*(1-th)*(1-kn)),('fingers1',h*(1-th)*kn*(1-pi)),('fingers2',h*(1-th)*kn*pi),
                    ('thigh',thigh*(1-knee)),('shin',thigh*knee*(1-ankle)),('foot',thigh*knee*ankle*(1-toes)),('toes',thigh*knee*ankle*toes)): W[:,IX[b+s]]+=v*me
    e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]; e=np.r_[e,e[:,::-1]]; A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); A.data[:]=1
    M=diags(1/np.maximum(1,np.asarray(A.sum(1)).ravel()))@A; hand=(arm*elbow*wrist)>.5
    for i in range(16):
        N=.4*W+.6*(M@W)
        if i>=5: N[hand]=W[hand]     # fingers are thin: smoothed less
        W=N
    # the armpit: skin runs from the chest and the back onto the arm, it does not turn at a line
    soft=(np.abs(out-np.interp(up,[1.0,1.2,1.45],[.165,.158,.15]))<.085)&(up>SOFT0)&(up<1.44); q=np.where(soft)[0]; Mq=M[q]
    for _ in range(SOFTN): W[q]=Mq@W
    groin=(up>.76)&(up<.98)&(arm<.5); q=np.where(groin)[0]; Mq=M[q]
    for _ in range(60): W[q]=Mq@W
    b=np.argsort(-W,1)[:,:4]; w=np.take_along_axis(W,b,1); w/=w.sum(1,keepdims=True); return b,w,W
if __name__=='__main__':
    b,w,W=weights(); print(W.sum(1).min(),W.sum(1).max(),{BONES[i]:int((b[:,0]==i).sum()) for i in range(len(BONES))})
    for who in('SteelMan','SteelWoman'):
        J=joints(who); print(who,{k:np.round(v,3).tolist() for k,v in J.items()})
        L=lambda a,b:round(float(np.linalg.norm(J[a]-J[b])),3); print('upperArm',L('shoulder','elbow'),'fore',L('elbow','wrist'),'thigh',L('hip','knee'),'shin',L('knee','ankle'))
