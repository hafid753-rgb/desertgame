"""The zombies' bodies: Reom's controls (CC-BY), wasted flesh, slack faces, on
AGLS's proportions. python3 shape.py <scavenger pipeline dir> [who ...] [look]
-> <dir>/work/z_<name>.npy  {V, B, A, J0, S (sleeping expression removed)}"""
import os, sys
MAN = os.path.abspath(sys.argv[1]); sys.path.insert(0, MAN); os.chdir(MAN)
from lib import *
import fit as FIT
L3 = lambda *a: np.array(a, float)
MEN = {
    # a hotel worker: young, starved, his jaw hanging to one side
    'worker': dict(W={'Race_MiddleEastern': .55, 'Race_Blackman': .55, 'Race_SouthAsian_Tamil': .4, 'Body_Age': 1.05, 'Body_ReomMuscle': -.10, 'Body_ReomFat': -.26, 'Cheeks_BoneDefiniton': 1.7, 'Cheeks_Zygomatic_Bone': 1.9, 'Eyes_EyeBagSize': .75, 'Eyes_EyeBagsProm': .5,
                      'Face_FrontalBone_BrowRidge': 1.0, 'Face_Various_Orbital': .5, 'Jaw_Mandible': .4, 'Mouth_Lips_Height': -.45, 'Neck_Girth': -.35, 'Shoulders_ShoulderWidth': .35, 'Torso_RibsWidth': .15, 'Arms_ForearmGirth': -.25, 'Arms_BicepSize': -.3, 'Legs_QuadsSize': -.15, 'Legs_CalvesSize': -.05, 'Nose_NasalBone': .6, 'Head_TemporalLines': .6},
                   E={'jawOpen': .52, 'jawLeft': .55, 'mouthUpperUpLeft': .75, 'mouthUpperUpRight': .35, 'noseSneerLeft': .7, 'noseSneerRight': .3, 'browDownLeft': .6, 'browDownRight': .35, 'mouthStretchLeft': .4, 'mouthLowerDownRight': .5, 'eyeBlinkLeft': .10, 'eyeBlinkRight': .30, 'cheekSquintLeft': .4}, hollow=1.0, seed=4),
    # a checkpoint guard: heavier, bearded, mouth half shut over his teeth
    'guard': dict(W={'Race_Blackman': 1.0, 'Race_MiddleEastern': .25, 'Body_Age': 1.5, 'Body_ReomMuscle': .35, 'Body_ReomFat': .20, 'Cheeks_BoneDefiniton': 1.0, 'Cheeks_Zygomatic_Bone': 1.2, 'Eyes_EyeBagSize': 1.0, 'Eyes_EyeBagsProm': .7, 'Face_FrontalBone_BrowRidge': 1.9, 'Jaw_Mandible': 1.7, 'Jaw_Mandible_GonialAngle': .8, 'Chin_AnteriorMandibleWidth': .7,
                     'Neck_Girth': .35, 'Shoulders_ShoulderWidth': .9, 'Shoulders_TrapeziusSize': .35, 'Torso_RibsWidth': .35, 'Arms_ForearmGirth': .25, 'Legs_QuadsSize': .1, 'Nose_NoseHeight': .2, 'Head_OccipitalBone': .4},
                  E={'jawOpen': .26, 'jawRight': .35, 'mouthLowerDownLeft': .9, 'mouthLowerDownRight': .7, 'mouthUpperUpRight': .7, 'mouthUpperUpLeft': .2, 'noseSneerRight': .8, 'browDownLeft': .8, 'browDownRight': .9, 'mouthFunnel': .15, 'eyeBlinkLeft': .34, 'eyeBlinkRight': .08, 'mouthStretchRight': .5}, hollow=.75, seed=9),
    # an old man who had gone to pray: dried up in his white robe
    'elder': dict(W={'Race_MiddleEastern': 1.0, 'Race_SouthAsian_Punjabi': .3, 'Body_Age': 2.1, 'Body_ReomMuscle': -.18, 'Body_ReomFat': -.28, 'Cheeks_BoneDefiniton': 1.6, 'Cheeks_Zygomatic_Bone': 2.0, 'Eyes_EyeBagSize': 1.1, 'Eyes_EyeBagsProm': .8, 'Face_FrontalBone_BrowRidge': 1.3, 'Jaw_Mandible': .7, 'Nose_NasalBone': 1.6, 'Nose_NoseHeight': .3, 'Neck_Girth': -.4, 'Shoulders_ShoulderWidth': .15, 'Arms_ForearmGirth': -.3, 'Arms_BicepSize': -.35, 'Legs_QuadsSize': -.2, 'Legs_CalvesSize': -.15, 'Head_TemporalLines': .8},
                  E={'jawOpen': .62, 'jawRight': .25, 'mouthLowerDownLeft': .6, 'mouthLowerDownRight': .4, 'mouthStretchRight': .5, 'browInnerUp': .5, 'noseSneerRight': .4, 'eyeBlinkLeft': .22, 'eyeBlinkRight': .12, 'mouthUpperUpRight': .45}, hollow=1.15, seed=14),
    # a stallholder from the market: a big man, one cheek gone
    'merchant': dict(W={'Race_MiddleEastern': .8, 'Race_Blackman': .4, 'Body_Age': 1.35, 'Body_ReomMuscle': .1, 'Body_ReomFat': .55, 'Cheeks_Zygomatic_Bone': 1.0, 'Eyes_EyeBagSize': 1.0, 'Eyes_EyeBagsProm': .6, 'Face_FrontalBone_BrowRidge': 1.2, 'Jaw_Mandible': 1.4, 'Jaw_Mandible_GonialAngle': .5, 'Neck_Girth': .45, 'Shoulders_ShoulderWidth': .6, 'Torso_RibsWidth': .4, 'Nose_NasalBone': .9},
                     E={'jawOpen': .34, 'jawLeft': .45, 'mouthUpperUpLeft': .9, 'mouthUpperUpRight': .5, 'mouthLowerDownLeft': .8, 'noseSneerLeft': .8, 'browDownLeft': .7, 'browDownRight': .6, 'eyeBlinkRight': .38, 'mouthStretchLeft': .6}, hollow=.65, seed=19),
    # a herdsman in from the bush: young, all sinew
    'herder': dict(W={'Race_Blackman': 1.1, 'Race_MiddleEastern': .1, 'Body_Age': .7, 'Body_ReomMuscle': .12, 'Body_ReomFat': -.25, 'Cheeks_BoneDefiniton': 1.8, 'Cheeks_Zygomatic_Bone': 2.1, 'Eyes_EyeBagSize': .6, 'Face_FrontalBone_BrowRidge': 1.4, 'Jaw_Mandible': 1.2, 'Jaw_Mandible_GonialAngle': .5, 'Neck_Girth': -.2, 'Shoulders_ShoulderWidth': .55, 'Arms_ForearmGirth': -.05, 'Head_TemporalLines': .6},
                   E={'jawOpen': .70, 'mouthUpperUpLeft': .6, 'mouthUpperUpRight': .7, 'noseSneerLeft': .6, 'noseSneerRight': .7, 'browDownLeft': .9, 'browDownRight': .8, 'mouthStretchLeft': .6, 'mouthStretchRight': .5, 'cheekSquintLeft': .5, 'cheekSquintRight': .5}, hollow=1.0, seed=24)}


