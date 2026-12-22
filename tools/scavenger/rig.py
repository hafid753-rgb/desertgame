"""His rig: AGLS's skeleton as it is, a few bones of his own for what swings, every part weighted.
python3 rig.py <blend with the AGLS skeleton> <armature name> -> work/Scavenger.blend, work/Scavenger.glb (private: AGLS joints)"""
import sys, os, re
import numpy as np, bpy
from mathutils import Vector
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from lib import mesh, REOM
SRC, NAME = sys.argv[1:3]; W_ = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work') + '/'; ld = lambda n: np.load(W_ + n + '.npy', allow_pickle=True); log = lambda *a: print('>>', *a, flush=True); L3 = lambda *a: np.array(a, float); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
fit, R, low, keep, H = ld('fit').item(), ld('reom').item(), ld('low'), ld('skinkeep'), ld('hair').item(); V, B, A = fit['V'], fit['B'], fit['A']; st = np.cumsum([0] + [len(q) for q in R['F']]); mi = R['mi']; HEAD = 1.045
# ------------------------------------------------------------------ skeleton
bpy.ops.wm.open_mainfile(filepath=SRC); rig = bpy.data.objects[NAME]
for o in list(bpy.data.objects):
    if o is not rig: bpy.data.objects.remove(o)
rig.name = rig.data.name = 'Scavenger_rig'; bpy.context.view_layer.objects.active = rig; rig.select_set(True); rig.animation_data_clear()
for p in rig.pose.bones: p.custom_shape = None; [p.constraints.remove(c) for c in list(p.constraints)]
bpy.ops.object.mode_set(mode='EDIT'); E = rig.data.edit_bones; out_ = re.compile(r'^(CTRL_|jaw|tongue|lip_|eye_|lid_|brow_|cheek_|squint_|nostril_|nose|scarf_|hem_|hip_pouch|cuff_|pack_strap|bedroll_end|pec_|lat_|scapula_|breath_|glute_)')
for b in [b for b in E if out_.match(b.name)]: E.remove(b)
def bone(n, head, tail, parent): b = E.new(n); b.head, b.tail, b.parent, b.use_deform = Vector(head), Vector(tail), E[parent], True; b.align_roll(Vector((0, -1, 0)) if abs(nrm(np.asarray(tail) - head)[1]) < .9 else Vector((0, 0, 1))); return b
Jx = {}
for s, k in (('l', 0), ('r', 1)): v = V[sorted({i for f, m in zip(R['F'], mi) if m == 0 for i in f if (V[i][0] > 0) == (s == 'l')})]; c = (v.min(0) + v.max(0)) / 2; c[1] = v[:, 1].max() - (v[:, 2].max() - v[:, 2].min()) / 2; Jx['eye_' + s] = c; bone('eye_' + s, c, c + L3(0, -.03, 0), 'head')
co = [q for q in low if q['name'] == 'coat'][0]; CV = co['lv']; cth = np.degrees(np.arctan2(CV[:, 0], -(CV[:, 1] - .012))); body_ = np.abs(CV[:, 0]) < .30; ZJ = (1.030, .885, .740, .600); CH = ((22, 'fl', 0), (66, 'sl', 0), (122, 'tl', 1), (160, 'bl', 1), (-22, 'fr', 3), (-66, 'sr', 3), (-122, 'tr', 2), (-160, 'br', 2))
for a, n, _ in CH:
    P = []
    for z in ZJ: m = body_ & (np.abs((cth - a + 180) % 360 - 180) < 11) & (np.abs(CV[:, 2] - max(z, .635)) < .03); t = np.radians(a); r = np.median(np.hypot(CV[m, 0], CV[m, 1] - .012)); P.append(L3(np.sin(t) * r, .012 - np.cos(t) * r, z))
    for k in range(3): bone('coat_%s_%d' % (n, k + 1), P[k], P[k + 1], 'pelvis' if k == 0 else 'coat_%s_%d' % (n, k))
