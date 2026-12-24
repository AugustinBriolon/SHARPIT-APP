"""The two bodies of the muscles page: SteelMan.bin and SteelWoman.bin.

    python3 -P scripts/steel-human.py <FJ2810.obj> <SHARPIT-APP/Steel/Body>

FJ2810 is the skin of BodyParts3D 4.0 (partof_BP3D_4.0_obj_99.zip, dbarchive.biosciencedbc.jp),
(c) The Database Center for Life Science, CC Attribution 4.0 International. Changed here: its inner
layer dropped, openings closed, made a plain mannequin, cut into the catalog's sixteen muscles, and
drawn out into a woman's proportions. Millimetres: x across, y from front to back, z up.
Needs numpy, scipy and Pillow.
"""
import sys
from collections import defaultdict
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import distance_transform_edt as edt, map_coordinates
from scipy.sparse import coo_matrix, diags, identity
from scipy.sparse.csgraph import connected_components
from scipy.sparse.linalg import spsolve

def load(p):
    v=[];f=[]
    for l in open(p):
        if l.startswith('v '): v.append([float(x) for x in l.split()[1:4]])
        elif l.startswith('f '): 
            q=[int(t.split('/')[0])-1 for t in l.split()[1:]]
            for i in range(1,len(q)-1): f.append([q[0],q[i],q[i+1]])
    return np.array(v,np.float32),np.array(f,np.int32)
def normals(v,f):
    fn=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]); n=np.zeros_like(v)
    for k in range(3): np.add.at(n,f[:,k],fn)
    return n/np.maximum(1e-9,np.linalg.norm(n,axis=1,keepdims=True))
def calm(n,v,W,h0,h1):
    # folded faces under a patch have no normal of their own: it comes from around
    q=(np.abs(v[:,0])<42)&(v[:,2]>h0)&(v[:,2]<h1)&(v[:,1]<-40); n=n.copy()
    good=q&(n[:,1]>-0.6); n[good]=0
    for _ in range(80): n[q]=(W@n)[q]
    return (n/np.maximum(1e-9,np.linalg.norm(n,axis=1,keepdims=True))).astype(np.float32)
import struct


def pack(path,v,n,who,w,f):
    at=np.c_[v[:,0],v[:,2]-780,-v[:,1]-100]/0.03; assert np.abs(at).max()<32767
    rec=np.zeros(len(v),dtype=[('p','<i2',3),('m','u1'),('w','u1'),('n','i1',4)]); rec['p']=np.round(at); rec['m']=who; rec['w']=np.round(np.clip(w,0,1)*255)
    rec['n']=np.round(np.c_[n[:,0],n[:,2],-n[:,1],np.zeros(len(v))]*127)
    open(path,'wb').write(struct.pack('<II',len(v),len(f)*3)+rec.tobytes()+f.astype('<u2').tobytes())


v,f=load(sys.argv[1]); OUT=sys.argv[2]
lab=connected_components(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2),False)[1]

# --- the man, and the muscles
big=np.argsort(-np.bincount(lab))[:2]; outer=max(big,key=lambda i:v[lab==i][:,2].max())
keep=lab==outer; new=-np.ones(len(v),int); new[keep]=np.arange(keep.sum()); f=new[f[keep[f].all(1)]]; v=v[keep].astype(np.float64)
# close the openings (eyes): each border is fanned to its own middle
e=np.r_[f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]; have={tuple(a) for a in e.tolist()}
nxt={b:a for a,b in have if (b,a) not in have}
used=set(); extra=[]; add=[]
for s in list(nxt):
    if s in used: continue
    loop=[s]; used.add(s)
    while nxt.get(loop[-1]) is not None and nxt[loop[-1]] not in used: loop.append(nxt[loop[-1]]); used.add(loop[-1])
    if len(loop)<3: continue
    c=len(v)+len(extra); m=v[loop].mean(0)
    extra.append(m); add+= [[loop[i],loop[(i+1)%len(loop)],c] for i in range(len(loop))]
