"""What the app will draw: the pose of the bones, the twist shared along the limbs, dual quaternions, the props."""
from animator import *
from scipy.sparse import coo_matrix,diags
from PIL import Image,ImageDraw
HELP=[b+s for s in 'LR' for b in('upperArmA','foreArmA','foreArmB','thighA','deltH','elbowH','hipH','kneeH','ankleH','pit')]; SB=BONES+HELP; SX={b:i for i,b in enumerate(SB)}
_c={}
PITR,PITT,PITL,PITA=.08,.05,.35,-.01
def skinw():
    if 'w' in _c: return _c['w']
    p,_,F,_,_=load('SteelMan'); _,_,W=weights(); P=to(p)*K; J=joints('SteelMan'); X=np.zeros((len(P),len(SB))); X[:,:len(BONES)]=W
    for s in 'LR':
        g=lambda n:side(J[n],s)
        def t(a,c): d=g(c)-g(a); return ((P-g(a))@d)/(d@d)
        u=t('shoulder','elbow'); a=1-st((u-.05)/.65); w=W[:,IX['upperArm'+s]]; X[:,SX['upperArmA'+s]]=w*a; X[:,IX['upperArm'+s]]=w*(1-a)
        u=t('elbow','wrist'); w=W[:,IX['foreArm'+s]]; a=1-st((u-.1)/.4); c=st((u-.5)/.4); X[:,SX['foreArmA'+s]]=w*a; X[:,IX['foreArm'+s]]=w*c; X[:,SX['foreArmB'+s]]=w*(1-a-c)
        u=t('hip','knee'); w=W[:,IX['thigh'+s]]; a=1-st((u-.0)/.7); X[:,SX['thighA'+s]]=w*a; X[:,IX['thigh'+s]]=w*(1-a)
    for s in 'LR':   # a joint folds through a half-way bone: the flesh keeps its volume
        for ps,c,h in((('chest','clav'+s,'neck'),'upperArmA'+s,'deltH'+s),(('upperArm'+s,),'foreArmA'+s,'elbowH'+s),(('hips','spine'),'thighA'+s,'hipH'+s),(('thigh'+s,),'shin'+s,'kneeH'+s),(('shin'+s,),'foot'+s,'ankleH'+s)):
            pi=[SX[p] for p in ps]; wp=X[:,pi].sum(1); wc=X[:,SX[c]].copy(); m=np.minimum(wp,wc); X[:,SX[h]]+=2*m; X[:,SX[c]]-=m; X[:,pi]*=((wp-m)/np.maximum(wp,1e-9))[:,None]
    # the armpit climbs towards the joint as the arm goes up
    f=load('SteelMan')[0]
    for s in 'LR':
        sg=1 if s=='L' else -1; q=f*[sg,1,1]; a=np.array([.158,1.215,.045]);c=np.array([.166,1.205,-.085]); t=np.clip(((q-a)@(c-a))/((c-a)@(c-a)),0,1); d=np.linalg.norm((q-a-t[:,None]*(c-a))*[1,.72,1],axis=1); v=np.exp(-(d/PITR)**2)*(q[:,1]<1.36)*st((q[:,1]-1.12)/.06); v=np.where(q[:,0]>0,v,0); sm=np.interp(q[:,1],[.5,.83,.98,1.08,1.18,1.25,1.47],[.2,.19,.172,.165,.158,.156,.176]); v*=(1-st((q[:,0]-sm-PITA)/.045))*np.where(armpart(),0,1)
        for _ in range(4): v=.4*v+.6*(MEAN()@v)
        X*=(1-v)[:,None]; X[:,SX['pit'+s]]+=v
    b=np.argsort(-X,1)[:,:4]; w=np.take_along_axis(X,b,1); w/=w.sum(1,keepdims=True); _c['w']=(b,w); return b,w
def twistof(R_,u):  # splits R = S T, T about u ; returns angle
    q=quat(R_); a=2*np.arctan2((q[...,1:]*u).sum(-1),q[...,0]); return (a+np.pi)%(2*np.pi)-np.pi
