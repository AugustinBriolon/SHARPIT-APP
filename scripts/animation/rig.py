"""What a movement means, read from intent.json: where the trunk and each limb point, at any moment of it."""
import numpy as np
nz=lambda v:v/max(1e-9,np.linalg.norm(v))
L={"torso":.5,"neck":.1,"upperArm":.28,"forearm":.27,"thigh":.42,"shin":.42,"foot":.2,"hand":.09}
def arc(a,b,t):
    a,b=nz(a),nz(b); c=np.clip(a@b,-1,1)
    if c<=-.995 or c>=.9999: return a+(b-a)*t
    g=np.arccos(c); return (np.sin((1-t)*g)*a+np.sin(t*g)*b)/np.sin(g)
def pose(m,ph):
    K=m['keys']; i=next((i for i,k in enumerate(K) if k['t']>=ph),0)
    if i==0: return np.array(K[0]['p']),{k:np.array(v,float) for k,v in K[0]['d'].items()}
    a,b=K[i-1],K[i]; r=(ph-a['t'])/max(b['t']-a['t'],1e-9); e=r if m.get('linear') else r*r*(3-2*r); d={}
    for n in set(a['d'])|set(b['d']):
        s=np.array(a['d'].get(n,b['d'].get(n)),float); t=np.array(b['d'].get(n,a['d'].get(n)),float)
        d[n]=s+(t-s)*e if n in('lift','twist') else arc(s,t,e)
    return np.array(a['p'])+(np.array(b['p'])-np.array(a['p']))*e,d
def rot(ax,an):
    ax=nz(ax);K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]);return np.eye(3)+np.sin(an)*K+(1-np.cos(an))*K@K
def bones(m,ph):
    p,d=pose(m,ph); lat=nz(np.array(m.get('lateral') or [0,0,1.]))
    def D(s,r):
        if r and s+'R' in d: return nz(d[s+'R'])
        l=nz(d.get(s,np.array([0,-1.,0]))); return l-2*(l@lat)*lat if r else l
    T=D('torso',0); o={'pelvis':p,'T':T,'lat':lat,'chest':p+T*.5}; ac=rot(T,d['twist'][0])@lat if 'twist' in d else lat; o['ac']=ac; o['neck']=D('neck',0)
    lift=T*(d['lift'][0] if 'lift' in d else 0)
    for s,r,g in(('L',0,1),('R',1,-1)):
        sh=o['chest']+ac*g*.2+lift; el=sh+D('upperArm',r)*.28; wr=el+D('forearm',r)*.27
        h=p+lat*g*.1; k=h+D('thigh',r)*.42; a=k+D('shin',r)*.42
        o[s]=dict(sh=sh,el=el,wr=wr,h=h,k=k,a=a,foot=D('foot',r),hand=D('hand',r) if ('hand' in d or 'handR' in d) else None)
    if 'gaze' in d: o['gaze']=nz(d['gaze'])
    if m.get('over'): o['lat']=-o['lat'];o['ac']=-o['ac'];o['L'],o['R']=o['R'],o['L']
    return o