def man(d):
    """-> his face at rest (its joints rule the fit), and what the expression adds."""
    V = shape(d['W']); J = joints(V); e, ch = J['eye.L_head'], J['chin_head']; h = d['hollow']
    # the flesh gone: cheeks, temples, round the eyes, the sides of the neck
    brush(V, L3(.040, e[1] + .012, e[2] - .058), (.027, .036, .030), (-.80, .58, 0), .0085 * h)
    brush(V, L3(.062, e[1] + .040, e[2] + .012), (.022, .034, .030), (-1, 0, 0), .0050 * h)
    brush(V, L3(e[0] + .002, e[1] - .012, e[2] - .017), (.021, .020, .011), (0, 1, .10), .0042 * h)
    brush(V, L3(e[0] + .004, e[1] - .010, e[2] + .017), (.022, .020, .009), (0, 1, 0), .0030 * h)
    brush(V, L3(.030, e[1] + .035, e[2] - .150), (.020, .036, .050), (-.9, .2, 0), .0060 * h)
    brush(V, L3(.058, e[1] + .010, e[2] - .030), (.022, .030, .010), (.7, -.7, .15), .0026 * h)          # the cheekbone stands out over it
    # collar bones and breast bone: the hollows above and beside them
    brush(V, L3(.060, J['neck_head'][1] - .055 if 'neck_head' in J else 0, 1.475), (.050, .040, .016), (0, .7, -.6), .0070 * h)
    r = np.random.default_rng(d['seed']); f = np.clip((V[:, 2] - (ch[2] - .02)) / .05, 0, 1); q = V - e * [0, 1, 1]
    for k in range(6):
        a = r.normal(size=3); a /= np.linalg.norm(a); ph = r.uniform(0, 6.28); n = r.normal(size=3); n /= np.linalg.norm(n); V += (np.sin(q @ a * 6.283 / r.uniform(.07, .15) + ph) * f)[:, None] * n * .0011
    X = np.zeros_like(V)
    for k, w in d['E'].items():
        z = np.load(REOM + 'morphs/L3/%s.npz' % k); X[z['idx']] += z['delta'] * w
    return V, X