sc = [q for q in low if q['name'] == 'scarf'][0]['lv']; fr = sc[(np.abs(sc[:, 0]) < .06) & (sc[:, 1] < -.02)]; tip = fr[fr[:, 2].argmin()]; top = L3(tip[0] * .5, fr[np.abs(fr[:, 2] - 1.475) < .012][:, 1].min() + .02, 1.475); mid = (top + tip) / 2 + L3(0, -.006, 0); bone('scarf_1', top, mid, 'spine_03'); bone('scarf_2', mid, tip, 'scarf_1')
part = lambda *n: np.concatenate([q['lv'] for q in low if q['name'].startswith(n)])
for n, keys, par in (('pouch_fl', ('mag1_box', 'mag2_box'), 'pelvis'), ('pouch_fr', ('tool_box',), 'pelvis'), ('pouch_b', ('hip_box',), 'pelvis'), ('canteen', ('canteen',), 'pelvis'), ('knife', ('sheath', 'knife'), 'pelvis')): p = part(*keys); c = p.mean(0); o_ = nrm(L3(c[0], c[1] - .012, 0)); hd = L3(c[0], c[1], 1.040) - o_ * .012; bone(n, hd, L3(c[0], c[1], p[:, 2].min()), par)
p = part('amulet'); c = p.mean(0); bone('amulet', L3(c[0], c[1], p[:, 2].max()), L3(c[0], c[1], p[:, 2].min()), 'spine_03'); bpy.ops.object.mode_set(mode='OBJECT'); bones = {b.name: (np.array(b.head_local), np.array(b.tail_local)) for b in rig.data.bones}; log(len(bones), 'bones')
# ------------------------------------------------------------------ weights: his skin's, on AGLS's names
SK = np.array([i for i in sorted({i for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6) for i in f})]); names = list(B); BW = np.stack([B[k] for k in names], 1); tree = cKDTree(V[SK])
def lap(F, n): e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); a = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)); a = (a + a.T).tocsr(); return a, np.maximum(np.asarray(a.sum(1)).ravel(), 1)
def base(P, k=10, eps=.012, F=None, it=0):
    d, i = tree.query(P, k=k); w = 1 / (d + eps) ** 2; w /= w.sum(1, keepdims=True); M = (BW[SK][i] * w[..., None]).sum(1)
    if it: a, g = lap(F, len(P)); 
    for _ in range(it): M = .5 * M + .5 * (a @ M) / g[:, None]
    return M


def full(P, M, legs=True):
    """AGLS's spine by height, twist bones along the limbs, half-way bones at the joints (as NorthJoints drives them)."""
    n = len(P); z0 = lambda: np.zeros(n); W = {k: M[:, j].copy() for j, k in enumerate(names)}
    if not legs:
        for s in 'lr': W['trunk'] = W['trunk'] + W.pop('thigh_' + s, z0()) + W.pop('calf_' + s, z0())
    t = W.pop('trunk'); cs = [1.00, 1.17, 1.33, 1.46]
    for j, k in enumerate(('pelvis', 'spine_01', 'spine_02', 'spine_03')): W[k] = t * np.interp(P[:, 2], cs, [1. if q == j else 0. for q in range(4)])
    def spread(b, stops):
        if b not in W: return
        a, c = bones[b]; ax = c - a; u = (P - a) @ ax / (ax @ ax); src = W[b]; W[b] = z0(); ts = [q[0] for q in stops]
        for j, (_, k) in enumerate(stops): W[k] = W.get(k, z0()) + src * np.interp(u, ts, [1. if q == j else 0. for q in range(len(ts))])
    for s in 'lr':
        spread('upperarm_' + s, [(.12, 'upperarm_twist_01_' + s), (.5, 'upperarm_twist_02_' + s), (.88, 'upperarm_' + s)]); spread('lowerarm_' + s, [(.15, 'lowerarm_' + s), (.52, 'lowerarm_twist_01_' + s), (.88, 'lowerarm_twist_02_' + s)]); spread('thigh_' + s, [(.12, 'thigh_twist_02_' + s), (.5, 'thigh_twist_01_' + s), (.88, 'thigh_' + s)]); spread('calf_' + s, [(.15, 'calf_' + s), (.5, 'calf_twist_01_' + s), (.88, 'calf_twist_02_' + s)])
    G = lambda k: W.get(k, z0())
    for s in 'lr':
        for j, X, Y in (('shoulder', ['clavicle_' + s, 'spine_03'], ['upperarm_twist_01_' + s, 'upperarm_twist_02_' + s]), ('elbow', ['upperarm_' + s, 'upperarm_twist_02_' + s], ['lowerarm_' + s, 'lowerarm_twist_01_' + s]), ('wrist', ['lowerarm_twist_02_' + s], ['hand_' + s]), ('hip', ['pelvis', 'spine_01'], ['thigh_twist_02_' + s, 'thigh_twist_01_' + s]), ('knee', ['thigh_' + s, 'thigh_twist_01_' + s], ['calf_' + s, 'calf_twist_01_' + s]), ('ankle', ['calf_twist_02_' + s, 'calf_twist_01_' + s], ['foot_' + s])):
            a, b = sum(G(x) for x in X), sum(G(x) for x in Y); m = np.minimum(a, b) * .8
            for grp, tot in ((X, a), (Y, b)):
                for x in grp:
                    if x in W: W[x] = W[x] * (1 - m / np.maximum(tot, 1e-9))
            W['%s_half_%s' % (j, s)] = 2 * m
    return W


