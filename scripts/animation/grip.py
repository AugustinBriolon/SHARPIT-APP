"""Hands closed on what they hold: every finger has its three joints and folds until it touches. Worked out once for
each handle, for both hands of both bodies; a hand keeps its shape for the whole of a movement."""
import os; os.environ.setdefault('VECLIB_MAXIMUM_THREADS','1')
import sys,pickle,numpy as np
from scipy.sparse import coo_matrix,diags
from scipy.sparse.linalg import splu
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from scipy.optimize import minimize
from animator import *
from PIL import Image
from skin import mesh,quat,dqs,skinw,SX
FINGERS=('index','middle','ring','little'); PHAL=(0,.47,.76,1.)
_r={}
def hand_points(s):
    b,w=skinw(); o=np.zeros(55007,bool); k=[SX[x+s] for x in('hand','fingers1','fingers2','thumb')]; o[(np.isin(b,k)*w).sum(1)>.02]=True; return o
def rig(who,s):
    """the hand laid out: along the palm (u), out of the palm (h), across towards the thumb (z), its fingers and joints"""
    if (who,s) in _r: return _r[who,s]
    P,Nn,F=mesh(who); b=Body.__new__(Body); J=joints(who); w=side(J['wrist'],s); k=side(J['knuckle'],s); d=nz(k-w); m=1. if s=='R' else -1.; z=np.array([0,0,m]); n=nz(np.cross(d,z)); n=n*np.sign(n[0]); E=np.stack([d,n,z])
    q=(P-w)@E.T; near=np.where(hand_points(s)&(q[:,0]>-.035))[0]
    lab=np.full(len(P),-1); on=np.zeros(len(P),bool); on[near]=True; e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]
    def parts(ok): kk=ok[e].all(1); l=connected_components(coo_matrix((np.ones(kk.sum()),(e[kk,0],e[kk,1])),shape=(len(P),)*2),False)[1]; c=np.bincount(l[ok]); return [np.where((l==i)&ok)[0] for i in np.argsort(-c)[:8] if c[i]>25]
    L=np.linalg.norm(k-w); best=None   # the lowest cut that leaves four fingers apart
    for cut in np.linspace(1.05,1.75,71):
        g=[x for x in parts(on&(q[:,0]>cut*L)) if len(x)>60]; g=[x for x in g if not(q[x,2].mean()>.045 and q[x,0].max()<.105)]   # without the thumb
        if len(g)>=4: break
    g=sorted(g[:4],key=lambda x:-q[x,2].mean())
    # the thumb is the part that leaves the palm on its own side, before the fingers do
    J_={}; 
    for f,x in zip(FINGERS,g):
        tip=x[np.argmax(q[x,0])]; base_u=L*{'index':.99,'middle':1.,'ring':.97,'little':.90}[f]; root=x[q[x,0]<cut*L+.006]; c0=q[root].mean(0); far=x[q[x,0]>q[tip,0]-.012]; c1=q[far].mean(0)
        ln=nz(c1-c0); mid=lambda t:c0+(c1-c0)*t
        mcp=np.array([base_u,0,c0[2]+(base_u-c0[0])*ln[2]/ln[0]*.6]); pal=near[(np.abs(q[near,0]-base_u)<.006)&(np.abs(q[near,2]-mcp[2])<.009)]; mcp[1]=np.percentile(q[pal,1],[4,96]).mean()
        # joints on the middle of the finger, at their share of its length
        full=np.linalg.norm(q[tip]-mcp); js=[mcp]
        for t in PHAL[1:3]:
            r_=np.linalg.norm(q[x]-mcp,axis=1); sl=x[np.abs(r_-t*full)<.005]; js.append(q[sl].mean(0))
        js.append(q[far].mean(0)*.4+q[tip]*.6); J_[f]=np.array(js)
    t0=(side(J['thumb'],s)-w)@E.T; t1=(side(J['thumbTip'],s)-w)@E.T; hold=near[(q[near,2]>.012)&(q[near,0]>.0)]; line=lambda a,c,x:np.linalg.norm(x-a-np.clip(((x-a)@(c-a))/((c-a)@(c-a)),0,1.1)[:,None]*(c-a),axis=1)
    fin=np.zeros(len(P),bool); fin[np.concatenate(g)]=True; th=hold[(line(t0,t1,q[hold])<.022)&~fin[hold]]; tip=th[np.argmax(((q[th]-t0)@nz(t1-t0)))]; t1=q[tip]*.8+t0*.2+0
    ax=nz(q[tip]-t0); far=th[((q[th]-t0)@ax)>.75*np.linalg.norm(q[tip]-t0)]; full=np.linalg.norm(q[tip]-t0); js=[np.array([.004,.004,.020])]   # its root is at the wrist, not where it leaves the palm
    for t in(.14,.58): sl=th[np.abs((q[th]-t0)@ax-t*full)<.005]; js.append(q[sl].mean(0))
    js.append(q[tip]*.85+js[-1]*.15); J_['thumb']=np.array(js)
    o=dict(w=w,E=E,q=q,near=near,L=L,cut=cut,g=dict(zip(FINGERS,g)),th=th,J=J_,m=m,n=Nn@E.T,F=F,palm=((w+(k-w)*.8)-w)@E.T); _r[who,s]=o; return o
