# Run from repo root with Python, NumPy and SciPy. Original bind matrices are never resampled.
from pathlib import Path
from math import sin, cos, pi, exp, sqrt
from collections import defaultdict
import sys
import numpy as np
from scipy.spatial import cKDTree
from glbio import GLB

D=Path('game/art/third_party/vitruvian')
out=Path('game/art/survivor/North.glb')
g=GLB(D/'man_body.glb')
j=g.j
if len(sys.argv)>1:
    portrait=Path(sys.argv[1]).read_bytes()
else:
    prior=GLB(out)
    view=prior.j['bufferViews'][prior.j['images'][0]['bufferView']]
    start=view['byteOffset']
    portrait=prior.bin[start:start+view['byteLength']]
rng=np.random.default_rng(48)
def view(data):
    g.bin+=b'\0'*(-len(g.bin)%4)
    j['bufferViews'].append(dict(buffer=0,byteOffset=len(g.bin),byteLength=len(data)))
    g.bin+=data
    return len(j['bufferViews'])-1

def acc(v,k='VEC3',dtype='<f4'):
    a=np.asarray(v,dtype=dtype)
    d=dict(bufferView=view(a.tobytes()),type=k,componentType={'<f4':5126,'<u2':5123,'<u4':5125}[dtype],count=len(a))
    if k=='VEC3':
        d.update(min=a.min(0).tolist(),max=a.max(0).tolist())
    j['accessors'].append(d)
    return len(j['accessors'])-1

def rgb(s):
    return (np.array(list(bytes.fromhex(s)))/255)**2.2
def material(name,color,rough=.85,metal=0,tex=None):
    p=dict(baseColorFactor=[*rgb(color),1],roughnessFactor=rough,metallicFactor=metal)
    if tex is not None: p['baseColorTexture']={'index':tex}
    return dict(name=name,doubleSided=True,pbrMetallicRoughness=p)

# Shape the upper torso and limbs without shifting the hand or shoulder pivots.
sources={}
for m in j['meshes']:
    for p in m['primitives']:
        a=p['attributes']
        name=j['materials'][p['material']]['name']
        for k in list(a):
            if k not in ('POSITION','NORMAL','TEXCOORD_0','JOINTS_0','WEIGHTS_0'): del a[k]
        v=g.acc(a['POSITION'])
        x,y,z=v.T
        if name in ('VitBody','VitShirt'):
            chest=np.exp(-((y-1.335)/.155)**2)*np.clip((.235-abs(x))/.065,0,1)
            z+=(z+.06)*.16*chest
            x*=1+.105*chest
            bulge=np.clip((abs(x)-.19)/.075,0,1)*np.clip((.49-abs(x))/.09,0,1)
            z+=(z+.07)*.22*bulge
            if name=='VitBody':
                v+=g.acc(a['NORMAL'])*(.008*bulge)[:,None]
        if name=='VitPants':
            # Loose utility cut, gathered cuffs and creases at the knees.
            v+=g.acc(a['NORMAL'])*(.009+.003*np.sin(165*y+21*z+12*x)*np.exp(-((y-.51)/.135)**2))[:,None]
        g.put(a['POSITION'],v)
        sources[name]=(v,g.acc(a['JOINTS_0']),g.acc(a['WEIGHTS_0']))
        if name=='VitBody': continue
        base=rgb({'VitShirt':'465342','VitPants':'48453e','VitShoes':'986d46'}[name])
        weather=.91+.065*np.sin(50*x+49*y)*np.sin(58*z+31*y)+rng.normal(0,.027,len(v))
        dust=.085*np.exp(-((y-.18)/.18)**2)+.028*np.sin(31*y+19*x+4*np.sin(14*z))**8*np.sin(36*x-13*z)**2
        j['materials'][p['material']]['base_tint']=base
        a['COLOR_0']=acc(np.clip((base*weather[:,None]+rgb('987446')*dust[:,None])/base/1.35,0,1))
for i,n in enumerate(j['materials']):
    name=n['name']
    j['materials'][i]=material(name,'b87856' if name=='VitBody' else 'ffffff',.69 if name=='VitBody' else .88)
    if 'base_tint' in n:
        j['materials'][i]['pbrMetallicRoughness']['baseColorFactor']=[*(n['base_tint']*1.35),1]