mixw = lambda a, b, t: {k: a.get(k, 0) * (1 - t) + b.get(k, 0) * t for k in set(a) | set(b)}; one = lambda n, **kw: {k: np.full(n, v) for k, v in kw.items()}


def slit(q, ang, top):
    """Opens the coat along an angle from an older slit up to `top`: the two sides get their own points."""
    lv, lf, vm, uf = q['lv'], q['lf'].copy(), q['vm'].copy(), q['uf'].copy(); c = lv[lf].mean(1); d = (np.degrees(np.arctan2(c[:, 0], -(c[:, 1] - .012))) - ang + 180) % 360 - 180; near = (np.abs(d) < 45) & (np.abs(c[:, 0]) < .30); A_, B_ = near & (d < 0), near & (d >= 0); both = np.intersect1d(np.unique(lf[A_]), np.unique(lf[B_])); both = both[(lv[both, 2] < top) & (lv[both, 2] > .5)]
    new = -np.ones(len(lv), int); new[both] = len(lv) + np.arange(len(both)); q['lv'] = np.r_[lv, lv[both]]; ib = np.nonzero(B_)[0]; m = new[lf[ib]]; lf[ib] = np.where(m >= 0, m, lf[ib]); inA = np.zeros(len(vm), bool); inA[uf[~B_]] = True; dup = {}; vm2, uv2, vn2 = list(vm), list(q['uv']), list(q['vn'])
    for i in ib:
        for k in range(3):
            u = uf[i, k]; v = vm[u]
            if new[v] < 0: continue
            if u not in dup:
                if inA[u]: dup[u] = len(vm2); vm2.append(new[v]); uv2.append(q['uv'][u]); vn2.append(q['vn'][u])
                else: dup[u] = u; vm2[u] = new[v]
            uf[i, k] = dup[u]
    q['lf'], q['uf'], q['vm'], q['uv'], q['vn'] = lf, uf, np.array(vm2), np.array(uv2), np.array(vn2); return len(both)


PAN = lambda th: np.where((th >= 0) & (th < 97), 0, np.where(th >= 97, 1, np.where(th < -93, 2, 3)))
def panel_of(q):
    """The panel a point belongs to: its faces'."""
    c = q['lv'][q['lf']].mean(1); p = PAN(np.degrees(np.arctan2(c[:, 0], -(c[:, 1] - .012)))); out = np.zeros(len(q['lv']), int); [out.__setitem__(q['lf'][:, k], p) for k in range(3)]; return out


def skirt(P, panel=None):
    """The coat below the belt: three bones down each of eight strips; the panels part where the coat is slit."""
    x, y, z = P.T; th = np.degrees(np.arctan2(x, -(y - .012))); W = {}; t = np.clip((ZJ[0] - z) / (ZJ[0] - ZJ[1]), 0, 2.999); vb = [np.interp(t, [.5, 1.5, 2.5], [1. if q == k else 0. for q in range(3)]) for k in range(3)]; d = np.stack([np.abs((th - a + 180) % 360 - 180) for a, _, _ in CH], 1); panel = PAN(th) if panel is None else panel; own = panel[:, None] == np.array([p for _, _, p in CH])[None]
    def share(dd): i = np.argsort(dd, 1)[:, :2]; w = np.zeros_like(dd); a, b = np.take_along_axis(dd, i[:, :1], 1), np.take_along_axis(dd, i[:, 1:2], 1); b_ = np.where(b > 400, 1e9, b); q = np.clip(b_ / np.maximum(a + b_, 1e-6), .5, 1); q = ss(q, .0, 1.0); np.put_along_axis(w, i[:, :1], q, 1); np.put_along_axis(w, i[:, 1:2], 1 - q, 1); return w
    ring, pan = share(d), share(np.where(own, d, 1e3)); near = np.argmin(np.stack([np.abs((th - 180 + 180) % 360 - 180), np.abs(th - 97), np.abs(th + 93)], 1), 1); zt = np.array([.930, .965, .965])[near]; f = ss(z, zt + .01, zt + .09)[:, None]; f = np.where((np.abs(th) < 45)[:, None], 0, f); w = pan * (1 - f) + ring * f
    for j, (_, n, _) in enumerate(CH):
        for k in range(3): W['coat_%s_%d' % (n, k + 1)] = w[:, j] * vb[k]
    return W