if extra: v=np.r_[v,extra]; f=np.r_[f,add]
N=len(v)
e=np.r_[f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]; e=np.r_[e,e[:,::-1]]
A=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(N,N)).tocsr(); A.data[:]=1
W=diags(1/np.maximum(1,np.asarray(A.sum(1)).ravel()))@A; L=identity(N)-W
ss_=lambda t:np.clip(t,0,1)**2*(3-2*np.clip(t,0,1))
def patch(R):
    ids=np.where(R)[0]; o=np.where(~R)[0]; B=(L.T@L).tocsr()[ids]
    M=B[:,ids].tocsc(); v[ids]=np.column_stack([spsolve(M,-B[:,o]@v[o][:,k]) for k in range(3)])
x,y,h=v.T.copy()
patch((np.abs(x)<np.interp(h,[660,720,800,905],[42,56,84,76]))&(h>664)&(h<905)&(y<np.interp(h,[660,715,740,800],[-88,-84,-84,-84])))
q=ss_((62-np.abs(v[:,0]))/30)*ss_((860-v[:,2])/40)*ss_((v[:,2]-690)/25)*ss_((-45-v[:,1])/25)
for _ in range(500): v+=(0.5*q)[:,None]*(W@v-v)
near=(np.abs(v[:,0])<75)&(v[:,2]>738)&(v[:,2]<850)&(v[:,1]<-60)
pit=near&(np.abs(v[:,0])<34)&(v[:,2]>752)&(v[:,2]<828); ring=near&~((np.abs(v[:,0])<40)&(v[:,2]>746)&(v[:,2]<834))
def terms(q): a,b=v[q,0]/75,(v[q,2]-790)/50; return np.c_[np.ones(len(a)),a*a,b,b*b,a*a*b,b**3,a**4]
fit=np.linalg.lstsq(terms(ring),v[ring,1],rcond=None)[0]; k=ss_((34-np.abs(v[pit,0]))/12)*ss_((v[pit,2]-752)/12)*ss_((828-v[pit,2])/12)
v[pit,1]+=(terms(pit)@fit-v[pit,1])*k
eyes=np.zeros(N,bool)
for sx in(-32,32): eyes|=((v[:,0]-sx)/17)**2+((v[:,2]-1517)/8.5)**2<1
patch(eyes&(v[:,1]<-100))
for sx in(-117,117): patch(((v[:,0]-sx)**2+(v[:,2]-1198)**2<18**2)&(v[:,1]<-120))
hand=(np.abs(v[:,0])>185)&(v[:,2]<800); face=(v[:,2]>1395)&~eyes
g=np.where(hand|face,0.15,0.5)[:,None]
for _ in range(6): v+=g*0.6*(W@v-v); v-=g*0.62*(W@v-v)
v=v.astype(np.float32); n=normals(v,f)

NAMES=['abs','pectorals','biceps','glutes','delts','triceps','lats','calves','quads','forearms','hamstrings','spine','traps','adductors','abductors','upper back']
FRONT=[('traps',[(24,1398),(55,1396),(110,1366),(146,1347),(100,1340),(45,1346)]),
('delts',[(150,1346),(195,1338),(232,1302),(245,1250),(240,1195),(222,1168),(202,1210),(176,1262),(152,1310)]),
('pectorals',[(6,1322),(60,1332),(125,1328),(150,1300),(168,1255),(162,1215),(135,1184),(80,1170),(30,1174),(6,1190)]),
('biceps',[(188,1218),(220,1165),(240,1110),(238,1050),(215,1022),(190,1042),(174,1100),(174,1165)]),
('forearms',[(186,1012),(225,1008),(280,1015),(284,960),(279,900),(266,830),(238,830),(214,890),(190,950)]),
('abs',[(5,1162),(52,1160),(66,1100),(64,1000),(58,900),(36,832),(5,815)]),
('abs',[(76,1122),(125,1112),(146,1040),(144,960),(152,905),(120,882),(72,850),(70,950)]),
('abductors',[(138,872),(168,850),(174,760),(156,732),(138,800)]),
('adductors',[(6,742),(50,802),(74,788),(54,700),(38,600),(20,545),(6,640)]),
('quads',[(84,812),(124,834),(142,740),(174,700),(172,600),(158,500),(136,446),(105,436),(62,436),(36,466),(32,540),(50,640),(68,740)]),
('calves',[(12,335),(38,332),(46,250),(48,165),(34,150),(14,250)]),
('calves',[(104,342),(148,322),(148,240),(122,140),(98,160),(106,260)])]
BACK=[('traps',[(-9,1424),(45,1418),(70,1382),(148,1347),(108,1318),(60,1285),(28,1200),(3,1110),(-9,1110)]),
('delts',[(150,1346),(195,1338),(232,1302),(245,1250),(238,1190),(215,1200),(186,1250),(138,1306)]),
('upper back',[(66,1280),(112,1314),(146,1282),(158,1218),(110,1196),(62,1192),(32,1198)]),
('lats',[(30,1150),(44,1186),(110,1192),(160,1202),(164,1130),(156,1060),(124,1000),(78,948),(52,960),(50,1050)]),
('spine',[(3,1095),(22,1132),(40,1040),(42,960),(46,905),(24,884),(3,872)]),
('triceps',[(188,1234),(224,1190),(250,1120),(268,1050),(236,1022),(203,1030),(174,1100),(168,1170)]),
('forearms',[(186,1000),(225,996),(280,1002),(284,960),(279,900),(266,830),(238,830),(214,890),(190,950)]),
('glutes',[(5,868),(40,908),(98,902),(143,862),(154,800),(140,752),(90,738),(30,736),(5,764)]),
('abductors',[(112,926),(146,908),(172,850),(174,740),(162,756),(152,862)]),
('hamstrings',[(24,722),(90,726),(146,736),(174,680),(168,580),(152,480),(128,424),(108,468),(75,480),(48,434),(26,466),(8,560),(6,660)]),
('calves',[(30,372),(75,352),(125,372),(150,300),(148,230),(126,150),(98,84),(74,78),(52,104),(20,220),(12,300)])]
X0,Z0=-20,-90; q=2; WD,HT=330*q,1750*q
def curve(p):
    p=np.array(p,float); out=[]
    for i in range(len(p)):
        a,b,c,d=p[i-1],p[i],p[(i+1)%len(p)],p[(i+2)%len(p)]
        for t in np.linspace(0,1,8,endpoint=False): out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return out