g.compact()
j['images']=[dict(bufferView=view(portrait),mimeType='image/png',name='Portrait')]
j['textures']=[dict(source=0)]
joint={j['nodes'][k]['name'].split(':')[-1]:i for i,k in enumerate(j['skins'][0]['joints'])}
batches=defaultdict(lambda:[[],[],[],[],[]])
V=np.array
X,Y,Z=np.eye(3)
def mesh(key,points,faces,bone,col,uv=None):
    vs,fs,bs,cs,us=batches[key]
    fs.extend(np.array(faces)+len(vs))
    vs.extend(points)
    bs.extend([bone]*len(points))
    cs.extend([rgb(col)]*len(points) if isinstance(col,str) else col)
    if uv is not None: us.extend(uv)

def grid(key,bone,col,n,m,fn,flip=False):
    pts=[];fs=[];uv=[]
    for i in range(m+1):
        for k in range(n+1):
            p,t=fn(k/n,i/m)
            pts.append(p);uv.append(t)
            if i and k:
                d=i*(n+1)+k
                fs.extend([[d-n-2,d-n-1,d],[d-n-2,d,d-1]])
    mesh(key,pts,[a[::-1] for a in fs] if flip else fs,bone,col,uv if key=='Face' else None)

def unit(a):
    return a/max(np.linalg.norm(a),1e-9)

def rod(a,b,r,c,bone,key='Canvas',count=7,r2=None):
    a,b=V(a),V(b)
    t=unit(b-a)
    u=unit(np.cross(t,X if abs(t[0])<.8 else Y))
    w=np.cross(t,u)
    v=[p+(cos(i*2*pi/count)*u+sin(i*2*pi/count)*w)*rad for p,rad in [(a,r),(b,r if r2 is None else r2)] for i in range(count)]
    f=[]
    for i in range(count):
        k=(i+1)%count
        f.extend([[i,k,k+count],[i,k+count,i+count]])
        if i>1: f.extend([[0,i,i-1],[count,count+i-1,count+i]])
    mesh(key,v,f,bone,c)

def ell(p,r,c,bone,key='Canvas',n=16,m=10,shape=1):
    def fn(a,b):
        t=2*pi*a;h=pi*(b-.5)
        q=V([sin(t)*cos(h),sin(h),cos(t)*cos(h)])
        return V(p)+V(r)*np.sign(q)*np.abs(q)**shape,None
    grid(key,bone,c,n,m,fn)

def band(p,r,h,c,bone,key='Canvas',n=48):
    grid(key,bone,c,n,1,lambda a,b:(V(p)+[r[0]*sin(2*pi*a),h*(b-.5),r[1]*cos(2*pi*a)],None))

# Landmark-controlled head. Millimetres in profile, Y up. The temples wrap
# into separate ear and scalp geometry. UVs follow the portrait features.
profile=V([
 [1496,9,36,-10,1142],[1504,39,66,-28,1100],[1518,57,80,-42,1030],
 [1537,67,86,-56,945],[1550,70,81,-72,890],[1562,71,83,-82,835],
 [1572,73,81,-92,783],[1584,74,76,-104,728],[1595,76,72,-112,675],
 [1610,78,68,-120,615],[1635,79,63,-127,537],[1653,80,71,-130,455],
 [1670,80,70,-130,373],[1690,78,65,-125,276],[1709,74,59,-116,187],
 [1726,65,48,-103,117],[1742,48,32,-82,61],[1753,28,8,-61,32],[1758,1,-24,-25,25]])