def quat(R_):
    R_=np.asarray(R_); t=np.trace(R_,axis1=-2,axis2=-1); q=np.zeros(R_.shape[:-2]+(4,)); m=R_
    c=np.stack([1+t,1+m[...,0,0]-m[...,1,1]-m[...,2,2],1-m[...,0,0]+m[...,1,1]-m[...,2,2],1-m[...,0,0]-m[...,1,1]+m[...,2,2]],-1); i=c.argmax(-1)
    a=np.stack([c[...,0],m[...,2,1]-m[...,1,2],m[...,0,2]-m[...,2,0],m[...,1,0]-m[...,0,1]],-1);b=np.stack([m[...,2,1]-m[...,1,2],c[...,1],m[...,0,1]+m[...,1,0],m[...,0,2]+m[...,2,0]],-1)
    d=np.stack([m[...,0,2]-m[...,2,0],m[...,0,1]+m[...,1,0],c[...,2],m[...,1,2]+m[...,2,1]],-1);e=np.stack([m[...,1,0]-m[...,0,1],m[...,0,2]+m[...,2,0],m[...,1,2]+m[...,2,1],c[...,3]],-1)
    A=np.stack([a,b,d,e],-2); q=np.take_along_axis(A,i[...,None,None].repeat(4,-1),-2)[...,0,:]; return q/np.linalg.norm(q,axis=-1,keepdims=True)
def allbones(b,S,F,kind):
    """kind {L,R}: how the hand is held. R,t for every skin bone, frame 0 of the batch."""
    R0,X0=F[0][0].copy(),F[1][0].copy(); Rw=np.zeros((len(SB),3,3)); X=np.zeros((len(SB),3)); Rw[:len(BONES)]=R0; X[:len(BONES)]=X0; pv=np.zeros((len(SB),3)); pv[:len(BONES)]=b.piv; q=S['q'][0]
    for s in 'LR':
        m=-1. if s=='L' else 1.; z=np.array([0,0,1.])
        ch=IX['chest']; sh=S['sh'+s][0]; u=b.u[s][0]; a=twistof(sh,u); i=SX['upperArmA'+s]; pv[i]=b.piv[IX['upperArm'+s]]; X[i]=X[IX['upperArm'+s]]; Rw[i]=Rw[ch]@sh@axrot(u,np.array(-a*.65))
        hp=S['hp'+s][0]; u=nz(side(b.J['knee']-b.J['hip'],s)); a=twistof(hp,u); i=SX['thighA'+s]; pv[i]=b.piv[IX['thigh'+s]]; X[i]=X[IX['thigh'+s]]; Rw[i]=Rw[0]@hp@axrot(u,np.array(-a*.6))
        f=IX['foreArm'+s]; base=Rw[f].copy(); uf=b.u[s][1]; pr=q[SI['pron'+s]]
        for n,k in(('foreArmA',.08),('foreArmB',.45)): i=SX[n+s]; pv[i]=b.piv[f]; X[i]=X[f]; Rw[i]=base@axrot(-m*uf,np.array(pr*k))
        Rw[f]=base@axrot(-m*uf,np.array(pr*.85))
        def half(n,p,c,j): 
            i=SX[n+s]; rel=Rw[SX[p]].T@Rw[SX[c]]; q_=quat(rel); q_=q_*(1 if q_[0]>=0 else -1); ang=2*np.arccos(np.clip(q_[0],-1,1)); ax=nz(q_[1:]) if ang>1e-6 else np.array([1.,0,0]); Rw[i]=Rw[SX[p]]@ex(ax*ang/2); pv[i]=pv[SX[c]]; X[i]=X[SX[c]]
        half('deltH','clav'+s,'upperArmA'+s,0); half('elbowH','upperArm'+s,'foreArmA'+s,0); half('hipH','hips','thighA'+s,0); half('kneeH','thigh'+s,'shin'+s,0); half('ankleH','shin'+s,'foot'+s,0)
        i=SX['pit'+s]; ua=nz(X0[IX['foreArm'+s]]-X0[IX['upperArm'+s]]); ch_=R0[IX['clav'+s]]; rel=swing(ch_@u,ua); q_=quat(rel); q_=q_*(1 if q_[0]>=0 else -1); ang=2*np.arccos(np.clip(q_[0],-1,1)); ax=nz(q_[1:]) if ang>1e-6 else np.array([1.,0,0])
        jp=b.piv[IX['upperArm'+s]]; p0=side(to(np.array([.162,1.21,-.02]))*K,s); Rw[i]=ex(ax*ang*PITT)@ch_; pv[i]=p0; X[i]=X[IX['upperArm'+s]]+Rw[i]@((p0-jp)*(1-PITL*st(ang/2.0)))
        h=IX['hand'+s]; E_=np.eye(3)
        def put(n,p,Rl): i=IX[n+s];k=IX[p+s]; Rw[i]=Rw[k]@Rl; X[i]=X[k]+Rw[k]@(b.piv[i]-b.piv[k])
        put('fingers1','hand',E_); put('fingers2','fingers1',E_); put('thumb','hand',E_)   # its fingers are in the shape of the hand itself (grip.py)
    return Rw,X-np.einsum('nij,nj->ni',Rw,pv)
