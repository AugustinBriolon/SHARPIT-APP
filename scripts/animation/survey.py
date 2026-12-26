"""Every movement on numbered sheets, as the app draws it: python3 survey.py man.pkl out/ [names…]"""
import os; os.environ.setdefault('VECLIB_MAXIMUM_THREADS','1')
import sys,pickle; from multiprocessing import Pool
from look import *
Z=int(os.environ.get('Z',250)); WHO_=os.environ.get('WHO','SteelMan'); db=None
def init(p): global db; db=pickle.load(open(p,'rb'))
def cell(n):
    m=solve.Move(n,solve.BODIES[WHO_]); cf=shares(WHO_,n,m.N); V=VIEWS; im=Image.new('RGB',(Z*len(V),Z+13),'white'); d=ImageDraw.Draw(im); d.text((3,1),n+'  '+' '.join(f'{k}:{v}' for k,v in (db[n][0] or {}).items())[:110],fill='black'); st_=MO_[n].get('still',.5)
    for c,(ph,vw) in enumerate(V):
        ph=st_ if ph is None else ph; im.paste(draw(m,db[n][1],int(ph*m.N)%m.N,cf,vw,Z),(c*Z,13))
    return im
MO_=solve.MO; FEW=bool(os.environ.get('FEW')); COL=int(os.environ.get('COL',2))
VIEWS=((0.,(1.,.55,1.5)),(None,(1.,.55,1.5)),(None,(1.5,.3,-.5)),(None,(-1.2,.5,1.))) if not FEW else ((0.,(1.,.5,1.5)),(None,(1.,.5,1.5)),(None,(-1.2,.5,1.)))
if __name__=='__main__':
    names=sys.argv[3:] or sorted(MO_); per=COL*(6 if not FEW else 7); n_=len(VIEWS)
    with Pool(9,init,(sys.argv[1],)) as p: C=p.map(cell,names,chunksize=2)
    for k in range(0,len(C),per):
        g=C[k:k+per]; sh=Image.new('RGB',((Z*n_+6)*COL,(Z+13)*((len(g)+COL-1)//COL)),'white')
        for i,c in enumerate(g): sh.paste(c,((i%COL)*(Z*n_+6),(i//COL)*(Z+13)))
        sh.save(f'{sys.argv[2]}{k//per:02d}.png')
    print(len(names),'movements',(len(C)-1)//per+1,'sheets')