def head(a,b):
    t=(a-.5)*2*pi
    y=1496+262*b
    w,f,back,row=[np.interp(y,profile[:,0],line) for line in profile.T[1:]]
    x=w*sin(t);s=cos(t)
    z=(f+back)/2+(f-back)/2*(abs(s)**(.67 if s>0 else 1))*(1 if s>=0 else -1)
    def spot(cx,cy,rx,ry):
        return exp(-((abs(x)-cx)/rx)**2-((y-cy)/ry)**2)
    if s>0:
        z+=23*spot(0,1595,14,14)+14*spot(0,1611,10,25)+12*spot(14,1591,8,7)
        z+=6*spot(41,1611,19,18)-5*spot(34,1637,20,13)+4*spot(34,1652,27,9)
        z+=3*spot(9,1557,17,4)+3*spot(10,1566,16,4)-1.4*spot(10,1562,17,1.7)
    # Wrap the texture around the scalp and beard without sampling the background.
    width=np.interp(y,[1496,1506,1520,1540,1580,1635,1695,1720,1740,1758],[16,127,218,280,318,331,298,259,158,15])
    u=630+width*sin(t)*(1+.12*s*s)
    if y<1.568e3 and s<.38:
        q=min(1,(.38-s)*4)
        u=u*(1-q)+q*(625+100*sin(t*3))
        row=row*(1-q)+q*(1050+32*sin(7*t))
    elif s<0:
        q=min(1,-s*4)
        if y>1660 or (y>1622 and s<-.3):
            row=(1-q)*row+q*(75+52*sin(13*b+3*t))
            u=(1-q)*u+q*(625+135*sin(t*2))
        else:
            u=630+sin(t)*(305-40*q)
            row=(1-q)*row+q*(470+80*sin(8*t))
    return V([x,y,z])/1000,(u/1254,row/1254)
grid('Face','Head','ffffff',144,155,head)
# Duplicate UVs on the hidden side of the jaw to avoid sampling the lips at the seam.
vs,fs,bs,cs,us=batches['Face']
for k,face in enumerate(fs):
    cols=V([us[ii] for ii in face])
    if np.ptp(cols,axis=0).max()>.055 or (vs[face[0]][1]<1.57 and vs[face[0]][2]<.016):
        base=len(vs)
        for ii in face:
            x,y,z=vs[ii]
            vs.append(vs[ii]);bs.append('Head');cs.append(cs[ii])
            us.append((.48+x,.84+z*.4) if y<1.573 else (.717+.32*x,.366+.3*z))
        fs[k]=V([base,base+1,base+2])
for side in [-1,1]:
    def ear(a,b):
        t=2*pi*a;l=(b-.5)*pi
        x=sin(t)*cos(l);y=sin(l)
        p=V([side*(.081+.014*x+.004*y),1.606+.032*y,-.022+.012*cos(t)*cos(l)+.004*x])
        return p,((627+side*(365+36*x))/1254,(657-y*132)/1254)
    grid('Face','Head','ffffff',28,28,ear,side<0)


# Short curls over a close fade. Lower hairline at the nape.
def scalp(a,b):
    t=(a-.5)*2*pi
    low=np.interp(cos(t),[-1,-.48,0,.32,.65,1],[1558,1608,1656,1688,1708,1709])
    y=low+(1758-low)*b
    p,_=head(a,(y-1496)/262)
    normal=unit((p-[0,1.657,-.026])*[1.3,1,.95])
    return p+normal*(.001+.007*b),normal
grid('Hair','Head','211914',92,25,lambda a,b:(scalp(a,b)[0],None))
for i in range(1300):
    a,b=rng.random(2)
    p,n=scalp(a,b)
    if p[1]<1.685: continue
    u=unit(np.cross(n,X));v=np.cross(n,u)
    angle=rng.uniform(0,6.28)
    r=rng.uniform(.0014,.0039)
    points=[];faces=[]
    for k in range(6):
        t=k*.84+angle
        h=cos(t)*u+sin(t)*v
        center=p+r*(h+sin(.62*k)*n)
        points.extend([center-.00076*h,center+.00076*h])
        d=2*k
        if k: faces.extend([[d-2,d-1,d],[d,d-1,d+1]])
    mesh('Hair',points,faces,'Head',rng.choice(['251c18','181413','100e0e','38291f']))
# Tufts break the beard silhouette along the jawline.
for i in range(1700):
    a=rng.uniform(.27,.73);b=rng.uniform(.015,.215)
    p,_=head(a,b)
    if p[1]>1.538 and abs(p[0])<.053: continue
    n=unit((p-[0,1.56,-.003])*[1,1.2,1])
    u=unit(np.cross(Y,n))*.00062
    end=p+n*rng.uniform(.001,.004)-Y*rng.uniform(.002,.007)
    mesh('Hair',[p-u,p+u,end],[[0,1,2]],'Head',rng.choice(['231918','150f0e','2d201b']))

