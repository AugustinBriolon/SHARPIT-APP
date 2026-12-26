"""Writes what the app plays: exercise-clips.bin (poses), exercise-motions.json (their index and props), SteelBones.bin (skeleton)."""
import sys,pickle,json,numpy as np,struct
import solve; from skin import *
JN=['pelvis','spine','chest','neck','head','clav','shoulder','elbow','wrist','knuckle','pip','thumb','hip','knee','ankle','ball','toe','fingerTip','crown']
def bones(path):
    """skeleton of both bodies, what each point follows, then the shapes of the shoulders and hips"""
    M=pickle.load(open('skin.pkl','rb')); ship=np.array([bake.SHIP.index(b) if b in bake.SHIP else 255 for b in SB]); b=ship[M['bi']]; k=np.round(M['bw']*255).astype(int); assert (b[k>0]<255).all(); b[k==0]=0
    o=b''.join(np.array([joints(who)[n] for n in JN],'<f4').tobytes() for who in('SteelMan','SteelWoman'))+np.c_[b,k].astype('u1').tobytes()
    for p in bake.PARTS: q=M[p]; o+=struct.pack('<HH',len(q['points']),len(q['shapes']))+q['points'].astype('<u2').tobytes()+q['shapes'].transpose(1,0,2).tobytes()
    open(path,'wb').write(o); print('bones',len(b),len(bake.SHIP),'bytes',len(o))
def shapes(who,n,frames):   # how much of each, on the frames of the clip: a loop with no corner between those worked out
    c=np.concatenate([COEF[who,n][p] for p in bake.PARTS],1); k=len(c)
    if k==frames: return c
    f=np.fft.rfft(c,axis=0); return np.fft.irfft(f,n=frames,axis=0)*frames/k
def frame(S):
    n=len(S['root']); o=[np.round(S['root']*8000)]
    for k in('Rr','shL','shR','hpL','hpR'):
        q=quat(S[k])
        for i in range(1,n): q[i]*=1 if q[i]@q[i-1]>=0 else -1
        # the loop closes on the same sign, or the last step turns the long way round
        if q[0]@q[-1]<0: raise SystemExit('loop does not close '+k)
        o.append(np.round(q*32767))
    o.append(np.round(S['q']*8000)); a=np.concatenate(o,1); assert abs(a).max()<=32767; return a.astype('<i2')
DIRS=nz(np.array([[x,y,z] for x in(-1,0,1) for y in(-1,0,1) for z in(-1,0,1) if (x,y,z)!=(0,0,0)],float))
def reach(m,S):
    pts=[]
    for t in range(0,m.N,max(1,m.N//8)):
        S1={k:v[t:t+1] for k,v in S.items()}; F=m.b.fk(S1); kind=hands(m); Rw,T=allbones(m.b,S1,F,kind); P,Nn,_=mesh(m.b.who); bi,bw=skinw(); v,_n=dqs(P[::7],Nn[::7],Rw,T,bi[::7],bw[::7]); pts.append(v)
        for a,_a,_c in props(m,F,t/m.N): a=a.reshape(-1,3); pts.append(a[(np.abs(a[:,[0,2]])<1.9).all(1)&(a[:,1]<2.75)])
    P=np.concatenate(pts); return P[np.unique((P@DIRS.T).argmax(0))]
def hands(m):   # how each hand is held: on a handle, round a ball, laid flat, or at rest
    def one(q):
        H=m.hands[q]
        if H['closed'] or 'skippingRope' in m.kinds or H['kind']=='back': return 'closed'
        if m.name.startswith('shadow-boxing'): return 'fist'
        return 'ball' if H['kind'] in('ball','gym','touch') else 'flat' if H['kind'] in('floor','wall','laid') or H['down'] is not None else 'open'
    return {q:one(q) for q in 'LR'}
def handle(m): return {q:.015 if 'skippingRope' in m.kinds else m.hands[q]['r'] if m.hands[q]['kind']=='grip' else .02 for q in 'LR'}
if __name__=='__main__':
    import bake; COEF=pickle.load(open('coef.pkl','rb')); man,wom=pickle.load(open(sys.argv[1],'rb')),pickle.load(open(sys.argv[2],'rb')); out=sys.argv[3]; intent=solve.MO; idx={};blob=[];off=0
    for n in sorted(intent):
        m=solve.Move(n,solve.BODY); a,b=[np.c_[frame(d[n][1]),np.round(shapes(w,n,m.N)*8000).astype('<i2')] for w,d in(('SteelMan',man),('SteelWoman',wom))]; assert a.shape==b.shape; kd=hands(m)
        rad=handle(m)
        idx[n]=dict(duration=intent[n]['duration'],still=intent[n].get('still',.5),props=m.m['props'],at=off,frames=len(a),hands=[kd['L'],kd['R']],grip=[round(rad['L'],3),round(rad['R'],3)],hull=np.round(reach(m,man[n][1]),3).tolist()); blob+=[a.tobytes(),b.tobytes()]; off+=len(a)*2
    open(out+'/exercise-clips.bin','wb').write(b''.join(blob)); json.dump({'motions':idx},open(out+'/exercise-motions.json','w'),ensure_ascii=False,separators=(',',':'),sort_keys=True); bones(sys.argv[4])
    # a few poses worked out here, for the app's own arithmetic to be held to
    ref=[]
    for n in('back-squat','pull-up','push-up','clamshell','snatch'):
        m=solve.Move(n,solve.BODY); S=man[n][1]
        for t in(0,m.N//2): 
            a=frame(S)[t].astype(float); S1={k:v[t:t+1] for k,v in S.items()}; F=m.b.fk(S1); Rw,T=allbones(m.b,S1,F,hands(m)); G=m.held(F)
            ref.append(dict(motion=n,frame=t,frames=m.N,points=[np.round(Rw[SX[b]]@(np.array([.1,1.,.1]))+T[SX[b]],4).tolist() for b in bake.SHIP],grips=[np.round(G[q][0][0],4).tolist() for q in 'LR'],axes=[np.round(G[q][1][0],4).tolist() for q in 'LR']))
    json.dump(ref,open(sys.argv[5],'w'),separators=(',',':')); print(off,'frames',len(b''.join(blob)),'bytes'); print(bake.SHIP)