def garment(q):
    P, F = q['lv'], q['lf']; n = q['name']
    if n == 'coat':
        M = base(P, F=F, it=10); W = full(P, M, legs=False); arm = sum(M[:, names.index(k)] for k in names if k.startswith(('upperarm', 'lowerarm', 'hand'))); s = (1 - ss(P[:, 2], .975, 1.040)) * (1 - ss(arm, .1, .4)) * (np.abs(P[:, 0]) < .33); return mixw(W, skirt(P, panel_of(q)), s)
    if n == 'shirt': return full(P, base(P, F=F, it=6), legs=False)
    if n == 'pants': return full(P, base(P, F=F, it=6))
    if n == 'scarf':
        M = base(P, F=F, it=14); W = full(P, M, legs=False)
        for s in 'lr':                                                       # no arm moves the scarf, a shoulder does a little
            for k in [k for k in W if k.endswith('_' + s) and not k.startswith('clavicle')]: W['clavicle_' + s] = W.get('clavicle_' + s, 0) + W.pop(k)
        c = W['clavicle_l'] + W['clavicle_r']
        for s in 'lr': W['spine_03'] = W['spine_03'] + W['clavicle_' + s] * .55; W['clavicle_' + s] = W['clavicle_' + s] * .45
        hd = W.pop('head', 0); W['neck_01'] = W.get('neck_01', 0) + hd; up = ss(P[:, 2], 1.53, 1.64); W = {k: v * (1 - .55 * up) for k, v in W.items()}; W['neck_01'] = W['neck_01'] + .40 * up; W['head'] = .15 * up; FLAT['scarf'] = (P, W); f = ss(-P[:, 1], .055, .105) * ss(1.52 - P[:, 2], .02, .10) * (1 - ss(np.abs(P[:, 0] - tip[0]), .05, .12)); u = np.clip((top[2] - P[:, 2]) / max(top[2] - tip[2], 1e-3), 0, 1); return mixw(W, {'scarf_1': 1 - ss(u, .3, .8), 'scarf_2': ss(u, .3, .8)}, f * .9)


FLAT = {}          # the scarf's weights without its loose end
cq = [q for q in low if q['name'] == 'coat'][0]; log('side slits opened', slit(cq, 97, .965), slit(cq, -93, .965))
CO = {}
for q in low:
    if q['name'] in ('coat', 'shirt', 'pants', 'scarf'): CO[q['name']] = (q['lv'], garment(q))
trees = {k: cKDTree(v[0]) for k, v in CO.items()}
def like(P, g, k=5, eps=.004): d, i = trees[g].query(P, k=k); w = 1 / (d + eps) ** 2; w /= w.sum(1, keepdims=True); return {b: (np.broadcast_to(v, len(CO[g][0]))[i] * w).sum(1) for b, v in CO[g][1].items()}
def follow(W, P, g, near, far, k=6):
    """What lies against a garment moves as that garment does, so neither comes through the other."""
    d = trees[g].query(P)[0]; return mixw(W, like(P, g, k, .006), 1 - ss(d, near, far))


CO['lying'] = FLAT['scarf']; trees['lying'] = cKDTree(FLAT['scarf'][0])
P_, W_c = CO['coat']; CO['coat'] = (P_, follow(W_c, P_, 'lying', .012, .048)); P_, W_s = CO['shirt']; fz = ss(P_[:, 2], 1.03, 1.10); CO['shirt'] = (P_, follow(mixw(W_s, like(P_, 'coat', 6, .006), (1 - ss(trees['coat'].query(P_)[0], .012, .030)) * fz), P_, 'lying', .012, .048))
PACK = (.45, .40, .15); onpack = lambda n, b: {b: np.full(n, PACK[0]), 'spine_02': np.full(n, PACK[1]), 'spine_01': np.full(n, PACK[2])}          # AglsRifleLayer.on_back has the same shares
def rigid(W, n): return {k: np.full(n, float(np.mean(v))) for k, v in W.items()}


