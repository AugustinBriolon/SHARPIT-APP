"""Pictures of exactly what the app draws: its weights, its shapes, its equipment, at any size and from anywhere.
python3 look.py man.pkl out.png pull-up@.5:handL:.12 goblet-squat@.5   (a joint and a half-width in metres frame a close-up)"""
import os; os.environ.setdefault('VECLIB_MAXIMUM_THREADS','1')
import sys,pickle,numba as nb
from skin import *
import solve,bake
from export import hands,handle
from grip import worn
M=pickle.load(open('skin.pkl','rb')); COEF=pickle.load(open('coef.pkl','rb')) if not os.environ.get('TARGET') else {}; FOLD=['L','R','Lleg','Rleg']
def shares(who,n,frames):
    if TARGET: return None
    c={p:COEF[who,n][p] for p in FOLD}; k=len(c['L'])
    return c if k==frames else {p:np.fft.irfft(np.fft.rfft(x,axis=0),n=frames,axis=0)*frames/k for p,x in c.items()}
def light(v,F,n0,of):
    a,b,c=v[F[:,0]],v[F[:,1]],v[F[:,2]]; f=np.cross(b-a,c-a); o=np.zeros_like(v)
    for i in range(3):
        for k in range(3): o[:,k]+=np.bincount(F[:,i],f[:,k],len(v))
    n=n0.copy(); n[of]=nz(o[of]); return n
def skin_of(m,S,t,cf):
    """the skin at one frame, as the shader folds it: points, normals"""
    b=m.b; S1={k:v[t:t+1] for k,v in S.items()}; F=b.fk(S1); Rw,T=allbones(b,S1,F,hands(m)); P,Nn=worn(m); Fc=mesh(b.who)[2]
    if TARGET: v,n=target(m,Rw,T,P,Nn); v[:,1]=np.maximum(v[:,1],.002); return F,Rw,T,v,n
    bi,bw=M['bi'],M['bw']; v,n=dqs(P,Nn,Rw,T,bi,bw)
    for p in FOLD:
        r=M[p]['points']
        if not p[1:]: v[r]=(bw[r][...,None]*(np.einsum('nkij,nj->nki',Rw[bi[r]],P[r])+T[bi[r]])).sum(1)
        v[r]+=np.einsum('k,kpc->pc',cf[p][t],M[p]['shapes']/127.)@Rw[SX[('hipH' if p[1:] else 'deltH')+p[0]]].T
    v[:,1]=np.maximum(v[:,1],.002); return F,Rw,T,v,light(v,Fc,n,np.concatenate([M[p]['points'] for p in FOLD]))
TARGET=bool(os.environ.get('TARGET'))   # the skin the shapes are fitted to, before they are
def target(m,Rw,T,P,Nn):
    from flesh import given; bi,bw=skinw(); v,n=dqs(P,Nn,Rw,T,bi,bw); of=[]
    o=v.copy()
    for p in FOLD: x,_e=given(m.b.who,p,Rw,T,v,it=10); r=moving_(p); o[r]=x; of.append(r)
    v=o
    return v,light(v,mesh(m.b.who)[2],n,np.concatenate(of))
def moving_(p):
    from flesh import moving; return moving(p)
@nb.njit(cache=True)
def fill(X,Y,Z,C,im,zb):
    H,W=zb.shape
    for t in range(len(X)):
        x0,x1,x2=X[t];y0,y1,y2=Y[t]; d=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(d)<1e-9: continue
        a,b=max(0,int(np.floor(min(x0,x1,x2)))),min(W-1,int(np.ceil(max(x0,x1,x2)))); c,e=max(0,int(np.floor(min(y0,y1,y2)))),min(H-1,int(np.ceil(max(y0,y1,y2))))
        for y in range(c,e+1):
            for x in range(a,b+1):
                u=((x-x0)*(y2-y0)-(x2-x0)*(y-y0))/d; v=((x1-x0)*(y-y0)-(x-x0)*(y1-y0))/d; w=1-u-v
                if u<-1e-6 or v<-1e-6 or w<-1e-6: continue
                z=w*Z[t,0]+u*Z[t,1]+v*Z[t,2]
                if z>zb[y,x]:
                    zb[y,x]=z
                    for k in range(3): im[y,x,k]=w*C[t,0,k]+u*C[t,1,k]+v*C[t,2,k]
def shade(n,col):   # the two lamps of the app's stage
    a,b=nz(np.array([1.2,2.6,2.])),nz(np.array([-1.8,1.,-1.2])); n=nz(n); s=.36+.52*np.clip(n@a,0,1)+.30*np.clip(n@b,0,1); return np.asarray(col,float)*s[...,None]
def draw(m,S,t,cf,view=(1.,.75,1.5),size=360,close=None,over=2):
    F,Rw,T,v,n=skin_of(m,S,t,cf); Fc=mesh(m.b.who)[2]; tr=[v[Fc]];co=[shade(n[Fc],(214,215,221))]
    for a,no,c in props(m,F,t/m.N): tr.append(a);co.append(shade(no,c))
    tr=np.concatenate(tr);co=np.concatenate(co); vd=nz(np.array(view,float));r=nz(np.cross([0,1.,0],vd));u=np.cross(vd,r); Z=size*over
    if close: c,half=(F[1][0,IX[close[0]]] if isinstance(close[0],str) else close[0]),close[1]
    else: c=(v.min(0)+v.max(0))/2; half=max(np.abs((v-c)@r).max(),np.abs((v-c)@u).max())*1.1
    q=tr-c; im=np.full((Z,Z,3),242.);zb=np.full((Z,Z),-1e9); fill(((q@r)/half+1)*Z/2,(1-(q@u)/half)*Z/2,q@vd,co,im,zb)
    return Image.fromarray(np.clip(im.reshape(size,over,size,over,3).mean((1,3)),0,255).astype('u1'))
def sheet(jobs,path,views,Z=330,who='SteelMan',db=None):
    im=Image.new('RGB',(Z*len(views),(Z+14)*len(jobs)),'white'); d=ImageDraw.Draw(im)
    for i,(n,ph,cl) in enumerate(jobs):
        m=solve.Move(n,solve.BODIES[who]); d.text((3,i*(Z+14)+1),f'{n} @{ph} {cl or ""}',fill='black')
        for k,vw in enumerate(views): im.paste(draw(m,db[n][1],int(ph*m.N)%m.N,shares(who,n,m.N),vw,Z,cl),(k*Z,i*(Z+14)+14))
    im.save(path)
AROUND=[(1.,.35,1.5),(1.6,.3,-.2),(-1.2,.5,1.),(-1.,.4,-1.4)]
if __name__=='__main__':
    db=pickle.load(open(sys.argv[1],'rb')); jobs=[]
    for a in sys.argv[3:]:
        p=a.split(':'); n,ph=p[0].split('@') if '@' in p[0] else (p[0],.5); jobs.append((n,float(ph),(p[1],float(p[2])) if len(p)>1 else None))
    sheet(jobs,sys.argv[2],AROUND,int(os.environ.get('Z',330)),os.environ.get('WHO','SteelMan'),db)
