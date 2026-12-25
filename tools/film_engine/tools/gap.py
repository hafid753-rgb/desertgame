"""finished pictures, film against game, part by part: gap.py side-by-side.jpg frame   (mean difference and typical gap, of 255)"""
import numpy as np, sys, cv2
np.set_printoptions(linewidth=250, precision=1, suppress=True)
from cmp import film
a=cv2.imread(sys.argv[1])[...,::-1].astype(np.float32); h=a.shape[0]//2; F,G=a[:h],a[h:]; d=film(int(sys.argv[2])); ix,z=d["ix.V"],d["z.V"]; c=d["dcol"]
P=dict(near_sand=(ix==4)&(z<8), mid_sand=(ix==4)&(z>=8)&(z<60), far_sand=(ix==4)&(z>=60)&(z<400), horizon=(ix==4)&(z>=400)&(z<1e6), robe=(ix==3)&(c[...,2]>c[...,0]*1.3), scarf=(ix==3)&(c[...,2]<c[...,0]), skin=(ix==1), hands=(ix==6), hair=(ix==2), sword=(ix==5), sky=ix<.5)
for k,m in P.items():
    if m.sum()>30: g=G[m]-F[m]; print("%-10s %7d px  film %s  game %s  gap %s  typical %.1f"%(k,m.sum(),F[m].mean(0),G[m].mean(0),g.mean(0),np.abs(g).mean()))