ell([0,1.5,-.051],[.066,.096,.072],'bf805e','Neck','Skin',32,20,.8)
# Hawli. Draped cloth with asymmetric rolls, woven borders and a short tail.
ch='Spine2'
for k in range(8):
    def scarf(a,b):
        t=2*pi*a
        h=2*pi*b
        y=1.395+k*.014-.028*cos(t)+.021*sin(t*2+k*.39)+.006*sin(5*t+k*.6)
        w=.161-k*.012+.016*cos(h)+.006*sin(6*t+h)+.0018*sin(22*t+3*h)
        d=.164-k*.012+.017*cos(h)+.005*sin(9*t+h)+.002*cos(21*t+2*h)
        return V([w*sin(t),y+.024*sin(h)+.003*cos(11*t+2*h),-.048+d*cos(t)]),None
    grid('Linen',ch,['b29d81','cbb798','d8c4a7','decaad','eadabf','e2d0b6','ccb898','c7b59a'][k],92,12,scarf)
# Embroidered edge on the lowest visible fold.
for i in range(140):
    def border(t):
        return V([.172*sin(t),1.395-.028*cos(t)+.021*sin(2*t)+.006*sin(5*t)-.011,-.048+.182*cos(t)])
    rod(border(i*pi/70),border((i+.78)*pi/70),.0016,'6a5341',ch,count=4)
# Inner wrap closes the collar and protects the neck.
for i in range(3):
    def wrap(a,b):
        t=2*pi*a;h=2*pi*b
        return V([(.091+.008*cos(h))*sin(t),1.474+i*.015-.019*cos(t)+.011*sin(2*t+.5*i)+.015*sin(h),-.049+(.099+.012*cos(h))*cos(t)]),None
    grid('Linen',ch,['ac9277','d6c3a5','e2d1b3'][i],68,12,wrap)
def tail(a,b):
    return V([-.115+.13*a-.062*b,1.459-.285*b+.032*a-.02*sin(a*pi),-.181-.041*sin(b*pi)-.011*cos(15*a+3*b)-.041*b]),None
grid('Linen',ch,'dbc6a4',24,32,tail)
for v in [.88,.92,.97]:
    for k in range(28):
        a=tail(k/28,v)[0];b=tail((k+1)/28,v)[0]
        rod(a-Z*.002,b-Z*.002,.00125,'624331',ch,count=4)
for k in range(22):
    p=tail(k/22,1)[0]
    rod(p,p-Y*rng.uniform(.014,.031),.0016,'cbb798',ch,count=4)
# Strap follows the torso from hip to opposite shoulder, skinned to shirt.
def strap(a,b):
    x=-.151+.307*b+.039*(a-.5)
    y=1.038+.416*b-.034*(a-.5)
    z=np.interp(b,[0,.2,.45,.7,.88,1],[.006,.086,.114,.103,.06,.008])
    return V([x,y,z+.004*sin(a*pi)]),None
grid('Hide','VitShirt','653e27',5,44,strap)
for s in [.07,.93]:
    for i in range(53):
        rod(strap(s,i/53)[0]+Z*.001,strap(s,(i+.54)/53)[0]+Z*.001,.0008,'c5a478','VitShirt',count=4)
def clasp(p,u,v,bone):
    p=V(p)
    for s in [-1,1]:
        rod(p+s*u-v,p+s*u+v,.0026,'bc8b47',bone,'Brass')
        rod(p+s*v-u,p+s*v+u,.0026,'c5904a',bone,'Brass')
    rod(p,p+v,.0017,'bc8b47',bone,'Brass')
clasp(strap(.5,.58)[0]+Z*.007,V([.019,-.016,0]),V([.011,.014,0]),'VitShirt')
ell([-.012,1.18,-.223],[.151,.107,.059],'6e5338','Spine1','Canvas',28,16,.38)
ell([-.012,1.225,-.279],[.153,.066,.018],'91714b','Spine1','Canvas',28,16,.37)
for s in [-1,1]:
    x=-.012+s*.094
    ell([x,1.181,-.299],[.014,.083,.005],'4e2e1a','Spine1','Hide',12,12,.28)
    clasp([x,1.167,-.307],X*.016,Y*.011,'Spine1')
    rod([x,1.124,-.304],[x,1.124,-.308],.004,'be9751','Spine1','Brass')
