"""The elbows and knees that stray from what each movement means: python3 meant.py man.pkl [how many]"""
import os; os.environ.setdefault('VECLIB_MAXIMUM_THREADS','1')
import sys
import solve,pickle; from animator import *; from multiprocessing import Pool
db=pickle.load(open(sys.argv[1],'rb'))
def f(n):
    m=solve.Move(n,solve.BODY); S=db[n][1]; o={}
    for h in 'LR':
        g=m.g[h]; e=np.degrees(np.arccos(np.clip((g['ua']*g['fa']).sum(-1),-1,1))); k=np.degrees(np.arccos(np.clip((g['th']*g['sn']).sum(-1),-1,1))); de=np.degrees(S['q'][:,SI['elbow'+h]])-e; dk=np.degrees(S['q'][:,SI['knee'+h]])-k; o[h]=(de[np.abs(de).argmax()].round(),dk[np.abs(dk).argmax()].round())
    return n,m.hands['L']['kind'],sorted(m.kinds),o
if __name__=='__main__':
    with Pool(8) as p: R=p.map(f,sorted(db),chunksize=8)
    E=[(max(abs(r[3][h][0]) for h in 'LR'),r) for r in R]; K=[(max(abs(r[3][h][1]) for h in 'LR'),r) for r in R]
    print('elbow off >20:',sum(e>20 for e,_ in E),'>35:',sum(e>35 for e,_ in E),'knee >20:',sum(e>20 for e,_ in K))
    for e,r in sorted(E,key=lambda x:-x[0])[:int(sys.argv[2]) if len(sys.argv)>2 else 30]: print(int(e),r[0],r[1],r[2],{h:int(v[0]) for h,v in r[3].items()})
    print('KNEE'); [print(int(e),r[0],{h:int(v[1]) for h,v in r[3].items()}) for e,r in sorted(K,key=lambda x:-x[0])[:25]]
