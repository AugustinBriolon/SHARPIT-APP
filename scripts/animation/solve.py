import sys,json,time,numpy as np
from animator import *
import importlib.util
sys.path.insert(0,'.'); import rig as ip
import os
MO=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'intent.json')))['motions']
N=24
PLANK=('plank','side-plank')
# a hand that takes hold of the body: on what, how far down it, how thick it is there
TOUCH={'triceps-stretch':('elbow',),'cross-body-stretch':('elbow',),'butterfly-stretch':('foot',.62,.042),'knees-to-chest':('shin',.16,.062)}
HELD={'levers','hammer','barbell','dumbbells','kettlebell','rings','pullUpBar','dipBars','cable','band','wheel','pole','medicineBall','barbellOnBack'}
SUPI={'planche','barbell-curl','dumbbell-curl','concentration-curl','preacher-curl','ball-seated-curl','cable-curl','wrist-curl','dumbbell-curl-alternating'}
NEUT={'sledgehammer','dumbbell-row','farmers-walk','shrug-dumbbell','triceps-kickback','goblet-squat','dumbbell-lunge','step-up','side-bend','rope-climb','dip','ring-dip','bulgarian-split-squat-dumbbell','calf-raise','romanian-deadlift-dumbbell','deadlift-dumbbell','skull-crusher-dumbbell','overhead-triceps-extension'}
# how far the back rounds (+) or arches (-) at the two ends of the movement, degrees
SPINE={'crunch':(6,46),'sit-up':(4,44),'ball-crunch':(-14,36),'reverse-crunch':(4,40),'cable-crunch':(6,62),'cable-crunch-band':(6,62),'bicycle-crunch':(34,40),'cat-cow':(-18,20),'child-pose':(40,48),'cobra':(-6,-34),
 'hollow-body':(26,30),'v-up':(4,34),'knees-to-chest':(16,34),'seated-hamstring-stretch':(20,42),'hamstring-stretch':(24,44),'butterfly-stretch':(16,30),'ball-back-extension':(34,-10),'hyperextension':(8,-6),'russian-twist':(20,24),'child':(0,0),'ab-wheel-rollout':(16,2),'ball-pull-in':(4,26),'hanging-leg-raise':(0,26),'dead-bug':(6,6),'l-sit':(12,12),'planche':(12,12),'front-lever':(6,6),'ninety-ninety':(12,28)}
SIDE={'side-bend':1,'standing-side-stretch':1,'windmill':.5}
def base(n):
    for s in('-alternating','-one-arm','-band','-cable','-kettlebell','-bodyweight','-barbell','-dumbbell'): n=n.replace(s,'')
    return n
def ends(m,**kw):   # rewrites a segment at the two ends of a there-and-back movement
    m=json.loads(json.dumps(m)); 
    for k in m['keys']:
        e=.5-.5*np.cos(2*np.pi*min(max((k['t']-.05)/.9,0),1)); e=1. if .5<=k['t']<=.66 else 0. if k['t']<=.15 or k['t']>=.99 else e
        for seg,(a,z) in kw.items():
            v=(np.array(a)+(np.array(z)-np.array(a))*e).tolist()
            if seg=='p': k['p']=v
            else: k['d'][seg]=v
    return m
_S=lambda y,z:[0,y,z]
def _machine(m,at):
    m=json.loads(json.dumps(m)); m['props'].append({'kind':'levers','at':at}); return m
def _hammer(m):
    m=json.loads(json.dumps(m)); m['props']=[p for p in m['props'] if p['kind']!='medicineBall']+[{'kind':'hammer'}]
    for p in m['props']:
        if p['kind']=='block': p['at'][1],p['size'][1]=.31,.62
    return m
def _rack(m):   # dumbbells start at the shoulders, forearms upright, and go up from there
    m=json.loads(json.dumps(m)); o=MO['overhead-press-dumbbell']['keys']; lo=o[0]['d']; hi=max(o,key=lambda k:k['d']['upperArm'][1])['d']; ks=m['keys']; side_=lambda d,g:np.array(d[g]) if g in d else np.array(d[g[:-1]])*[1,1,-1]
    for a,b in(('upperArm','forearm'),('upperArmR','forearmR')):
        if a not in ks[0]['d']: continue
        y=[k['d'][a][1] for k in ks]; y0,y1=y[0],max(y)
        for k,v in zip(ks,y):
            e=min(1,max(0,(v-y0)/max(y1-y0,1e-6)))
            for g in(a,b): k['d'][g]=(side_(lo,g)*(1-e)+side_(hi,g)*e).tolist()
    return m
def _onback(m):   # the bar lies on the shoulders and is held there while the trunk leans
    b=MO['back-squat']['keys'][0]['d']; m=json.loads(json.dumps(m))
    for k in m['keys']:
        for g in('upperArm','forearm'): k['d'][g]=b[g]; k['d'][g+'R']=(np.array(b[g])*[1,1,-1]).tolist()
    return m
def _onepost(m):   # the post the band is tied to, not its mirror
    m=json.loads(json.dumps(m)); at=next(p['at'] for p in m['props'] if p['kind']=='band'); keep=min((p for p in m['props'] if p['kind']=='pole'),key=lambda p:np.hypot(p['at'][0]-at[0],p['at'][2]-at[2])); m['props']=[p for p in m['props'] if p['kind']!='pole' or p is keep]; return m
for _n,_m in MO.items():   # shown still, a thruster is seen at the top of its press
    if _n.startswith('thruster'): _m['still']=max(_m['keys'],key=lambda k:k['d']['upperArm'][1]+k['d']['forearm'][1])['t']
EDIT={'chest-press-machine':lambda m:_machine(m,[-.34,1.62,.46]),'shoulder-press-machine':lambda m:_machine(m,[-.42,1.25,.46]),'sledgehammer':lambda m:_hammer(m),'external-rotation':lambda m:ends(m,forearm=([.93,0,-.36],[.6,0,.8])),'push-up-on-ball':lambda m:_spread(m,.5),'human-flag':lambda m:_near(ends(m,upperArm=([-.62,.77,0],[-.62,.77,0]),forearm=([-.62,.77,0],[-.62,.77,0]),upperArmR=([-.66,-.74,0],[-.66,-.74,0]),forearmR=([-.66,-.74,0],[-.66,-.74,0])),.02),
 'thoracic-rotation':lambda m:_open_book(m),
 'hyperextension':lambda m:_hyper(m),'stationary-bike':lambda m:_cycle(m),
 'push-up':lambda m:_pushup(m),
 # the back knee goes down under the hip, not out to the side
 'bulgarian-split-squat':lambda m:ends(m,thighR=([-.26,-.96,-.06],[-.48,-.87,-.08]),shinR=([-.98,.07,.03],[-.8,.57,.05]),footR=([.2,-.98,0],[.2,-.98,0])),
 # elbows higher than the hands, and wide of them
 'upright-row':lambda m:ends(m,upperArm=([.24,-.96,.12],[.42,.22,.88]),forearm=([.16,-.96,-.1],[.02,-.84,-.54])),
 'leg-curl':lambda m:_roller(m,-.105),'leg-extension':lambda m:_roller(m,.110),
 'child-pose':lambda m:ends(m,foot=([-1,.12,0],[-1,.12,0])),
 'overhead-lunge':lambda m:ends(m,upperArmR=([.05,-.6,-.8],[.05,-.6,-.8]),forearmR=([.25,-.85,-.45],[.25,-.85,-.45])) if any(p.get('hand') for p in m['props']) else m,
 'clamshell':lambda m:_clam(m),'planche':lambda m:_planche(m),'reverse-plank':lambda m:_replank(m),'shadow-boxing':lambda m:_box(m),'leg-press':lambda m:_press(m),'knees-to-chest':lambda m:_knees(m),'butterfly-stretch':lambda m:_butter(m),'rope-climb':lambda m:_rope(m),'jump-rope':lambda m:_skip(m),
 'neck-stretch':lambda m:ends(m,neck=([0,1,-.02],[0,.72,-.7])),
 'side-bend':lambda m:ends(m,torso=([0,.92,.39],[0,.92,-.39]),neck=([0,.89,.46],[0,.89,-.46]),p=([0,.9,0],[0,.9,0]),upperArm=([0,-.8,-.05],[0,-.97,.5]),forearm=([0,-1,-.05],[0,-1,.35]),upperArmR=([0,-.97,-.5],[0,-.8,.05]),forearmR=([0,-1,-.35],[0,-1,.05])),
 'standing-side-stretch':lambda m:ends(m,torso=([0,1,-.02],[0,.84,-.54]),neck=([0,1,0],[0,.78,-.62]),p=([0,.9,0],[0,.9,0]),upperArm=([0,1,.12],[-.02,.86,-.5]),forearm=([0,1,-.12],[0,.55,-.83])),
 'windmill':lambda m:ends(m,torso=([0,1,0],[.34,.42,-.84]),neck=([.05,1,0],[.2,.55,-.8]),p=([0,.87,0],[-.08,.84,.12]),upperArm=([0,1,.1],[0,1,.06]),forearm=([0,1,.02],[0,1,0]),upperArmR=([0,-1,-.1],[.05,-1,-.05]),forearmR=([0,-1,0],[.05,-1,0])),
 'cable-crunch':lambda m:ends(m,torso=([.12,.99,0],[.86,.5,0]),neck=([.25,.97,0],[.75,-.65,0]),p=([0,.49,0],[-.06,.49,0]),upperArm=([.9,-.1,.35],[.55,-.75,.35]),upperArmR=([.9,-.1,-.35],[.55,-.75,-.35]),forearm=([-.35,.8,-.45],[.1,.85,-.45]),forearmR=([-.35,.8,.45],[.1,.85,.45])),
 'inverted-row':lambda m:ends(m,torso=([-.91,.42,0],[-.77,.64,0]),neck=([-.9,.45,0],[-.78,.63,0]),thigh=([.91,-.42,.04],[.77,-.64,.04]),shin=([.91,-.42,0],[.77,-.64,0]),p=([.139,.415,0],[.25,.61,0]),upperArm=([.02,.98,.18],[.5,-.1,.86]),upperArmR=([.02,.98,-.18],[.5,-.1,-.86]),forearm=([-.02,1,.07],[-.25,.96,-.1]),forearmR=([-.02,1,-.07],[-.25,.96,.1])),
 'ring-row':lambda m:EDIT['inverted-row'](m),
 'cat-cow':lambda m:_cat(m),
 'lying-twist':lambda m:ends(m,thigh=([.25,.96,.0],[.35,.35,-.87]),shin=([.95,-.1,-.05],[.6,-.45,-.66])),
}
def ik(p,torso,hand,pole,right=False,gap=.2):   # directions of the arm that brings the hand there
    z=-1 if right else 1; T=np.array(torso,float); T/=np.linalg.norm(T); sh=np.array(p)+T*.5+[0,0,gap*z]; d=np.array(hand,float)-sh; L=np.linalg.norm(d); u=d/L; L=min(L,.545); a=(L*L+.28**2-.27**2)/(2*L); h=np.sqrt(max(.28**2-a*a,0)); w=np.array(pole,float); w-=(w@u)*u; w/=np.linalg.norm(w)
    e=u*a+w*h; f=u*L-e; return (e/.28).tolist(),(f/.27).tolist()