for i in range(15):
    a=i/15;b=(i+1)/15
    rod([.163-.245*a,1.47-.22*a,-.125-.11*sqrt(a)],[.163-.245*b,1.47-.22*b,-.125-.11*sqrt(b)],.019,'4e301c',ch,'Hide')

# Continuous leather yoke wraps over the left shoulder, joining the two straps.
def yoke(a,b):
    t=b*pi
    return V([.154+(a-.5)*.042,1.449+.059*sin(t),-.063+.079*cos(t)]),None
grid('Hide',ch,'70482e',6,32,yoke)
for edge in [0,1]:
    for i in range(26):
        rod(yoke(edge,i/26)[0],yoke(edge,(i+1)/26)[0],.0023,'9d7049',ch,'Hide',5)
# Web belt, layered cargo pouches, boot uppers and lacing.
band([0,1.005,-.042],[.177,.139],.065,'655037','Hips')
for y in [.976,1.034]: band([0,y,-.042],[.179,.141],.005,'ad8957','Hips')
ell([0,1.005,.102],[.046,.033,.009],'463d30','Hips','Brass',20,10,.28)
clasp([0,1.005,.113],X*.032,Y*.019,'Hips')
for s,side in [(1,'Left'),(-1,'Right')]:
    for ii in range(2):
        x=s*(.105+ii*.056);z=.071-ii*.063
        ell([x,.985,z],[.051,.065,.032],'7c5e3b','Hips','Canvas',18,12,.34)
        ell([x,1.012,z+.029],[.05,.029,.009],'94754c','Hips','Canvas',16,10,.4)
        rod([x,1.003,z+.037],[x,1.003,z+.043],.006,'4b3e2a','Hips','Brass')
    if s<0:
        # Brass climbing clip attached to the belt.
        for k in range(24):
            def hook(t):
                return V([-.152+.019*cos(t)+.014*sin(t),.916+.036*sin(t),.096+.005*sin(t)])
            rod(hook(k*pi/12),hook((k+1)*pi/12),.0037,'bcb9a3' if k<18 else 'c58535','Hips','Brass')
        rod([-.14,.953,.1],[-.14,.974,.1],.008,'54432e','Hips')
    thigh=side+'UpLeg'
    ell([s*.18,.7,-.026],[.036,.099,.078],'544f43',thigh,'Canvas',20,16,.39)
    ell([s*.21,.751,-.026],[.012,.038,.078],'665f50',thigh,'Canvas',20,12,.35)
    for z in [-.067,.013]:
        rod([s*.221,.744,z],[s*.225,.744,z],.007,'342f25',thigh,'Brass')
    leg=side+'Leg';foot=side+'Foot'
    ell([s*.115,.504,.022],[.064,.076,.018],'4b463c','VitPants','Canvas',20,14,.56)
    x=s*.146
    ell([x,.116,-.057],[.062,.097,.079],'906944',foot,'Hide',24,14,.65)
    ell([s*.155,.041,.078],[.061,.042,.075],'87603c',foot,'Hide',24,12,.62)
    for k in range(10):
        ell([s*.152,-.015,-.077+.022*k],[.057,.004,.007],'2a241f',foot,'Hide',12,6,.46)
    band([x,.189,-.062],[.073,.09],.037,'64452f',leg)
    for k in range(6):
        y=.067+k*.019
        z=.026-.012*(k/6)**2
        for d in [-1,1]:
            rod([x+.026*d,y,z],[x-.026*d,y+.018,z-.002],.0027,'c1a278',foot)
            rod([x+.026*d,y,z-.008],[x+.026*d,y,z+.002],.0045,'43372b',foot,'Brass')
    ell([s*.152,.007,.024],[.068,.024,.128],'403327',foot,'Hide',28,14,.57)

# Wristwatch on the character's left, black ring and embroidered flag.
w=V([.467,1.084,-.04])
axis=unit(X-Y+.2*Z)
up=unit(X+Y)
front=unit(np.cross(axis,up))
for k in range(22):
    t=2*pi*k/22
    p=w+.039*(up*cos(t)+front*sin(t))
    rod(p-axis*.012,p+axis*.012,.006,'c08c3d','LeftForeArm','Brass')