def turn(ax,t): return ex(nz(np.asarray(ax,float))*t)
def graph(r):
    if 'G' not in r:
        near=r['near']; loc=-np.ones(len(r['q']),int); loc[near]=np.arange(len(near)); F=loc[r['F']]; F=F[(F>=0).all(1)]; e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]; e=np.unique(np.r_[e,e[:,::-1]],axis=0); n=len(near); A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); r['G']=(A,diags(1/np.maximum(1,np.asarray(A.sum(1)).ravel()))@A,F)
    return r['G']
def share(r):
    """which bone each point of the hand follows: 0 the palm, then three a finger, then the thumb's"""
    if 'W' in r: return r['W']
    near=r['near'];x=r['q'][near];n=len(near);W=np.zeros((n,16));loc={v:i for i,v in enumerate(near)}; label=np.full(n,-1)
    for i,f in enumerate(FINGERS): label[[loc[v] for v in r['g'][f]]]=i
    th=np.zeros(n,bool); th[[loc[v] for v in r['th'] if v in loc]]=True; th&=label<0
    lateral=np.stack([np.abs(x[:,2]-np.interp(x[:,0],r['J'][f][:,0],r['J'][f][:,2])) for f in FINGERS],1); soft=np.exp(-(lateral/.007)**2)+1e-9; soft/=soft.sum(1,keepdims=True)
    for i,f in enumerate(FINGERS):
        own=np.where(label==i,1.,np.where(label<0,soft[:,i],0)); j=r['J'][f]; cum=np.r_[0,np.cumsum(np.linalg.norm(np.diff(j,axis=0),axis=1))]; best=np.full(n,9.);pos=np.zeros(n)
        for k in range(3):
            d=j[k+1]-j[k]; t=((x-j[k])@d)/(d@d); t=np.clip(t,-9 if k==0 else 0,9 if k==2 else 1); e=np.linalg.norm(x-j[k]-t[:,None]*d,axis=1); u=e<best; best[u]=e[u]; pos[u]=(cum[k]+t*np.linalg.norm(d))[u]
        a,b,c=[st((pos-z)/wd+.5) for z,wd in((0,.016),(cum[1],.010),(cum[2],.008))]
        own=own*np.where(th,0,1); W[:,1+3*i]=own*a*(1-b);W[:,2+3*i]=own*b*(1-c);W[:,3+3*i]=own*c
    j=r['J']['thumb']; ax=nz(j[3]-j[0]); pos=(x-j[0])@ax; q1,q2=(j[1]-j[0])@ax,(j[2]-j[0])@ax; near_=np.linalg.norm(x-j[0]-np.clip(pos,0,q1)[:,None]*ax,axis=1)
    # the skin between the wrist, the palm and the thumb shares the turn evenly: nothing pulls at a line
    zero=(x[:,0]<-.022)|(x[:,2]<.010)|(label>=0)|((x[:,0]>r['L']*.86)&~th); one=th&(pos>q1*1.02); A_=graph(r)[0]; L_=diags(np.asarray(A_.sum(1)).ravel())-A_; B_=L_; fr_=np.where(~zero&~one)[0]; fx_=np.where(zero|one)[0]; mine=one*1.; mine[fr_]=splu((B_.tocsr()[fr_][:,fr_]+diags(np.full(len(fr_),1e-9))).tocsc()).solve(-(B_.tocsr()[fr_][:,fx_]@mine[fx_])); mine=(st(np.clip(mine,0,1))*.35+np.clip(mine,0,1)*.65)*st((x[:,0]+.024)/.042)*(label<0); a,b,c=[st((pos-z)/wd+.5) for z,wd in((0,1.),(q1,.012),(q2,.010))]; b=b*th;c=c*th; W[:,1:13]*=(1-mine)[:,None]; W[:,13]=mine*(1-b);W[:,14]=mine*b*(1-c);W[:,15]=mine*c
    W[:,0]=np.maximum(0,1-W[:,1:].sum(1)); M=graph(r)[1]
    root=(label<0)&(pos<q1*.9)&(x[:,0]>-.03)
    for k in range(30):
        V=.5*W+.5*(M@W); W=V if k<4 else W
    r['label']=np.where(th,4,label); r['W']=W/W.sum(1,keepdims=True); return r['W']