def keyed(m,ks,props=None,**kw):   # a movement told again from its moments: [(t, p, {segment: direction})]
    m=json.loads(json.dumps(m)); m.pop('linear',None); m['keys']=[dict(t=t,p=p,d=d) for t,p,d in ks]; m.update(kw)
    if props is not None: m['props']=props
    return m
def arms(p,torso,l,r,pole=(0,-.4,1.)):
    a,b=ik(p,torso,l,pole); c,d=ik(p,torso,r,(pole[0],pole[1],-pole[2]),True); return dict(upperArm=a,forearm=b,upperArmR=c,forearmR=d)
def _clam(m):
    lo=dict(foot=[1,0,0],footR=[1,0,0],neck=[-1,0,0],torso=[-1,0,0],upperArm=[.9,.1,.3],forearm=[.9,.1,.2],upperArmR=[-.3,0,.95],forearmR=[-.9,.2,.1],thighR=[.66,0,.75],shinR=[.58,0,-.81])
    a=dict(lo,thigh=[.66,-.06,.75],shin=[.58,-.05,-.81]); b=dict(lo,thigh=[.62,.56,.55],shin=[.6,-.56,-.57]); p=[0,.22,0]; return keyed(m,[(0,p,a),(.08,p,a),(.46,p,b),(.58,p,b),(1,p,a)])
def _open_book(m):   # one straight arm threaded under the chest, swept out to the side, then up to the ceiling as the shoulders turn; the hips stay
    way=np.array([[.34,-.52,-.78],[.2,-.93,.3],[.03,-.25,.97],[0,.55,.84],[0,.96,.28]]); at=np.array([0,.3,.6,.82,1.]); m=json.loads(json.dumps(m))
    from scipy.interpolate import PchipInterpolator as P
    def far(t):
        r=0. if t<=.1 else (t-.1)/.4 if t<.5 else 1. if t<=.62 else (1-t)/.38
        return r*r*(3-2*r)
    line=P(at,way)
    for k in m['keys']:
        u=far(k['t']); d=line(u); d/=np.linalg.norm(d); k['d'].update(upperArm=d.tolist(),forearm=(d+np.array([-.06,.06*(1-u),0])).tolist(),twist=[-.42+1.2*u])
    return m
def _cat(m):   # the back rises with the shoulders over straight arms
    d=dict(foot=[1,0,0],shin=[1,-.05,0],thigh=[0,-1,.05],upperArm=[0,-1,.05],forearm=[0,-1,0]); lo=dict(d,neck=[-.8,.6,0],torso=[-1,.1,0]); up=dict(d,neck=[-.6,-.8,0],torso=[-1,.2,0]); a,b=[.25,.5,0],[.25,.55,0]
    return keyed(m,[(0,a,lo),(.15,a,lo),(.5,b,up),(.65,b,up),(1,a,lo)])
def _planche(m):
    d=dict(foot=[1,-.1,0],neck=[-1,.2,0],shin=[1,.02,0],thigh=[1,.02,.03],torso=[-1,.05,0],upperArm=[.52,-.85,.05],forearm=[.52,-.85,.0]); return keyed(m,[(0,[.45,.53,0],d),(.5,[.44,.545,0],d),(1,[.45,.53,0],d)])
def _replank(m):
    f=lambda k:dict(foot=[.45,.9,0],neck=[-.88,.47,0],shin=[.89,-.45-k,0],thigh=[.89,-.45-k,.05],torso=[-.93,.36+k,0],upperArm=[.02,-1,.08],forearm=[.02,-1,.04]); return keyed(m,[(0,[0,.45,0],f(0)),(.5,[0,.465,0],f(.02)),(1,[0,.45,0],f(0))])
def _box(m):
    g=dict(foot=[1,0,0],neck=[.12,1,0],shin=[-.12,-.99,0],shinR=[-.3,-.95,0],thigh=[.42,-.9,.12],thighR=[-.05,-1,-.14],torso=[.14,.99,0]); up=dict(upperArm=[.34,-.9,.22],forearm=[.42,.9,-.14],upperArmR=[.34,-.9,-.22],forearmR=[.42,.9,.14])
    l=dict(up,upperArm=[.99,.1,-.12],forearm=[.99,.08,-.14]); r=dict(up,upperArmR=[.99,.1,.12],forearmR=[.99,.08,.14]); p=[0,.87,0]; k=lambda a,tw:dict(g,**a,twist=[tw]); return keyed(m,[(0,p,k(up,0)),(.22,p,k(l,.45)),(.30,p,k(l,.45)),(.5,p,k(up,0)),(.72,p,k(r,-.45)),(.80,p,k(r,-.45)),(1,p,k(up,0))])
def _press(m):
    P=json.loads(json.dumps(m['props']))
    for q in P:
        if q['kind']=='footplate': q['at']=[.105,.095,0]
    m=json.loads(json.dumps(m)); m['props']=P; return m
def _knees(m):
    p=[0,.12,0]; T=[-1,0,0]; f=lambda th,sn,h:dict(neck=[-1,.12,0],torso=T,thigh=th,shin=sn,foot=[.7,.7,0],**arms(p,T,h,[h[0],h[1],-h[2]],(0,.2,1.)))
    a=f([-.4,.91,.12],[.95,.3,0],[-.12,.56,.17]); b=f([-.74,.66,.14],[.98,.16,0],[-.27,.45,.18]); return keyed(m,[(0,p,a),(.1,p,a),(.5,p,b),(.65,p,b),(1,p,a)])
def _butter(m):
    p=[0,.12,0]
    def f(T,n,h): return dict(foot=[1,0,0],neck=n,torso=T,thigh=[.55,.1,.83],shin=[.47,-.1,-.87],**arms(p,T,h,[h[0],h[1],-h[2]],(-.2,-.2,1.)))
    a=f([.12,.99,0],[.2,1,0],[.46,.24,.17]); b=f([.5,.87,0],[.62,.78,0],[.46,.22,.17]); return keyed(m,[(0,p,a),(.12,p,a),(.5,p,b),(.65,p,b),(1,p,a)])
def _rope(m):
    T=[.06,1,0]
    def f(y,hl,hr,k): return ([0,y,0],dict(foot=[.45,-.9,0],neck=[.05,1,0],torso=T,thigh=[.74,-.67+k,.1],shin=[-.22,-.97,-.13],**arms([0,y,0],T,[.27,hl,.0],[.27,hr,.0],(-.25,-1,.95))))
    a=f(1.0,1.98,1.54,0); b=f(1.12,1.98,1.54,-.12); c=f(1.12,1.54,1.98,-.12); d=f(1.0,1.54,1.98,0)
    # pulls on one hand while the other goes up
    return keyed(m,[(0,)+a,(.32,)+b,(.5,)+f(1.03,1.54,1.98,.06),(.82,)+f(1.12,1.54,1.98,-.12),(1,)+a],[{'at':[.27,0,0],'kind':'pole','size':[.04,3.2,.04]}])
def _skip(m):
    f=lambda y,k:([0,.9+y,0],dict(foot=[.95-k*.3,-.3-k*.5,0],neck=[.06,1,0],torso=[.03,1,0],shin=[-.1*(1-k),-1,0],thigh=[.1*(1-k),-1,.03],upperArm=[-.05,-1,.32],forearm=[.62,-.42,.66])); a,b=f(-.02,0),f(.075,1); return keyed(m,[(0,)+a,(.5,)+b,(1,)+a],[{'kind':'skippingRope'}])
def _hyper(m):
    m=json.loads(json.dumps(m)); 
    for k in m['keys']: k['d']['foot']=[.72,-.7,0]; k['d'].pop('footR',None)
    m=ends(m,upperArm=([.12,.12,.98],[.12,-.12,.98]),forearm=([.35,.45,-.82],[.45,-.35,-.82]))   # elbows out, hands at the temples all the way
    m['props'][1].update(angle=-45.,at=[-.65,.216,0],size=[.28,.05,.45]); return m