def weigh(q):
    n, P, b = q['name'], q['lv'], q['bone']; m = len(P); I = lambda *k: n.startswith(k)
    if n in CO: return CO[n][1]
    if I('gog_'): return one(m, head=1)
    if I('arm0'): return one(m, shoulder_half_l=1)
    if I('arm1'): return one(m, shoulder_half_l=.5, upperarm_twist_01_l=.5)
    if I('arm2'): return one(m, shoulder_half_l=.2, upperarm_twist_01_l=.8)
    if I('arm3'): return one(m, upperarm_twist_01_l=1)
    if I('knee_strap'): return mixw(like(P, 'pants', 8, .01), one(m, knee_half_l=1), np.full(m, .6))
    if I('knee_'): return one(m, knee_half_l=1)
    if b in ('pack', 'pack_top', 'bedroll'): return onpack(m, b)
    if n.endswith('_loop') and not I('rope', 'canteen'): return rigid(full(P, base(P), False), m) if I('mag', 'tool', 'hip') else full(P, base(P))
    for k, bn in (('mag', 'pouch_fl'), ('tool', 'pouch_fr'), ('hip_', 'pouch_b'), ('canteen', 'canteen'), ('sheath', 'knife'), ('knife', 'knife'), ('amulet', 'amulet')):
        if I(k): return {bn: np.ones(m)}
    if I('belt'): W = full(np.c_[P[:, :2], np.clip(P[:, 2], 1.0, 1.2)], base(np.c_[P[:, :2], np.full(m, 1.045)]), False); return rigid(W, m) if 'buckle' in n else W
    if I('pad_', 'web_', 'sternum', 'arm_strap'):
        W = like(P, 'coat', 8, .01); W = mixw(W, onpack(m, 'pack'), ss(P[:, 1], .10, .19)) if I('pad_', 'web_') else W; e = np.exp(-(np.linalg.norm(P - A['upperarm_l'], axis=1) / .085) ** 4) if n == 'arm_strap' else 0; W = mixw(W, one(m, shoulder_half_l=1), e * np.ones(m)) if n == 'arm_strap' else W; return rigid(W, m) if 'buckle' in n else W
    if I('arm_wrap', 'arm_cord', 'glove', 'tape'): return full(P, base(P, 5, .0025))
    if I('sleeve_roll'): return like(P, 'shirt', 8, .01)
    if I('leg_', 'upper', 'sole', 'welt', 'lace', 'facing', 'tongue', 'collar', 'eyelet', 'loop'): W = full(P, base(P, 8, .008)); return W if not I('eyelet') else rigid(W, m)
    W = like(P, 'coat', 6, .004); return rigid(W, m) if any(k in n for k in ('buckle', 'button', 'rivet')) else W


for o in low: o['W'] = weigh(o)
# ------------------------------------------------------------------ what lies under the scarf goes under it (after the weights: only hidden places move)
from mathutils.bvhtree import BVHTree
def corner_mean(P, F): n = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); N = np.zeros_like(P); [np.add.at(N, F[:, k], n) for k in range(3)]; return nrm(N)
def tuck(name, cover, gap, reach):
    """Points of a garment that lie just under another go at least `gap` beneath it."""
    q, c = ([p for p in low if p['name'] == n][0] for n in (name, cover)); t_ = BVHTree.FromPolygons([Vector(v) for v in c['lv']], [list(map(int, f)) for f in c['lf']]); P = q['lv']; N = corner_mean(P, q['lf']); push = np.zeros(len(P))
    for i in range(len(P)):
        h = t_.ray_cast(Vector(P[i] - N[i] * .012), Vector(N[i]), .012 + reach)
        if h[0] is not None: push[i] = np.clip(gap - (np.array(h[0]) - P[i]) @ N[i], 0, .018)
    a, g = lap(q['lf'], len(P)); push = np.maximum(push, .8 * (a @ push) / g * (push > 0)); q['lv'] = P - N * push[:, None]; return int((push > 5e-4).sum())