def field(polys):
    best=np.full((HT,WD),-1e3); who=np.zeros((HT,WD),int)
    for name,p in polys:
        im=Image.new('1',(WD,HT)); ImageDraw.Draw(im).polygon([((a-X0)*q,(b-Z0)*q) for a,b in curve(p)],fill=1)
        m=np.array(im); d=(edt(m)-edt(~m))/q; up=d>best; best[up]=d[up]; who[up]=NAMES.index(name)+1
    return best,who
def read(F):
    r=[(v[:,2]-Z0)*q,(np.abs(v[:,0])-X0)*q]; return map_coordinates(F[0],r,order=1,mode='nearest'),map_coordinates(F[1],r,order=0,mode='nearest')
(df,wf),(db,wb)=read(field(FRONT)),read(field(BACK))
ss=lambda t:np.clip(t,0,1)**2*(3-2*np.clip(t,0,1))
front=n[:,1]<0
d=np.where(front,df,db); who=np.where(front,wf,wb)
w=ss((d+1)/8)
other=np.where(front,wb,wf); od=np.where(front,db,df)
w*=np.where((other==who)&(od>0),1,ss(np.abs(n[:,1])/0.3))
arm=np.abs(v[:,0])>np.interp(v[:,2],[750,900,1000,1100,1200,1260],[190,172,165,160,163,400])
isarm=np.isin(who,[NAMES.index(k)+1 for k in('biceps','triceps','forearms')])
w[isarm&~arm]=0; w[~isarm&arm&(who!=NAMES.index('delts')+1)]=0
for _ in range(2): w=0.5*w+0.5*(W@w)
who[w<0.02]=0
v2=(v+n*(w*2.6)[:,None]).astype(np.float32); 
n=calm(normals(v2,f),v2,W,742,838); print(N,len(f),{k:int((who==i+1).sum()) for i,k in enumerate(NAMES)})
pack(OUT+'/SteelMan.bin',v2,n,who,w,f)

# --- the woman, drawn out of him, each point keeping its muscle
v=v2.astype(np.float64); w=w.astype(np.float64)
I=lambda q,a,b:np.interp(q,a,b)
ss=lambda t:np.clip(t,0,1)**2*(3-2*np.clip(t,0,1))
def P(q,pts):  # smooth curve through (height, value)
    a=np.array(sorted(pts),float); return PchipInterpolator(a[:,0],a[:,1])(np.clip(q,a[0,0],a[-1,0]))