def _pushup(m):   # hands that stay where they are, and elbows half way between the ribs and the shoulders
    m=json.loads(json.dumps(m))
    for k in m['keys']:
        up=.04*(k['p'][1]-.2)/.25; [k['d'][q].__setitem__(1,k['d'][q][1]+up*z) for q,z in(('torso',1),('thigh',-1),('shin',-1))]; k['p'][1]+=.03-.07*(.45-k['p'][1])/.25
        for s_ in('upperArmR','forearmR'): k['d'].pop(s_,None)
        k['d'].update(arms(k['p'],k['d']['torso'],[-.60,.075,.26],[-.60,.075,-.26],(.75,.25,.75)))
    return m
def _cycle(m):   # a handlebar a hand goes round
    m=json.loads(json.dumps(m))
    for p in m['props']:
        if p['kind']=='block' and p['size'][2]==.5: p['size']=[.035,.035,.5]
    return m
def _roller(m,x):
    m=json.loads(json.dumps(m))
    for p in m['props']:
        if p['kind']=='footplate': p.update(grip='shin',at=[x,.10 if x>0 else .05,0],size=[.09,.09,.5]); p.pop('angle',None)
    return m
def _spread(m,k_):   # the forearms cross less towards the middle
    m=json.loads(json.dumps(m))
    for k in m['keys']:
        for q in('forearm','forearmR'):
            if q in k['d']: k['d'][q][2]*=k_
    return m
def _near(m,dx):
    m=json.loads(json.dumps(m))
    for k in m['keys']: k['p'][0]+=dx
    return m
def edited(n,m):
    f=EDIT.get(base(n)); m=f(m) if f else m
    if n=='side-bend-barbell': m=_onback(m)
    if n in('pallof-press-band','woodchop-band'): m=_onepost(m)
    if n.startswith(('push-jerk-dumbbell','thruster-dumbbell')): m=_rack(m)
    if n in('bench-press-dumbbell-one-arm-cable','dumbbell-fly-one-arm-cable','lat-pulldown','lat-pulldown-band'):   # no column through a seat or a body
        m=json.loads(json.dumps(m))
        for p in m['props']:
            if n.startswith('lat') and p['kind']=='cable': p['size']=[.62]
            elif n.startswith('lat') and p['kind']=='pole': p['at'][0]=.74
            elif n.startswith('lat') and p['kind']=='band': pass
            elif p['kind']=='cable': p['at']=[.0,.15,.85]
        if n=='lat-pulldown-band': m['props'].append({'kind':'block','at':[.43,2.33,0],'size':[.68,.05,.06]})
    return m