log('shirt tucked under the coat', tuck('shirt', 'coat', .008, .02))
def under(names, cover, gap, most):
    """Neckline: measured from his skin outwards, a garment's points stay `gap` inside the innermost fold of what covers them."""
    c = [p for p in low if p['name'] == cover][0]; t_ = BVHTree.FromPolygons([Vector(v) for v in c['lv']], [list(map(int, f)) for f in c['lf']]); bv = V; bT = np.array([[f[0], f[k], f[k + 1]] for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6) for k in range(1, len(f) - 1)]); bn = corner_mean(bv, bT); a_, g_ = lap(bT, len(bv))
    for _ in range(12): bn = nrm(bn + (a_ @ bn) / np.maximum(g_, 1)[:, None])
    sk = BVHTree.FromPolygons([Vector(v) for v in bv], [list(map(int, f)) for f in bT]); own = np.unique(bT); kt = cKDTree(bv[own]); lo_, hi_ = c['lv'].min(0) - .03, c['lv'].max(0) + .03; out = []
    for nm in names:
        q = [p for p in low if p['name'] == nm][0]; before = len(BVHTree.FromPolygons([Vector(v) for v in q['lv']], [list(map(int, f)) for f in q['lf']]).overlap(t_)); P = q['lv'].copy(); D = np.zeros_like(P); push = np.zeros(len(P)); room = np.full(len(P), .02)
        for i in np.nonzero(((P > lo_) & (P < hi_)).all(1))[0]:
            dd, ii = kt.query(P[i], k=6); w = 1 / np.maximum(dd, 1e-4); D[i] = nrm((bn[own[ii]] * w[:, None]).sum(0)); r = sk.ray_cast(Vector(P[i]), Vector(-D[i]), .09); h = r[3] if r[0] is not None else 0.; room[i] = max(h - .0015, 0)
            e = t_.ray_cast(Vector(P[i] - D[i] * h), Vector(D[i]), h + .03)
            if e[0] is not None: need = h - (e[3] - gap); push[i] = min(need, room[i]) if 0 < need < most else 0
        a, g = lap(q['lf'], len(P)); g = np.maximum(g, 1); soft = push.copy()
        for _ in range(4): soft = np.maximum(push, .85 * (a @ soft) / g)
        push = np.minimum(soft, room); q['lv'] = P - D * push[:, None]; out.append((nm, int((push > 5e-4).sum()), 'crossings', before, '->', len(BVHTree.FromPolygons([Vector(v) for v in q['lv']], [list(map(int, f)) for f in q['lf']]).overlap(t_))))
    return out


sq = [q for q in low if q['name'] == 'scarf'][0]; tb = BVHTree.FromPolygons([Vector(v) for v in sq['lv']], [list(map(int, f)) for f in sq['lf']]); lo_, hi_ = sq['lv'].min(0) - .02, sq['lv'].max(0) + .02; moved = 0
for q in low:
    if q['name'] not in ('coat', 'shirt', 'pad_l', 'pad_r', 'arm_strap', 'arm0', 'arm0_lip'): continue
    P = q['lv']; N = corner_mean(P, q['lf']); C_ = np.array([0, .045, 0]); push = np.zeros(len(P))
    for i in np.nonzero(((P > lo_) & (P < hi_)).all(1))[0]:
        o_ = nrm(P[i] - C_ * [1, 1, 0] - [0, 0, P[i][2] - .06]) if q['name'] not in ('coat', 'shirt') else N[i]; o_ = o_ if q['name'] in ('coat', 'shirt') else nrm(o_ * [1, 1, .6] + [0, 0, .4])
        h = tb.ray_cast(Vector(P[i] - o_ * .006), Vector(o_), .030)                             # is there scarf in front of it, or just behind its surface?
        if h[0] is not None: g = (np.array(h[0]) - P[i]) @ o_; push[i] = np.clip(.0060 - g, 0, .011)
    a, g = lap(q['lf'], len(P)); push = np.maximum(push, (a @ push) / g * .7) * (push > 0) + (push == 0) * np.minimum((a @ push) / g * .5, .003); D_ = N if q['name'] in ('coat', 'shirt') else np.array([nrm(nrm((p - C_) * [1, 1, 0]) * [1, 1, .6] + [0, 0, .4]) for p in P]); q['lv'] = P - D_ * push[:, None]; moved += int((push > 5e-4).sum())
log('moved under the scarf', moved)
log('neckline inside the scarf', under(['shirt', 'coat'], 'scarf', .0035, .030))
# ------------------------------------------------------------------ meshes
for x in list(bpy.data.materials): bpy.data.materials.remove(x)
def mat(n): m = bpy.data.materials.get(n) or bpy.data.materials.new(n); return m
def build(name, V_, F, uv, N=None, W=None, mats=(), mid=None, col=None):
    """A mesh with one map coordinate, normal and weight set per vertex."""
    me = bpy.data.meshes.new(name); F = [list(map(int, f)) for f in F] if not isinstance(F, np.ndarray) else F; ln = np.array([len(f) for f in F]); fl = np.concatenate([np.asarray(f) for f in F]) if not isinstance(F, np.ndarray) else F.ravel(); me.vertices.add(len(V_)); me.vertices.foreach_set('co', np.asarray(V_, np.float32).ravel()); me.loops.add(len(fl)); me.loops.foreach_set('vertex_index', fl.astype(np.int32)); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.r_[0, np.cumsum(ln)[:-1]].astype(np.int32)); me.polygons.foreach_set('loop_total', ln.astype(np.int32)); me.polygons.foreach_set('use_smooth', np.ones(len(F), bool)); [me.materials.append(mat(m)) for m in mats]
    if mid is not None: me.polygons.foreach_set('material_index', np.asarray(mid, np.int32))
    u = me.uv_layers.new(name='UVMap'); u.data.foreach_set('uv', np.asarray(uv, np.float32)[fl].ravel() if len(uv) == len(V_) else np.asarray(uv, np.float32).ravel()); me.update()
    if N is not None: me.normals_split_custom_set_from_vertices([tuple(map(float, x)) for x in N])
    if col is not None: c = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.c_[col, np.ones(len(col))].astype(np.float32).ravel()); me.color_attributes.active_color = c
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.parent = rig; a = o.modifiers.new('rig', 'ARMATURE'); a.object = rig; skin(o, W); return o


