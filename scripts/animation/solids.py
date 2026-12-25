"""Capsules the parts are measured by, fitted on the points of the body."""
import numpy as np
from body import *
nz_=lambda v:v/np.linalg.norm(v)
def fit(who):
    p,_,F,_,_=load(who); P=to(p)*K; J=joints(who); b,w,W=weights(); dom=b[:,0]
    caps=[]   # (name, bone, a, b, r)
    def pts(bone): return P[dom==IX[bone]]
    def seg(q,a,c):
        d=c-a; t=np.clip(((q-a)@d)/(d@d),0,1); return np.linalg.norm(q-a-t[:,None]*d,axis=1),((q-a)@d)/(d@d)
    k=J['crown'][1]/(1.71*K)
    arm=W[:,[IX[x+s] for s in 'LR' for x in('upperArm','foreArm','hand','fingers1','fingers2','thumb')]].sum(1)
    leg=W[:,[IX[x+s] for s in 'LR' for x in('thigh','shin','foot','toes')]].sum(1)
    for i,(y,bone) in enumerate([(.89,'hips'),(.95,'hips'),(1.02,'spine'),(1.09,'spine'),(1.17,'chest'),(1.25,'chest'),(1.33,'chest')]):
        Y=y*K*k; s=(abs(P[:,1]-Y)<.02)&(arm<.35)&(leg<.6); q=P[s]
        x0,x1=np.percentile(q[:,0],4),np.percentile(q[:,0],96); r=(x1-x0)/2; z=np.percentile(abs(q[:,2]),97); h=max(z-r,.005)
        caps.append((f'trunk{i}',bone,np.array([(x0+x1)/2,Y,-h]),np.array([(x0+x1)/2,Y,h]),r*.97))
    q=pts('neck'); c=J['neck']; caps.append(('neck','neck',c+[0,-.0,0],J['head']+[-.012,-.03,0],np.percentile(seg(q,c,J['head'])[0],60)))
    q=pts('head'); cy=J['head'][1]; 
    for nm,y0,y1,xx in(('skull',.045,.095,-.018),('jaw',-.03,.02,.02)):
        s=q[(q[:,1]>cy+y0-.03)&(q[:,1]<cy+y1+.03)]; r=np.percentile(abs(s[:,2]),96); xs=np.percentile(s[:,0],[3,97]); 
        a=np.array([xs[0]+r,cy+(y0+y1)/2,0]);e=np.array([max(xs[1]-r,xs[0]+r+.004),cy+(y0+y1)/2,0]); caps.append((nm,'head',a,e,r))
    for s in 'LR':
        g=lambda n:side(J[n],s)
        def limb(nm,bone,a,c,cuts,pc=80):
            q=pts(bone+s); d,t=seg(q,a,c)
            def mid(t0):
                m=abs(t-t0)<.07; q_=q[m]; ax=(c-a)/np.linalg.norm(c-a); 
                lo,hi=q_.min(0),q_.max(0); m_=(lo+hi)/2; on=a+(c-a)*t0; o=m_-on; return on+o-(o@ax)*ax
            for i,(u,v) in enumerate(zip(cuts,cuts[1:])):
                A,C=mid(u+.06),mid(v-.06); m=(t>u)&(t<v); dd,_=seg(q[m],A,C); r=np.percentile(dd,pc) if m.sum()>20 else .03
                caps.append((nm+str(i)+s,bone+s,A,C,r))
        limb('upperArm','upperArm',g('shoulder'),g('elbow'),[.12,.55,1.]); limb('foreArm','foreArm',g('elbow'),g('wrist'),[0,.5,1.])
        limb('thigh','thigh',g('hip'),g('knee'),[.18,.6,1.]); limb('shin','shin',g('knee'),g('ankle'),[0.05,.5,1.])
        w0,kn=g('wrist'),g('knuckle'); ax=np.array([0,0,1.]); caps.append(('palmA'+s,'hand'+s,w0+(kn-w0)*.35-ax*.026,w0+(kn-w0)*.35+ax*.026,.024)); caps.append(('palmB'+s,'hand'+s,kn-ax*.03,kn+ax*.03,.022))
        tip=g('fingerTip')+(kn-w0)*.06+np.array([.006,0,0]); caps.append(('fing0'+s,'hand'+s,kn+ax*.028,tip+ax*.028,.016)); caps.append(('fing2'+s,'hand'+s,kn-ax*.03,tip-ax*.03,.016)); caps.append(('fing1'+s,'hand'+s,g('thumb'),g('thumbTip'),.014))
        an,ba,to_=g('ankle'),g('ball'),g('toe'); heel=np.array([an[0]-.018,.034,an[2]]); caps.append(('heel'+s,'foot'+s,heel,np.array([ba[0],.033,ba[2]]),.033)); caps.append(('toes'+s,'toes'+s,ba*[1,0,1]+[0.01,.02,0],to_*[1,0,1]+[-.005,.018,0],.019))
    return caps
if __name__=='__main__':
    for who in('SteelMan','SteelWoman'):
        print(who)
        for c in fit(who): print(' ',c[0],c[1],np.round(c[2],3),np.round(c[3],3),round(c[4],3))