def dqs(P,Nn,Rw,T,bi,bw):
    q=quat(Rw); t=T; w,x,y,z=q.T; tx,ty,tz=t.T
    d=.5*np.stack([-tx*x-ty*y-tz*z,tx*w+ty*z-tz*y,-tx*z+ty*w+tz*x,tx*y-ty*x+tz*w],-1)
    Q=q[bi];Du=d[bi]; sg=np.sign((Q*Q[:,:1]).sum(-1,keepdims=True)); sg[sg==0]=1; k=bw[...,None]*sg; Q=(Q*k).sum(1);Du=(Du*k).sum(1); n=np.linalg.norm(Q,axis=1,keepdims=True);Q/=n;Du/=n
    w0,v=Q[:,:1],Q[:,1:]; r=lambda p:p+2*np.cross(v,np.cross(v,p)+w0*p); e0,ev=Du[:,:1],Du[:,1:]
    return r(P)+2*(w0*ev-e0*v+np.cross(v,ev)),r(Nn)
_m={}
def MEAN():
    if 'M' not in _c:
        F=load('SteelMan')[2]; n=55007; e=np.r_[F[:,[0,1]],F[:,[1,2]],F[:,[2,0]]]; e=np.r_[e,e[:,::-1]]; A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); A.data[:]=1; _c['M']=diags(1/np.maximum(1,np.asarray(A.sum(1)).ravel()))@A
    return _c['M']
def mesh(who):
    if who not in _m: p,n,F,m,w=load(who); _m[who]=(to(p)*K,to(n),F)
    return _m[who]
