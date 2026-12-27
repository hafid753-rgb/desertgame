"""the shine along the top of his shoulder, film against game: rim.py raw frame"""
import numpy as np, sys
np.set_printoptions(linewidth=250, precision=1, suppress=True)
from cmp import raw, film
g=raw(sys.argv[1])[...,:3]*1e3; f=int(sys.argv[2]); d=film(f); c=lambda k:d[k][...,:3]
F=(c("dcol")*c("dlight")+c("glossd")+c("transd")+c("emit"))*1e3; ix=d["ix.V"]; z=d["z.V"]; sky=(z>1e4)|(d["env"][...,:3].sum(-1)>1e-4)&(ix<.5)
for n,i in (("robe",3),("hands",6),("hair",2),("head skin",1),("sword",5)):
    m=np.abs(ix-i)<.01
    if n=="robe": m&=c("dcol")[...,2]>c("dcol")[...,0]*1.2
    up=np.zeros_like(m); up[1:]=(ix[:-1]<.5)&m[1:]                 # his pixels with open sky just above
    ys,xs=np.nonzero(up); a=np.zeros(3); b=np.zeros(3); n_=0
    for y,x in zip(ys,xs):
        if y<4 or y>800 or (ix[y-3:y-1,x]>.5).any(): continue
        a+=F[y-3:y+2,x].sum(0); b+=g[y-3:y+2,x].sum(0); n_+=1
    if n_: print("%-10s %4d px"%(n,n_),"film",a/n_,"game",b/n_,"ratio",(b/a).round(2))
