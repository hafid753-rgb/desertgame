"""The backpack: welded tube frame, canvas bag, lid with a salvaged solar panel, bedroll, rope, flask, shoulder straps. python3 pack.py -> work/pack.npy"""
import sys, os
from lib import *
import cloth as C, vol
from kitlib import *
f = np.load('work/fit.npy', allow_pickle=True).item(); V, A = f['V'], f['A']; R = reom(); clear(); parts = []; L3 = A3; COAT, SH = [np.load('work/%s.npy' % n, allow_pickle=True).item() for n in ('coat', 'shirt')]
def put(p, **kw):
    for q in (p if isinstance(p, list) else [p]): parts.append(tag(q, **kw))
tr_ = lambda g, k: dict(V=g['V'], F=[list(map(int, q)) for q in g['F'] if k(g['V'][q].mean(0))])
trunk = Surf(tr_(COAT, lambda p: abs(p[0]) < .24 and p[2] > .55), tr_(SH, lambda p: abs(p[0]) < .20)); bk = lambda x, z: trunk.ray(L3(x, .5, z), (0, -1, 0), .7)[0]
zs = np.linspace(1.06, 1.50, 12); yb = np.array([max(bk(x, z)[1] for x in (-.115, -.06, 0, .06, .115) if bk(x, z) is not None) for z in zs]); lean = np.polyfit(zs, yb, 1); off = max(yb - np.polyval(lean, zs)); Y = lambda z: np.polyval(lean, z) + off; print('>> back line', lean, off, yb.round(3)); S = np.sign
UP = nrm(L3(0, lean[0], 1)); BK = nrm(np.cross(L3(1, 0, 0), UP)); BK = BK if BK[1] > 0 else -BK; O = L3(0, Y(1.27), 1.27); M = np.stack([L3(1, 0, 0), UP, BK], 1); W = lambda q: np.asarray(q, float) @ M.T + O          # local: x his left, y up, z away from his back
# ------------------------------------------------------------------ frame
fx, r_ = .118, .0085
left = spline(np.array([[fx, -.262, .040], [fx, -.225, .022], [fx, -.10, .020], [fx, .06, .022], [fx, .20, .022], [fx * .97, .262, .026], [fx * .80, .292, .032], [fx * .45, .304, .036], [0, .306, .037]]), .010); full = np.r_[left, (left * [-1, 1, 1])[::-1][1:]]; put(tube(W(full), r_, 14), mat='Frame', part='frame', bone='pack')
for y in (-.235, -.07, .115, .235): zc = np.interp(y, left[:, 1][:len(left) // 2 + 4], left[:, 2][:len(left) // 2 + 4]); q = np.stack([np.linspace(-fx, fx, 24), np.full(24, y), zc + .012 * (1 - np.linspace(-1, 1, 24) ** 2)], 1); put(tube(W(q), .0068, 12), mat='Frame', part='frame_bar', bone='pack')
for y in (-.235, -.07, .115, .235):
    for sx in (-1, 1): zc = np.interp(y, left[:, 1][:len(left) // 2 + 4], left[:, 2][:len(left) // 2 + 4]); t = np.arange(18) / 18 * 2 * np.pi; put(tube(W(np.stack([np.full(18, sx * (fx - .0085)), y + .0078 * np.cos(t), zc + .0078 * np.sin(t)], 1)), .0021 + .0005 * np.sin(5 * t), 6, True), mat='Frame', part='weld', bone='pack')
# two webbing bands across the frame keep it off his back
for y, w in ((-.155, .050), (.040, .050)): q = np.stack([np.linspace(-fx - .004, fx + .004, 26), np.full(26, y), .0085 + .004 * np.linspace(-1, 1, 26) ** 2], 1); put(strap(W(q), np.repeat(-BK[None], 26, 0), np.repeat(UP[None], 26, 0), w, .0032), mat='Webbing', part='back_band', bone='pack')
# ------------------------------------------------------------------ the bag: a sewn box, filled and let go under its straps
import stuffed
w, h, d = .262, .332, .138; bc = L3(0, -.005, .040 + d / 2); B, F = stuffed.fill(w, h, d, 36, grow=.045); B = B + bc; y_ = (B[:, 1] - bc[1]) / (h / 2); B[:, 2] += .012 * (1 - y_) * .5 * np.clip((B[:, 2] - .06) / .13, 0, 1) - .010 * ss(y_, .3, 1.1) * np.clip((B[:, 2] - .06) / .13, 0, 1); B[:, 2] = np.maximum(B[:, 2], .034); print('>> bag', B.min(0).round(3), B.max(0).round(3)); BF = [list(map(int, q)) for q in F]; put(dict(V=W(B), F=fix(B, BF), loc=B), mat='Canvas', part='bag', bone='pack'); bag = Surf(dict(V=B, F=fix(B, BF)))
def on(x, y, r=.45): return bag.ray(L3(x, y, r), (0, 0, -1), .5)
# seam cords along the bag's front edges
for sx in (-1, 1):
    q = []
    for y in np.linspace(-.165, .155, 40):
        best = None
        for x in np.linspace(.09, .165, 40):
            hit, n = on(sx * x, y)
            if hit is not None and n[2] > .45: best = hit
        if best is not None: q.append(best)
    q = np.array(q); q = np.stack([GF1(q[:, k]) if False else np.convolve(np.pad(q[:, k], 3, 'edge'), np.ones(7) / 7, 'valid') for k in range(3)], 1); put(tube(W(q + [sx * .0005, 0, .0005]), .0021, 7), mat='Canvas', part='piping', bone='pack')
# ------------------------------------------------------------------ lid: a cloth cap let down over the bag
nu, nv = 45, 40; u = np.linspace(-1, 1, nu); ztop = np.array([max((bag.ray(L3(x, .45, z), (0, -1, 0), .5)[0] or [0])[1] if False else (lambda t: t[1] if t is not None else 0)(bag.ray(L3(x, .45, z), (0, -1, 0), .5)[0]) for x in (-.09, 0, .09)) for z in (.06, .11, .16)]).max(); zf = max((lambda t: t[2] if t is not None else 0)(on(x, y)[0]) for x in (-.09, 0, .09) for y in (.0, .05, .10)); prof = spline(np.array([[ztop + .004, .030, 0], [ztop + .009, .060, 0], [ztop + .009, .120, 0], [ztop + .002, zf - .022, 0], [ztop - .020, zf + .002, 0], [ztop - .050, zf + .010, 0], [ztop - .100, zf + .012, 0]]), .002); idx = np.linspace(0, len(prof) - 1, nv).astype(int); G = np.zeros((nv, nu, 3))
for i, k in enumerate(idx):
    t = i / (nv - 1); y, z = prof[k][:2]; side = np.clip((np.abs(u) - .80) / .20, 0, 1) ** 2; G[i] = np.stack([u * (.150 + .002 * t) * (1 - .04 * side), y - side * .046 * (1 - ss(t, .40, .62)) - .012 * ss(t, .85, 1) * (1 - np.abs(u) ** 3), z - side * .034 * ss(t, .40, .62)], 1)
LV = G.reshape(-1, 3); LF = [[i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j] for i in range(nv - 1) for j in range(nu - 1)]; q = LV[LF[len(LF) // 3]]; LF = LF if np.cross(q[1] - q[0], q[2] - q[0]) @ (q.mean(0) - bc) > 0 else [k[::-1] for k in LF]
lo = C.obj('lid', W(LV), LF); bo = C.obj('bagc', W(B), fix(W(B), BF)); C.collider(bo, .003); T2 = np.repeat(np.linspace(0, 1, nv), nu); U2 = np.tile(u, nv); pin = np.maximum((T2 < .10) * 1.0, np.exp(-((np.abs(U2) - .53) / .06) ** 2 - ((T2 - 1) / .05) ** 2)); r = np.random.default_rng(2); pat = LV + np.stack([U2 * .010, 0 * U2, 0 * U2], 1); pat[:, 1] -= .012 * ss(T2, .5, 1); C.drape(lo, pin, .006, 40, stiff=30, bend=1.6, mass=.35, pattern=W(pat), quality=6, self_dist=0, grow_group=np.clip(.6 + .4 * np.sin(U2 * 7 + T2 * 9) * np.sin(T2 * 13 + 1), 0, 1)); G = ((C.verts(lo) - O) @ M).reshape(nv, nu, 3)
for q in (lo, bo): bpy.data.objects.remove(q)
g = shell(W(G), .0034); put(dict(V=g['V'], F=fix(g['V'], g['F']), st=g['st'], loc=np.r_[G.reshape(-1, 3), G.reshape(-1, 3)]), mat='Canvas2', part='lid', bone='pack_top'); rim = resample(np.r_[g['rim'], g['rim'][:1]], .006); put(tube(rim[:-1], .0024, 7, True), mat='Leather', part='lid_edge', bone='pack_top')
lid = Surf(dict(V=G.reshape(-1, 3), F=[[i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j] for i in range(nv - 1) for j in range(nu - 1)])); both = Surf(dict(V=B, F=BF), dict(V=G.reshape(-1, 3), F=[[i * nu + j, i * nu + j + 1, (i + 1) * nu + j + 1, (i + 1) * nu + j] for i in range(nv - 1) for j in range(nu - 1)]))
for x in (-.078, .078):                                                   # lid straps down to buckles on the bag
    q = []
    for y in np.linspace(.112, -.060, 24): hit, n = both.ray(L3(x, y, .45), (0, 0, -1), .5); q.append(hit)
    p, n, s_ = lay(both, q, .024, .0052, .008, False, 16); n = np.where((n[:, 2] < 0)[:, None], -n, n); s_ = nrm(np.cross(nrm(np.gradient(p, axis=0)), n)); put(strap(W(p), n @ M.T, s_ @ M.T, .024, .0030), mat='Leather', part='lid_strap', bone='pack'); k = int(len(p) * .70); put(buckle(W(p[k] + n[k] * .004), (p[k + 1] - p[k - 1]) @ M.T, n[k] @ M.T, .036, .026, .0021), mat='Brass', part='lid_buckle', bone='pack')
    for t_ in (.80, .87, .94): k = int(len(p) * t_); put(rivet(W(p[k] + n[k] * .003), n[k] @ M.T, .0022, .0008, 8), mat='Brass', part='lid_hole', bone='pack')
# ------------------------------------------------------------------ pocket low on the bag
pk = L3(0, -.105, 0); hit, n = on(0, -.105); pw, ph, pd = .118, .118, .036; zb = max(on(x, y)[0][2] for x in (-.04, 0, .04) for y in (-.14, -.10, -.06)); Pp, Fp = block((pw / 2, ph / 2, pd / 2), 16, 6.5); Pp[:, 2] += np.sign(Pp[:, 2]) * .004 * (1 - (Pp[:, 0] / (pw / 2)) ** 2) + .0018 * np.sin(Pp[:, 1] * 130) * np.sin(Pp[:, 0] * 60 + 1) * (Pp[:, 2] > 0); Pp = Pp + [0, -.105, zb + pd / 2 - .008]; put(dict(V=W(Pp), F=Fp, loc=Pp), mat='Canvas', part='pocket', bone='pack')
fl_ = np.zeros((14, 15, 3)); uu = np.linspace(-1, 1, 15); fp = spline(np.array([[-.043, zb - .004, 0], [-.041, zb + .014, 0], [-.045, zb + pd - .002, 0], [-.062, zb + pd + .004, 0], [-.092, zb + pd + .0055, 0]]), .001)
for i, k in enumerate(np.linspace(0, len(fp) - 1, 14).astype(int)): t = i / 13; fl_[i] = np.stack([uu * (pw / 2 + .003), fp[k, 0] - .009 * ss(t, .75, 1) * (1 - uu ** 2), fp[k, 1] - .004 * np.abs(uu) ** 5 * ss(t, .3, .6)], 1)
gg = shell(W(fl_), .0028); put(dict(V=gg['V'], F=fix(gg['V'], gg['F']), st=gg['st']), mat='Canvas', part='pocket_flap', bone='pack'); put(rivet(W(L3(0, -.092, zb + pd + .0052)), BK, .0068, .0040, 16), mat='Brass', part='pocket_snap', bone='pack')
# a sewn-on patch of other cloth
def patch(x0, y0, w0, h0, tilt, part, mat):
    n1, n2 = 11, 13; ct, st_ = np.cos(tilt), np.sin(tilt); Gp = np.zeros((n1, n2, 3)); rr = np.random.default_rng(int(abs(x0) * 1e4))
    for i, a in enumerate(np.linspace(-1, 1, n1)):
        for j, b in enumerate(np.linspace(-1, 1, n2)):
            q = (b * w0 / 2 + rr.normal() * .0006, a * h0 / 2 + rr.normal() * .0006); x, y = x0 + ct * q[0] - st_ * q[1], y0 + st_ * q[0] + ct * q[1]; hit, n = on(x, y); Gp[i, j] = (hit if hit is not None else L3(x, y, .15)) + L3(0, 0, .0016)
    g_ = shell(W(Gp), .0014); put(dict(V=g_['V'], F=fix(g_['V'], g_['F']), st=g_['st']), mat=mat, part=part, bone='pack')
    e_ = resample(np.r_[g_['rim'], g_['rim'][:1]], .004); cc = e_.mean(0); e2 = cc + (e_ - cc) * .90 + BK * .0006; put(stitches(e2, np.repeat(BK[None], len(e2), 0), .0085, .0056, .0009), mat='Thread', part=part + '_thread', bone='pack')
patch(-.118 + .075, .055, .060, .052, .10, 'patch1', 'Patch')
# ------------------------------------------------------------------ solar panel on the lid
c_, n_ = lid.ray(L3(0, .60, .125), (0, -1, 0), .7); hit2, n2 = lid.ray(L3(0, .6, .165), (0, -1, 0), .7); hit1, _ = lid.ray(L3(0, .6, .075), (0, -1, 0), .7); du_ = nrm(hit2 - hit1); nn_ = nrm(np.cross(du_, L3(1, 0, 0))); nn_ = nn_ if nn_[1] > 0 else -nn_; pc = (hit1 + hit2) / 2 + nn_ * .0165; PM = np.stack([L3(1, 0, 0), du_, nn_], 1); q4 = lambda q: W(np.asarray(q) @ PM.T + pc); sw, sh_ = .196, .118
Pb, Fb = block((sw / 2 - .003, sh_ / 2 - .003, .0030), 4, 14.0); put(dict(V=q4(Pb), F=Fb, loc=Pb), mat='Solar', part='solar', bone='pack_top')
for (x0, y0), (x1, y1) in ((((-1, -1), (1, -1))), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
    a_, b_ = L3(x0 * sw / 2, y0 * sh_ / 2, 0), L3(x1 * sw / 2, y1 * sh_ / 2, 0); dd = nrm(b_ - a_); nx = L3(0, 0, 1); q = np.stack([a_ - dd * .004, a_, (a_ + b_) / 2, b_, b_ + dd * .004]); t_ = strip(q, np.repeat(nx[None], 5, 0), np.repeat(np.cross(dd, nx)[None], 5, 0), .009, .009); t_['V'] = q4(t_['V'] - [0, 0, .0045]); put(t_, mat='Steel', part='solar_frame', bone='pack_top')
for x in (-.082, .082):
    for y in (-.047, .047): put(rivet(q4(L3(x, y, .0040)), nn_ @ M.T, .0036, .0018, 10), mat='Steel', part='solar_screw', bone='pack_top')
q = spline(np.array([q4(L3(-.092, .02, -.001)), q4(L3(-.108, .010, -.004)), W(L3(-.150, .175, .120)), W(L3(-.156, .120, .110)), W(L3(-.150, .06, .10)), W(L3(-.138, .03, .10))]), .006); put(tube(q, .0026, 8), mat='Cable', part='cable', bone='pack_top')
# ------------------------------------------------------------------ bedroll under the bag
br, bl, by, bz = .062, .400, -.262, .110; ns, nph = 74, 44; sx_ = np.linspace(-1, 1, ns); ph = np.arange(nph) / nph * 2 * np.pi; rr = np.random.default_rng(5); no = [(rr.uniform(1, 5), rr.integers(1, 5), rr.uniform(0, 6)) for _ in range(9)]; Vb = []
for s in sx_:
    x = s * bl / 2; pin_ = sum(np.exp(-((x - x0) / .016) ** 2) for x0 in (-.098, .098)); R0 = br * (1 + .030 * sum(np.sin(a * s * 3 + b * ph + c) for a, b, c in no) / 5) - pin_ * .010 + .003 * np.cos(ph * 7 + 2) * np.exp(-((abs(x) - .098) / .05) ** 2); R0 = R0 * (1 - .10 * ss(abs(s), .93, 1.0)); step_ = .0045 * (1 - ss((ph - 1.1) % (2 * np.pi), 0, .16)); R0 = R0 + step_ * (1 - pin_ * .6); Vb.append(np.stack([np.full(nph, x) + .004 * np.sin(ph * 2 + s) * abs(s) ** 9 * np.sign(s), by + R0 * np.cos(ph) * .96, bz + R0 * np.sin(ph)], 1))
Vb = np.concatenate(Vb); Fb = [[i * nph + j, i * nph + (j + 1) % nph, (i + 1) * nph + (j + 1) % nph, (i + 1) * nph + j] for i in range(ns - 1) for j in range(nph)]
for e_, sg in ((0, -1), (ns - 1, 1)):                                      # rolled ends: a spiral
    ring0 = np.arange(nph) + e_ * nph; c0 = Vb[ring0].mean(0); prev = ring0
    for k in range(1, 12):
        f_ = 1 - k / 12.0; off_ = sg * (-.0035 + .0052 * np.abs(np.sin((k + ph / (2 * np.pi)) * np.pi * .75))); v = c0 + (Vb[ring0] - c0) * f_ * .97; v[:, 0] = c0[0] + off_; st0 = len(Vb); Vb = np.r_[Vb, v]; cur = np.arange(nph) + st0; Fb += [[prev[j], prev[(j + 1) % nph], cur[(j + 1) % nph], cur[j]][::-sg] for j in range(nph)]; prev = cur
    Vb = np.r_[Vb, [c0 + [sg * -.003, 0, 0]]]; Fb += [[prev[j], prev[(j + 1) % nph], len(Vb) - 1][::-sg] for j in range(nph)]
put(dict(V=W(Vb), F=fix(Vb, Fb), loc=Vb), mat='Blanket', part='bedroll', bone='bedroll'); roll = Surf(dict(V=Vb, F=fix(Vb, Fb)))
for x0 in (-.098, .098):
    q = []
    for t in np.radians(np.linspace(20, 340, 34)): d_ = L3(0, np.cos(t), np.sin(t)); hit, _ = roll.ray(L3(x0, by, bz) + d_ * .12, -d_, .12); q.append(hit)
    q = [L3(x0, by + .115, bz - .020)] + q[2:-2] + [L3(x0, by + .105, bz - .062)]; p, n, s_ = lay(roll, q, .022, .0018, .008, False, 12); put(strap(W(p), n @ M.T, s_ @ M.T, .022, .0028), mat='Leather', part='roll_strap', bone='bedroll'); k = int(len(p) * .36); put(buckle(W(p[k] + n[k] * .0035), (p[k + 1] - p[k - 1]) @ M.T, n[k] @ M.T, .032, .024, .0019), mat='Brass', part='roll_buckle', bone='bedroll')
# ------------------------------------------------------------------ rope on his right side, flask on his left
def strand(P, r, twist=.030, k=9): return tube(P, r, k)
rc = L3(-.172, .015, .105); pts = []; tn = 4.35; N = 420; t = np.linspace(0, tn * 2 * np.pi, N); rrg = np.random.default_rng(8); a0 = rrg.uniform(0, 6, 4); rad = .070 + .006 * np.sin(t * .37 + a0[0]) + .003 * np.sin(t * 2.1 + a0[1]); pts = np.stack([rc[0] - .010 + .019 * (t / t[-1] - .5) * 2 * .9 + .004 * np.sin(t * 1.3 + a0[2]), rc[1] + rad * 1.22 * np.cos(t), rc[2] + rad * .80 * np.sin(t)], 1)
pinch = np.exp(-((pts[:, 1] - (rc[1] + .078)) / .022) ** 2); pts[:, 0] = pts[:, 0] * (1 - .6 * pinch) + rc[0] * .6 * pinch; put(tube(W(resample(pts, .0055)), .0053, 9), mat='Rope', part='rope', bone='pack'); wr = np.linspace(0, 5.6 * 2 * np.pi, 170); q = np.stack([rc[0] - .004 + .0185 * np.cos(wr), rc[1] + .066 + .026 * wr / wr[-1], rc[2] + .0165 * np.sin(wr)], 1); put(tube(W(q), .0050, 9), mat='Rope', part='rope_wrap', bone='pack'); lp = spline(np.array([[rc[0], rc[1] + .088, rc[2]], [rc[0] + .012, rc[1] + .125, rc[2] - .010], [-.135, .165, .080], [-.120, .150, .050]]), .006); put(tube(W(lp), .0050, 9), mat='Rope', part='rope_loop', bone='pack')
fc = L3(.176, -.070, .105); pr = [(.0008, -.105), (.030, -.105), (.0352, -.1015), (.0362, -.094), (.0362, .050), (.0350, .062), (.0290, .074), (.0215, .080), (.0205, .083), (.0205, .088), (.0240, .0885), (.0243, .112), (.0225, .1155), (.0008, .116)]; lt = lathe(pr, L3(0, 0, 0), (0, 1, 0), (0, 0, 1), 36); fv_ = lt['V']; fv_ = fv_ - [0, 0, 0]; dn = np.exp(-((fv_[:, 1] + .01) / .03) ** 2 - ((np.arctan2(fv_[:, 0], fv_[:, 2]) - 1.2) / .5) ** 2) * .0035; rad_ = np.maximum(np.hypot(fv_[:, 0], fv_[:, 2]), 1e-6); fv_[:, 0] -= fv_[:, 0] / rad_ * dn; fv_[:, 2] -= fv_[:, 2] / rad_ * dn; put(dict(V=W(fv_ + fc), F=fix(fv_, lt['F']), loc=fv_), mat='Flask', part='flask', bone='pack')
sk = lathe([(.0378, -.030), (.0385, -.034), (.0400, -.060), (.0398, -.098), (.0370, -.110), (.0290, -.1135), (.0008, -.114)], L3(0, 0, 0), (0, 1, 0), (0, 0, 1), 32); sk['V'] = sk['V'] * (1 + .02 * np.sin(np.arctan2(sk['V'][:, 0], sk['V'][:, 2]) * 5 + 1)[:, None] * np.array([1, 0, 1])); put(dict(V=W(sk['V'] + fc), F=fix(sk['V'], sk['F'][::-1])), mat='Canvas2', part='flask_pocket', bone='pack'); t = np.arange(32) / 32 * 2 * np.pi; put(strap(W(np.stack([.0368 * np.cos(t), 0 * t + .030, .0368 * np.sin(t)], 1) + fc), np.stack([np.cos(t), 0 * t, np.sin(t)], 1) @ M.T, np.repeat(UP[None], 32, 0), .018, .0022, True), mat='Leather', part='flask_strap', bone='pack')
# ------------------------------------------------------------------ shoulder straps, over the coat
for sx in (1, -1):
    top = W(L3(sx * .072, .222, .030)); q = [top]
    for x, y0 in ((.078, .10), (.082, .06), (.086, .02), (.090, -.02)): hit, n = trunk.ray(L3(sx * x, y0, 1.75), (0, 0, -1), .5); q.append(hit)
    for x, z in ((.095, 1.440), (.102, 1.400), (.109, 1.350), (.118, 1.300), (.132, 1.250)): hit, n = trunk.ray(L3(sx * x, -.5, z), (0, 1, 0), .7); q.append(hit)
    q = [k for k in q if k is not None]; p, n, s_ = lay(trunk, q, .046, .0028, .010, False, 34); put(strap(p, n, s_, .050, .0095, wmul=1 - .30 * ss(np.linspace(0, 1, len(p)), .86, 1)), mat='Canvas', part='pad_' + 'rl'[sx > 0], bone='strap_' + 'rl'[sx > 0], path=(p, n, s_)); e = p[-1]; T_ = nrm(p[-1] - p[-3])
    q2 = [e - T_ * .030 + n[-1] * .009, e + n[-1] * .004]
    for a_, z in ((62, 1.205), (78, 1.180), (95, 1.150), (112, 1.115), (130, 1.075)): t = np.radians(a_ * sx); d_ = L3(np.sin(t), -np.cos(t), 0); hit, _ = trunk.ray(L3(0, .012, z) + d_ * .34, -d_, .34); q2.append(hit)
    q2.append(W(L3(sx * .118, -.215, .030))); p2, n2, s2 = lay(trunk, q2, .024, .0024, .010, False, 26); put(strap(p2, n2, s2, .025, .0026), mat='Webbing', part='web_' + 'rl'[sx > 0], bone='strap_' + 'rl'[sx > 0]); put(buckle(p2[3] + n2[3] * .004, p2[4] - p2[2], n2[3], .038, .026, .0024), mat='Steel', part='web_buckle', bone='strap_' + 'rl'[sx > 0])
    if sx > 0: PL = (p, n)
    else: PR = (p, n)
z = 1.292; a, b = PL[0][np.argmin(abs(PL[0][:, 2] - z) + (PL[0][:, 1] > 0) * 9)], PR[0][np.argmin(abs(PR[0][:, 2] - z) + (PR[0][:, 1] > 0) * 9)]; q = [a + L3(0, -.008, 0)]
for x in np.linspace(.07, -.07, 7): hit, _ = trunk.ray(L3(x, -.5, z), (0, 1, 0), .7); q.append(hit)
q.append(b + L3(0, -.008, 0)); p, n, s_ = lay(trunk, q, .020, .0040, .008, False, 40); put(strap(p, n, s_, .020, .0024), mat='Webbing', part='sternum', bone='chest'); k = len(p) // 2; put(buckle(p[k] + n[k] * .003, p[k + 1] - p[k - 1], n[k], .030, .034, .0022), mat='Steel', part='sternum_buckle', bone='chest')
for p in parts: p['F'] = fix(p['V'], p['F'])                             # the pack's own axes are mirrored: turn the faces out again
np.save('work/pack.npy', dict(parts=parts, M=M, O=O), allow_pickle=True); print('DONE pack', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts')
if len(sys.argv) < 2:
    clear(); sys.path.insert(0, '.'); import view
    COL = dict(Leather=(.26, .15, .08, 1), Canvas=(.36, .33, .24, 1), Canvas2=(.30, .29, .22, 1), Patch=(.42, .22, .12, 1), Thread=(.7, .65, .5, 1), Steel=(.42, .42, .43, 1), Brass=(.55, .42, .2, 1), Webbing=(.24, .22, .16, 1), Rope=(.55, .45, .28, 1), Frame=(.22, .27, .22, 1), Solar=(.03, .05, .12, 1), Cable=(.05, .05, .05, 1), Blanket=(.42, .25, .16, 1), Flask=(.45, .46, .47, 1))
    view.mesh('body', V, R['F'], (.5, .35, .26, 1)); view.mesh('coat', COAT['V'], COAT['F'].tolist(), (.42, .36, .28, 1)); view.mesh('sh', SH['V'], SH['F'].tolist(), (.46, .45, .42, 1))
    for i, q in enumerate(parts): view.mesh('p%d' % i, q['V'], q['F'], COL[q['mat']])
    v = [(180, 1.27, .80), (130, 1.27, .80), (90, 1.27, .80), (0, 1.27, .80), (225, 1.27, .80), (270, 1.27, .80)]; bpy.context.scene.display.shading.show_specular_highlight = False; view.shots('out/pk', v, (700, 640)); sheet(['out/pk_%d.jpg' % i for i in range(6)], 'out/pk.jpg', 3)
