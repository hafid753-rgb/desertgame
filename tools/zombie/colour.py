"""Dead skin and ruined cloth, painted per texel in the bind pose, in real millimetres.
python3 colour.py <scavenger pipeline dir> [worker|guard] [skin] [cloth]
-> <dir>/work/zt_<name>_<sheet>_{c,n,r}.png (colour, OpenGL normal, occlusion/roughness); cloth's colour has the tears in its alpha"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN)
import numpy as np
from numba import njit, prange
from PIL import Image
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as EDT, zoom
from scipy.spatial import cKDTree
from embreex import rtcore_scene as rtcs; from embreex.mesh_construction import TriangleMesh
import noise3 as nz, tatter as TT
Image.MAX_IMAGE_PIXELS = None; t0 = time.time(); log = lambda *a: print('>>', *a, round(time.time() - t0, 1), 's', flush=True); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); ss = TT.ss
T = '/home/claude/res/cmdb/characters/reom/textures/4K/' if os.path.isdir('/home/claude/res/cmdb') else 'res/cmdb/characters/reom/textures/4K/'
lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4); srgb = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12); V3 = lambda *a: np.array(a, np.float32)
R, A = ld('reom').item(), ld('fit').item()['A']; mi = np.asarray(R['mi']); st = np.cumsum([0] + [len(q) for q in R['F']])


@njit(cache=True)
def raster(P, n, tri, b1, b2, grow):
    for i in range(len(P)):
        x0, y0, x1, y1, x2, y2 = P[i, 0, 0], P[i, 0, 1], P[i, 1, 0], P[i, 1, 1], P[i, 2, 0], P[i, 2, 1]; d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(d) < 1e-9: continue
        for r in range(max(int(np.floor(min(y0, y1, y2) - .5)), 0), min(int(np.ceil(max(y0, y1, y2) + .5)) + 1, n)):
            for c in range(max(int(np.floor(min(x0, x1, x2) - .5)), 0), min(int(np.ceil(max(x0, x1, x2) + .5)) + 1, n)):
                px, py = c + .5, r + .5; u = ((px - x0) * (y2 - y0) - (x2 - x0) * (py - y0)) / d; v = ((x1 - x0) * (py - y0) - (px - x0) * (y1 - y0)) / d
                if u >= -grow and v >= -grow and u + v <= 1 + grow: tri[r, c] = i; b1[r, c] = u; b2[r, c] = v


class Sheet:
    """A map: for each texel where it lies on the body, and which way that faces."""
    def __init__(s, V, N, F, UV, n, Vd=None):              # UV: per corner; Vd: the points as posed (his snarl), for the open sky
        s.n = n; s.F, s.UV = F, UV; px = np.stack([UV[..., 0] * n, (1 - UV[..., 1]) * n], -1); tri = np.full((n, n), -1, np.int32); b1, b2 = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32); raster(px.astype(np.float64), n, tri, b1, b2, .02); s.mask = tri >= 0; i = EDT(~s.mask, return_distances=False, return_indices=True); s.pad = i; s.ix = np.nonzero(s.mask.ravel())[0]; t = tri.ravel()[s.ix]; u, v = b1.ravel()[s.ix], b2.ravel()[s.ix]; w = np.stack([1 - u - v, u, v], 1); s.tri = t; s.P = (V[F[t]] * w[..., None]).sum(1).astype(np.float32); s.N = nrm((N[F[t]] * w[..., None]).sum(1)).astype(np.float32); s.Pd = s.P if Vd is None else (Vd[F[t]] * w[..., None]).sum(1).astype(np.float32); s.Nd = s.N if Vd is None else nrm(np.cross(Vd[F[t, 1]] - Vd[F[t, 0]], Vd[F[t, 2]] - Vd[F[t, 0]])).astype(np.float32)
        if Vd is not None: k = np.sign((s.Nd * s.N).sum(1))[:, None]; s.Nd = nrm(.5 * s.Nd * k + .5 * s.N).astype(np.float32)
        p = V[F]; e1, e2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]; d1, d2 = UV[:, 1] - UV[:, 0], UV[:, 2] - UV[:, 0]; det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; det = np.where(abs(det) < 1e-12, 1e-12, det); X = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) / det[:, None]; Y = (e2 * d1[:, :1] - e1 * d2[:, :1]) / det[:, None]; s.sx = n / 1000 / np.maximum(np.linalg.norm(X, axis=1), 1e-6)[t]; s.sy = n / 1000 / np.maximum(np.linalg.norm(Y, axis=1), 1e-6)[t]       # texels per mm
    def take(s, img): return img.reshape(-1, img.shape[-1])[s.ix] if img.ndim == 3 else img.ravel()[s.ix]
    def put(s, v, fill=True):
        o = np.zeros((s.n * s.n,) + v.shape[1:], np.float32); o[s.ix] = v; o = o.reshape((s.n, s.n) + v.shape[1:]); return o[s.pad[0], s.pad[1]] if fill else o
    def relief(s, h_mm, base=None):
        """height in mm (per texel) -> normal map; base: tangent-space normals to add it to"""
        h = s.put(h_mm); gx = np.gradient(h, axis=1).ravel()[s.ix] * s.sx; gy = -np.gradient(h, axis=0).ravel()[s.ix] * s.sy; b = np.tile(V3(0, 0, 1), (len(gx), 1)) if base is None else base; return nrm(np.stack([b[:, 0] - gx, b[:, 1] - gy, np.maximum(b[:, 2], .08)], 1))


def save(a, p): Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save('work/zt_%s.png' % p, compress_level=1)
def tex(p, n, m='RGB'): return np.asarray(Image.open(T + p).convert(m).resize((n, n), Image.LANCZOS)).astype(np.float32) / 255
def to(c, col, a): return c + (np.asarray(col, np.float32) - c) * np.clip(a, 0, 1)[:, None]
def mul(c, col, a): return c * (1 + (np.asarray(col, np.float32) - 1) * np.clip(a, 0, 1)[:, None])
fb = lambda P, mm, o=4, s=1, **k: nz.fbm(P, mm, o, s, **k)
def vnorm(V, F): n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, k], n) for k in range(3)]; return nrm(N)
K = 96; i_ = np.arange(K) + .5; z_ = np.sqrt(1 - i_ / K); r_ = np.sqrt(i_ / K); a_ = i_ * 2.399963; HEMI = np.stack([r_ * np.cos(a_), r_ * np.sin(a_), z_], 1)
def sky(sc, P, N, far=.12, off=.0012):
    x = nrm(np.cross(N, np.where(np.abs(N[:, 2:3]) < .9, [[0, 0, 1.]], [[1., 0, 0]]))); y = np.cross(N, x); o = np.zeros(len(P), np.float32)
    for s in range(0, len(P), 8000): v = slice(s, s + 8000); D = (HEMI[None, :, :1] * x[v][:, None] + HEMI[None, :, 1:2] * y[v][:, None] + HEMI[None, :, 2:] * N[v][:, None]).reshape(-1, 3).astype(np.float32); O = np.repeat(P[v] + N[v] * off, K, 0).astype(np.float32); t = sc.run(O, D, dists=np.full(len(O), far, np.float32), query='DISTANCE').reshape(-1, K); o[v] = (np.minimum(t, far) / far).mean(1)
    return o
def ao(sc, S, far=.12):
    """Open sky on the sheet, worked out on every fourth texel each way."""
    r, c = S.ix // S.n, S.ix % S.n; m = (r % 4 == 1) & (c % 4 == 1); v = np.zeros((S.n // 4, S.n // 4), np.float32); w = np.zeros_like(v); v[r[m] // 4, c[m] // 4] = sky(sc, S.Pd[m].astype(float), S.Nd[m].astype(float), far); w[r[m] // 4, c[m] // 4] = 1; i = EDT(w == 0, return_distances=False, return_indices=True); v = G(v[i[0], i[1]], .8); return zoom(v, 4, order=1).ravel()[S.ix]


MEN = {'worker': dict(mel=.70, dead=(.95, .98, .78), tone=.74, grey=.70, seed=100, base=(.285, .280, .240), leg=(.060, .066, .080)),
       'guard': dict(mel=.92, dead=(1.02, .93, .74), tone=1.30, grey=.58, seed=200, base=(.235, .175, .105), leg=(.235, .175, .105)),
       # in what people wear here: robes of bazin, a haouli
       'elder': dict(mel=.45, dead=(.97, .97, .80), tone=.86, grey=.74, seed=300, base=(.560, .530, .450), leg=(.300, .280, .230), wrap=(.500, .470, .395), stitch=(.34, .25, .11)),
       'merchant': dict(mel=.70, dead=(.98, .97, .78), tone=1.0, grey=.66, seed=400, base=(.085, .165, .270), leg=(.125, .120, .110), wrap=(.052, .054, .060), stitch=(.42, .38, .28)),
       'herder': dict(mel=1.0, dead=(1.02, .92, .76), tone=1.35, grey=.60, seed=500, base=(.180, .092, .045), leg=(.190, .170, .130), wrap=(.170, .040, .022), stitch=(.36, .27, .13))}
TOP = ('shirt', 'robe', 'daraa')
from lib import joints
for name in [a for a in sys.argv[2:] if a in MEN] or list(MEN):
    M, D = MEN[name], ld('zd_' + name).item(); body, X = D['body'], D['X']; J = joints(body); sd = M['seed']; BN = D['BN']; allF = np.array([[q[0], q[k], q[k + 1]] for q, m in zip(R['F'], mi) if m in (0, 3, 4, 5, 6, 7) for k in range(1, len(q) - 1)]); wd = []
    skt = cKDTree(np.where(np.isin(np.arange(len(body)), np.unique(np.concatenate([q for q, m in zip(R['F'], mi) if m in (3, 4, 5, 6)])))[:, None], body, 9.0))
    for c, r, dp, s in TT.wounds(name, J): wd.append((body[skt.query(c)[1]].astype(np.float32), np.array(r, np.float32), dp, s))
    mouth = (J['lip.T_head'] + J['lip.B_head']) / 2 if 'lip.T_head' in J and 'lip.B_head' in J else J['chin_head'] + V3(0, -.01, .045); eye = J['eye.L_head']
    fr = (np.abs(body[:, 0]) < .012) & (np.abs(body[:, 2] - mouth[2]) < .012) & (body[:, 1] < 0); mouth = V3(0, body[fr, 1].min(), mouth[2])          # the lips themselves
    print(name, 'mouth', np.round(mouth, 3), 'eye', np.round(eye, 3), 'chin', np.round(J['chin_head'], 3))
    sc = rtcs.EmbreeScene(); keep = [TriangleMesh(sc, (body + X).astype(np.float32), allF.astype(np.int32))] + [TriangleMesh(sc, q['V'].astype(np.float32), q['F'].astype(np.int32)) for q in D['parts']]

    def flesh(P, N, C, pack, part):
        """-> colour, relief in mm, roughness"""
        L = (C * V3(.2126, .7152, .0722)).sum(1, keepdims=True); C = C + (L ** .92 * .92 * M['tone'] * V3(*M['dead']) - C) * M['grey']; h = (pack[:, 1] - .5) * {'Face': 1.0, 'Arms': 1.5}.get(part, 1.2); ro = .50 + .30 * pack[:, 0]
        n1, n2, n3 = fb(P, 75, 4, sd + 1), fb(P, 24, 4, sd + 2), fb(P, 7, 3, sd + 3)
        C = mul(C, (.62, .52, .60), ss(n1 + .35 * n2, .05, .75) * .75); C = mul(C, (1.16, 1.14, .90), ss(-n1 + .3 * n2, .10, .8) * .55); C = mul(C, (.80, .76, .78), ss(n3, .1, .8) * .35)                                          # livid and waxy patches
        low_ = ss(1.05 - P[:, 2], .0, .9) * .5 + ss(np.abs(P[:, 0]), .50, .72) * .6; C = mul(C, (.60, .48, .54), low_ * (.7 + .3 * n2))                                                          # blood settled in hands and feet
        # veins: thin ridges, darker on the temples, neck and arms
        v1, v2 = np.abs(fb(P + V3(0, 0, .3), 46, 3, sd + 4, gain=.38)), np.abs(fb(P, 21, 3, sd + 5, gain=.40)); face = part == 'Face'; e2 = P - eye * np.where(P[:, :1] >= 0, 1, [[-1, 1, 1]] if False else 1) if False else None
        ve = np.maximum(np.exp(-(v1 / .035) ** 2), .75 * np.exp(-(v2 / .042) ** 2)); where = {'Face': .55, 'Torso': .45, 'Arms': .85, 'Legs': .60}[part]; where = where * ss(n1 - .5 * n2, -.9, .3); C = mul(C, (.42, .47, .55), ve * where); h = h + .22 * ve * where * (1 if part in ('Arms', 'Legs') else .6)
        if face:
            ex = np.minimum(np.linalg.norm((P - eye) / V3(.030, .040, .024), axis=1), np.linalg.norm((P - eye * V3(-1, 1, 1)) / V3(.030, .040, .024), axis=1)); C = mul(C, (.34, .27, .30), ss(1.35 - ex, 0, .65) * .92); C = mul(C, (.55, .30, .30), ss(.80 - ex, 0, .25) * .6)                     # sunk, dark sockets
            lp = np.linalg.norm((P - mouth) / V3(.032, .040, .017), axis=1); C = mul(C, (.42, .36, .40), ss(1.25 - lp, 0, .45) * .85); C = mul(C, (.7, .66, .68), ss(P[:, 2] - eye[2], .055, .10) * .35)
            cr = np.abs(fb(P, (7, 30, 5), 3, sd + 9)); h = h - .30 * np.exp(-(cr / .07) ** 2) * ss(n2, -.4, .6)                                                                    # dry, cracked skin
        # flesh rotted through in spots, then the wounds
        so = ss(fb(P, 15, 4, sd + 6) + .30 * n1, .52, .74); C = to(C, (.050, .020, .016), so * .75); h = h - .5 * so + .25 * ss(fb(P, 15, 4, sd + 6) + .30 * n1, .40, .52) * (1 - so)
        for c, r, dp, s in wd:
            q = P - c; d0 = np.linalg.norm(q / r.astype(np.float32), axis=1); m = d0 < 2.2
            if not m.any(): continue
            Pm = P[m]; d = d0[m] + .34 * fb(Pm, 12, 4, s) + .12 * fb(Pm, 4, 3, s + 1); inn, rim, bru = ss(.92 - d, 0, .16), np.exp(-((d - .98) / .11) ** 2), ss(1.75 - d, 0, .75); fib = np.abs(fb(Pm, (3.2, 9, 14), 3, s + 2)); deep = ss(.62 - d, 0, .4); Cm = C[m]
            Cm = mul(Cm, (.44, .26, .27), bru * .85); raw = V3(.115, .013, .011) * (.45 + .95 * np.clip(fib * 1.6, 0, 1))[:, None] + V3(.10, .055, .025) * (ss(fb(Pm, 5, 3, s + 3), .35, .75) * .7)[:, None]; raw = mul(raw, (.28, .22, .22), deep * .8); Cm = Cm + (raw - Cm) * inn[:, None]; Cm = to(Cm, (.026, .008, .007), rim * .85); C[m] = Cm
            h[m] += -dp * inn - dp * .5 * deep + .9 * rim + inn * (fib - .4) * 1.1; ro[m] = ro[m] + (.30 + .12 * fib - ro[m]) * inn * .9
        # old blood: from his mouth down chin and neck, out of the wounds, up his hands
        st_ = fb(P, (6.5, 6.5, 85), 4, sd + 7); fl = fb(P, 11, 4, sd + 8); bl = np.zeros(len(P), np.float32)
        if part in ('Face', 'Torso'):
            q = P - mouth; dn = -q[:, 2]; side = np.abs(q[:, 0] - .10 * np.clip(dn, 0, .2)) / (.021 + .16 * np.clip(dn, 0, .25)); front = ss(.075 - (P[:, 1] - mouth[1]), 0, .05); bl = np.maximum(bl, front * ss(dn, -.016, .004) * ss(1.25 - side, 0, .55) * ss(.30 - dn, 0, .22) * ss(st_ + .55 * fl + .62 - 1.4 * dn / .3, .05, .45)); lp = np.linalg.norm(q / V3(.036, .05, .021), axis=1); bl = np.maximum(bl, ss(1.35 - lp - .35 * fl, 0, .5))
        for c, r, dp, s in wd: q = P - c; dn = -q[:, 2]; rr = float(max(r[0], r[1])); bl = np.maximum(bl, ss(np.linalg.norm(q[:, :2], axis=1) * -1 + rr * 1.15, 0, rr * .6) * ss(dn, -.004, .012) * ss(.17 - dn, 0, .14) * ss(st_ + .3 * fl + .25, .05, .4))
        if part == 'Arms': tip = ss(np.abs(P[:, 0]), .585, .665); bl = np.maximum(bl, tip * ss(fl + .5 * n1 + (.28 if name in ('worker', 'elder') else .10), 0, .5) * .95)
        thick = ss(bl, .45, .95); Cb = V3(.085, .0095, .0070) * (1 - .62 * thick)[:, None] * (.85 + .3 * fl)[:, None]; C = C + (Cb - C) * (bl * .93)[:, None]; h = h + .10 * thick + .05 * bl * fl; ro = ro + (.42 + .15 * fl - ro) * bl * .85
        # dust of the street, earth on feet, hands and knees
        up = ss(N[:, 2], .15, .9); du = np.clip(.10 + .34 * up + .25 * n2, 0, 1) * ss(n3 + .6 * n1, -.7, .6); C = to(C, (.30, .205, .125), du * .42); ft = np.maximum(ss(.16 - P[:, 2], 0, .15), ss(np.abs(P[:, 0]), .60, .70) * .7); hv = np.clip(-(pack[:, 1] - .5) * 3, 0, 1); C = to(C, (.052, .036, .024), ft * np.clip(.42 + .6 * n2 + .5 * n3 + hv, 0, 1) * .85); ro = ro + (.86 - ro) * np.clip(du * .5 + ft * .5, 0, 1)
        return np.clip(C, .002, .8), h, np.clip(ro, .25, .95)
    if 'cloth' not in sys.argv:
        for m, part, n in ((3, 'Face', 2048), (5, 'Arms', 2048), (4, 'Torso', 1024), (6, 'Legs', 2048 if name != 'guard' else 1024)):
            F, U = [], []
            for i in np.nonzero(mi == m)[0]:
                q = R['F'][i]
                for k in range(1, len(q) - 1): F.append([q[0], q[k], q[k + 1]]); U.append([R['uv'][st[i]], R['uv'][st[i] + k], R['uv'][st[i] + k + 1]])
            S = Sheet(body, BN, np.array(F), np.array(U), n, body + X); C = S.take(lin(tex('LightSkin_%s_BaseColor.jpg' % part, n)) * (1 - M['mel']) + lin(tex('DarkSkin_%s_BaseColor.jpg' % part, n)) * M['mel']); pk = S.take(tex('%s_ChannelPack.png' % part, n)); C, h, ro = flesh(S.P, S.N, C, pk, part); o = ao(sc, S) if part in ('Face', 'Arms', 'Legs') else np.ones(len(ro), np.float32); o = np.clip(o * 1.22, 0, 1); C = C * (.62 + .38 * o)[:, None]
            save(srgb(S.put(C)), '%s_%s_c' % (name, part)); save(S.put(S.relief(h) * .5 + .5), '%s_%s_n' % (name, part)); save(S.put(np.stack([o, ro, 0 * ro], 1)), '%s_%s_r' % (name, part)); log(name, part, len(S.ix) // 1000, 'k texels', 'texels per mm', np.median(S.sx).round(1))
    if 'skin' in sys.argv: continue
    # ------------------------------------------------------------------ cloth
    n = 2048; o_ = np.cumsum([0] + [len(q['vm']) for q in D['parts']]); VV = np.concatenate([q['V'][q['vm']] for q in D['parts']]); NN = np.concatenate([q['vn'] for q in D['parts']]); FF = np.concatenate([q['uf'] + k for q, k in zip(D['parts'], o_)]); UU = np.concatenate([q['uv'] for q in D['parts']]); which = np.concatenate([np.full(len(q['uf']), k) for k, q in enumerate(D['parts'])]); S = Sheet(VV, NN, FF, UU[FF], n); part = which[S.tri]; P, N = S.P, S.N
    # the folds of the full cloth, in this mesh's tangent space (as MikkTSpace has it)
    p, w = VV[FF], UU[FF]; e1, e2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]; d1, d2 = w[:, 1] - w[:, 0], w[:, 2] - w[:, 0]; det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; sg = np.where(det < 0, -1., 1.); t = nrm((e1 * d2[:, 1:] - e2 * d1[:, 1:]) * sg[:, None]); TA = np.zeros_like(VV); SG = np.zeros(len(VV))
    for k in range(3): a, b = nrm(p[:, (k + 1) % 3] - p[:, k]), nrm(p[:, (k + 2) % 3] - p[:, k]); an = np.arccos(np.clip((a * b).sum(1), -1, 1)); nv = NN[FF[:, k]]; np.add.at(TA, FF[:, k], nrm(t - nv * (t * nv).sum(1)[:, None]) * an[:, None]); np.add.at(SG, FF[:, k], sg * an)
    TA = nrm(TA - NN * (TA * NN).sum(1)[:, None]); SG = np.where(SG < 0, -1., 1.); hiN = np.zeros((len(P), 3), np.float32); r_, c_ = S.ix // n, S.ix % n
    for k, q in enumerate(D['parts']):
        h2 = rtcs.EmbreeScene(); km = TriangleMesh(h2, q['hiV'].astype(np.float32), q['hiF'].astype(np.int32)); HN = vnorm(q['hiV'], q['hiF']); m = np.nonzero(part == k)[0]; sgn = np.sign((HN[cKDTree(q['hiV']).query(q['V'][::50])[1]] * vnorm(q['V'], q['F'])[::50]).sum()); HN = HN * sgn; Nf = N[m] * np.sign((N[m[::97]] * HN[cKDTree(q['hiV']).query(P[m[::97]])[1]]).sum() + 1e-9)
        res = h2.run((P[m] + Nf * .010).astype(np.float32), (-Nf).astype(np.float32), output=1); pr, uu, vv = res['primID'], res['u'], res['v']; ok = (pr >= 0) & (res['tfar'] < .024); hf = q['hiF'][np.maximum(pr, 0)]; hn = HN[hf[:, 0]] * (1 - uu - vv)[:, None] + HN[hf[:, 1]] * uu[:, None] + HN[hf[:, 2]] * vv[:, None]; hiN[m] = np.where(ok[:, None], nrm(hn), Nf); D['parts'][k]['flip'] = float((Nf[:50] * N[m][:50]).sum())
        if (Nf[0] * N[m][0]).sum() < 0: hiN[m] = -hiN[m]
    tb = np.zeros((n, n), np.int32); tb[S.mask] = 1; f = FF[S.tri]; bu = np.linalg.norm; q0 = VV[f]; e1, e2 = q0[:, 1] - q0[:, 0], q0[:, 2] - q0[:, 0]; dd = P - q0[:, 0]; a11, a12, a22 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1); b1_, b2_ = (dd * e1).sum(1), (dd * e2).sum(1); de = np.maximum(a11 * a22 - a12 ** 2, 1e-18); u = (a22 * b1_ - a12 * b2_) / de; v = (a11 * b2_ - a12 * b1_) / de; wb = np.stack([1 - u - v, u, v], 1)[..., None]
    Tt = nrm((TA[f] * wb).sum(1)); Bt = np.cross(N, Tt) * (SG[f] * wb[..., 0]).sum(1)[:, None]; tn = np.stack([(hiN * Tt).sum(1), (hiN * Bt).sum(1), np.maximum((hiN * N).sum(1), .1)], 1).astype(np.float32); log(name, 'folds')
    nm_ = [q['name'] for q in D['parts']]; shirt = np.isin(part, [k for k, m_ in enumerate(nm_) if m_ in TOP]); hw = np.isin(part, [k for k, m_ in enumerate(nm_) if m_ in ('wrap', 'veil')]); n1, n2, n3 = fb(P, 120, 4, sd + 11), fb(P, 34, 4, sd + 12), fb(P, 9, 4, sd + 13); C = np.where(shirt[:, None], V3(*M['base']), V3(*M['leg'])).astype(np.float32)
    if 'wrap' in M: C[hw] = V3(*M['wrap'])
    if 'stitch' in M:                                        # embroidery at the neck and on the pocket, worn thin
        f_ = shirt & (P[:, 1] < .045) & (P[:, 2] > 1.20); en = np.where(P[:, 2] > 1.318, np.abs(P[:, 0]) - np.interp(P[:, 2], [1.318, 1.333, 1.378, 1.44, 1.52, 1.60], [.0, .014, .030, .058, .090, .104]), np.hypot(P[:, 0], P[:, 2] - 1.318)) * 1000; zg = np.abs((P[:, 2] * 1000 / 9) % 1 - .5) * 2; w_ = np.clip(ss(en, 1.2, 2.2) * ss(6 - en, 0, 1) + ss(1.3 - np.abs(en - 10 - 3.2 * zg), 0, .8) + ss(1.1 - np.abs(en - 17), 0, .6) + ss(1.0 - np.abs(en - 33), 0, .6), 0, 1) * f_ * ss(fb(P, 14, 4, sd + 33), -.35, .05); a_, b_ = (P[:, 0] - .098) * 1000, (P[:, 2] - 1.245) * 1000; ed_ = np.minimum(74 - np.abs(a_), 86 - np.abs(b_)); w_ = np.maximum(w_, f_ * (ss(1.2 - np.abs(ed_ - 3), 0, .7) * .7 + (ed_ > 0) * ss(1.3 - np.abs(86 - b_ - 11 - 3.4 * (np.abs((a_ / 10) % 1 - .5) * 2)), 0, .8)) * ss(fb(P, 14, 4, sd + 34), -.35, .05)); C = to(C, V3(*M['stitch']), np.clip(w_, 0, 1) * .85)
    if name == 'guard':                                                          # desert pattern: three tones in soft-edged blots
        a, b = fb(P, (150, 150, 80), 3, sd + 14, gain=.42), fb(P + .7, (120, 120, 60), 3, sd + 15, gain=.42); C = to(C, (.120, .082, .050), ss(a, .16, .20)); C = to(C, (.105, .100, .058), ss(b, .24, .28)); C = to(C, (.34, .275, .185), ss(-b - .3 * a, .42, .46))
    left = np.full(len(P), .5); [left.__setitem__(part == k, TT.left(name, m_, P[part == k], A)) for k, m_ in enumerate(nm_)]; hs = TT.small(P, sd + 20, .62); left = np.minimum(left, hs); thread = fb(P, (1.6, 1.6, 9), 2, sd + 21); left = left + .0045 * thread + .003 * n3; frayed = ss(.030 - left, 0, .028)
    # wrinkles the simulation is too coarse for; seams along the charts' edges
    wr = np.abs(fb(P, (26, 26, 60), 4, sd + 22, gain=.55)); bend = np.maximum.reduce([np.exp(-(np.linalg.norm(P - A[k_], axis=1) / .13) ** 2) for k_ in ('lowerarm_l', 'lowerarm_r', 'calf_l', 'calf_r', 'upperarm_l', 'upperarm_r', 'thigh_l', 'thigh_r')]); h = (1 - np.exp(-(wr / .16) ** 2)) * -0.0 + np.exp(-(wr / .13) ** 2) * -(.55 + .9 * bend) * ss(n1 + .5 * bend, -.6, .5) + .35 * n2
    edge = EDT(S.mask).ravel()[S.ix] / np.maximum(S.sx, .2); seam = np.exp(-((edge - 5.5) / 1.3) ** 2); h = h - .45 * seam + .35 * ss(6 - edge, 0, 5); C = mul(C, (.72, .72, .74), seam * .6)
    C = C * (1 + .10 * n2 + .08 * n3)[:, None]; hid = np.clip(ss(n1 + .4 * n2, -.2, .7), 0, 1); C = mul(C, (.62, .53, .42), .35 + .6 * hid); sweat = ss(.17 - np.minimum(np.linalg.norm(P - A['upperarm_l'] + V3(0, 0, .09), axis=1), np.linalg.norm(P - A['upperarm_r'] + V3(0, 0, .09), axis=1)), 0, .10); C = mul(C, (.62, .55, .45), sweat * .7 * shirt)
    dirt = np.clip(ss(.62 - P[:, 2], 0, .35) * .8 + np.maximum(np.exp(-(np.linalg.norm(P - A['calf_l'] - V3(0, -.05, 0), axis=1) / .10) ** 2), np.exp(-(np.linalg.norm(P - A['calf_r'] - V3(0, -.05, 0), axis=1) / .10) ** 2)) * .9 + frayed * .45 + .28 * ss(n1, .2, .8), 0, 1) * np.clip(.62 + .55 * n2 + .3 * n3, 0, 1); C = to(C, (.075, .050, .032), dirt * .80); dust = np.clip(.18 + .35 * ss(N[:, 2], .1, .9) + .3 * n2, 0, 1); C = to(C, (.31, .215, .135), dust * .38)
    # blood: down the front from his mouth, round every wound, and spatter
    st_ = fb(P, (12, 12, 120), 4, sd + 23); bl = np.zeros(len(P), np.float32); q = P - mouth; dn = -q[:, 2]; amt = {'worker': (.30, .36), 'guard': (.19, .22), 'elder': (.34, .42), 'merchant': (.22, .28), 'herder': (.26, .32)}[name]; bl = np.maximum(bl, ss(mouth[1] + .125 - P[:, 1], 0, .05) * ss(1.2 - np.abs(q[:, 0] - .03) / (.050 + .18 * np.clip(dn, 0, .30)) + .5 * n2, 0, .7) * ss(amt[1] - dn + .10 * st_, 0, amt[0]) * (shirt | hw))
    for c, r, dp, s in wd: q = P - c; d = np.linalg.norm(q / (V3(*r) * 2.3 + .012), axis=1); dn = -q[:, 2]; bl = np.maximum(bl, ss(1.30 - d + .55 * n2 + .15 * n3, 0, .5)); bl = np.maximum(bl, ss(float(r[0]) * 1.3 - np.linalg.norm(q[:, :2], axis=1), 0, .02) * ss(dn, 0, .02) * ss(.26 - dn, 0, .2) * ss(st_ + .25, 0, .4) * .9)
    if name in ('worker', 'elder'): bl = np.maximum(bl, ss(np.abs(P[:, 0]), .36, .46) * ss(n2 + .4 * n1, -.1, .5) * .9 * shirt)
    near_ = ss(.55 - np.linalg.norm(P - mouth - V3(0, 0, -.18), axis=1), 0, .45)
    for fr, sq, cut, big_ in ((15, .62, .80, .26), (34, .80, .74, .20), (70, 1., .70, .20)):      # few large drops that ran a little, more small ones
        f1, _, kk = nz.cells(P * V3(1, 1, sq) + .0035 * np.stack([n3, n2, n3 * 0], 1), fr, sd + 24 + fr); bg = np.clip((kk - cut) / (1 - cut), 0, 1) ** 2.4; bl = np.maximum(bl, ss((.04 + big_ * bg) * (1 + .45 * n3) - f1, 0, .05) * (kk > cut) * near_ * ss(n2 + near_, .1, .7))
    thick = ss(bl, .5, .98); rimb = np.exp(-((bl - .22) / .13) ** 2) * (bl > .03); C = C * (1 - .30 * rimb)[:, None]; C = C + (V3(.050, .0068, .0050) * (1 - .55 * thick)[:, None] * (.85 + .3 * n3)[:, None] - C) * (np.clip(bl * 1.05, 0, 1) * .90)[:, None]
    C = to(C, C * .35 + V3(.02, .014, .009), ss(.010 - left, 0, .009) * .75); lt = ss(.004 - left, 0, .003) * ss(thread, -.1, .5); C = to(C, np.clip(C * 1.9 + .03, 0, .6), lt * .5)
    o = np.clip(ao(sc, S, .10) * 1.25, 0, 1); C = C * (.60 + .40 * o)[:, None]; ro = np.clip(.90 - .28 * thick - .10 * sweat * shirt, .4, 1); al = np.where(hw & (left > .02), 1, ss(left, -.0004, .0010))
    save(np.concatenate([srgb(S.put(np.clip(C, .002, .8))), S.put(al)[..., None]], -1), name + '_Cloth_c'); save(S.put(S.relief(h, tn) * .5 + .5), name + '_Cloth_n'); save(S.put(np.stack([o, ro, 0 * ro], 1)), name + '_Cloth_r'); log(name, 'cloth')