def chain(j,axis,ang):   # turns and places of three bones in a row
    R_=[];o=[];A=np.eye(3);p=j[0]
    for k in range(3):
        if k: p=p+A@(j[k]-j[k-1])
        A=A@turn(axis[k],ang[k]); R_.append(A);o.append(p-A@j[k])
    return R_,o
def floor_of(r):   # the palm as a height over the hand's plane
    if 'pt' not in r:
        x=r['q'][r['near']];n=r['n'][r['near']];W=share(r); k=(W[:,0]>.6)&(n[:,1]>.2); r['pt']=(cKDTree(x[k][:,[0,2]]),x[k][:,1])
    t,h=r['pt']; return lambda p:h[t.query(p[:,[0,2]])[1]]
FLEX=np.array([0,0,1.]); SEAT,PAD_=.96,.015
def close(r,rad,at,caps=(98,108,72),gap=0.,soft=.0009):
    """every finger folds, joint after joint, until it touches the handle or the palm"""
    x=r['q'][r['near']];W=share(r);top=floor_of(r);o={}
    for i,f in enumerate(FINGERS):
        j=r['J'][f];A=[FLEX]*3; pts=[x[W[:,1+3*i+k]>.8] for k in range(3)]
        def cost(v):
            R_,t=chain(j,A,v); c=0
            for k in range(3):
                p=pts[k]@R_[k].T+t[k]
                if rad: g=np.linalg.norm(p[:,:2]-at,axis=1)-rad+.0006; c+=(np.minimum(0,g)**2).mean()*4e7+(np.sort(g)[:8].mean()/.004)**2*(.4,1.,1.)[k]
                if k: h=(p[:,1]-top(p)-.0005)[p[:,0]<r['L']*.92]; c+=(np.minimum(0,h)**2).sum()/len(p)*4e7
            lo,hi=np.array([15 if f=='little' else 4,5,5])*D,np.array([95,108,68])*D; return c+40*(np.maximum(0,v-hi)**2+np.maximum(0,lo-v)**2).sum()+.25*(v[2]-.62*v[1])**2
        o[f]=min((minimize(cost,np.array(v0)*D,method='Nelder-Mead',options=dict(maxiter=400,xatol=1e-3,fatol=1e-4)) for v0 in((25,60,30),(45,50,40),(60,80,40),(15,90,55))),key=lambda q:q.fun).x
    return o
def posed(r,ang,thumb):
    x=r['q'][r['near']];W=share(r);R_=[np.eye(3)];T=[np.zeros(3)]
    for f in FINGERS: a,b=chain(r['J'][f],[FLEX]*3,ang[f]); R_+=a;T+=b
    a,b=thumbs(r,thumb); R_+=a;T+=b; R_=np.array(R_);T=np.array(T); b=np.argsort(-W,1)[:,:4];w=np.take_along_axis(W,b,1);w/=w.sum(1,keepdims=True)
    return dqs(x,r['n'][r['near']],R_,T,b,w)[0]