for l,r,c in [(.044,.025,'ecb551'),(.049,.021,'242621'),(.052,.017,'e9d3a0')]:
    rod(w+front*(l-.006),w+front*l,r,c,'LeftForeArm','Brass',28)
for direction in [up,axis*.75+up*.33]:
    rod(w+front*.053,w+front*.053+direction*.014,.0013,'302719','LeftForeArm','Brass')
pos=np.linalg.inv(g.acc(j['skins'][0]['inverseBindMatrices']).reshape(-1,4,4))[:,3,:3]
r1,r2=pos[[joint['LeftHandRing1'],joint['LeftHandRing2']]]
rod(.8*r1+.2*r2,.6*r1+.4*r2,.011,'201d19','LeftHandRing1','Hide',18)

u=unit(X*.85+Y*.52);v=unit(Y*.85-X*.52)
patch=V([.253,1.345,.003])
def mark(x,y,d=0):
    return patch+u*x+v*y+Z*(d-4.4*x*x)
for lo,hi,c in [(-.034,.034,'342e21'),(-.031,.031,'9f3026'),(-.022,.022,'19613e')]:
    pts=[];ff=[]
    for k in range(17):
        for y in [lo,hi]:pts.append(mark((k-8)*.0058,y,.034-hi))
        i=2*k
        if i: ff.extend([[i-2,i,i+1],[i-2,i+1,i-1]])
    mesh('Canvas',pts,ff,'LeftArm',c)
for k in range(20):
    def cres(t,r):
        return mark(.021*cos(t),-.002-r*sin(t),.013)
    a=k*pi/20;b=(k+1)*pi/20
    mesh('Canvas',[cres(a,.016),cres(b,.016),cres(b,.009),cres(a,.009)],[[0,1,2],[0,2,3]],'LeftArm','f3c44a')
for k in range(5):
    mesh('Canvas',[mark(.009*sin(t),.007+.009*cos(t),.0135) for t in (k*2*pi/5,(k+2)*2*pi/5,(k+3)*2*pi/5)],[[0,1,2]],'LeftArm','f6cd59')


# Emit a single skin. Flexible pieces inherit weights from the closest garment.
for key,(vs,fs,bs,cs,us) in batches.items():
    v=np.array(vs);f=np.array(fs)
    a,b,c=v[f].transpose(1,0,2)
    norms=np.cross(b-a,c-a)
    f=f[np.linalg.norm(norms,axis=1)>1e-12]
    a,b,c=v[f].transpose(1,0,2)
    norms=np.cross(b-a,c-a)
    n=np.zeros_like(v)
    for k in range(3):np.add.at(n,f[:,k],norms)
    length=np.linalg.norm(n,axis=1)
    n[length<1e-10]=[0,1,0]
    n/=np.linalg.norm(n,axis=1)[:,None]
    if key in ['Linen','Canvas','Hide']:
        cs=np.clip(V(cs)*(1+.06*np.cos(v[:,0]*277+v[:,1]*59)+rng.normal(0,.036,len(v)))[:,None],0,1)
    ids=np.zeros((len(v),4),int);ws=np.zeros_like(ids,float)
    bs=np.array(bs)
    for bone in np.unique(bs):
        mask=bs==bone
        if bone in joint:
            ids[mask,0]=joint[bone];ws[mask,0]=1
        else:
            ref,idx,weight=sources[bone]
            ix=cKDTree(ref).query(v[mask])[1]
            ids[mask]=idx[ix];ws[mask]=weight[ix]
    if key in ['Linen','Canvas','Hide','Skin','Brass']:
        cs=np.clip(V(cs)**.78,0,1)
    attrs=dict(POSITION=acc(v),NORMAL=acc(n),COLOR_0=acc(cs),JOINTS_0=acc(ids,'VEC4','<u2'),WEIGHTS_0=acc(ws,'VEC4'))
    if us:attrs['TEXCOORD_0']=acc(us,'VEC2')
    j['materials'].append(material(key,'ffffff',{'Face':.82,'Brass':.36,'Hide':.65}.get(key,.9),.68 if key=='Brass' else 0,0 if key=='Face' else None))
    j['meshes'][0]['primitives'].append(dict(attributes=attrs,material=len(j['materials'])-1,indices=acc(f.ravel(),'SCALAR','<u4')))
g.save(out)
print('Built',out,'bytes',out.stat().st_size)