# softer: less muscle under the skin
h=v[:,2]; ax=np.abs(v[:,0])
hand=ss((ax-180)/20)*ss((830-h)/30); foot=ss((40-h)/40); head=ss((h-1385)/30)
g=(1-np.maximum.reduce([hand,foot,head*0.85]))[:,None]
for _ in range(45): v+=g*0.5*(W@v-v)
x,y,h=v.T.copy(); s=np.sign(x); ax=np.abs(x)
# arm or not, softly over the shoulder
line=P(h,[(640,195),(750,190),(900,176),(1000,168),(1100,163),(1200,166),(1270,172),(1360,178)])
arm=ss((ax-line+6)/12)*np.where(h<1360,1,0); soft=ss((ax-140)/70); arm=np.where(h>1180,np.minimum(1,arm*(1-ss((h-1180)/90))+soft*ss((h-1180)/90)),arm)
# the trunk
wide=P(h,[(-80,.9),(50,.88),(300,.93),(420,.92),(520,.99),(680,1.05),(780,1.09),(850,1.06),(930,.95),(1010,.82),(1090,.83),(1190,.86),(1290,.86),(1350,.80),(1400,.80),(1450,.92),(1520,.95),(1640,.95)])
deep=P(h,[(-80,.92),(50,.88),(300,.92),(420,.92),(600,1.02),(760,1.06),(850,1.03),(930,.95),(1010,.88),(1100,.88),(1200,.88),(1300,.86),(1400,.84),(1450,.93),(1640,.95)])
# legs keep their own middle
leg=P(h,[(-80,84),(0,80),(200,82),(400,78),(600,84),(700,84)]); below=ss((720-h)/60); mid=leg*below
tx=s*(mid*I(h,[0,700],[.93,1.03])+(ax-mid)*wide)
back=P(h,[(-80,-80),(0,-60),(200,-55),(400,-85),(600,-95),(800,-100),(1000,-105),(1200,-95),(1400,-90),(1640,-105)])
ty=back+(y-back)*deep
# the arms: thinner, and brought in with the shoulders
cx=P(h,[(640,285),(720,270),(800,250),(900,246),(1000,230),(1100,214),(1200,204),(1300,196),(1350,185)]); cy=P(h,[(640,-140),(720,-130),(800,-115),(900,-85),(1000,-62),(1100,-55),(1200,-62),(1350,-70)])
thin=P(h,[(640,.9),(780,.88),(830,.84),(950,.84),(1100,.80),(1200,.82),(1300,.88)])
# fingers have no single middle: the whole hand is scaled about the wrist's line
axx=s*(cx-P(h,[(640,18),(900,20),(1100,24),(1200,28),(1350,28)])+(ax-cx)*thin); axy=cy+(y-cy)*thin
X=tx*(1-arm)+axx*arm; Y=ty*(1-arm)+axy*arm; Z=h.copy()
Z+=22*ss((ax-90)/100)*0-14*ss((ax-110)/80)*ss((h-1240)/80)*(1-head)   # shoulders fall a little
v=np.c_[X,Y,Z]; n=normals(v.astype(np.float32),f)
# the breasts, on the front of the chest only
bx,bz=64,1200
r=np.hypot((np.abs(v[:,0])-bx)/70,np.where(v[:,2]>bz,(v[:,2]-bz)/100,(v[:,2]-bz)/66)); b=(1-ss(r))*ss(-n[:,1]/0.25)*(1-arm)
v[:,1]-=33*b; v[:,2]-=5*b
q=(np.hypot((np.abs(v[:,0])-bx)/62,(v[:,2]-bz)/62)<1)&(v[:,1]<-120)&(arm<.1)
for _ in range(60): v[q]+=0.5*(W@v-v)[q]
# the seat
r=np.hypot((np.abs(v[:,0])-72)/72,(v[:,2]-815)/80); v[:,1]+=11*np.clip(1-r**2,0,1)*ss(n[:,1]/0.3)*(1-arm)
for _ in range(10): v+=g*0.5*(W@v-v)
# the chest's muscle shows above the breasts
c=who==NAMES.index('pectorals')+1; w[c]*=ss((v[c,2]-1212)/40)
who[w<.02]=0
v[:,2]=(v[:,2]+78)*0.965-78
v=v.astype(np.float32); n=calm(normals(v,f),v,W,714,806)

pack(OUT+'/SteelWoman.bin',v,n,who,w,f)