def thumbs(r,v):
    """v: how its root turns, then its two hinges"""
    j=r['J']['thumb']; l=nz(j[3]-j[0]); h=nz(np.cross(l,[0,1.,0])); h=h*np.sign(h[0]) ; A0=ex(np.asarray(v[:3],float)); hinge=nz(np.cross(l,nz(np.array([0,.5,-1.])-(np.array([0,.5,-1.])@l)*l)))
    p=j[0]; R_=[A0];o=[p-A0@j[0]]; A=A0
    for k in(1,2): p=p+A@(j[k]-j[k-1]); A=A@turn(hinge,v[2+k]); R_.append(A);o.append(p-A@j[k])
    return R_,o
def wrap(r,rad,at,ang):
    """the thumb comes round the other side and lies on the handle, over the fingers it meets"""
    W=share(r);x=r['q'][r['near']];body=posed(r,ang,np.zeros(5));fing=np.where(W[:,1:13].sum(1)>.6)[0]; tree=cKDTree(body[fing]); pts=[np.where((W.argmax(1)==13+k)&(W[:,13+k]>.5*W[:,13+k].max()))[0][::3] for k in range(3)]; tz=r['J']['index'][0][2]-.004; tip=pts[2]; pc=[x[p] for p in pts]
    fn=np.zeros((len(body),3)); F=graph(r)[2]; c=np.cross(body[F[:,1]]-body[F[:,0]],body[F[:,2]]-body[F[:,0]]); [np.add.at(fn,F[:,k],c) for k in range(3)]; fn=nz(fn)*(1 if (nz(fn)*r['n'][r['near']]).sum(1)[W[:,0]>.9].mean()>0 else -1); fn=fn[fing]; fb=body[fing]
    over=np.interp(rad or 0,[.012,.02,.03],[95,75,50])*D
    def cost(v):
        R_,t=thumbs(r,v); c=0
        for k in range(3):
            p=pc[k]@R_[k].T+t[k]
            if rad: d=np.linalg.norm(p[:,:2]-at,axis=1)-rad; c+=np.minimum(0,d).__pow__(2).mean()*6e6+(np.sort(d)[:6].clip(0).mean()*(60 if k==2 else 25))**2*.05
            dd,ii=tree.query(p); s=((p-fb[ii])*fn[ii]).sum(1); c+=(np.where((dd<.02),np.minimum(0,s-.0004),0)**2).mean()*6e6
        p=pc[2]@R_[2].T+t[2]; mid=p.mean(0)
        if rad: go=np.array([at[0]-(rad+.010)*np.cos(over),at[1]+(rad+.010)*np.sin(over),tz]); c+=(((mid-go)/.012)**2*[1,1,.5]).sum()
        else: c+=((mid[1]-(fb[:,1].max()+.004))/.01)**2+((mid[2]-tz)/.01)**2
        return c+1.*(np.asarray(v[:3])**2).sum()+.05*(v[3]**2+v[4]**2)+8*(np.minimum(0,v[3:]+.05)**2).sum()+8*(np.maximum(0,v[3:]-np.array([1.0,1.1]))**2).sum()+4*max(0,np.linalg.norm(v[:3])-.6)**2*4
    best=None
    for v0 in([-.5,0,.5,.3,.3],[-.8,.3,.3,.4,.4],[-.3,-.3,.8,.2,.4],[-1.,0,0,.4,.6],[-.6,.5,.8,.2,.2],[0,.4,.8,.3,.3]):
        o=minimize(cost,v0,method='Nelder-Mead',options=dict(maxiter=700,xatol=1e-3,fatol=1e-4,adaptive=True))
        if best is None or o.fun<best.fun: best=o
    return best.x,best.fun