def skin(o, W):
    n = len(o.data.vertices); k = [b for b in W if b in bones]; miss = [b for b in W if b not in bones and np.max(W[b]) > 0]; assert not miss, miss; D = np.stack([np.broadcast_to(np.asarray(W[b], float), n) for b in k], 1); D = np.where(D < .004, 0, D); i8 = np.argsort(-D, 1)[:, :8]; m = np.zeros(D.shape, bool); np.put_along_axis(m, i8, True, 1); D = np.where(m, D, 0); s = D.sum(1); assert s.min() > .2, (o.name, s.min(), int((s < .2).sum())); D /= s[:, None]
    for j, b in enumerate(k):
        ids = np.nonzero(D[:, j] > 0)[0]
        if not len(ids): continue
        g = o.vertex_groups.new(name=b); val = np.round(D[ids, j], 4)
        for v in np.unique(val): g.add(ids[val == v].tolist(), float(v), 'REPLACE')


def joinw(L): ks = sorted({k for q in L for k in q}); return ks
def group(st_, name, mt, sel=lambda q: True):
    L = [q for q in low if q['set'] == st_ and sel(q)]; Vv, Fv, Uv, Nv, k0 = [], [], [], [], 0; keys = sorted({b for q in L for b in q['W']}); WW = {b: [] for b in keys}
    for q in L:
        vm = q['vm']; Vv.append(q['lv'][vm]); Fv.append(q['uf'] + k0); Uv.append(q['uv']); Nv.append(q['vn']); k0 += len(vm); n = len(q['lv'])
        for b in keys: WW[b].append(np.broadcast_to(np.asarray(q['W'].get(b, 0.0), float), n)[vm])
    return build(name, np.concatenate(Vv), np.concatenate(Fv), np.concatenate(Uv), np.concatenate(Nv), {b: np.concatenate(v) for b, v in WW.items()}, [mt])


obs = [group('coat', 'Scav_coat', 'Scav Coat'), group('cloth', 'Scav_cloth', 'Scav Cloth'), group('gear', 'Scav_gear', 'Scav Gear')]; log('clothes and gear', [len(o.data.polygons) for o in obs])
# ------------------------------------------------------------------ skin: the head rounded twice, with closed lids as a shape; hands and forearm once
dl = np.zeros_like(V)
for n in ('eyeBlinkLeft', 'eyeBlinkRight'): z = np.load(REOM + 'morphs/L3/%s.npz' % n); dl[z['idx']] += z['delta'] * HEAD


def rounded(sel, lv, Vs):
    ids = sorted({i for f in sel for i in R['F'][f]}); mp = {i: k for k, i in enumerate(ids)}; F = [[mp[i] for i in R['F'][f]] for f in sel]; uv = np.concatenate([R['uv'][st[f]:st[f + 1]] for f in sel]); out = []
    for X in Vs:
        me = bpy.data.meshes.new('r'); me.from_pydata([tuple(v) for v in X[ids]], [], F); me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.astype(np.float32).ravel()); me.polygons.foreach_set('use_smooth', [True] * len(F)); me.polygons.foreach_set('material_index', [0 if mi[f] in (3, 5) else 1 for f in sel]); me.materials.append(mat('a')); me.materials.append(mat('b')); o = bpy.data.objects.new('r', me); bpy.context.collection.objects.link(o); m = o.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = lv; bpy.context.view_layer.update(); ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); q = ev.to_mesh(); v = np.empty(len(q.vertices) * 3); q.vertices.foreach_get('co', v); f_ = [list(p.vertices) for p in q.polygons]; u = np.empty(len(q.loops) * 2); q.uv_layers[0].data.foreach_get('uv', u); k = np.empty(len(q.polygons), int); q.polygons.foreach_get('material_index', k); out.append((v.reshape(-1, 3), f_, u.reshape(-1, 2), k)); bpy.data.objects.remove(o)
    return out


