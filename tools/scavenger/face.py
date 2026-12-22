"""The new man's shape: Reom's controls, then sculpting he has no controls for."""
from lib import *
W = {'Race_MiddleEastern': .85, 'Race_SouthAsian_Punjabi': .35, 'Race_Blackman': .22, 'Body_Age': .9, 'Body_ReomMuscle': .55, 'Body_ReomFat': .06,
     'Jaw_Mandible': 1.8, 'Jaw_Mandible_GonialAngle': .75, 'Chin_AnteriorMandibleWidth': .7, 'Chin_Mentalis_Portrusion': .35, 'Nose_NoseHeight': .12, 'Nose_NasalBone': 1.5,
     'Cheeks_Zygomatic_Bone': 2.2, 'Cheeks_BoneDefiniton': .7, 'Face_FrontalBone_BrowRidge': 1.7, 'Eyes_EyeBagSize': .12, 'Face_Various_Orbital': .3, 'Mouth_Lips_Height': -.30, 'Mouth_Lips_Length': .25,
     'Shoulders_ShoulderWidth': .75, 'Shoulders_TrapeziusSize': .22, 'Arms_ForearmGirth': .35, 'Arms_BicepSize': .25, 'Neck_Girth': .10, 'Hands_HandGirth': .15, 'Torso_RibsWidth': .25, 'Legs_CalvesSize': .2, 'Legs_QuadsSize': .2}


def neighbours():
    R = reom(); nb = [set() for _ in range(len(R['V']))]
    for f in R['F']:
        for i in range(len(f)): nb[f[i]] |= {f[i - 1], f[(i + 1) % len(f)]}
    R_ = dict(nb=[list(x) or [i] for i, x in enumerate(nb)]); np.save('work/nb.npy', R_, allow_pickle=True); return R_


def man():
    V = shape(W); J = joints(V); e, ch = J['eye.L_head'], J['chin_head']; L = lambda x, y, z: np.array([x, y, z])
    # hollow cheeks under the cheekbone, fuller jaw muscle behind
    brush(V, L(.043, e[1] + .012, e[2] - .062), (.026, .034, .030), (-.75, .62, 0), .0050)
    brush(V, L(.056, e[1] + .045, e[2] - .078), (.022, .030, .032), (1, -.1, 0), .0022)
    # brow heavier and lower on the outside, bridge with a small hump
    brush(V, L(.030, e[1] - .012, e[2] + .021), (.026, .020, .010), (0, -.85, -.55), .0026)
    brush(V, L(0, e[1] - .030, e[2] - .012), (.010, .020, .012), (0, -1, .1), .0020, False)
    # fold from nose to mouth, corners of the mouth down a little
    brush(V, L(.029, e[1] - .008, e[2] - .058), (.009, .016, .018), (-.35, .9, 0), .0020)
    brush(V, L(.037, e[1] - .004, e[2] - .050), (.012, .016, .016), (.4, -.9, -.2), .0016)
    # the shelf between lid and cheek, eased out
    R_ = np.load('work/nb.npy', allow_pickle=True).item() if os.path.exists('work/nb.npy') else neighbours()
    w = np.zeros(len(V)); lids = np.array([J[k] for k in J if k.startswith('lid.')])
    for sx in (1, -1):
        q = (V - (e * [sx, 1, 1] + L(sx * .004, -.004, -.021))) / np.array([.026, .030, .013]); w = np.maximum(w, np.clip(1 - (q ** 2).sum(1), 0, 1))
    dl = np.sqrt(((V[:, None] - lids[None]) ** 2).sum(-1)).min(1); w = np.sqrt(w) * np.clip((dl - .0045) / .005, 0, 1)
    for _ in range(10): V = V + (np.array([V[x].mean(0) for x in R_['nb']]) - V) * (w * .55)[:, None]
    # no face is a mirror
    r = np.random.default_rng(4); f = np.clip((V[:, 2] - (ch[2] - .02)) / .05, 0, 1); q = V - e * [0, 1, 1]
    for k in range(5):
        a = r.normal(size=3); a /= np.linalg.norm(a); ph = r.uniform(0, 6.28); d = r.normal(size=3); d /= np.linalg.norm(d); V += (np.sin(q @ a * 6.283 / r.uniform(.09, .16) + ph) * f)[:, None] * d * .00055
    return V