def finish(r,y,rad,at,lam=.0035):
    """the relief of the skin laid back over the smooth fold, then pressed against the handle"""
    A,Mn,F=graph(r); x=r['q'][r['near']]; W=share(r); m=st((x[:,0]+.03)/.025)
    if 'lu' not in r:
        el=np.median(np.linalg.norm(x[F[:,0]]-x[F[:,1]],axis=1)); dg=np.asarray(A.sum(1)).ravel(); j=r['J']['thumb']; root_=np.exp(-(np.minimum(np.linalg.norm(x-j[1],axis=1),np.linalg.norm(x-(j[0]+j[1])/2,axis=1))/.020)**2)*(r['label']!=0)*(r['label']!=1); lam=lam+.0125*root_; mu=(el/lam)**2*4/np.maximum(m,1e-2)**2*dg; r['lu']=(splu((diags(dg)-A+diags(mu)).tocsc()),mu); 
    lu,mu=r['lu']; sm=lambda z:lu.solve(mu[:,None]*lu.solve(mu[:,None]*z)); a,b=sm(x),sm(y); c=A.tocoo();i,j=c.row,c.col; S_=np.stack([np.bincount(i,(b[i]-b[j])[:,p]*(a[i]-a[j])[:,q],len(x)) for p in range(3) for q in range(3)],1)
    for _ in range(3): S_=.5*S_+.5*(Mn@S_)
    U,_,V=np.linalg.svd(S_.reshape(-1,3,3)); s=np.sign(np.linalg.det(U@V)); U[:,:,2]*=s[:,None]; z=b+np.einsum('nij,nj->ni',U@V,x-a)
    if rad:
        for _ in range(3):
            d=z[:,:2]-at; l=np.linalg.norm(d,axis=1); push=np.maximum(0,rad+.0004-l); mv_=np.c_[d/np.maximum(l,1e-6)[:,None]*push[:,None],0*l]; sp=mv_.copy()
            for _ in range(2): sp=.5*sp+.5*(Mn@sp)
            z=z+np.where((push>0)[:,None],mv_,sp)
    k=m[:,None]; return y*(1-k)+z*k if 0 else np.where(x[:,:1]<-.029,x,z)
KINDS=[('closed',.015),('closed',.02),('closed',.025),('closed',.03),('ball',.12),('flat',0),('open',0),('fist',.009)]
def grip(who,s,rad,kind='closed'):
    r=rig(who,s); at=np.array([r['L']*(SEAT if kind in('closed','fist') else .8),(PAD_ if kind in('closed','fist') else .0165)+rad])
    if kind=='open': ang={f:np.array(a)*D for f,a in zip(FINGERS,((5,10,5),(8,13,7),(11,15,8),(13,17,8)))}; v=np.array([-.05,-.12,.05,.1,.15]); c=0
    elif kind=='flat': ang=spread(r); v=np.array([.1,.15,-.12,-.05,-.05]); c=0
    elif kind=='ball': ang={f:np.array([-4,6,5])*D for f in FINGERS}; v=np.array([.0,.12,-.05,.0,.05]); c=0   # its curve is close to that of the hand at rest
    else: ang=close(r,rad,at); v,c=wrap(r,rad,at,ang)
    y=posed(r,ang,v); return r,finish(r,y,rad if kind in('closed','fist') else 0,at),ang,v,c,at
def spread(r):   # every finger laid on the plane the palm rests on
    x=r['q'][r['near']];W=share(r);o={}
    for i,f in enumerate(FINGERS):
        pts=[x[W[:,1+3*i+k]>.8] for k in range(3)]
        def cost(v): R_,t=chain(r['J'][f],[FLEX]*3,v); return sum(((p@R_[k].T+t[k])[:,1].max()-.0165)**2 for k,p in enumerate(pts))*1e5+.05*(v**2).sum()
        o[f]=minimize(cost,np.array([-10,-5,-5])*D,method='Nelder-Mead',options=dict(maxiter=300)).x
    return o
def normals_of(r,z):
    F=graph(r)[2]; n=np.zeros_like(z);c=np.cross(z[F[:,1]]-z[F[:,0]],z[F[:,2]]-z[F[:,0]]); [np.add.at(n,F[:,k],c) for k in range(3)]; n=nz(n); rest=np.zeros_like(z);x=r['q'][r['near']];c=np.cross(x[F[:,1]]-x[F[:,0]],x[F[:,2]]-x[F[:,0]]); [np.add.at(rest,F[:,k],c) for k in range(3)]; k=r['n'][r['near']]; f=1 if (nz(rest)*k).sum(1).mean()>0 else -1; n*=f; edge=np.linalg.norm(x-z,axis=1)<2e-5; n[edge]=k[edge]; return n
def shaped(job):
    who,s,(kind,rad)=job; r,z,ang,v,c,at=grip(who,s,rad,kind); return job,r['near'],r['w']+z@r['E'],normals_of(r,z)@r['E']
