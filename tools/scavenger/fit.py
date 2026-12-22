"""The new man on AGLS's joints. Trunk: a smooth map of his spine onto AGLS's.
Limbs: bone to bone, length by the joints, girth by one scale for the whole man.
fit() -> dict(V, W) : bind-pose vertices, weights by AGLS bone name."""
from lib import *
import face
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
SIZE = 1.035
HEAD = 1.045          # a little large, as game heroes are: bulky clothes make a head look small
FING = {'thumb': 'thumb', 'index': 'f_index', 'middle': 'f_middle', 'ring': 'f_ring', 'pinky': 'f_pinky'}; PALM = {'index': '01', 'middle': '02', 'ring': '03', 'pinky': '04'}


def frame(h, t, side):
    y = nrm(t - h); x = nrm(side - y * (side @ y)); return np.stack([x, y, np.cross(x, y)], 1)


def fit(V=None):
    V = face.man() if V is None else V; J = joints(V); W = weights(); rig = np.load('work/rig.npy', allow_pickle=True).item(); A = {k: v[0] for k, v in rig.items()}; n = len(V)
    # his own joints, named as AGLS's
    R = {}
    for s, S in (('l', 'L'), ('r', 'R')):
        sx = 1 if s == 'l' else -1; g = lambda k: J[k % S] if '%' in k else J[k]
        R['upperarm_' + s], R['lowerarm_' + s], R['hand_' + s] = g('upper_arm.%s_head'), g('upper_arm.%s_tail'), g('forearm.%s_tail')
        R['thigh_' + s] = np.array([sx * .094, .056, .958]); R['calf_' + s] = g('thigh.%s_tail'); R['foot_' + s] = g('shin.%s_tail') * [1, 1, 1] + [0, -.012, 0]; R['ball_' + s] = g('foot.%s_tail'); R['toe_' + s] = g('toe.%s_tail')
        for f, F in FING.items():
            h = [g('palm.%s.%%s_tail' % PALM[f]) if f != 'thumb' else g('thumb.01.%s_head')] + [g('%s.0%d.%%s_tail' % (F, i)) for i in (1, 2, 3)]
            for i in range(4): R['%s_0%d_%s' % (f, i + 1, s)] = h[i]
    # weights on AGLS's names (trunk as one, shared out below)
    B = {}
    def add(k, w): B[k] = B.get(k, 0) + w
    for k, w in W.items():
        if k == 'corrective_smooth_inv': continue
        m = k[4:]; s = 'l' if '.L' in m else 'r' if '.R' in m else ''
        if m.startswith('spine') or m.startswith('pelvis') or m.startswith('breast'):
            i = int(m[-3:]) if m[-3:].isdigit() else 0; add('head' if i >= 6 and m.startswith('spine') else 'neck_01' if i in (4, 5) and m.startswith('spine') else 'trunk', w)
        elif m.startswith('shoulder'): add('clavicle_' + s, w)
        elif m.startswith('upper_arm'): add('upperarm_' + s, w)
        elif m.startswith('forearm'): add('lowerarm_' + s, w)
        elif m.startswith(('hand', 'palm')): add('hand_' + s, w)
        elif m.startswith('thigh'): add('thigh_' + s, w)
        elif m.startswith('shin'): add('calf_' + s, w)
        elif m.startswith('foot'): add('foot_' + s, w)
        elif m.startswith('toe'): add('ball_' + s, w)
        elif m.startswith(('f_', 'thumb')): f = m[2:].split('.')[0] if m.startswith('f_') else 'thumb'; add('%s_0%s_%s' % (f, m.split('.')[1][1], s), w)
        else: add('head', w)
    tot = sum(B.values()); B = {k: w / np.maximum(tot, 1e-9) for k, w in B.items()}
    # trunk: heights and depths of the two spines, matched at pelvis, chest, neck and head
    SP = ('pelvis', 'spine_01', 'spine_02', 'spine_03', 'neck_01', 'head'); Z_, Y_ = ([A[k][j] for k in SP] for j in (2, 1)); zr = [.0, .60, .958, 1.067, 1.249, 1.374, 1.529, 1.639, 2.2]; za = [.012, A['calf_l'][2] + .075, Z_[0] - .0075, Z_[1], Z_[2], Z_[3], Z_[4] - .011, Z_[5] - .005, Z_[5] - .005 + .561 * HEAD]
    yr = [.053, .053, .056, .060, .066, .076, .086, .052, .052]; ya = [.008, .008, .008, Y_[1] + .002, Y_[2], Y_[3] - .002, Y_[4] - .005, Y_[5], Y_[5]]
    from scipy.interpolate import PchipInterpolator as PI
    fz, fd = PI(zr, za), PI(zr, np.array(ya) - np.array(yr)); hs = SIZE; hd = np.clip((V[:, 2] - 1.55) / .08, 0, 1); sc = SIZE * (1 - hd) + HEAD * hd
    yc = PI(zr, yr)(V[:, 2]); T = np.stack([V[:, 0] * sc, yc + (V[:, 1] - yc) * sc + fd(V[:, 2]), fz(V[:, 2])], 1)
    out = sum(B[k] for k in ('trunk', 'neck_01', 'head'))[:, None] * T; Mx = {}
    nxt = lambda k, s: {'upperarm_': 'lowerarm_', 'lowerarm_': 'hand_', 'thigh_': 'calf_', 'calf_': 'foot_', 'foot_': 'ball_'}.get(k)
    for s in 'lr':
        sx = 1 if s == 'l' else -1; bend_r = R['hand_' + s] - R['lowerarm_' + s]; bend_a = A['hand_' + s] - A['lowerarm_' + s]
        pr = np.cross(R['index_01_' + s] - R['hand_' + s], R['pinky_01_' + s] - R['hand_' + s]); pa = np.cross(A['index_01_' + s] - A['hand_' + s], A['pinky_01_' + s] - A['hand_' + s])
        er, ea = np.cross(R['lowerarm_' + s] - R['upperarm_' + s], bend_r), np.cross(A['lowerarm_' + s] - A['upperarm_' + s], bend_a)
        seg = [('upperarm_', 'lowerarm_', er, ea), ('lowerarm_', 'hand_', er, ea), ('hand_', 'middle_01_', pr, pa), ('thigh_', 'calf_', np.array([1., 0, 0]), np.array([1., 0, 0])), ('calf_', 'foot_', np.array([1., 0, 0]), np.array([1., 0, 0])), ('foot_', 'ball_', np.array([1., 0, 0]), np.array([1., 0, 0]))]
        for a, b, hr, ha in seg:
            h0, t0, h1, t1 = R[a + s], R[b + s], A[a + s], A[b + s]; F0, F1 = frame(h0, t0, hr), frame(h1, t1, ha); k = np.linalg.norm(t1 - h1) / np.linalg.norm(t0 - h0)
            if a == 'foot_':
                an_ = lambda v: np.arctan2(v[0], -v[1]); th = an_(A['ball_' + s] - A['foot_' + s]) - an_(R['ball_' + s] - R['foot_' + s]); c_, s_ = np.cos(th), np.sin(th); F1 = np.array([[c_, -s_, 0], [s_, c_, 0], [0, 0, 1.]]) @ F0; k = SIZE; h1 = A['foot_' + s] * [1, 1, 0] + np.array([0, .004, .030 + (R['foot_' + s][2] - .009) * SIZE])           # his own foot, flat, on a 3 cm sole
            if a == 'hand_': k = SIZE * 1.02
            M = F1 @ np.diag([SIZE, k, SIZE]) @ F0.T; Mx[a + s] = (h0, h1, M)
        if True:       # twist: the lower arm's roll goes from the elbow's plane to the palm's
            pass
        Mx['clavicle_' + s] = None; f_ = Mx['foot_' + s]; Mx['ball_' + s] = f_
        for f in FING:
            for i in (1, 2, 3):
                n0 = '%s_0%d_%s' % (f, i, s); h0, t0, h1 = R[n0], R['%s_0%d_%s' % (f, i + 1, s)], A[n0]; t1 = A['%s_0%d_%s' % (f, i + 1, s)] if i < 3 else rig[n0][1]; hr, ha = (pr, pa) if f != 'thumb' else (np.cross(R['thumb_02_' + s] - R['thumb_01_' + s], R['index_01_' + s] - R['thumb_01_' + s]), np.cross(A['thumb_02_' + s] - A['thumb_01_' + s], A['index_01_' + s] - A['thumb_01_' + s]))
                k = np.linalg.norm(t1 - h1) / np.linalg.norm(t0 - h0) if i < 3 else SIZE; Mx[n0] = (h0, h1, frame(h1, t1, ha) @ np.diag([SIZE, k, SIZE]) @ frame(h0, t0, hr).T)
        # the collar bone: the trunk's place, carried to where AGLS has the shoulder
        c = B['clavicle_' + s]; h0 = R['upperarm_' + s]; yc0 = PI(zr, yr)(h0[2]); at = np.array([h0[0] * SIZE, yc0 + (h0[1] - yc0) * SIZE + fd(h0[2]), fz(h0[2])]); d = A['upperarm_' + s] - at; g = np.clip((V[:, 0] * sx - .03) / (.156 - .03), 0, 1); out += c[:, None] * (T + d * g[:, None])
    for k, m in Mx.items():
        if m is None: continue
        h0, h1, M = m; out += B[k][:, None] * ((V - h0) @ M.T + h1)
    return dict(V=out, B=B, R=R, A=A, J0=J)


if __name__ == '__main__':
    import sys
    R = reom(); f = fit(); np.save('work/fit.npy', f, allow_pickle=True); V = f['V']; J = joints(V); print('foot points', J['foot.L_tail'] - J['shin.L_tail'])
    if len(sys.argv) > 1: sys.exit()
    print('height', V[:, 2].max().round(3), 'sole', V[:, 2].min().round(3)); J = joints(V)
    for k in ('eye.L_head', 'chin_head', 'upper_arm.L_head', 'forearm.L_tail', 'thigh.L_tail', 'shin.L_tail'): print(k, J[k].round(3))
    clear(); o = mesh('m', V, R['F'], R['mi'], R['uv'], skin_mats('4K', .72, .0016, (.90, .91, .82))); s = o.modifiers.new('s', 'SUBSURF'); s.render_levels = 2; studio(1.3, .16); floor((.12, .11, .10)); fs = []
    for i, az in enumerate((0, 40, 90, 180)): fs.append(shot('out/b_%d.jpg' % i, az, (0, 0, .95), 4.6, 85, (460, 860), 20))
    sheet(fs, 'out/b.jpg', 4)
