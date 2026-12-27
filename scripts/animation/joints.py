"""What a wrist, a forearm and a shoulder do over a loop, and which of it no body can: python3 joints.py man.pkl"""
import os; os.environ.setdefault('VECLIB_MAXIMUM_THREADS','1')
import sys,pickle,json; import solve; from animator import *; from multiprocessing import Pool
WHO=os.environ.get('WHO','SteelMan')
def unwrap(a): return np.degrees(np.unwrap(a))
def foot(m,F,h):   # how far a planted foot turns, in degrees, and slides, in metres
    k=m.feet[h]['kind']
    if k=='free': return None
    i=IX[('toes' if k=='ball' else 'foot')+h]; R,X=F[0][:,i],F[1][:,i]
    return k,float(np.degrees(np.arccos(np.clip((np.einsum('ij,nij->n',R[0],R)-1)/2,-1,1))).max()),float(np.linalg.norm(X-X[0],axis=-1).max())
def one(job):
    n,S=job; m=solve.Move(n,solve.BODY); b=m.b; F=b.fk(S); Rw,X=F; o={}
    for h in 'LR':
        H=m.hands[h]; pm=b.palm[h]; d=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['d'],(len(X),3))); p=b.at(F,'hand'+h,pm['p']); q=S['q']; Hn=mv(Rw[:,IX['hand'+h]],np.broadcast_to(pm['n'],(len(X),3)))
        head=unwrap(np.arctan2(d[:,2],d[:,0])); flat=np.linalg.norm(d[:,[0,2]],axis=1)>.6
        # humerus: its hinge against the chest, by the shortest swing from hanging
        u0=b.u[h][0]; u=mv(S['sh'+h],np.broadcast_to(u0,(len(X),3))); hi=mv(S['sh'+h],np.broadcast_to(b.h[h],(len(X),3))); z0=mv(swing(np.broadcast_to(u0,u.shape),u),np.broadcast_to(b.h[h],u.shape)); r=unwrap(np.arctan2((np.cross(z0,hi)*u).sum(-1),(z0*hi).sum(-1)))*(1 if h=='R' else -1)
        g=lambda k:np.degrees(q[:,SI[k+h]])
        o[h]=dict(kind=H['kind'],planted=H['kind'] in('floor','wall','gym','laid'),down=None if H['down'] is None else float((H['down']>.9).mean()),turn=float(np.ptp(head)) if flat.all() else None,head=float(np.median(head)),slip=float(np.linalg.norm(p-p.mean(0),axis=-1).max()),pron=(float(g('pron').min()),float(g('pron').max())),wrf=(float(g('wr_f').min()),float(g('wr_f').max())),wrd=(float(g('wr_d').min()),float(g('wr_d').max())),hum=(float(r.min()),float(r.max())),elbow=(float(g('elbow').min()),float(g('elbow').max())),foot=foot(m,F,h))
    return n,o
if __name__=='__main__':
    db=pickle.load(open(sys.argv[1],'rb'))
    with Pool(6) as p: R=dict(p.map(one,[(n,db[n][1]) for n in sorted(db)],chunksize=6))
    pickle.dump(R,open('joints.pkl','wb')); rows=[(n,h,v) for n,o in R.items() for h,v in o.items()]
    P=[(v['turn'] or 0,n,h,v) for n,h,v in rows if v['planted']]
    print('planted hands',len(P),'turning >8:',sum(t>8 for t,*_ in P),'>20:',sum(t>20 for t,*_ in P))
    for t,n,h,v in sorted(P,key=lambda x:-x[0])[:45]: print(f'{t:5.0f} {n:34s}{h} {v["kind"]:6s} head {v["head"]:5.0f} slip {v["slip"]*100:4.1f} pron {v["pron"][0]:.0f}..{v["pron"][1]:.0f} wrf {v["wrf"][0]:.0f}..{v["wrf"][1]:.0f} wrd {v["wrd"][0]:.0f}..{v["wrd"][1]:.0f} hum {v["hum"][0]:.0f}..{v["hum"][1]:.0f}')
    E=[(v['foot'][1],n,h,v['foot']) for n,h,v in rows if v['foot']]; print('planted feet',len(E),'turning >12:',sum(e[0]>12 for e in E)); [print(f'{t:5.0f} {n:34s}{h} {f[0]:6s} slip {f[2]*100:4.1f}') for t,n,h,f in sorted(E,key=lambda x:-x[0])[:20]]
    print('comes and goes:',[(n,h,v['down']) for n,h,v in rows if v['down'] is not None])
    for k,lim in(('pron',60),('wrd',30),('hum',70)): 
        q=sorted(((v[k][1]-v[k][0],n,h,v) for n,h,v in rows if not v['planted']),key=lambda x:-x[0]); print('\nRANGE',k,'over',lim,':',sum(x[0]>lim for x in q)); [print(f'  {a:4.0f} {n:36s}{h} {v["kind"]:6s} {v[k][0]:.0f}..{v[k][1]:.0f} elbow {v["elbow"][0]:.0f}..{v["elbow"][1]:.0f}') for a,n,h,v in q[:40]]
    q=[(max(abs(v['wrf'][0]),abs(v['wrf'][1])),n,h,v) for n,h,v in rows]; print('\nWRIST bent >60:',sum(x[0]>60 for x in q)); [print(f'  {a:4.0f} {n:36s}{h} {v["kind"]} {v["wrf"][0]:.0f}..{v["wrf"][1]:.0f}') for a,n,h,v in sorted(q,key=lambda x:-x[0])[:45]]
