import os; os.environ['VECLIB_MAXIMUM_THREADS']='1'
import pickle,sys,solve
from multiprocessing import Pool
from skin import *
db=pickle.load(open(sys.argv[1],'rb')); Z=int(os.environ.get('Z',150)); views=[(.8,.45,1.6),(-1.2,.5,1.0)]; ts=[0,.25,.5]
def cell(n):
    m=solve.Move(n,solve.BODY); im=Image.new('RGB',(Z*6,Z+13),'white'); d=ImageDraw.Draw(im); d.text((3,1),f'{n} {db[n][0] or ""}'[:Z*6//6],fill='black')
    for a,vw in enumerate(views):
        for c,t in enumerate(ts): im.paste(picture(m,db[n][1],int(t*m.N),vw,Z),((a*3+c)*Z,13))
    return im
if __name__=='__main__':
    names=sys.argv[3:]
    if names==['bases']: names=[n for n in sorted(solve.MO) if solve.base(n)==n]
    print(len(names))
    with Pool(8) as p: C=p.map(cell,names)
    per=2*int(os.environ.get('ROWS',9))
    for k in range(0,len(C),per):
        g=C[k:k+per]; sh=Image.new('RGB',(Z*12+8,(Z+13)*((len(g)+1)//2)),'white')
        for i,c in enumerate(g): sh.paste(c,((i%2)*(Z*6+8),(i//2)*(Z+13)))
        sh.save(f'{sys.argv[2]}{k//per}.png')
