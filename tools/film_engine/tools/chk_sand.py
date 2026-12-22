import sys, numpy as np
sys.argv=["x","daraa"]; T=__import__("os").environ["FILM_WORK"] + "/gm/"
sys.path.insert(0,T+"tools"); sys.path.insert(0,T+"../tz/src")
exec(open(T+"tools/fit_brdf.py").read().split("if __name__")[0]); from cmp import raw, film, fit as rz
import cams, json
o=film(440,lamp="moon"); a=raw(T+"out/n5"); H,W=a.shape[:2]; N=a[...,:3]*2-1; ix=np.rint(o["ix.V"]); z=o["z.V"]; c=cams.back(440/24.); f=c["lens"]/36*W; jj,ii=np.meshgrid(np.arange(W)+.5,np.arange(H)+.5); r=np.stack([(jj-W/2)/f,-(ii-H/2)/f,-np.ones_like(jj)],-1); d=r@c["R"].T; P=c["c"]+d*z[...,None]; V=-d/np.linalg.norm(d,axis=-1,keepdims=True); dist=np.linalg.norm(P-c["c"],axis=-1)
import light; M=light.MOON; E=np.array(light.MOONC)*.72; D_=(o["dcol"][...,:3]*o["dlight"][...,:3])/E
q=np.load(T+"data/gonio_sand.npz"); R=q["R"]; VE,LE,PH,DD=q["VE"],q["LE"],q["PH"],q["D"]; print("VE",VE,"LE",LE,"PH",PH,"D",DD)
from scipy.interpolate import RegularGridInterpolator as RG
near=lambda x:1/(1+(x/2.4)**2); g=RG((near(DD)[::-1],VE,LE,PH),R[::-1,:,:,:,0,:],bounds_error=False,fill_value=None)
br=json.load(open(T+"proj/game/film/data/brdf.json")); tab=np.array(br["sand"]); ns=np.array(br["sand_near"]); tb=RG((ns[::-1],np.array(br["cos"])),tab[::-1],bounds_error=False,fill_value=None)
rng=np.random.default_rng(0)
for lo,hi in ((1,3),(3,10),(60,400)):
    m=(ix==4)&(z>lo)&(z<hi)&np.isfinite(N).all(-1); y,x=np.where(m); s=rng.choice(len(y),min(len(y),3000),False); y,x=y[s],x[s]; n=N[y,x]/np.linalg.norm(N[y,x],axis=1,keepdims=True); v=V[y,x]; nv=(n*v).sum(1); nl=n@M; tv=v-n*nv[:,None]; tl=M-n*nl[:,None]; tv/=np.linalg.norm(tv,axis=1,keepdims=True); tl/=np.linalg.norm(tl,axis=1,keepdims=True); ph=np.degrees(np.arccos(np.clip((tv*tl).sum(1),-1,1))); ve=np.degrees(np.arcsin(np.clip(nv,-1,1))); le=np.degrees(np.arcsin(np.clip(nl,-1,1))); lit=(nl>.05)&(nv>.03)&(D_[y,x,1]>.3*np.median(D_[y,x,1]))
    k=np.array([1,2.5,5,9,16,30,60,150,400,1500]); fall=np.interp(np.log(np.maximum(np.hypot(P[y,x,0],P[y,x,1]),.5)),np.log(k),[1,1,.84,.66,.5,.37,.27,.165,.095,.055]); far=1-np.exp(-np.maximum(dist[y,x]-25,0)/720)
    G=g(np.stack([near(dist[y,x]),np.clip(ve,VE[0],VE[-1]),np.clip(le,LE[0],LE[-1]),ph],1)); tt=tb(np.stack([near(dist[y,x]),np.clip(nv,.07,.99)],1)); alb=np.array([.415,.2525,.1387])
    F=np.array([[ON(np.array([0,0,1.]),np.array([np.sqrt(1-nv[i]**2),0,nv[i]]),np.array([np.sqrt(max(1-nl[i]**2,0))*np.cos(np.radians(ph[i])),np.sqrt(max(1-nl[i]**2,0))*np.sin(np.radians(ph[i])),nl[i]]),.85,alb[ch])*alb[ch]*tt[i,0] for ch in range(3)] for i in range(0,len(s),10)]) if False else None
    A=D_[y,x][lit]; B=(G*fall[:,None]*(1-far)[:,None])[lit]; print("z %g-%g: ve %.0f le %.0f ph %.0f  film %s gonio %s ratio gonio/film %s, shadow/lit px %.2f"%(lo,hi,np.median(ve),np.median(le),np.median(ph),np.median(A,0).round(4),np.median(B,0).round(4),(np.median(B,0)/np.median(A,0)).round(3),lit.mean()))