if __name__ == '__main__':
    R = reom(); np.save('work/reom.npy', R, allow_pickle=True) if not os.path.exists('work/reom.npy') else 0; got = {}; want = [a for a in sys.argv[2:] if a in MEN] or list(MEN)
    for n, d in [(k, MEN[k]) for k in want]:
        V0, X = man(d); a = FIT.fit(V0.copy()); b = FIT.HEAD; hd = np.clip((V0[:, 2] - 1.42) / .06, 0, 1)[:, None]; a['X'] = X * b * hd; a['V0'] = V0; np.save('work/z_%s.npy' % n, a, allow_pickle=True); np.save('work/p_z_%s.npy' % n, dict(V=a['V'] + a['X']), allow_pickle=True);          # (the second for tools/people/haouli.py)
        got[n] = a; print(n, 'height', (a['V'][:, 2].max()).round(3), 'sole', a['V'][:, 2].min().round(3))
    if 'look' in sys.argv:
        clear(); fs = []
        for i, (n, a) in enumerate(got.items()):
            o = mesh(n, a['V'] + a['X'], R['F'], R['mi'], R['uv'], skin_mats('4K', (.80, .95)[i % 2], .0016, (.62, .70, .60)) if i == 0 else [bpy.data.materials[m] for m in MATS]); s = o.modifiers.new('s', 'SUBSURF'); s.render_levels = 1; o.location.x = i * 3
        studio(1.3, .16); floor((.12, .11, .10))
        for i, n in enumerate(got):
            for j, (az, t, dist, res) in enumerate(((25, (i * 3, 0, .95), 4.6, (420, 780)), (25, (i * 3, -.02, 1.66), .95, (560, 780)), (-70, (i * 3, -.02, 1.66), .95, (560, 780)))): fs.append(shot('/tmp/zs_%d_%d.jpg' % (i, j), az, t, dist, 85, res, 24))
        from PIL import Image
        im = [Image.open(f) for f in fs]; S = Image.new('RGB', (sum(q.size[0] for q in im[:3]), 780 * len(got))); 
        for k, q in enumerate(im): S.paste(q, (sum(p.size[0] for p in im[k // 3 * 3:k]), k // 3 * 780))
        S.save('/tmp/zshape.jpg', quality=90)