SUNK = np.load(W_ + 'sunk.npy'); c5 = np.array([V[R['F'][i]].mean(0) for i in range(len(mi))]); face = [i for i in range(len(mi)) if mi[i] in (3, 7) and (mi[i] == 7 or keep[i])]; (v0, f0, u0, k0), (vb, *_), (v1, *_) = rounded(face, 2, [V + SUNK, V, V + SUNK + dl]); M = base(vb, 4, .0015); W = full(vb, M); hv = len(v0)
L = H['lashes']; root = L['V'].reshape(-1, 8, 3)[:, :2].mean(1); d_, i_ = cKDTree(v0).query(root); mv = np.repeat((v1 - v0)[i_], 8, 0); mv[np.repeat(root[:, 2] < np.array([Jx['eye_l'][2]]), 8)] *= .6
VV, F2 = np.r_[v0, L['V']], f0 + (L['F'] + hv).tolist(); UU = np.r_[u0, L['uv'][L['F'].ravel()]]; WW = {k: np.r_[np.broadcast_to(x, hv), np.zeros(len(L['V']))] for k, x in W.items()}; WW['head'] = np.r_[np.broadcast_to(W['head'], hv), np.ones(len(L['V']))]
hd = build('Scav_head', VV, F2, UU, None, WW, ['Scav Face', 'Scav Mouth', 'Scav Lash'], np.r_[k0, np.full(len(L['F']), 2)]); hd.shape_key_add(name='Basis', from_mix=False); sk = hd.shape_key_add(name='Blink', from_mix=False); sk.data.foreach_set('co', np.r_[v1, L['V'] + mv].astype(np.float32).ravel()); sk.value = 0
# his forearm shows no further up than the middle of the rolled sleeve
c5 = np.array([V[R['F'][i]].mean(0) for i in range(len(mi))]); hands = [i for i in range(len(mi)) if mi[i] == 5 and keep[i] and ((c5[i, 0] < -.36 and (c5[i] - A['lowerarm_r']) @ nrm(A['hand_r'] - A['lowerarm_r']) > .050) or (np.abs(c5[i, 0]) > .50))]; (a0, af, au, ak), (a1, *_) = rounded(hands, 1, [V, V + SUNK]); ar = build('Scav_hands', a1, af, au, None, full(a0, base(a0, 4, .0015)), ['Scav Arms'], ak * 0)
ey = [i for i in range(len(mi)) if mi[i] in (0, 1, 2)]; ids = sorted({i for f in ey for i in R['F'][f]}); mp = {i: k for k, i in enumerate(ids)}; es = build('Scav_eyes', V[ids], [[mp[i] for i in R['F'][f]] for f in ey], np.concatenate([R['uv'][st[f]:st[f + 1]] for f in ey]), None, {'eye_l': (V[ids][:, 0] > 0) * 1.0, 'eye_r': (V[ids][:, 0] <= 0) * 1.0}, ['Scav Eye', 'Scav Iris', 'Scav Pupil'], [int(mi[f]) for f in ey])
hh = [H[k] for k in ('hair', 'beard', 'brows')]; o_ = np.cumsum([0] + [len(p['V']) for p in hh]); used = np.unique(np.concatenate([p['F'] + k for p, k in zip(hh, o_)])); mp = -np.ones(o_[-1], int); mp[used] = np.arange(len(used)); ha = build('Scav_hair', np.concatenate([p['V'] for p in hh])[used], mp[np.concatenate([p['F'] + k for p, k in zip(hh, o_)])], np.concatenate([p['uv'] for p in hh])[used], np.concatenate([p['N'] for p in hh])[used], {'head': np.ones(len(used))}, ['Scav Hair'], None, np.concatenate([p['C'] for p in hh])[used])
al = obs + [hd, ar, es, ha]; tr = {o.name: sum(p.loop_total - 2 for p in o.data.polygons) for o in al}; log('triangles', tr, sum(tr.values()))
for x in [m for m in bpy.data.materials if m.users == 0]: bpy.data.materials.remove(x)
bpy.ops.wm.save_as_mainfile(filepath=W_ + 'Scavenger.blend', compress=True); bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in al + [rig]]; bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=W_ + 'Scavenger.glb', export_format='GLB', use_selection=True, export_animations=False, export_def_bones=False, export_all_influences=True, export_yup=True, export_morph=True, export_morph_normal=True, export_apply=False, export_tangents=True, export_vertex_color='ACTIVE', export_image_format='NONE'); log('DONE rig', os.path.getsize(W_ + 'Scavenger.glb') // 1024, 'KB')