# ---- drawing: a z-buffer over triangles, light from the app
def raster(tris,shade,cols,S,view,centre,half):
    vd=nz(np.array(view,float)); r=nz(np.cross([0,1.,0],vd)); u=np.cross(vd,r); q=tris-centre; X=((q@r)/half+1)*S/2; Y=(1-(q@u)/half)*S/2; Z=q@vd
    im=np.full((S,S,3),243.); zb=np.full((S,S),-9.)
    # splat by subdividing: points on each triangle, enough for its size
    e=np.maximum(np.abs(X-np.roll(X,1,1)).max(1),np.abs(Y-np.roll(Y,1,1)).max(1)); 
    for lo,hi,n in((0,1.2,2),(1.2,3,4),(3,8,10),(8,30,34),(30,120,130),(120,900,420)):
        m=(e>=lo)&(e<hi); 
        if not m.any(): continue
        g=(np.arange(n)+.33)/n; a,b=np.meshgrid(g,g); k=a+b<=1.02; a,b=a[k],b[k]; c=1-a-b; w=np.stack([a,b,c],0)
        idx=np.where(m)[0]
        for part in np.array_split(idx,max(1,len(idx)*len(a)//4_000_000+1)):
            x=(X[part]@w).ravel();y=(Y[part]@w).ravel();z=(Z[part]@w).ravel(); s=(shade[part]@w).ravel(); col=np.repeat(cols[part],len(a),0)*s[:,None]
            xi=x.astype(int);yi=y.astype(int); ok=(xi>=0)&(xi<S)&(yi>=0)&(yi<S); xi,yi,z,col=xi[ok],yi[ok],z[ok],col[ok]; o=np.argsort(z,kind='stable'); xi,yi,z,col=xi[o],yi[o],z[o],col[o]
            fl=yi*S+xi; last=np.full(S*S,-1); last[fl]=np.arange(len(fl)); h=np.where(last>=0)[0]; L=last[h]; Zb=zb.reshape(-1); up=z[L]>Zb[h]; Zb[h[up]]=z[L][up]; im.reshape(-1,3)[h[up]]=col[L][up]
    return im
def lit(n,vd,r):
    k=nz(np.array(vd)*.72+np.array(r)*-.45+np.array([0,.62,0])); return .40+.55*np.clip(n@k,0,1)+.13*np.clip(n@nz(np.array(r)+np.array([0,.1,0])),0,1)
def cyl(a,c,r,n=14):
    d=c-a; L=np.linalg.norm(d); d=d/L; u=nz(np.cross(d,[0,1.,0] if abs(d[1])<.9 else [1.,0,0])); v=np.cross(d,u); th=np.arange(n)*2*np.pi/n; ring=np.outer(np.cos(th),u)+np.outer(np.sin(th),v); t=[];no=[]
    for i in range(n):
        j=(i+1)%n;p,q=ring[i]*r,ring[j]*r; t+=[[a+p,a+q,c+q],[a+p,c+q,c+p],[a,a+q,a+p],[c,c+p,c+q]]; no+=[[ring[i],ring[j],ring[j]],[ring[i],ring[j],ring[i]],[-d]*3,[d]*3]
    return np.array(t),np.array(no)
def ball(c,r,n=16):
    t=[];no=[]; f=lambda a,b:np.array([np.cos(a)*np.sin(b),np.cos(b),np.sin(a)*np.sin(b)])
    for i in range(n):
        for j in range(n//2):
            a0,a1=[2*np.pi*k/n for k in(i,i+1)];b0,b1=[2*np.pi*k/n for k in(j,j+1)]; p=[f(a0,b0),f(a1,b0),f(a1,b1),f(a0,b1)]
            t+=[[c+r*p[0],c+r*p[1],c+r*p[2]],[c+r*p[0],c+r*p[2],c+r*p[3]]]; no+=[[p[0],p[1],p[2]],[p[0],p[2],p[3]]]
    return np.array(t),np.array(no)
def boxm(at,Rb,h):
    t=[];no=[]
    for ax in range(3):
        for sg in(-1,1):
            u,v=[k for k in range(3) if k!=ax]; q=[]
            for a,b in((-1,-1),(1,-1),(1,1),(-1,1)): p=np.zeros(3);p[ax]=sg*h[ax];p[u]=a*h[u];p[v]=b*h[v];q.append(at+Rb@p)
            n=Rb[:,ax]*sg; t+=[[q[0],q[1],q[2]],[q[0],q[2],q[3]]]; no+=[[n]*3]*2
    return np.array(t),np.array(no)
LIME,FR,PAD,MATC=(160,205,35),(80,80,84),(112,112,116),(225,225,222)
def plate(p,F):   # a platform keeps its tilt; a roller turns with the shins
    c=(F[1][0,IX['footL']]+F[1][0,IX['footR']])/2; R_=F[0][0,IX['shinL']] if p.get('grip')=='shin' else np.eye(3); T_=R_ if p.get('grip')=='shin' else ex(np.array([0,0,(p.get('angle') or 0)*D])); return c+R_@np.array(p.get('at') or [0,0,0]),T_,np.array(p.get('size') or [.5,.04,.6])/2
def ring(p,a,wide=.1,thick=.015):   # a gymnast's ring standing on the hand, in the plane of the handle and of the strap
    up=np.array([0,1.,0]); s_=nz(np.cross(np.cross(up,a),up)); q=[p+up*wide+(up*np.cos(t)+s_*np.sin(t))*wide for t in np.linspace(0,2*np.pi,29)]; return [(*cyl(x,y,thick,10),FR) for x,y in zip(q,q[1:])]
def pulley(at,p):
    s=(p.get('size') or [.08])[0]; x=at[0]+(s if at[0]>=0 else -s); h=max(at[1],.3)+.15; o=[(*boxm(np.array([x,h/2,at[2]]),np.eye(3),np.array([.04,h/2,.04])),FR),(*ball(at,.045),FR)]
    if s>.1: o.append((*boxm(np.array([(at[0]+x)/2,at[1]+.06,at[2]]),np.eye(3),np.array([(s+.08)/2,.03,.03])),FR))
    return o
def props(mv_,F,turn=0):
    o=[];K_=mv_.kinds;G=mv_.held(F);H=mv_.hands; hl,hr=G['L'][0][0],G['R'][0][0]
    for bx in mv_.box: o.append((*boxm(bx[0],bx[1],bx[2]),MATC if bx[3]=='mat' else PAD))
    def bar(c,ax,half=.85,r=.02,pl=True):
        o.append((*cyl(c-ax*half,c+ax*half,r),FR))
        if pl:
            for s in(-.66,.66): o.append((*cyl(c+ax*(s-.05),c+ax*(s+.05),.2,24),LIME))
    if 'barbell' in K_ and K_['barbell'].get('grip')!='landmine': bar((hl+hr)/2,nz(hr-hl))
    if 'barbell' in K_ and K_['barbell'].get('grip')=='landmine':
        pv=np.array(K_['barbell']['at']); h=K_['barbell'].get('hand'); e=(hl+hr)/2 if not h else (hr if h=='L' else hl); d=nz(e-pv); o.append((*cyl(pv,e+d*.1,.02),FR)); o.append((*cyl(e-d*.2,e-d*.1,.2,24),LIME))
    if 'pullUpBar' in K_: bar((hl+hr)/2,nz(hr-hl),.65,.025,False)
    if 'wheel' in K_: c=(hl+hr)/2;a=nz(hr-hl); bar(c,a,.18,.015,False); o.append((*cyl(c-a*.035,c+a*.035,.1,24),FR))
    if 'barbellOnBack' in K_: bar(mv_.backbar(F)[0],F[0][0,IX['chest']]@np.array([0,0,1.]))
    if 'barbellOnHips' in K_: c=mv_.b.at(F,'hips',mv_.b.J['pelvis']+[.17,.03,0])[0]; bar(c,F[0][0,0]@np.array([0,0,1.]))
    for q in 'LR':
        if H[q]['kind']!='grip': continue
        p,a=G[q][0][0],G[q][1][0]
        if 'dumbbells' in K_:
            o.append((*cyl(p-a*.13,p+a*.13,.02),FR))
            for s in(-.12,.12): o.append((*cyl(p+a*(s-.045),p+a*(s+.045),.085,20),LIME))
        if 'dipBars' in K_: x=np.array([.4,0,0]); o.append((*cyl(p-x,p+x,.03),FR))
        if 'rings' in K_: o+=ring(p,a); o.append((*boxm(np.array([p[0],(p[1]+.215+2.4)/2,p[2]]),np.eye(3),np.array([.0175,max(.02,(2.4-p[1]-.215)/2),.004])),FR))
        if 'cable' in K_ and K_['cable'].get('grip')!='bar': at=np.array(K_['cable'].get('at'),float); at=at*[1,1,1 if (at[2]>0)==(q=='R') else -1]; o+=pulley(at,K_['cable']); o.append((*cyl(at,p,.008),FR)); o.append((*cyl(p-a*.065,p+a*.065,.02),FR))
        if 'band' in K_ and K_['band'].get('grip') not in('hands','knees','ankle'): at=K_['band'].get('at'); at=np.array(at) if at else F[1][0,IX['foot'+q]]*[1,0,1]+[.06,.02,0]; rope=K_['band'].get('grip')=='rope'; o.append((*cyl(at,p,.02 if rope else .012),FR if rope else LIME)); o.append((*cyl(p-a*.055,p+a*.055,.015),FR))
    if 'cable' in K_ and K_['cable'].get('grip')=='bar':
        c=(hl+hr)/2; a=nz(hr-hl); h=np.linalg.norm(hr-hl)/2+.09; at=np.array(K_['cable']['at'],float); o+=pulley(at,K_['cable']); o.append((*cyl(at,c,.008),FR)); o.append((*cyl(c-a*h,c+a*h,.02),FR))
    if 'band' in K_ and K_['band'].get('grip')=='hands': o.append((*cyl(hl,hr,.012),LIME))
    if 'band' in K_ and K_['band'].get('grip')=='knees': k=[F[1][0,IX['thigh'+q]]*.15+F[1][0,IX['shin'+q]]*.85 for q in 'LR']; o.append((*cyl(k[0],k[1],.03),LIME))
    if 'band' in K_ and K_['band'].get('grip')=='ankle': o.append((*cyl(np.array(K_['band']['at'],float),F[1][0,IX['footR']],.012),LIME))
    if 'kettlebell' in K_: g=[G[q][0][0] for q in 'LR' if H[q]['kind']=='grip']; c=np.mean(g,0); qs=[q for q in 'LR' if H[q]['kind']=='grip']; e=mv_.bell(F,qs)[0]; a=nz(np.mean([G[q][1][0]*np.sign(G[q][1][0]@G[qs[0]][1][0]) for q in qs],0)); d=nz(e-c); w_=.1 if len(qs)==2 else .055; o.append((*ball(e,.1),LIME)); o.append((*cyl(c-a*w_,c+a*w_,.015),LIME)); o+=[(*cyl(c+a*x,c+a*x+d*.07,.013),LIME) for x in(-w_,w_)]
    if 'hammer' in K_: d=nz(hl-hr); o.append((*cyl(hr-d*.10,hl+d*.46,.02),FR)); e=hl+d*.46; y=nz(np.cross(d,[0,0,1.])); o.append((*boxm(e,np.stack([d,y,np.cross(d,y)],-1),np.array([.055,.11,.055])),LIME))
    if 'levers' in K_:
        for q in 'LR': p,a=G[q][0][0],G[q][1][0]; v=np.array(K_['levers']['at'],float)*[1,1,1 if q=='R' else -1]; a=a*(1 if (a[2]>0)==(q=='R') else -1); e=p+a*.10; o.append((*cyl(p-a*.065,e,.02),FR)); o.append((*cyl(v,e,.022),FR)); o.append((*ball(v,.04),FR))
    if 'medicineBall' in K_: o.append((*ball((hl+hr)/2,.12),LIME))
    if 'skippingRope' in K_:
        a=2*np.pi*turn; c=-np.cos(a); low=(hl+hr)[1]/2-.03; e=np.clip((c+1)/2,0,1); out=np.array([np.sin(a),np.cos(a),0])*(.85+(low-.85)*e*e*(3-2*e))-np.array([(hl+hr)[0]/2*e*e*(3-2*e),0,0]); q=[hl*(1-u)+hr*u+out*np.sin(u*np.pi)**.55 for u in np.arange(23)/22]; o+=[(*cyl(x,y,.007),FR) for x,y in zip(q,q[1:])]
    for p in mv_.m['props']:
        if p['kind']=='pole': at=np.array(p.get('at') or [0,0,0],float)*[1,0,1]; o.append((*cyl(at,at+[0,(p.get('size') or [0,2.4])[1],0],.03),FR))
    if 'ball' in K_: p=K_['ball']; r=(p.get('size') or [.65])[0]/2; c=np.array(p.get('at') or [0,r,0]); c=(F[1][0,IX['footL']]+F[1][0,IX['footR']])/2+c if p.get('grip')=='feet' else c; o.append((*ball(c,r,28),PAD))
    if 'footplate' in K_: o.append((*boxm(*plate(K_['footplate'],F)),PAD))
    return o
def picture(mv_,S,t,view=(.8,.45,1.6),size=300,zoom=None):
    b=mv_.b; S1={k:v[t:t+1] for k,v in S.items()}; F=b.fk(S1); kind={q:'closed' if mv_.hands[q]['closed'] or mv_.hands[q]['kind']=='back' else 'flat' if mv_.hands[q]['kind'] in('floor','wall') else 'open' for q in 'LR'}
    Rw,T=allbones(b,S1,F,kind); P,Nn,Fc=mesh(b.who); bi,bw=skinw(); v,n=dqs(P,Nn,Rw,T,bi,bw); vd=nz(np.array(view,float)); r=nz(np.cross([0,1.,0],vd)); u=np.cross(vd,r)
    tr=[v[Fc]];sh=[lit(n,vd,r)[Fc]];co=[np.tile([214.,215,221],(len(Fc),1))]
    under=v[:,1]<-.008; 
    if under.any(): co[0][under[Fc].any(1)]=[235,60,60]
    for a,no,c in props(mv_,F,t/mv_.N): tr.append(a);sh.append(lit(no,vd,r));co.append(np.tile(np.array(c,float),(len(a),1)))
    if zoom is None: lo,hi=v.min(0),v.max(0); c=(lo+hi)/2; q=v-c; half=max(np.abs(q@r).max(),np.abs(q@u).max())*1.12
    else: c,half=zoom(F)
    return Image.fromarray(np.clip(raster(np.concatenate(tr),np.concatenate(sh),np.concatenate(co),size,view,c,half),0,255).astype('u1'))
if __name__=='__main__':
    import pickle,sys,solve
    db=pickle.load(open(sys.argv[1],'rb')); names=sys.argv[3:]; views=[(.8,.45,1.6),(-1.2,.5,1.0)]; ts=[0,.25,.5]; Z=230
    sh=Image.new('RGB',(Z*6,(Z+14)*len(names)),'white'); dr=ImageDraw.Draw(sh)
    for i,n in enumerate(names):
        m=solve.Move(n,solve.BODY); dr.text((4,i*(Z+14)+1),f'{n}  {db[n][0]}',fill='black')
        for a,vw in enumerate(views):
            for c,t in enumerate(ts): sh.paste(picture(m,db[n][1],int(t*m.N),vw,Z),((a*3+c)*Z,i*(Z+14)+14))
    sh.save(sys.argv[2])
