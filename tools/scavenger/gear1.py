"""Goggles, gloves, tape, wraps, knee guard. python3 gear1.py -> work/gear1.npy"""
import sys
from lib import *
import cloth as C, vol
from kitlib import *
f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; J = joints(V); R = reom(); clear(); rig = np.load('work/rig.npy', allow_pickle=True).item(); parts = []
put = lambda p, **kw: parts.extend([tag(q, **kw) for q in p]) if isinstance(p, list) else parts.append(tag(p, **kw))
skinF = [q for q, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)]; body = C.obj('b', V, skinF); C.subdiv(body, 2); BV, BN, BF = C.verts(body), C.norms(body), [list(p.vertices) for p in body.data.polygons]
from scipy.spatial import cKDTree
nn_ = cKDTree(V).query(BV, k=4); w4 = 1 / (nn_[0] + 1e-4); w4 /= w4.sum(1, keepdims=True); W = {k: (B[k][nn_[1]] * w4).sum(1) for k in B}; skin = dict(V=BV, F=BF)
# ---------------------------------------------------------------- goggles, pushed up on the brow
sk = Surf(skin); e = J['eye.L_head']; zg = e[2] + .066; fr, fnn = sk.ray(A3(0, -.4, zg), (0, 1, 0), .6); up_ = nrm(A3(0, fnn[2] * -1 * -fnn[1] * 0 - fnn[2] * fnn[1] * 0 + .0, 1)); tilt = nrm(A3(0, -1, .52)); u0 = nrm(np.cross(A3(1, 0, 0), tilt)) * -1; u0 = u0 if u0[2] > 0 else -u0; cups = {}
for sx in (1, -1):
    ax = nrm(tilt + A3(sx * .30, 0, 0)); h, hn = sk.ray(A3(sx * .0335, 0, zg) + ax * .3, -ax, .5); c = h + ax * .004; cups[sx] = (c, ax)
    put(lathe([(.0245, -.004), (.0300, -.0055), (.0335, -.0020), (.0325, .0025), (.0295, .0060), (.0282, .0080)], c, ax, u0, 44), mat='Rubber', part='gog_pad', bone='head')
    put(lathe([(.0282, .0065), (.0290, .0072), (.0290, .0100), (.0276, .0112), (.0272, .0190), (.0282, .0200), (.0300, .0210), (.0304, .0225), (.0304, .0275), (.0296, .0290), (.0268, .0292), (.0258, .0282), (.0256, .0262)], c, ax, u0, 44), mat='Steel', part='gog_cup', bone='head')
    put(lathe([(.0258, .0268), (.0215, .0282), (.0150, .0294), (.0075, .0301), (.00001, .0303)], c, ax, u0, 44), mat='Lens', part='gog_lens', bone='head')
    x_ = nrm(np.cross(u0, ax))
    for k in range(3):                                         # vents and the strap's lug
        a = np.radians(60 + k * 30); put(tube(np.array([c + ax * .0148 + (np.cos(a) * u0 + np.sin(a) * x_ * sx) * r_ for r_ in (.0268, .0292)]), .0021, 10), mat='Brass', part='gog_vent', bone='head')
    out = x_ if x_[0] * sx > 0 else -x_; lug = c + ax * .010 + out * .031; put(buckle(lug, out, ax, .030, .013, .0017, prong=False), mat='Steel', part='gog_lug', bone='head'); cups[sx] = (c, ax, lug, out)
br = spline([cups[1][0] + cups[1][1] * .013 - cups[1][3] * .0275, (cups[1][0] + cups[-1][0]) / 2 + tilt * .0155, cups[-1][0] + cups[-1][1] * .013 - cups[-1][3] * .0275], .003); put(strap(br, np.repeat(tilt[None], len(br), 0), np.repeat(u0[None], len(br), 0), .010, .0028), mat='Leather', part='gog_bridge', bone='head')
hd = dict(V=BV + BN * (.0055 * ss(BV[:, 2], e[2] + .02, e[2] + .05))[:, None], F=BF); hs = Surf(hd); pts = [cups[1][2] + cups[1][3] * .004]
for a in np.radians(np.linspace(62, 298, 22)):
    zz = np.interp(abs(np.degrees(a) - 180), [0, 60, 118], [e[2] + .010, e[2] + .034, pts[0][2] - .004]); d = A3(np.sin(a), -np.cos(a), 0); h, _ = hs.ray(A3(0, .045, zz) + d * .3, -d, .4); pts.append(h)
