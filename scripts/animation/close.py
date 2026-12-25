import sys,pickle,solve
from skin import *
import skin
db=pickle.load(open(sys.argv[1],'rb')); n=sys.argv[2]; t=float(sys.argv[3]); j=sys.argv[4]; half=float(sys.argv[5]); views=[(1.6,.3,.5),(.4,.3,1.6),(-1.5,.4,.9),(-1.6,.2,-.2)]; Z=430
m=solve.Move(n,solve.BODY); f=int(t*m.N); o=Image.new('RGB',(Z*4,Z))
for i,v in enumerate(views): o.paste(picture(m,db[n][1],f,v,Z,lambda F:(F[1][0,IX[j]],half)),(i*Z,0))
o.save(sys.argv[6])