_h={}
def hand(who,s,kind,rad=.02):
    """the points of one hand, where they are at rest in that shape, and their normals"""
    if not _h: _h.update(pickle.load(open('hands.pkl','rb')))
    k=min((k for k in KINDS if k[0]==kind),key=lambda k:abs(k[1]-rad)); return _h[who,s,k]
def worn(m):
    """the body at rest, its hands already in the shape they keep"""
    from export import hands,handle; P,N_,_=mesh(m.b.who); P,N_=P.copy(),N_.copy(); k,r=hands(m),handle(m)
    for q in 'LR': i,p,n=hand(m.b.who,q,k[q],r[q]); P[i]=p;N_[i]=n
    return P,N_
def picture_of(r,z,rad,at,Z=300):
    F=graph(r)[2]; sys.path.insert(0,'.'); from look import fill,shade; from skin import cyl; out=[]
    n=np.zeros_like(z);c=np.cross(z[F[:,1]]-z[F[:,0]],z[F[:,2]]-z[F[:,0]]); [np.add.at(n,F[:,k],c) for k in range(3)]; n=nz(n); f=1 if (n*r['n'][r['near']]).sum(1)[z[:,0]<.02].mean()>0 else -1; n=n*f
    tr=[z[F]];co=[n[F]];cc=[np.full((len(F),3,3),(214.,215,221))]
    if rad: t,no=cyl(np.array([*at,-.09]),np.array([*at,.09]),rad,48); tr.append(t);co.append(no);cc.append(np.full((len(t),3,3),(110.,110,116)))
    tr=np.concatenate(tr);co=np.concatenate(co);cc=np.concatenate(cc); im=Image.new('RGB',(Z*5,Z))
    for k,vw in enumerate(((.1,1.,.25),(.9,.45,.25),(.15,.15,1.),(.1,-1,.2),(.25,.2,-1))):
        vd=nz(np.array(vw,float));r_=nz(np.cross([-1.,0,0],vd));u=np.cross(vd,r_); l=.42+.6*np.clip(co@nz(vd+.5*r_+.3*u),0,1); q=tr-np.array([.075,.02,.01]); i_=np.full((Z*2,Z*2,3),242.);zb=np.full((Z*2,Z*2),-1e9);h=.105; fill(((q@r_)/h+1)*Z,(1-(q@u)/h)*Z,q@vd,cc*l[...,None],i_,zb); im.paste(Image.fromarray(np.clip(i_.reshape(Z,2,Z,2,3).mean((1,3)),0,255).astype('u1')),(k*Z,0))
    return im
def write(path):   # for the app: how many points a hand, which, then every shape as the body's own file tells its points
    import struct; o=b''
    for who in('SteelMan','SteelWoman'):
        for s in 'LR':
            for k in KINDS:
                i,p,n=hand(who,s,*k); f=np.stack([-p[:,2],p[:,1],p[:,0]],1)/1.06-[0,.858,0]; m=np.stack([-n[:,2],n[:,1],n[:,0]],1)
                if k==KINDS[0]: o+=struct.pack('<H',len(i))+i.astype('<u2').tobytes()
                q=np.round(f/3e-5); assert abs(q).max()<32767; o+=q.astype('<i2').tobytes()+np.round(m*127).astype('i1').tobytes()
    open(path,'wb').write(o); print('hands',len(o),'bytes')
if __name__=='__main__':
    from multiprocessing import Pool
    if sys.argv[1]=='write': write(sys.argv[2]); sys.exit()
    J_=[(w,s,k) for w in('SteelMan','SteelWoman') for s in 'LR' for k in KINDS]
    with Pool(8) as p: pickle.dump({j:(a,b,c) for j,a,b,c in p.map(shaped,J_,chunksize=1)},open('hands.pkl','wb'))
    o=Image.new('RGB',(1500,300*len(KINDS)))
    for i,(kind,rad) in enumerate(KINDS): r=rig('SteelWoman','L'); z=(hand('SteelWoman','L',kind,rad)[1]-r['w'])@r['E'].T; o.paste(picture_of(r,z,rad if kind in('closed','fist') else 0,np.array([r['L']*SEAT,PAD_+rad])),(0,300*i))
    o.save(sys.argv[1])