pts.append(cups[-1][2] + cups[-1][3] * .004); p, n, s = lay(hs, pts, .024, .0010, .006, tight=26); put(strap(p, n, s, .024, .0020), mat='Webbing', part='gog_strap', bone='head', path=(p, n, s))
for k in (int(len(p) * .16), int(len(p) * .84)): put(buckle(p[k] + n[k] * .003, p[k + 1] - p[k - 1], n[k], .029, .012, .0014), mat='Steel', part='gog_slide', bone='head')
# ---------------------------------------------------------------- hands
for s_, sx in (('l', 1), ('r', -1)):
    hw = sum(W[k] for k in W if k.endswith('_' + s_) and k.startswith(('hand', 'thumb', 'index', 'middle', 'ring', 'pinky', 'lowerarm'))); ea, ha = A['lowerarm_' + s_], A['hand_' + s_]; ax = nrm(ha - ea); La = np.linalg.norm(ha - ea); ta = (BV - ea) @ ax / La; sel = (hw > .5) & (ta > .70); T = np.array([[q[0], q[i], q[i + 1]] for q in BF if sel[q].all() for i in range(1, len(q) - 1)]); s_f = (ta - .885) * La; cuts = []
    for fi in ('thumb', 'index', 'middle', 'ring', 'pinky'):
        a0, a1 = A['%s_0%d_%s' % (fi, 2 if fi == 'thumb' else 1, s_)], A['%s_0%d_%s' % (fi, 3 if fi == 'thumb' else 2, s_)]; d = nrm(a1 - a0); Lf = np.linalg.norm(a1 - a0); fw = sum(W['%s_0%d_%s' % (fi, i, s_)] for i in (1, 2, 3)); q = (Lf * (.52 if fi == 'thumb' else .66)) - (BV - a0) @ d; s_f = np.where(fw > .45, np.minimum(s_f, q), s_f); cuts.append((a0 + d * Lf * (.52 if fi == 'thumb' else .66), d))
    GV = BV + BN * (.0013 + .0006 * np.sin(BV @ A3(700, 400, 900)) * 0)[..., None] if False else BV + BN * .0015; gv, gf = vol.clip(GV, T, s_f); gv, gf = vol.biggest(gv, gf); g = dict(V=gv, F=gf.tolist()); put(dict(g), mat='Glove', part='glove', bone='skin', side=s_)
    ed = {}
    for t in gf:
        for i in range(3): k = (min(t[i], t[(i + 1) % 3]), max(t[i], t[(i + 1) % 3])); ed[k] = ed.get(k, 0) + 1
    nb = {}
    for (a, b), c_ in ed.items():
        if c_ == 1: nb.setdefault(a, []).append(b); nb.setdefault(b, []).append(a)
    seen = set()
    for a in nb:
        if a in seen: continue
        l = [a]; seen.add(a)
        while True:
            nx = [b for b in nb[l[-1]] if b not in seen]
            if not nx: break
            l.append(nx[0]); seen.add(nx[0])
        if len(l) > 14:
            rp = resample(np.r_[gv[l], gv[l][:1]], .0035)[:-1]; rp = np.stack([np.real(np.fft.ifft(np.fft.fft(rp[:, k]) * (abs(np.fft.fftfreq(len(rp)) * len(rp)) < 7))) for k in range(3)], 1); put(tube(rp, .0011, 6, True), mat='Glove', part='glove_hem', bone='skin', side=s_)
    gs = Surf(g, dict(V=BV + BN * .0002, F=[q for q in BF if sel[q].all()])); nothumb = Surf(dict(V=GV, F=[q for q in BF if sel[q].all() and sum(W['thumb_0%d_%s' % (i, s_)][q].mean() for i in (1, 2, 3)) < .25]))
    k1 = (A['index_01_' + s_] + A['pinky_01_' + s_]) / 2; pn = nrm(np.cross(A['index_01_' + s_] - ha, A['pinky_01_' + s_] - ha))
    put(rag(wind(nothumb, [ha + (k1 - ha) * .60, ha + (k1 - ha) * .88], 2.6, .019, .0008, pn, 1.0, wob=.0016, seed=3 + sx, mat='Tape', part='tape_palm', bone='skin', side=s_), .0006, 1)); put(rag(wind(nothumb, [ea + (ha - ea) * .90, ha + (k1 - ha) * .13], 3.4, .021, .0008, pn, 2.0, wob=.002, seed=5 + sx, mat='Tape', part='tape_wrist', bone='skin', side=s_), .0006, 2))
    for fi, on in (('index', 1), ('middle', s_ == 'l'), ('ring', s_ == 'r')):
        if not on: continue
        a1, a2 = A['%s_02_%s' % (fi, s_)], A['%s_03_%s' % (fi, s_)]; a0 = A['%s_01_%s' % (fi, s_)]; fw = sum(W['%s_0%d_%s' % (fi, i, s_)] for i in (1, 2, 3)); fs = Surf(dict(V=GV, F=[q for q in BF if fw[q].min() > .5])); put(rag(wind(fs, [a0 + (a1 - a0) * .72, a1 + (a2 - a1) * .62], 2.7, .0125, .0006, pn, .5, step=.004, far=.03, wob=.0008, seed=9 + sx, mat='Tape', part='tape_finger', bone='skin', side=s_), .0004, 3))
np.save('work/gear1.npy', parts, allow_pickle=True); print('DONE gear1', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts')
if len(sys.argv) < 2:
    clear(); sys.path.insert(0, '.'); import view
    col = dict(Rubber=(.10, .10, .10, 1), Steel=(.45, .45, .46, 1), Lens=(.45, .24, .05, 1), Brass=(.6, .45, .2, 1), Leather=(.30, .17, .09, 1), Webbing=(.28, .25, .18, 1), Glove=(.20, .15, .11, 1), Tape=(.62, .58, .50, 1))
    view.mesh('body', BV, BF, (.55, .38, .28, 1))
    for i, p in enumerate(parts): view.mesh('p%d' % i, p['V'], p['F'], col[p['mat']])
    sc = bpy.context.scene; view.shots('out/g1', [(0, e[2] + .01, .34), (50, e[2] + .01, .34), (150, e[2] + .01, .34)], (640, 640))
    cam = bpy.data.objects['vc']
    from mathutils import Vector
    for i, (s_, d) in enumerate((('l', (.5, -.75, .45)), ('l', (-.9, .2, .5)), ('r', (-.5, -.75, .45)))):
        t = Vector(A['hand_' + s_] * .45 + A['middle_02_' + s_] * .55); cam.location = t + Vector(d) * 2; cam.rotation_euler = (t - cam.location).to_track_quat('-Z', 'Y').to_euler(); cam.data.ortho_scale = .30; sc.render.filepath = 'out/g1_%d.jpg' % (3 + i); bpy.ops.render.render(write_still=True)
    sheet(['out/g1_%d.jpg' % i for i in range(6)], 'out/g1.jpg', 3)