LONG=('jump-rope','shadow-boxing','burpee','snatch','power-clean','muscle-up','push-jerk','thruster','kettlebell-swing','jump-squat','jumping-jack','skater','medicine-ball-slam','sledgehammer','ski-erg','run','battling-ropes','shoulder-dislocate','cable-crossover','bird-dog','front-lever')
FAST=('rope-climb','burpee','snatch','power-clean','muscle-up','push-jerk','thruster','kettlebell-swing','jump','skater','medicine-ball','sledgehammer','ski-erg','run','battling-ropes','shadow-boxing','mountain-climber','stationary-bike','wall-march')
TEMPLE={'hyperextension','ball-back-extension','crunch','sit-up','ball-crunch','bicycle-crunch'}
def even(x):   # a loop with no corner, as wide as it was
    k=np.array([1,4,6,4,1.])/16; n=len(x); w=max(1,n//24); f=x
    for _ in range(w): f=sum(k[i]*np.roll(f,(i-2)*w,0) for i in range(5))
    m0,m1=x.mean(0),f.mean(0); a,b=np.linalg.norm(x-m0,axis=-1).max(),np.linalg.norm(f-m1,axis=-1).max(); return m1+(f-m1)*(min(a/b,1.35) if b>1e-4 else 1)
def boxes(m):
    o=[]
    for p in m['props']:
        if p['kind'] in('bench','mat','block'):
            sz=np.array(p.get('size') or [1.2,.06,.3],float); at=np.array(p.get('at') or [0,.42,0],float); a=(p.get('angle') or 0)*D
            o.append((at,ex(np.array([0,0,a])),sz/2,p['kind']))
    return o
def boxsd(x,bx):   # signed distance from points to the box, and nothing else
    at,Rb,h,_=bx; q=np.abs((x-at)@Rb)-h; return np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(q.max(-1),0)
class Move:
    def __init__(s,name,body,m=None,n=None):
        n=n or (48 if name.startswith(LONG) else N); s.name=name;s.b=body;m=dict(edited(name,m or MO[name]));s.m=m;s.N=n;s.ts=np.arange(n)/n; b=body
        I=[ip.bones(m,t) for t in s.ts]; s.I=I; A=lambda f:np.array([f(o) for o in I])
        s.T=A(lambda o:o['T']);s.lat=A(lambda o:nz(o['lat']));s.ac=A(lambda o:nz(o['ac']));s.neck=A(lambda o:nz(o['neck']));s.pel=A(lambda o:o['pelvis'])
        s.g={}
        for me,rig in(('R','L'),('L','R')):
            G=lambda k:np.array([o[rig][k] for o in I]); 
            sh,el,wr,h,k,a=[G(x) for x in('sh','el','wr','h','k','a')]; ft=nz(G('foot')); hd=[o[rig]['hand'] for o in I]
            hp=wr if hd[0] is None else wr+np.array(hd)*.09
            s.g[me]=dict(ua=nz(el-sh),fa=nz(wr-el),th=nz(k-h),sn=nz(a-k),wrist=wr,hand=hp,hdir=None if hd[0] is None else np.array(hd),foot=ft,ankle=a,knee=k,toe=a+ft*.2)
        for k_ in('T','lat','ac','neck'): setattr(s,k_,nz(even(getattr(s,k_))))
        s.pel=even(s.pel)
        for g_ in s.g.values():
            for k_ in g_:
                if g_[k_] is not None: g_[k_]=nz(even(g_[k_])) if k_ in('ua','fa','th','sn','hdir','foot') else even(g_[k_])
        s.kinds={p['kind']:p for p in m['props']}; s.box=boxes(m); bn=base(name)
        lie=np.abs(s.T[:,1]).mean()<.45; s.rw=np.array([1,1 if lie else 2.6,1.]); s.lie=lie; s.lean=False
        lean=all(s.g[q]['hand'][:,1].mean()<.15 and np.ptp(s.g[q]['hand'],0).max()<.05 and s.g[q]['ua'][:,1].mean()<-.3 for q in 'LR')
        if {'pullUpBar','rings','dipBars'}&set(s.kinds) or lean:   # hung from the hands: the trunk hangs by real arms
            sh=s.pel+s.T*.5; hd=(s.g['L']['hand']+s.g['R']['hand'])/2; hd=np.where(np.array([lean or len({'pullUpBar','dipBars'}&set(s.kinds))>0]),hd.mean(0),hd); new=hd-(hd-sh)*1.13-s.T*.561; s.pel=np.where(np.array([lean]),s.pel+(new-s.pel)*[.5,1,1],new)
            if 'pullUpBar' in s.kinds and np.abs(s.T[:,1]).mean()>.8: s.pel=s.pel-[.09,0,0]*np.clip((s.pel[:,1:2]+.75-hd[:,1:2])/.25,0,1)
        s.lean=bool(lean) and not {'pullUpBar','rings','dipBars'}&set(s.kinds) and bn in('push-up','handstand-push-up','push-up-on-ball')
        a,z=SPINE.get(bn,(0,0)); w=np.array([.5-.5*np.cos(2*np.pi*t) for t in s.ts]); s.sp=(a+(z-a)*w)*D
        s.side=np.zeros(n)
        if bn in SIDE: # follows how far the trunk leans to its side
            s.side=-np.arcsin(np.clip((s.T*s.lat).sum(-1),-1,1))*SIDE[bn]*.8
        s.plan(); s.aim(); s.S=s.start(); s.sided(); m_=s.markers(b.fk(s.S)); s.ref=(np.roll(m_,1,0)+2*m_+np.roll(m_,-1,0))/4
        s.touch=None; s.mar={}; s.sym=s.even_sided(); s.balance()
    def box_held(s): return bool(set(s.kinds)-{'mat'})
    def plan(s):
        m=s.m; K_=s.kinds; n=s.N; s.hands={}; s.feet={}
        mid=(s.g['L']['hand']+s.g['R']['hand'])/2; bn=base(s.name)
        pref=20*D if bn in SUPI else 88*D if bn in NEUT else 150*D
        for q in 'LR':
            g=s.g[q]; H=g['hand']; sgn=1 if q=='R' else -1; e=None
            only=next((p.get('hand') for p in m['props'] if p.get('hand')),None); rig={'R':'L','L':'R'}[q] if not m.get('over') else q
            free=only is not None and rig!=only
            r=.02; ax=None; pos=None; w=1.
            both=lambda half:mid+s.lat*sgn*half
            hw=float(np.mean(np.abs(((H-mid)*s.lat).sum(-1)))); wide_={'upright-row':.25,'dumbbell-pullover':.2,'skull-crusher':.17,'preacher-curl':.17}.get(bn,.0); hw=max(hw,wide_)
            if ('band' in K_ or 'cable' in K_) and hw<.07: H=mid+s.lat*sgn*.07+((H-mid)-((H-mid)*s.lat).sum(-1,keepdims=True)*s.lat)
            if free: pass
            elif 'barbell' in K_ and K_['barbell'].get('grip')!='landmine': pos,ax=both(max(hw,.1)),s.lat
            elif 'barbell' in K_: pos,ax=(H,nz(mid-np.array(K_['barbell']['at'])))
            elif 'levers' in K_: pos,ax=H,s.lat
            elif 'hammer' in K_:   # the shaft leans out of the line of the forearms, both hands along it
                f=nz(s.g['L']['fa']+s.g['R']['fa']); w_=np.interp(f[:,1:2],[-.55,.5],[24,62])*D; c_,s_=np.cos(w_),np.sin(w_); up_=np.stack([-f[:,1],f[:,0],0*f[:,0]],-1); d=nz(f*c_+up_*s_*(1 if s.kinds['hammer'].get('grip')!='down' else -1)); s.shaft=d; pos,ax=mid+d*(.08 if q=='L' else -.08),d
            elif 'pullUpBar' in K_: c=mid.mean(0); pos,ax,r=c+s.lat*sgn*max(hw,.12),s.lat,.025
            elif 'dipBars' in K_: c=H.mean(0); pos,ax,r=np.repeat(c[None],n,0),np.repeat([[1.,0,0]],n,0),.03
            elif 'wheel' in K_: pos,ax,r=both(.115),s.lat,.015
            elif 'barbellOnBack' in K_: 
                c=s.b_chest()+0; pos=None; s.back=True; ax=s.ac; e='back'
            elif 'dumbbells' in K_:
                neutral=K_['dumbbells'].get('grip')=='neutral'; f=g['fa'] if g['hdir'] is None else nz(g['hdir']); L=s.lat
                a=np.cross(L,f) if neutral else L-(L*f).sum(-1,keepdims=True)*f; bad=np.linalg.norm(a,axis=-1)<.2; a=nz(a); a[bad]=[1,0,0] if neutral else L[bad]; pos,ax=H,a
            elif 'kettlebell' in K_: pos,ax,r=(H if only else both(.045)),s.lat,.015
            elif 'rings' in K_: pos,ax,r=H,None,.015
            elif bn=='stationary-bike': pos,ax,r=np.repeat(np.array([[.64,.99,.19*sgn]]),n,0),s.lat,.018
            elif 'pole' in K_ and not {'band','cable','dipBars'}&set(K_) and len([p for p in m['props'] if p['kind']=='pole'])==1: pp=np.array(K_['pole'].get('at') or [0,0,0]); pos,ax,r=np.stack([0*H[:,1]+pp[0],H[:,1],0*H[:,1]+pp[2]],-1),np.repeat([[0,1.,0]],n,0),.03
            elif 'cable' in K_: pos,ax=(both(max(hw,.05)),s.lat) if K_['cable'].get('grip')=='bar' else (H,None)
            elif 'band' in K_ and K_['band'].get('grip') not in('knees','ankle'): pos,ax,r=H,None,.015
            elif 'medicineBall' in K_: c=mid+np.array(K_['medicineBall'].get('at') or [0,0,0]); pos=c+s.lat*sgn*.12; e='ball'; r=0; ax=s.lat
            weak='dumbbells' in K_ or 'kettlebell' in K_ or K_.get('barbell',{}).get('grip')=='landmine'
            if base(s.name) in TEMPLE: e='temple'
            if bn in TOUCH:
                o_='R' if q=='L' else 'L'; far=lambda a,b:np.linalg.norm(s.g[a]['hand']-(s.g[b]['wrist']-s.g[b]['fa']*.27),axis=-1).mean(); t_=TOUCH[bn]
                if t_[0]=='elbow':
                    if far(q,o_)<far(o_,q): e='touch'; s.on={**getattr(s,'on',{}),q:('foreArm'+o_,'hand'+o_,-.12 if bn[0]=='t' else -.05,.056)}
                else: e='touch'; a_,c_=('foot','toes') if t_[0]=='foot' else ('shin','foot'); s.on={**getattr(s,'on',{}),q:(a_+q,c_+q,t_[1],t_[2])}
            if pos is None and e is None:
                low=H[:,1]<.15; still=np.linalg.norm(H-H.mean(0),axis=-1).max()<.03
                near=[bx for bx in s.box if bx[3]!='mat' and np.median(boxsd(H,bx))<.09]
                big=next((p for p in m['props'] if p['kind']=='ball' and p.get('grip')!='feet'),None)
                if big is not None and np.ptp(H,0).max()<.09 and bn!='ball-leg-curl':
                    c=np.array(big.get('at') or [0,.325,0],float); rr=(big.get('size') or [.65])[0]/2; to_=H.mean(0)-c
                    if abs(np.linalg.norm(to_)-rr)<.14: s.big=(c,rr); e='gym'; pos=np.repeat((c+nz(to_)*rr)[None],n,0)
                if e is None and low.mean()>.6 and bn in PLANK and np.abs(g['fa'][:,1]).mean()<.4: e='laid'; pos=np.repeat(H.mean(0)[None],n,0)
                if e or bn=='leg-curl': pass
                elif bn=='push-up' or low.mean()>.6 and still and g['fa'][:,1].mean()<-.35: e='floor';pos=np.repeat(H.mean(0)[None],n,0)
                elif near and still and 'ball' not in K_: e='wall';pos=np.repeat(H.mean(0)[None],n,0);s.wall=near[0]
            # a hand that comes and goes is laid flat for as long as it is down
            down=np.clip((.115-H[:,1])/.03,0,1)*(g['fa'][:,1]<-.35) if pos is None and e is None and not s.box_held() else None
            s.hands[q]=dict(down=down if down is not None and down.max()>.9 else None,low=H,weak=weak,kind=e or('grip' if pos is not None else 'free'),pos=pos,ax=ax,r=r,pref=pref,closed=pos is not None and e not in('floor','wall','ball','temple','gym','laid','touch'))
            # feet
            an,ft,toe=g['ankle'],g['foot'],g['toe']; stillA=np.linalg.norm(an-an.mean(0),axis=-1).max(); stillT=np.linalg.norm((toe-toe.mean(0))[:,[0,2]],axis=-1).max()
            under=[bx for bx in s.box if bx[3]=='block']
            top=0.
            for bx in under:
                d=np.median(boxsd(an+[0,-.05,0],bx)); 
                if d<.05 and an[:,1].mean()>bx[0][1]: top=bx[0][1]+bx[2][1]
            sn=g['sn']; kn=g['knee']; down=sn[:,1].mean()<-.35
            flat=(np.abs(ft[:,1]).mean()<.45) and (an[:,1].mean()-top<.16) and down
            fwd=nz(np.cross(s.lat,-s.T)).mean(0) if abs(s.T[:,1].mean())<.5 else nz((np.cross(s.T,s.lat)*[1,0,1]).mean(0)); behind=((an-s.pel).mean(0)@fwd)<-.28 and abs(s.T[:,1].mean())>.6
            hx=nz((ft*[1,0,1]).mean(0)) if np.linalg.norm((ft*[1,0,1]).mean(0))>.3 else np.array([1.,0,0])
            knee=kn[:,1].mean()<.13 and np.linalg.norm(kn-kn.mean(0),axis=-1).max()<.05 and g['th'][:,1].mean()<-.5
            if stillA<.05 and flat and behind: f=dict(kind='ball',pos=np.r_[an.mean(0)[0]+hx[0]*.10,top+.022,an.mean(0)[2]+hx[2]*.10],dir=hx)
            elif stillA<.035 and flat: f=dict(kind='flat',pos=np.r_[an.mean(0)[0],top+s.b.J['ankle'][1],an.mean(0)[2]],dir=hx)
            elif stillT<.05 and np.ptp(an[:,1])>.03 and toe[:,1].min()<.1+top and np.ptp(toe[:,1])<.07 and down: 
                f=dict(kind='ball',pos=np.r_[toe.mean(0)[0]-hx[0]*.07,top+.022,toe.mean(0)[2]-hx[2]*.07],dir=hx)
            elif stillA<.035 and ft[:,1].mean()<-.6 and toe[:,1].mean()<.12: f=dict(kind='ball',pos=np.r_[toe.mean(0)[0],.022,toe.mean(0)[2]],dir=None)
            else: f=dict(kind='free')
            if s.name=='bear-crawl': f=dict(kind='free')   # it steps
            if s.name=='push-up' and f['kind']=='ball': f['pos'][0]+=.07; f['pos'][1]+=.02; f['dir']=np.array([-1.,0,0])   # real legs are longer than the intention's: a straight body reaches further back
            f['knee']=np.r_[kn.mean(0)[0],.068,kn.mean(0)[2]] if knee else None
            if knee and f['kind']=='flat': f=dict(kind='free',knee=f['knee'])
            if base(s.name).startswith('bulgarian') and an[:,0].mean()<s.pel[:,0].mean()-.3:
                bx=s.box[0]; f=dict(kind='ball',knee=None,pos=np.r_[bx[0][0]-.04,bx[0][1]+bx[2][1]+.022,an.mean(0)[2]],dir=np.array([1.,0,0]))   # on the ball of the foot, toes tucked
            elif base(s.name).startswith('bulgarian') and f['kind']=='flat': f['pos'][0]-=.10
            s.feet[q]=f
    def rolled(s,h):
        H=s.hands[h]; return H['pref'] if H['closed'] or base(s.name)=='planche' else 155*D if H.get('aim') is not None and s.T[:,1].mean()>-.6 else 80*D
    def aim(s):
        """A hand that bears on something does not turn on it: its fingers point one way for the whole loop, the way
        a wrist bent back lets them. Over the head for one who faces the floor, towards the feet for one who has it
        behind, up a wall, and behind the back upside down."""
        front=nz(np.cross(s.T,s.lat)); level=lambda v:nz(v*[1,0,1])
        for q in 'LR':
            H=s.hands[q]; H['aim']=None; w=np.ones(s.N) if H['down'] is None else H['down']
            if H['kind'] not in('floor','wall','gym') and H['down'] is None: continue
            T=nz((s.T*w[:,None]).sum(0)); fr=nz((front*w[:,None]).sum(0)); out=s.lat.mean(0)*(1 if q=='R' else -1); up=np.array([0,1.,0])
            if H['kind']=='wall':
                at,Rb,hf,_=s.wall; loc=(H['pos'].mean(0)-at)@Rb; i=int(np.argmax(np.abs(loc)-hf)); up=Rb[:,i]*np.sign(loc[i])
            if H['kind']=='gym': c,rr=s.big; up=nz(H['pos'].mean(0)-c)
            if abs(up[1])<.6: d=np.array([0,1.,0])+out*.12
            elif T[1]<-.6: d=level(-fr)+out*.2
            elif fr[1]<-.25: d=level(T)+out*(.2 if base(s.name).startswith('push-up') else .12)
            elif T[1]>.6: d=level(fr)+out*.15
            else: d=level(-T)+out*.25
            H['aim']=nz(d-(d@up)*up)
    def even_sided(s):
        M_=np.array([1,1,-1.]); g=s.g; P=[p for p in s.m['props'] if p.get('hand') or p['kind']=='hammer']
        return not P and np.abs(s.lat[:,2]).min()>.999 and np.abs(s.ac[:,2]).min()>.999 and np.abs(s.T[:,2]).max()<.01 and np.abs(s.side).max()<.01 and np.abs(s.neck[:,2]).max()<.01 and all(np.abs(g['L'][k]-g['R'][k]*M_).max()<.012 for k in('ua','fa','th','sn','foot')) and s.feet['L']['kind']==s.feet['R']['kind']
    def reach(s,F):
        """the drawn figure has short arms: what is meant is where they point, so the handle goes where this body's arms put it"""
        X=F[1]; G=s.held(F); K_=s.kinds; new={}; low=lambda x:np.fft.irfft(np.fft.rfft(x,axis=0)[:7],n=s.N,axis=0) if s.N>12 else x
        fixed={'pole','wheel'}&set(K_) and not {'band','cable','dipBars'}&set(K_); hung={'pullUpBar','dipBars','rings'}&set(K_)
        for h in 'LR':
            H=s.hands[h]; g=s.g[h]
            if H['kind'] not in('grip','ball','floor') or fixed or s.name=='stationary-bike': continue
            if H['kind']=='floor' and not s.lean: continue
            sh,el,wr=[X[:,IX[b+h]] for b in('upperArm','foreArm','hand')]; c_=(g['ua']*g['fa']).sum(-1,keepdims=True); side_=nz(g['fa']-c_*g['ua']); fa=np.where(c_<np.cos(128*D),g['ua']*np.cos(128*D)+side_*np.sin(128*D),g['fa']); w=sh+g['ua']*np.linalg.norm(el-sh,axis=-1,keepdims=True)+fa*np.linalg.norm(wr-el,axis=-1,keepdims=True)
            at=G[h][0] if H['kind']=='grip' else s.b.at(F,'hand'+h,s.b.palm[h]['p']+s.b.palm[h]['n']*.018); new[h]=low(w+at-wr)
        if not new: return
        if hung or s.lean:   # what is held does not move: the body does
            d=np.mean([new[h]-s.hands[h]['pos'] for h in new],0); d=d-d.mean(0)*0; s.pel=s.pel-low(d)*([1,1,0] if hung else [0,.85,0])
            if hung and all(s.feet[h]['kind']=='free' for h in 'LR'):   # a bar high enough for arms that straighten and feet that hang
                toe=np.minimum(*[s.b.at(F,'toes'+h,side(s.b.J['toe'],h))[:,1] for h in 'LR'])-low(d)[:,1]; up=max(0,.07-toe.min())
                if up>.005:
                    s.pel=s.pel+[0,up,0]
                    for h in new: s.hands[h]['pos']=s.hands[h]['pos']+[0,up,0]
            return
        two=len(new)==2 and ('barbell' in K_ and K_['barbell'].get('grip')!='landmine' or 'medicineBall' in K_ or 'hammer' in K_ or 'kettlebell' in K_ and not any(p.get('hand') for p in s.m['props']) or K_.get('cable',{}).get('grip')=='bar')
        if two:
            old=(s.hands['L']['pos']+s.hands['R']['pos'])/2; mid=(new['L']+new['R'])/2; mid=mid-((mid-old)*s.lat).sum(-1,keepdims=True)*s.lat if s.sym else mid; new={h:mid+s.hands[h]['pos']-old for h in new}
        rest={'barbell':.2,'dumbbells':.09,'kettlebell':.24,'medicineBall':.12}; foot=max((v for k,v in rest.items() if k in K_),default=.05)
        for h in new:
            o=s.hands[h]['pos']; near=np.clip((.50-o[:,1:2])/.22,0,1); y=new[h][:,1:2]; new[h]=np.c_[new[h][:,:1],np.maximum(y*(1-near)+o[:,1:2]*near,foot),new[h][:,2:]]; s.hands[h]['pos']=new[h]
    def astray(s):   # how far an arm meant straight is from it, in degrees
        o=0
        for h in 'LR':
            if s.hands[h]['kind']!='grip': continue
            g=s.g[h]; m=np.degrees(np.arccos(np.clip((g['ua']*g['fa']).sum(-1),-1,1))); k=m<35
            if k.any(): o=max(o,(np.degrees(s.S['q'][:,SI['elbow'+h]])-m)[k].max())
        return o
    def mirrored(s,S):
        M_=np.diag([1,1,-1.]); q=S['q']; o=np.zeros_like(q)
        for n,i in SI.items(): o[:,i]=(-1 if n in('sp_s','sp_t','ch_s','ch_t','nk_s','nk_t') else 1)*q[:,SI[n[:-1]+{'L':'R','R':'L'}[n[-1]]] if n[-1] in 'LR' else i]
        return dict(root=S['root']*[1,1,-1],Rr=M_@S['Rr']@M_,shL=M_@S['shR']@M_,shR=M_@S['shL']@M_,hpL=M_@S['hpR']@M_,hpR=M_@S['hpL']@M_,q=o)
    def balance(s):   # what is meant even on both sides is
        if not s.sym: return
        A,B=s.S,s.mirrored(s.S)
        def mid(x):
            if x.ndim<3: return x
            U,_,V=np.linalg.svd(x); return U@V
        s.S={k:mid((A[k]+B[k])/2) for k in A}
    def sided(s):   # a hand takes a bar one way, and keeps it
        F=s.b.fk(s.S)
        for q in 'LR':
            H=s.hands[q]
            if H['ax'] is None or H['kind'] not in('grip','back'): continue
            c=(s.held(F)[q][1]*H['ax']).sum(-1); H['ax']=H['ax']*(1 if c.mean()>=0 else -1)
    def b_chest(s): return s.pel+s.T*.5
    def start(s):
        n=s.N;b=s.b; S=dict(root=s.pel.copy(),Rr=np.zeros((n,3,3)),q=np.zeros((n,NS)))
        def fr(y,z): y=nz(y);x=nz(np.cross(y,z));return np.stack([x,y,np.cross(x,y)],-1)
        S['Rr']=fr(s.T,s.lat); q=S['q']; q[:,SI['sp_f']]=q[:,SI['ch_f']]=s.sp/2; q[:,SI['sp_s']]=q[:,SI['ch_s']]=0
        rc=fr(s.T,s.ac)
        for h in 'LR':
            g=s.g[h]; u0,f0=b.u[h]; H0=b.h[h]
            for (k,u,f,Rp,u0_,h0,sgn) in(('sh'+h,g['ua'],g['fa'],rc,u0,H0,1),('hp'+h,g['th'],g['sn'],S['Rr'],nz(side(b.J['knee']-b.J['hip'],h)),np.array([0,0,1.]),-1)):
                sw=swing(mv(Rp,np.broadcast_to(u0_,u.shape)),u)@Rp; z=mv(sw,np.broadcast_to(h0,u.shape)); hn=np.cross(u,f)*sgn; bend=np.linalg.norm(hn,axis=-1); w=st((bend-.12)/.45)[:,None]
                z=nz(z*(1-w)+nz(hn)*w); z=nz(z-(z*u).sum(-1,keepdims=True)*u); z0=mv(sw,np.broadcast_to(h0,u.shape)); z0=nz(z0-(z0*u).sum(-1,keepdims=True)*u)
                ang=np.arctan2((np.cross(z0,z)*u).sum(-1),(z0*z).sum(-1)); S[k]=np.swapaxes(Rp,-1,-2)@(axrot(u,ang)@sw)
                q[:,SI[('elbow' if sgn==1 else 'knee')+h]]=np.arccos(np.clip((u*f).sum(-1),-1,1))
            q[:,SI['pron'+h]]=s.rolled(h)
            q[:,SI['toe'+h]]=0
        q[:]=np.clip(q,LO,HI); return S
    # ---- props that ride on the body, from a pose
    def held(s,F):
        o={}; b=s.b
        for q in 'LR':
            pm=b.palm[q]; H=s.hands[q]; o[q]=(b.at(F,'hand'+q,pm['g']+pm['n']*(.015+H['r'])),mv(F[0][:,IX['hand'+q]],np.broadcast_to(pm['a'],(F[0].shape[0],3))))
        return o
    def bell(s,F,qs):   # it hangs below the hand; on a raised arm it lies on the back of the forearm
        b=s.b;G=s.held(F);o=0
        for q in qs:
            f=nz(F[1][:,IX['hand'+q]]-F[1][:,IX['foreArm'+q]]); back=-mv(F[0][:,IX['hand'+q]],np.broadcast_to(b.palm[q]['n'],f.shape)); k=st((f[:,1:2]-.1)/.6)*(st((F[1][:,IX['hand'+q]]-F[1][:,IX['head']])[:,1:2]/.12) if len(qs)==2 else 1); d=nz(np.array([0,-1.,0])*(1-k)+(back*.95-f*.35)*k); o=o+(G[q][0]+d*(.12+.035*k))/len(qs)
        return o
    def residuals(s,S,fr,W):
        """fr: the frame each row of the batch stands for."""
        b=s.b;F=b.fk(S);Rw,X=F;q=S['q'];r=[];B=len(fr)
        add=lambda v,w:r.append((v*w).reshape(B,-1))
        # what is meant
        add(X[:,0]-s.pel[fr],np.array(W['root'])*s.rw)
        neck=X[:,IX['neck']]-X[:,0]; add(nz(neck)-s.T[fr],W['trunk']); z=np.array([0,0,1.])
        add(Rw[:,0]@z-s.lat[fr],W['trunk']*.6); add(Rw[:,IX['chest']]@z-s.ac[fr],W['trunk']*.6)
        add(Rw[:,IX['head']]@np.array([0,1.,0])-s.neck[fr],.9)
        add(q[:,[SI['sp_f'],SI['ch_f']]]-s.sp[fr][:,None]/2,W['spine']); add(q[:,[SI['sp_s'],SI['ch_s']]]-s.side[fr][:,None]/2,W['spine']); add(q[:,[SI['sp_t']]]-q[:,[SI['ch_t']]]*.35,.5); add(q[:,[SI['nk_s'],SI['nk_t']]],.3)
        G=s.held(F)
        for h in 'LR':
            g=s.g[h];H=s.hands[h];ft=s.feet[h]
            el,wr=X[:,IX['foreArm'+h]],X[:,IX['hand'+h]]; ua=nz(el-X[:,IX['upperArm'+h]]); fa=nz(wr-el); kn,an=X[:,IX['shin'+h]],X[:,IX['foot'+h]]; th=nz(kn-X[:,IX['thigh'+h]]); sn=nz(an-kn)
            loose=H['kind'] in('free','laid','touch') or H['weak']; still_=6. if any(t[0]=='foreArm'+h for t in getattr(s,'on',{}).values()) else 1.; add(ua-g['ua'][fr],W['limb']*still_ if loose else W['limb']*(1. if base(s.name)=='upright-row' else .35)); add(fa-g['fa'][fr],W['limb'] if loose else W['limb']*.25)   # an arm that is held keeps its place
            lf=ft['kind']=='free'; add(th-g['th'][fr],W['limb'] if lf else W['limb']*.4); add(sn-g['sn'][fr],W['limb'] if lf else W['limb']*.4)
            # shoulder rhythm, and joints that stay near their rest
            ch=Rw[:,IX['chest']]; lift=np.arccos(np.clip(-(ua*(ch@np.array([0,1.,0]))).sum(-1),-1,1)); add((q[:,SI['cl_e'+h]]-np.clip((lift-50*D)*.26,0,.46))[:,None],.8); add(q[:,[SI['cl_p'+h]]],.6)
            for k,p,u0,h0,w in(('sh'+h,ch,b.u[h][0],b.h[h],.10),('hp'+h,Rw[:,0],nz(side(b.J['knee']-b.J['hip'],h)),z,.12)):
                u=mv(S[k],np.broadcast_to(u0,(B,3))); add(mv(S[k],np.broadcast_to(h0,(B,3)))-mv(swing(np.broadcast_to(u0,u.shape),u),np.broadcast_to(h0,u.shape)),w if k[0]=='h' else (w+.45*st((.2-(u*[0,1,0]).sum(-1))/.5)*(np.linalg.norm(u-u0,axis=-1)>.35))[:,None])   # below the shoulder an arm does not wring; above it the turn has no zero
            add(q[:,[SI['wr_f'+h]]],.32); add(q[:,[SI['wr_d'+h]]],.55); add((q[:,SI['pron'+h]]-s.rolled(h))[:,None],.3 if H['ax'] is None else .10)
            if H['closed']: dp=q[:,SI['pron'+h]]-s.steady[h]; add((np.sign(dp)*np.maximum(0,np.abs(dp)-28*D))[:,None],.5)   # a forearm does not wind round its bones from one end of a movement to the other
            add(q[:,[SI['an_i'+h]]],.6)
            pt,ax=G[h]
            if H['kind']=='grip':
                add(pt-H['pos'][fr],W['hold']*(.10 if H['weak'] else 1))
                if H['ax'] is not None: add(ax-H['ax'][fr],W['axis']*(.25 if H['weak'] else 1))
            elif H['kind']=='back':
                c=X[:,IX['chest']]; bar=s.backbar(F); lat=ch@z; add(np.cross(pt-bar,lat),W['hold']*.5); add(((pt-bar)*lat).sum(-1,keepdims=True)-(1 if h=='R' else -1)*.36,3.); add(ax-H['ax'][fr],W['axis']*.6)
            elif H['kind']=='temple':
                hd=b.J['head']; add(b.at(F,'hand'+h,side(b.J['fingerTip'],h))-b.at(F,'head',np.array([hd[0]-.045,hd[1]+.055,.092*(1 if h=='R' else -1)])),18.); add(b.at(F,'hand'+h,side(b.J['knuckle'],h))-b.at(F,'head',np.array([hd[0]-.05,hd[1]+.05,.155*(1 if h=='R' else -1)])),4.)
            elif H['kind']=='ball':
                pm=b.palm[h]; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); add(b.at(F,'hand'+h,pm['p']+pm['n']*.018)-H['pos'][fr],W['hold']*.6); add(n_+s.lat[fr]*(1 if h=='R' else -1),W['axis']*.5)
            elif H['kind'] in('floor','wall'):
                pm=b.palm[h]; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); p=b.at(F,'hand'+h,pm['p']+pm['n']*.016)
                if H['kind']=='floor': up=np.array([0,1.,0]); tg=H['pos'][fr].copy(); tg[:,1]=0+.01*(base(s.name)=='push-up')
                else:
                    at,Rb,hf,_=s.wall; loc=(H['pos'][fr]-at)@Rb; i=int(np.argmin(hf-np.abs(loc.mean(0)))) if (np.abs(loc.mean(0))<hf+.12).all() else 0; i=int(np.argmax(np.abs(loc.mean(0))-hf)); sg=np.sign(loc.mean(0)[i]); up=Rb[:,i]*sg; loc=loc.copy(); loc[:,i]=sg*hf[i]; tg=loc@Rb.T+at
                add(p-tg,W['hold']*{'push-up':1.4,'quadruped-hip-extension':1.}.get(base(s.name),.7)); add(n_+up,W['axis']*.6); add(mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['d'],(B,3)))-(nz(np.array([1.,0,.45*(1 if h=='R' else -1)])) if base(s.name)=='planche' else H['aim']),W['axis']*(1.6 if base(s.name) in('push-up','mountain-climber') else .9))
            elif H['kind']=='gym':
                pm=b.palm[h]; c,rr=s.big; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); p=b.at(F,'hand'+h,pm['p']+pm['n']*.017); add((np.linalg.norm(p-c,axis=-1)-rr)[:,None],W['hold']*.7); add(p-H['pos'][fr],W['hold']*.12); add(n_-nz(c-p),W['axis']*.6); add(mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['d'],(B,3)))-H['aim'],W['axis']*.5)
            elif H['kind']=='touch':
                a_,c_,t_,r_=s.on[h]; c=X[:,IX[a_]]*(1-t_)+X[:,IX[c_]]*t_; pm=b.palm[h]; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); p=b.at(F,'hand'+h,pm['p']+pm['n']*.014); add((np.linalg.norm(p-c,axis=-1)-r_)[:,None],W['hold']*.5); add(n_-nz(c-p),W['axis']*.5)
            elif H['kind']=='laid':
                pm=b.palm[h]; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); p=b.at(F,'hand'+h,pm['p']+pm['n']*.017); top_=max([bx[0][1]+bx[2][1] for bx in s.box if bx[3]=='mat'],default=0.); add(p[:,1:2]-top_,W['hold']*.6); add(n_+[0,1.,0],W['axis']*.25)
            if H['down'] is not None:
                pm=b.palm[h]; c=H['down'][fr][:,None]; n_=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(B,3))); add((b.at(F,'hand'+h,pm['p']+pm['n']*.016)-H['low'][fr]*[1,0,1])*c,W['hold']*.7); add((n_+[0,1.,0])*c,W['axis']*.6); add((mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['d'],(B,3)))-H['aim'])*c,W['axis']*.9)
            if ft.get('knee') is not None: add(kn-ft['knee'],W['hold']*.6)
            if ft['kind']=='flat':
                add(an-ft['pos'],W['hold']); Rf=Rw[:,IX['foot'+h]]; add(Rf@np.array([0,1.,0])-[0,1,0],W['axis']); add(Rf@np.array([1.,0,0])-ft['dir'],3.); add(q[:,[SI['toe'+h]]],1.)
            elif ft['kind']=='ball':
                ba=b.at(F,'foot'+h,side(b.J['ball'],h)); add(ba-ft['pos'],W['hold']); Rt=Rw[:,IX['toes'+h]]; add((Rt@np.array([0,1.,0])-[0,1,0]),W['axis']*.6)
                if ft['dir'] is not None: add(Rt@np.array([1.,0,0])-ft['dir'],1.)
            else: add(Rw[:,IX['foot'+h]]@np.array([1.,0,0])-g['foot'][fr],.2 if ft.get('knee') is not None else .5); add(q[:,[SI['toe'+h]]],.6)
        d,_=s.clear(F,fr); 
        for k,(dist,w) in d.items():
            add(np.maximum(0,W['gap']-dist)*w,W['solid'])
        if s.touch is not None:
            for k,mask in s.touch.items(): add(np.where(mask[fr],d[k][0],0.),W['touch'])
        # limits, softly before the hard stop
        add(np.maximum(0,LO+.05-q)+np.maximum(0,q-HI+.05),2.)
        return np.concatenate(r,1),F
    def backbar(s,F):
        b=s.b; p=s.kinds['barbellOnBack'].get('at') or [-.12,.02,0]; front=p[0]>0
        base_=np.array([b.J['neck'][0]-.125 if not front else b.J['neck'][0]+.13,b.J['shoulder'][1]+(.045 if not front else .03),0]); return b.at(F,'chest',base_)
    def clear(s,F,fr):
        """Distances (body to itself, floor, boxes, what is held), positive when free."""
        b=s.b; A,C=b.caps_at(F); o={}; i,j=b.pairs.T
        for h in 'LR':
            if s.hands[h]['closed'] or s.hands[h]['kind'] in('back','temple'): k=[b.cn.index(f'fing{x}'+h) for x in(0,1,2)]; w_=b.cn.index('palmB'+h); A=A.copy();C=C.copy(); A[:,k]=A[:,[w_]]; C[:,k]=C[:,[w_]]
        for h in 'LR':
            if s.hands[h]['kind'] in('floor','wall','gym','laid','touch') or s.hands[h]['down'] is not None:   # laid flat, the fingers follow the palm
                w0,kn=side(b.J['wrist'],h),side(b.J['knuckle'],h); d_=nz(kn-w0)*.078+[.004,0,0]; A=A.copy();C=C.copy()
                for x,z_ in((0,.028),(2,-.03)): k=b.cn.index(f'fing{x}'+h); A[:,k]=b.at(F,'hand'+h,kn+[0,0,z_]); C[:,k]=b.at(F,'hand'+h,kn+d_+[0,0,z_])
        o['self']=(segseg(A[:,i],C[:,i],A[:,j],C[:,j])-b.cr[i]-b.cr[j]-s.mar.get('self',0),s.soft())
        o['floor']=(np.minimum(A[...,1],C[...,1])-b.cr-s.mar.get('floor',0)*s.mass()-s.mar.get('tips floor',0),1.)
        ts=np.linspace(0,1,4)[:,None,None,None]; P=A+(C-A)*ts
        for n_,bx in enumerate(s.box): o[f'box{n_}']=(boxsd(P,bx).min(0)-b.cr-s.mar.get(f'box{n_}',0)*s.mass()-s.mar.get(f'tips box{n_}',0),1.)
        for n_,p in enumerate(s.m['props']):
            kd=p['kind']; big=[(None)]
            if kd=='ball' and p.get('grip')!='feet':
                c=np.array(p.get('at') or [0,.325,0]); r=(p.get('size') or [.65])[0]/2; o['ballp']=(segseg(np.broadcast_to(c,A.shape),np.broadcast_to(c,A.shape)+1e-6,A,C)-r+.035-b.cr-s.mar.get('ballp',0),1.)
        G=s.held(F); K_=s.kinds; names=b.cn
        def seg(k,a,c,r,skip):
            m=np.array([not n.startswith(skip) for n in names]); w=m*1.; r=r+s.mar.get(k.rstrip('LR-0123456789') if k[:2] in('kb','db','mb') else k.rstrip('0123456789-_') if k[:5]=='plate' else k,0); o[k]=(segseg(a[:,None],c[:,None],A,C)-r-b.cr,w)
        hl,hr=G['L'][0],G['R'][0]; both=s.hands['L']['kind']==s.hands['R']['kind']=='grip'
        if ('barbell' in K_ and K_['barbell'].get('grip')!='landmine') or 'pullUpBar' in K_ or 'wheel' in K_:
            c=(hl+hr)/2; ax=nz(hr-hl); half,rad=(.85,.02) if 'barbell' in K_ else (.65,.025) if 'pullUpBar' in K_ else(.18,.015)
            seg('bar',c-ax*half,c+ax*half,rad,('palm','fing','foreArm1'))
            if 'barbell' in K_:
                u=nz(np.cross(ax,np.broadcast_to([0,1.,0],ax.shape))+1e-6);v=np.cross(ax,u)
                for e_,sg in enumerate((-.66,.66)):
                    for f_,(x,y) in enumerate(((1,0),(0,1),(.7,.7),(.7,-.7))): w_=(u*x+v*y)*.16; seg(f'plate{e_}{f_}',c+ax*sg-w_,c+ax*sg+w_,.05,('none',))
        if 'barbellOnBack' in K_:
            c=s.backbar(F); ax=F[0][:,IX['chest']]@np.array([0,0,1.]); seg('bar',c-ax*.85,c+ax*.85,.02,('palm','fing','foreArm1','trunk','neck','upperArm0'))
        for q in 'LR':
            if s.hands[q]['kind']!='grip': continue
            pt,ax=G[q]
            if 'dumbbells' in K_:
                for e_ in(-1,1): seg(f'db{q}{e_}',pt+ax*.095*e_,pt+ax*.135*e_,.108,('palm','fing','foreArm1'+q))
            if 'kettlebell' in K_ and not both: c=s.bell(F,q); seg('kb'+q,c,c+1e-6,.1,('palm','fing'))
        if 'kettlebell' in K_ and both: c=s.bell(F,'LR'); seg('kb',c,c+1e-6,.1,('palm','fing','foreArm1'))
        if 'medicineBall' in K_: c=(hl+hr)/2; seg('mb',c,c+1e-6,.12,('palm','fing','foreArm1'))
        return o,G
    def mass(s):   # hands and feet are measured as they are; the trunk and the limbs carry more flesh than their capsules
        return np.array([0. if n.startswith(('palm','fing','heel','toes')) else 1. for n in s.b.cn])
    def heed(s,bad):   # what the skin itself was caught doing becomes room to keep
        part=lambda n:'trunk' if n.startswith('trunk') else 'head' if n.startswith(('neck','skull','jaw')) else {'upperArm':'arm','foreArm':'fore','palmA':'hand','palmB':'hand','fing':'hand','thigh':'thigh','shin':'shin','heel':'foot','toes':'foot'}[n.rstrip('LR').rstrip('0123456789')]+n[-1]
        for k,v in bad.items():
            v=v/1000+.004
            if k=='floor' : s.mar['floor']=s.mar.get('floor',0)+v
            elif k[:-1] in('mat','bench','block'): s.mar['box'+k[-1]]=s.mar.get('box'+k[-1],0)+v
            elif k in('gym ball','kettlebell','dumbbell','bar','plate','ball held'): n={'gym ball':'ballp','kettlebell':'kb','dumbbell':'db','ball held':'mb'}.get(k,k); s.mar[n]=s.mar.get(n,0)+v
            elif 'x' in k:
                a,b_=k.split('x'); w=s.mar.get('self',np.zeros(len(s.b.pairs))); w=w+np.array([v if {part(s.b.cn[i]),part(s.b.cn[j])}=={a,b_} else 0 for i,j in s.b.pairs]); s.mar['self']=w
    def soft(s):
        """Flesh presses on flesh: calf on thigh, thigh on belly, arm on chest give a little."""
        if not hasattr(s,'_soft'):
            part=lambda n:n.rstrip('LR').rstrip('0123456789'); s._soft=np.array([.35 if {part(s.b.cn[i]),part(s.b.cn[j])} in({'thigh','shin'},{'thigh','trunk'},{'thigh'},{'foreArm','upperArm'},{'trunk','upperArm'},{'heel','trunk'},{'shin'}) else 1. for i,j in s.b.pairs])
        return s._soft
    def markers(s,F):
        b=s.b;o=[F[1][:,IX[k]] for k in('hips','neck','head','upperArmL','upperArmR','foreArmL','foreArmR','handL','handR','shinL','shinR','footL','footR')]
        for h in 'LR': o+= [b.at(F,'hand'+h,side(b.J['fingerTip'],h)),b.at(F,'hand'+h,side(b.J['thumbTip'],h)),b.at(F,'foot'+h,side(b.J['toe'],h))]
        o.append(b.at(F,'head',b.J['jawtip'] if 'jawtip' in b.J else b.J['head']+[.12,-.03,0])); return np.stack(o,1)
    def solve(s,W,iters=12,lam=1e-2):
        n=s.N;S=s.S;fr=np.arange(n);eps=1e-4; s.steady={h:S['q'][:,SI['pron'+h]].mean() for h in 'LR'}; ws=W['smooth'];wl=W['calm']
        def cost(S):
            r,F=s.residuals(S,fr,W); M_=s.markers(F); E=M_-s.ref; a=np.concatenate([(np.roll(E,1,0)-2*E+np.roll(E,-1,0))*ws,(np.roll(M_,1,0)-2*M_+np.roll(M_,-1,0))*wl],1); return (r**2).sum()+(a**2).sum(),r,M_,F
        c,r,M_,F=cost(S)
        for it in range(iters):
            P=NP; T=rep(S,P); d=np.tile(np.eye(P)*eps,(n,1)); r2,F2=s.residuals(step(T,d),np.repeat(fr,P),W)
            J=np.swapaxes((r2.reshape(n,P,-1)-r[:,None])/eps,1,2); M2=s.markers(F2).reshape(n,P,-1); J0_=np.swapaxes((M2-M_.reshape(n,1,-1))/eps,1,2); Jm=np.concatenate([J0_*ws,J0_*wl],1)
            H=np.zeros((n*P,n*P)); g=np.zeros(n*P); E=M_-s.ref; a=np.concatenate([((np.roll(E,1,0)-2*E+np.roll(E,-1,0))*ws).reshape(n,-1),((np.roll(M_,1,0)-2*M_+np.roll(M_,-1,0))*wl).reshape(n,-1)],1)
            for t in range(n):
                sl=slice(t*P,t*P+P); H[sl,sl]+=J[t].T@J[t]; g[sl]+=J[t].T@r[t]
                tt=[(t-1)%n,t,(t+1)%n]; co=[1,-2,1]
                for u,cu in zip(tt,co):
                    su=slice(u*P,u*P+P); g[su]+=cu*Jm[u].T@a[t]
                    for v,cv in zip(tt,co): H[su,slice(v*P,v*P+P)]+=cu*cv*Jm[u].T@Jm[v]
            dg=np.diag(H).copy()
            for _ in range(5):
                A=H.copy(); A[np.diag_indices(n*P)]+=lam*dg+1e-5
                x=-np.linalg.solve(A,g).reshape(n,P); mx=np.abs(x).max(); x*=min(1,.35/mx); S2=step(S,x); S2['q']=np.clip(S2['q'],LO,HI); c2,rr,MM,FF=cost(S2)
                if c2<c: break
                lam=min(lam*6,1e4)
            else: break
            done=(c-c2)/c<1e-4; S,c,r,M_,F=S2,c2,rr,MM,FF; lam=max(lam*.25,1e-5)
            if done: break
        s.S=S; s.balance(); s.F=s.b.fk(s.S); return c
    def run(s):
        W=dict(root=(3.,1.5,3.),trunk=4.5,spine=1.2,limb=1.4,hold=12.,axis=1.2,solid=6.,gap=0.,touch=0.,smooth=4.,calm=1.)
        s.solve(W,8)
        F=s.F; fr=np.arange(s.N); d,_=s.clear(F,fr); s.touch={}
        for k in d:
            if k=='floor' or k.startswith('box') or k=='ballp':
                dist=d[k][0]; names=s.b.cn; ok=np.array([not n.startswith(('palm','fing','heel','toes')) and not any(n.startswith(a) and np.abs(s.g[n[-1]][g_][:,1]).mean()>.35 for a,g_ in(('foreArm','fa'),('upperArm','ua'),('shin','sn'),('thigh','th'))) for n in names]); near=(dist<(.10 if s.lie else .055))&ok; s.touch[k]=near&(near.mean(0)>.7)
        s.reach(F); W.update(hold=45.,axis=3.,solid=40.,gap=.004,touch=8.,smooth=8.,calm=1.5); s.solve(W,14); s.reach(s.F); W.update(hold=90.,solid=90.,gap=.006,touch=14.); s.solve(W,14)
        for _ in range(2):   # the shoulder has moved since the handle was placed: a few centimetres bend a straight arm by half a right angle
            if s.astray()<14: break
            s.reach(s.F); s.solve(W,10)
        for k in range(5):   # insist where it still catches
            f=s.report()
            if not f: break
            if any(x.startswith('hit') for x in f): W['solid']*=1.8; W['gap']=min(.012,W['gap']+.002)
            if any(x.startswith(('foot','grip')) for x in f): W['hold']*=1.4
            if any(x.startswith(('rough','acc')) for x in f): W['smooth']*=1.15; W['calm']*=1.9
            if any(x.startswith('twist') for x in f): W['axis']*=1.7
            s.solve(W,12)
        s.W=W
        for top_ in(8,6,5):   # what is left of a tremble has no place in a slow movement
            f=s.report()
            if not any(x.startswith(('rough','acc')) for x in f): break
            keep=s.S; low=lambda x:np.fft.irfft(np.fft.rfft(x,axis=0)*(np.arange(s.N//2+1)<=top_)[(slice(None),)+(None,)*(x.ndim-1)],n=s.N,axis=0)
            def orth(R_): U,_,V=np.linalg.svd(R_); return U@V
            s.S={k:orth(low(v)) if v.ndim==3 else low(v) for k,v in keep.items()}; s.S['q']=np.clip(s.S['q'],LO,HI); g=s.report()
            if len(g)>=len(f): s.S=keep
        return s
    def again(s):
        W=dict(s.W,solid=max(90.,s.W['solid'])); s.solve(W,14); f=s.report()
        if any(x.startswith(('foot','grip')) for x in f): s.W['hold']*=1.4
        if any(x.startswith('hit') for x in f): s.W['solid']*=1.6
        if any(x.startswith(('rough','acc')) for x in f): s.W['smooth']*=1.2; s.W['calm']*=1.7
    def report(s):
        kept,s.mar=s.mar,{}
        q_=s.N/24; fr=np.arange(s.N); F=s.b.fk(s.S); d,G=s.clear(F,fr); s.mar=kept; o={}; nm=s.b.cn
        for k,(dist,w) in d.items():
            m=np.where(np.asarray(w)*np.ones_like(dist)>0,dist,9.); t,i=np.unravel_index(m.argmin(),m.shape); v=m[t,i]; lim=-.012
            if k=='self': sw=s.soft(); v2=np.where(sw<1,m+.03,m); t,i=np.unravel_index(v2.argmin(),v2.shape); v=v2[t,i]; lab=f'{nm[s.b.pairs[i][0]]}x{nm[s.b.pairs[i][1]]}'
            else: lab=f'{k}x{nm[i]}'
            if v<lim: o['hit '+lab]=round(float(-v)*1000)
        for h in 'LR':
            H=s.hands[h]
            if H['kind']=='grip': e=np.linalg.norm(G[h][0]-H['pos'],axis=-1).max(); 
            else: e=0
            if e>(.09 if H['weak'] else .02): o['grip '+h]=round(float(e)*1000)
            if H['kind']=='grip' and H['ax'] is not None and not H['weak']:
                a=np.degrees(np.arcsin(np.clip(np.linalg.norm(np.cross(G[h][1],H['ax']),axis=-1),0,1))).max()
                if a>(26 if 'pole' in s.kinds or 'band' in s.kinds else 15): o['twist '+h]=round(float(a))
            f=s.feet[h]
            if f['kind'] in('flat','ball'):   # planted: it does not slide, nor leave the ground
                x=F[1][:,IX['foot'+h]] if f['kind']!='ball' else s.b.at(F,'foot'+h,side(s.b.J['ball'],h)); e=max(np.linalg.norm(x-x.mean(0),axis=-1).max(),abs(x[:,1]-f['pos'][1]).max()*.8)
            else: e=0
            if e>.015: o['foot '+h]=round(float(e)*1000)
        M_=s.markers(F); dt=s.m['duration']/s.N; a=np.linalg.norm(np.roll(M_,1,0)-2*M_+np.roll(M_,-1,0),axis=-1)/dt**2; o_=a.max(); top=60 if s.name.startswith(FAST) else 16
        if o_>top: o['acc '+str(int(np.unravel_index(a.argmax(),a.shape)[1]))]=round(float(o_))
        V=np.fft.rfft(np.roll(M_,-1,0)-M_,axis=0); e=(np.abs(V)**2).sum((1,2)); hi=e[9:].sum()/max(e.sum(),1e-12); travel=np.linalg.norm(np.ptp(M_,0),axis=-1).max()
        if hi>.012 and travel>.06: o['rough']=round(float(hi),3)
        lift=[np.degrees(np.linalg.norm(s.m['duration'])*0)]
        return o
def go(n): 
    import check
    t=time.time(); m=Move(n,BODY); m.run(); best=None
    for k in range(5):
        f=m.report(); e=check.measure(m,m.S); sc=len(f)+len(e)
        if best is None or sc<best[0] or (sc==best[0] and sum(e.values())<best[3]): best=(sc,{a:v.copy() for a,v in m.S.items()},{**f,**{'skin '+a:v for a,v in e.items()}},sum(e.values()))
        if not e and not f: break
        for x,v in f.items():
            if x.startswith(('hit floorx','hit box')): w_,c=x[4:].split('x',1) if x[4]=='f' else (x[4:8],x[9:]); m.mar['tips '+w_]=m.mar.get('tips '+w_,0)+np.array([(v/1000+.003)*(q==c) for q in m.b.cn])
        m.heed({a:v-check.limit(a) for a,v in e.items()}); m.again()
    if best[0]==0 or not any(not x.startswith('skin') for x in best[2]): return n,best[2],best[1],time.time()-t
    m.S=best[1]; m.mar={}; f=m.report()
    if f:   # the same movement with other equipment may have found a better way there
        for o in sorted(MO):
            if o!=n and base(o)==base(n) and len(o)<=len(n)+2:
                k=Move(n,BODY); d=Move(o,BODY); d.run(); k.S=d.S; g=k.report()
                if k.N==d.N and len(g)<len(f): m,f=k,g
                if not f: break
    return n,m.report(),m.S,time.time()-t
import os
class _Bodies(dict):
    def __missing__(s,k): s[k]=Body(k); return s[k]
BODIES=_Bodies(); BODY=BODIES[os.environ.get('WHO','SteelMan')]
if __name__=='__main__':
    for n in sys.argv[1:]:
        r=go(n); print(n,r[1],round(r[3],1),'s')
