"""The body under North's clothes: MakeHuman's base mesh (CC0, from mpfb2),
shaped and carried onto AGLS's joints. Only a form to cut and drape cloth on,
and the skin of his forearms.
  body.load(mpfb_data, rig_bones) -> dict(V, faces, group, W)  Blender metres"""
import gzip, json, os
import numpy as np

SHAPE = {   # target -> weight: strong and solid, about 90 kg at 1.85 m
    'macrodetails/caucasian-male-young': 0.45, 'macrodetails/african-male-young': 0.55,
    'macrodetails/universal-male-young-averagemuscle-averageweight': 0.20,
    'macrodetails/universal-male-young-maxmuscle-averageweight': 0.65,
    'macrodetails/universal-male-young-maxmuscle-maxweight': 0.15,
    'torso/torso-vshape-incr': 0.15,
}
# AGLS's limbs are longer than this mesh's at the same hip height, so its girths
# alone left him thin (a slender man, the owner said): thicker round each bone
GIRTH = {'pelvis': 1.06, 'spine': 1.07, 'neck': 1.12, 'clavicle': 1.04, 'upperarm': 1.14, 'lowerarm': 1.22, 'thigh': 1.05, 'calf': 1.08}


def read_obj(path):
    V, F, g, G = [], [], None, []
    for l in open(path):
        if l.startswith('v '):
            V.append([float(x) for x in l.split()[1:4]])
        elif l.startswith('g '):
            g = l.split()[1]
        elif l.startswith('f '):
            F.append([int(t.split('/')[0]) - 1 for t in l.split()[1:]]); G.append(g)
    return np.array(V), F, G


def frame(h, t, side):
    y = (t - h) / np.linalg.norm(t - h)
    x = side - y * side.dot(y); x /= np.linalg.norm(x)
    return np.stack([x, y, np.cross(x, y)], 1)


def load(data, rig):
    """rig: name -> (head, tail) of AGLS's bones."""
    V, F, G = read_obj(os.path.join(data, '3dobjs/base.obj'))
    for t, w in SHAPE.items():
        p = os.path.join(data, 'targets', t + '.target.gz')
        for l in gzip.open(p, 'rt'):
            if l.strip() and l[0] != '#':
                i, x, y, z = l.split(); V[int(i)] += w * np.array([float(x), float(y), float(z)])
    V = np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1) * 0.1          # facing -Y, metres
    cube = {}
    for f, g in zip(F, G):
        if g.startswith('joint-'):
            cube.setdefault(g, set()).update(f)
    J = {k: V[list(v)].mean(0) for k, v in cube.items()}
    bones = json.load(open(os.path.join(data, 'rigs/standard/rig.game_engine.json')))
    bones = bones.get('bones', bones)
    wt = json.load(open(os.path.join(data, 'rigs/standard/weights.game_engine.json')))['weights']

    def place(e):
        return J[e['cube_name']] if e['strategy'] == 'CUBE' else V[e['vertex_index']] if e['strategy'] == 'VERTEX' else V[e['vertex_indices']].mean(0)
    mh = {n: (place(b['head']), place(b['tail'])) for n, b in bones.items() if n != 'Root'}
    size = (rig['thigh_l'][0][2] - rig['foot_l'][0][2]) / (mh['thigh_l'][0][2] - mh['foot_l'][0][2])
    # where a bone ends: the next one's joint, on both skeletons
    nxt = {'pelvis': 'spine_01', 'spine_01': 'spine_02', 'spine_02': 'spine_03', 'spine_03': 'neck_01', 'neck_01': 'head'}
    for s in 'lr':
        nxt.update({'clavicle_' + s: 'upperarm_' + s, 'upperarm_' + s: 'lowerarm_' + s, 'lowerarm_' + s: 'hand_' + s, 'hand_' + s: 'middle_01_' + s,
                    'thigh_' + s: 'calf_' + s, 'calf_' + s: 'foot_' + s, 'foot_' + s: 'ball_' + s})
        for f in ('index', 'middle', 'ring', 'pinky', 'thumb'):
            for k in (1, 2):
                nxt['%s_0%d_%s' % (f, k, s)] = '%s_0%d_%s' % (f, k + 1, s)
    out, tot, W = np.zeros_like(V), np.zeros(len(V)), {}
    for n, pairs in wt.items():
        if n not in mh or n not in rig or not pairs:
            continue
        a = nxt.get(n)
        # the two spines are divided at other heights: one piece, pelvis to neck
        o = 'pelvis' if n.startswith('spine') else n
        a = 'neck_01' if n.startswith(('spine', 'pelvis')) else a
        h0, t0 = mh[o][0], mh[a][0] if a else mh[n][1]
        h1 = rig[o][0]
        t1 = rig[a][0] if a else h1 + (rig[n][1] - h1)
        side = np.array([0., -1, 0]) if n.startswith(('clav', 'upper', 'lower', 'hand', 'index', 'middle', 'ring', 'pinky', 'thumb')) else np.array([1., 0, 0])
        A, B = frame(h0, t0, side), frame(h1, t1, side)
        k = np.linalg.norm(t1 - h1) / np.linalg.norm(t0 - h0) if a else size
        gi = size * next((q for p, q in GIRTH.items() if n.startswith(p)), 1.0); S = np.diag([gi, k, gi])
        idx = np.array([int(p[0]) for p in pairs]); w = np.array([p[1] for p in pairs], float)
        q = (V[idx] - h0) @ A @ S @ B.T + h1
        out[idx] += q * w[:, None]; tot[idx] += w
        W[n] = (idx, w)
    ok = tot > 1e-4
    out[ok] /= tot[ok, None]
    W = {n: (i, w / tot[i]) for n, (i, w) in W.items()}
    return dict(V=out, F=F, G=G, W=W, ok=ok, size=size)
