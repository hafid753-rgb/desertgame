import sys, numpy as np; from scipy.optimize import least_squares
D=__import__("os").environ["FILM_WORK"] + "/gm/data/"
def dirs(ve,le,ph): r=np.radians; v=np.array([np.cos(r(ve)),0,np.sin(r(ve))]); l=np.array([np.cos(r(le))*np.cos(r(ph)),np.cos(r(le))*np.sin(r(ph)),np.sin(r(le))]); return v,l
def G(c): 
    s=np.sqrt(max(1-c*c,0)); return (np.pi/2-2/3)-c if c<1e-6 else s*(np.arccos(c)-2/3-s*c)+2/3*(s/c)*(1-s**3)
def ON(v,l,sig,alb):
    a=1/(np.pi+sig*(np.pi/2-2/3)); b=sig*a; nl=max(l[2],0); nv=max(v[2],1e-3); t=l@v-nl*nv
    if t>0: t/=max(nl,nv)
    ea=a*np.pi+((2*np.pi-5.6)/3)*b; ems=alb*(ea/(1-ea))/(1-alb*(1-ea))/np.pi; ev=a*np.pi+b*G(nv); el=a*np.pi+b*G(nl); return nl*(a+b*t+ems*(1-ev)*(1-el))
def LTC(v,l,a,b):
    w=np.array([a*l[0]+b*l[2],a*l[1],l[2]]); n=np.linalg.norm(w); return max(w[2],0)/n/np.pi*a*a/n**3 if l[2]>0 else 0.
if __name__=="__main__":
    n=sys.argv[1]; q=np.load(D+"gonio_%s.npz"%n); R=q["R"]; VE,LE,PH=q["VE"],q["LE"],q["PH"]; i=int(sys.argv[2]) if len(sys.argv)>2 else 0; sig=float(sys.argv[3]) if len(sys.argv)>3 else .6; up=LE>0; print(n,"distance",q["D"][i])
    for j,ve in enumerate(VE):
        Y=R[i,j][up][:,:,0]; dc=R[i,j][up][:,:,1].mean((0,1)); L=[[dirs(ve,le,ph) for ph in PH] for le in LE[up]]
        def f(x):
            kb=x[:3]; S=x[3]; a,b=np.exp(x[4]),x[5]; m=np.array([[[kb[c]*ON(*L[p][k],sig,.2)+S*LTC(*L[p][k],a,b) for c in range(3)] for k in range(len(PH))] for p in range(len(L))]); s=np.sin(np.radians(LE[up]))[:,None,None]; return ((m-Y)/(Y.mean(1,keepdims=True)*.5+.5*Y+1e-4)).ravel()
        r=least_squares(f,[dc[0],dc[1],dc[2],.05,np.log(.6),-.5 if ve<60 else 0.],bounds=([0,0,0,0,-5,-5],[2,2,2,3,3,5]))
        print("VE %2d base %s S %.4f a %.3f b %.3f  err rms %.3f max %.3f"%(ve,r.x[:3].round(4),r.x[3],np.exp(r.x[4]),r.x[5],np.sqrt((r.fun**2).mean()),abs(r.fun).max()))
