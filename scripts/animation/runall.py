import os; os.environ['VECLIB_MAXIMUM_THREADS']='1'
import sys,pickle,time,collections,traceback
from multiprocessing import Pool
import solve
def w(n):
    try: return solve.go(n)
    except Exception: return n,{'crash':traceback.format_exc()[-300:]},None,0
if __name__=='__main__':
    names=sys.argv[2:] or sorted(solve.MO); t=time.time(); out={}
    if os.path.exists(sys.argv[1]) and sys.argv[2:]: out=pickle.load(open(sys.argv[1],'rb'))
    with Pool(8) as p:
        for n,r,S,dt in p.imap_unordered(w,names): out[n]=(r,S)
    pickle.dump(out,open(sys.argv[1],'wb')); bad={n:out[n][0] for n in names if out[n][0]}
    print(len(names),'motions',len(bad),'with faults',round(time.time()-t),'s'); C=collections.Counter(k.split()[0] for r in bad.values() for k in r); print(C)
    for n in sorted(bad): print(n,bad[n])
