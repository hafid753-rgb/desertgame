"""Their skin from Reom's two (CC-BY): how dark, how old, what beard shadow, dust; pores and lines are the scavenger's.
python3 skins.py <scavenger pipeline dir> <who> -> <dir>/work/ps_<who>_<Face|Arms|Legs|Torso>_{c,n,r}.png"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); WHO = sys.argv[2]
import numpy as np
from PIL import Image
from numba import njit
from scipy.ndimage import gaussian_filter as G, distance_transform_edt as EDT, zoom
from embreex import rtcore_scene as rtcs; from embreex.mesh_construction import TriangleMesh
import noise3 as nz
from cast import PEOPLE
Image.MAX_IMAGE_PIXELS = None; t0 = time.time(); log = lambda *a: print('>>', WHO, *a, round(time.time() - t0, 1), 's', flush=True); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); P_ = PEOPLE[WHO]; SK = P_['skin']; SD = P_['seed'] * 100; T = '/home/claude/res/cmdb/characters/reom/textures/'
lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4); srgb = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12); V3 = lambda *a: np.array(a, np.float32)
def ss(a, x, y): t = np.clip((np.asarray(a, np.float32) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
def pic(p, n, m='RGB'): return np.asarray(Image.open(p).convert(m).resize((n, n), Image.LANCZOS)).astype(np.float32) / 255
def save(a, p): Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save('work/ps_%s_%s.png' % (WHO, p), compress_level=1)
R, D = ld('reom').item(), ld('pd_' + WHO).item(); V = D['V']; mi = np.asarray(R['mi']); st = np.cumsum([0] + [len(q) for q in R['F']]); lo = ld('lo_' + WHO)


@njit(cache=True)
def raster(P, n, tri, b1, b2):
    for i in range(len(P)):
        x0, y0, x1, y1, x2, y2 = P[i, 0, 0], P[i, 0, 1], P[i, 1, 0], P[i, 1, 1], P[i, 2, 0], P[i, 2, 1]; d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(d) < 1e-9: continue
        for r in range(max(int(np.floor(min(y0, y1, y2) - .5)), 0), min(int(np.ceil(max(y0, y1, y2) + .5)) + 1, n)):
            for c in range(max(int(np.floor(min(x0, x1, x2) - .5)), 0), min(int(np.ceil(max(x0, x1, x2) + .5)) + 1, n)):
                px, py = c + .5, r + .5; u = ((px - x0) * (y2 - y0) - (x2 - x0) * (py - y0)) / d; v = ((x1 - x0) * (py - y0) - (px - x0) * (y1 - y0)) / d
                if u >= -.02 and v >= -.02 and u + v <= 1.02: tri[r, c] = i; b1[r, c] = u; b2[r, c] = v


allF = np.array([[q[0], q[k], q[k + 1]] for q, m in zip(R['F'], mi) if m in (0, 3, 4, 5, 6, 7) for k in range(1, len(q) - 1)]); n_ = np.cross(V[allF[:, 1]] - V[allF[:, 0]], V[allF[:, 2]] - V[allF[:, 0]]); N = np.zeros_like(V); [np.add.at(N, allF[:, k], n_) for k in range(3)]; N = nrm(N); sc = rtcs.EmbreeScene(); keep = [TriangleMesh(sc, V.astype(np.float32), allF.astype(np.int32))] + [TriangleMesh(sc, q['lv'].astype(np.float32), q['lf'].astype(np.int32)) for q in lo]
K = 128; i_ = np.arange(K) + .5; z_ = np.sqrt(1 - i_ / K); r_ = np.sqrt(i_ / K); a_ = i_ * 2.399963; HEMI = np.stack([r_ * np.cos(a_), r_ * np.sin(a_), z_], 1)
def sheet(m, n):
    """-> texel index, where on him, which way it faces, open sky, and how to fill the gaps"""
    F, U = [], []
    for i in np.nonzero(mi == m)[0]:
        q = R['F'][i]
        for k in range(1, len(q) - 1): F.append([q[0], q[k], q[k + 1]]); U.append([R['uv'][st[i]], R['uv'][st[i] + k], R['uv'][st[i] + k + 1]])
    F, U = np.array(F), np.array(U); px = np.stack([U[..., 0] * n, (1 - U[..., 1]) * n], -1); tri = np.full((n, n), -1, np.int32); b1, b2 = np.zeros((n, n), np.float32), np.zeros((n, n), np.float32); raster(px.astype(np.float64), n, tri, b1, b2); mk = tri >= 0; ix = np.nonzero(mk.ravel())[0]; t = tri.ravel()[ix]; w = np.stack([1 - b1.ravel()[ix] - b2.ravel()[ix], b1.ravel()[ix], b2.ravel()[ix]], 1)[..., None]; P = (V[F[t]] * w).sum(1).astype(np.float32); Nn = nrm((N[F[t]] * w).sum(1)).astype(np.float32); pad = EDT(~mk, return_distances=False, return_indices=True); r, c = ix // n, ix % n; s4 = (r % 4 == 1) & (c % 4 == 1); o = np.zeros(s4.sum(), np.float32); Pq, Nq = P[s4].astype(float), Nn[s4].astype(float); x = nrm(np.cross(Nq, np.where(np.abs(Nq[:, 2:3]) < .9, [[0, 0, 1.]], [[1., 0, 0]]))); y = np.cross(Nq, x)
    for s in range(0, len(o), 8000): v = slice(s, s + 8000); Dd = (HEMI[None, :, :1] * x[v][:, None] + HEMI[None, :, 1:2] * y[v][:, None] + HEMI[None, :, 2:] * Nq[v][:, None]).reshape(-1, 3).astype(np.float32); O = np.repeat(Pq[v] + Nq[v] * .0012, K, 0).astype(np.float32); q = sc.run(O, Dd, dists=np.full(len(O), .12, np.float32), query='DISTANCE').reshape(-1, K); o[v] = (np.minimum(q, .12) / .12).mean(1)
    a = np.zeros((n // 4, n // 4), np.float32); g = np.zeros_like(a); a[r[s4] // 4, c[s4] // 4] = o; g[r[s4] // 4, c[s4] // 4] = 1; i = EDT(g == 0, return_distances=False, return_indices=True); a = zoom(G(a[i[0], i[1]], .8), 4, order=1); put = lambda v: (lambda im: (im.__setitem__(ix, v), im.reshape((n, n) + v.shape[1:])[pad[0], pad[1]])[1])(np.zeros((n * n,) + v.shape[1:], np.float32)); return ix, P, Nn, a, put


mel, tone = SK['mel'], np.array(SK['tone'], np.float32) * SK['val']; fb = lambda P, mm, o=4, s=1, **k: nz.fbm(P, mm, o, s, **k)
def base(part, n): a, b = lin(pic(T + '4K/LightSkin_%s_BaseColor.jpg' % part, n)), lin(pic(T + '4K/DarkSkin_%s_BaseColor.jpg' % part, n)); return (a * (1 - mel) + b * mel) * tone
def dusty(c, P, Nn, s, much, low=None):
    d = np.clip(.12 + .5 * ss(Nn[:, 2], .1, .9) + .35 * fb(P, 40, 4, s) + .15 * fb(P, 7, 3, s + 1), 0, 1) * much; d = d if low is None else np.clip(d + low * (.6 + .5 * fb(P, 22, 4, s + 2)), 0, .85); return c + (V3(.34, .235, .145) - c) * d[:, None]
# ------------------------------------------------------------------ face, in 700ths of the map as skin.py measures it
n = 2048; ix, P, Nn, ao, put = sheet(3, n); C = base('Face', n).reshape(-1, 3)[ix]; pk = pic(T + '4K/Face_ChannelPack.png', n).reshape(-1, 3)[ix]; M = pic(T + 'Head_ScalpBeardShadowMask.png', n); k_ = 700 / n; y, x = (ix // n) * k_, (ix % n) * k_; age = SK['age']; bl = lambda cx, cy, rx, ry=None: np.exp(-(((x - cx) / rx) ** 2 + ((y - cy) / (ry or rx)) ** 2)); pair = lambda cx, cy, rx, ry=None: bl(350 - cx, cy, rx, ry) + bl(350 + cx, cy, rx, ry)
def tint(m, col, a): global C; w = np.clip(m * a, 0, 1)[:, None]; C = C * (1 - w) + C * V3(*col) * w
nose, cheek, fore = np.minimum(1, bl(350, 335, 40, 36) + pair(24, 350, 22, 18)), np.minimum(1, pair(88, 335, 52, 48)), bl(350, 170, 120, 55); lids, lips = np.minimum(1, pair(92, 258, 50, 20)), ss(1.15 - np.sqrt(((x - 350) / 80) ** 2 + ((y - 443) / 36) ** 2), 0, .3); dark = ss(mel, .6, 1.0)
tint(np.minimum(1, nose + cheek * .8), (1.12, .92, .86), .45 * (1 - .5 * dark)); tint(fore, (1.05, 1.0, .9), .4); tint(lids, (.74, .68, .71), .50); tint(pair(92, 283, 42, 13), (.74, .68, .74), .35 + .35 * age); tint(lips, (.80, .84, .76) if dark < .5 else (.92, .80, .78), .8)
bm, sm = G(M[..., 2], n / 160).ravel()[ix], np.clip(G(M[..., 1], n / 120) * 1.05, 0, 1).ravel()[ix]; bk = P_['beard']['keep']; mus = np.exp(-((y - (408 + ((x - 350) / 80) ** 2 * 20)) / 14.) ** 2) * (np.abs(x - 350) < 92); shadow = {'full': bm, 'moustache': np.maximum(bm * .45, mus), 'none': bm * .10}[bk]; tint(shadow, (.55, .56, .60), .62)
sc_ = SK.get('scalp', .85); P2 = np.stack([x, y, 0 * x], 1) * .0043; f1, _, _ = nz.cells(P2, .62, 5); dot = np.clip(1 - f1 / .30, 0, 1); br = fb(P2, 9, 3, 6); hm = np.clip(sm * sc_ * (1.05 + .25 * br), 0, 1); C = C + (V3(.022, .017, .014) - C) * (hm * (.70 + .28 * dot))[:, None]; g = np.clip(shadow * (1 + .5 * br), 0, 1); C = C + (V3(.030, .022, .018) - C) * (.70 * dot * g)[:, None]
n1, n2, n3 = fb(P, 55, 4, SD + 1), fb(P, 20, 3, SD + 2), fb(P, 6, 3, SD + 3); tint(ss(n1, -.1, .7), (.82, .78, .77), .38); tint(ss(n2, .1, .8), (1.14, .94, .86), .28); tint(ss(n3, .1, .8), (.86, .83, .81), .30)
f1, _, kk = nz.cells(P, 9, SD + 4); sp = ss(.05 + .10 * np.clip((kk - .80) / .2, 0, 1) - f1, 0, .05) * (kk > .80) * (1 - lips); tint(sp, (.58, .48, .44), .55 * (.35 + .65 * age))
hh = np.asarray(Image.open('work/face_h.png')).astype(np.float32); hh = zoom(hh / (65535 if hh.max() > 300 else 255) * 2 - 1, n / hh.shape[0], order=1); cav = np.clip(-(hh - G(hh, n / 130)) / .16, 0, 1).ravel()[ix]; tint(cav, (.62, .50, .46), .25 + .55 * age); ear = ss(np.abs(x - 350), 195, 215) * (np.abs(y - 320) < 85); tint(ear, (.94, .82, .84), .6)
LL = lin(pic(T + '4K/LightSkin_Face_BaseColor.jpg', n)); red = G(((LL[..., 0] > 5 * LL[..., 1]) & (np.abs(np.arange(n)[:, None] * k_ - 259) < 22)).astype(np.float32), 2.5).ravel()[ix] * .9; C = C * (1 - red)[:, None] + V3(.36, .19, .15) * (red * (1.1 - .5 * mel))[:, None]
o = np.clip(ao.ravel()[ix] * 1.2, 0, 1); C = C + (dusty(C, P, Nn, SD + 5, .20 + .12 * (P_['seed'] % 3) / 2) - C) * (1 - .85 * np.clip(hm * 1.4, 0, 1))[:, None]; C = C * (.66 + .34 * o)[:, None]; save(srgb(put(np.clip(C, .002, .8))), 'Face_c'); nm = pic('work/sk_face_n.png', n) * 2 - 1; nm[..., :2] *= .50 + .50 * age; save(nrm(nm) * .5 + .5, 'Face_n'); rr = pic('work/sk_face_r.png', n)[..., 1].ravel()[ix]; save(put(np.stack([np.clip(ao.ravel()[ix] * 1.18, 0, 1), np.clip(rr + .10 * hm, .28, .95), 0 * rr], 1)), 'Face_r'); log('face')
# ------------------------------------------------------------------ hands and arms: his dirt and nails on another skin
n = 1024; ix, P, Nn, ao, put = sheet(5, n); a, b = lin(pic(T + '4K/LightSkin_Arms_BaseColor.jpg', n)), lin(pic(T + '4K/DarkSkin_Arms_BaseColor.jpg', n)); old = (a * .28 + b * .72) * V3(.90, .91, .82); his = lin(pic('work/sk_arms_c.png', n)); ratio = np.clip(base('Arms', n) / np.maximum(old, 1e-3), .15, 2.2); C = (his * ratio).reshape(-1, 3)[ix]; palm = ss(lin(pic(T + '4K/DarkSkin_Arms_BaseColor.jpg', n)).mean(-1).ravel()[ix], .16, .30); C = C * (1 - .10 * palm)[:, None]
if WHO == 'mechanic': oil = ss(fb(P, 26, 4, SD + 11) + .5 * ss(np.abs(P[:, 0]), .50, .64), .30, .62) * ss(np.abs(P[:, 0]), .44, .56); C = C + (V3(.020, .017, .014) - C) * (oil * .78)[:, None]
C = dusty(C, P, Nn, SD + 12, .22); save(srgb(put(np.clip(C, .002, .8))), 'Arms_c'); save(pic('work/sk_arms_n.png', n), 'Arms_n'); rr = pic('work/sk_arms_r.png', n)[..., 1]; save(np.stack([np.clip(ao * 1.15, 0, 1), rr, 0 * rr], -1), 'Arms_r'); log('arms')
# ------------------------------------------------------------------ what else shows: shins and feet in sandals, the throat
cen = np.array([V[f].mean(0) for f in R['F']])
for m, part, n in ((6, 'Legs', 1024), (4, 'Torso', 1024)):
    if not (D['skin'] & (mi == m)).any(): continue
    ix, P, Nn, ao, put = sheet(m, n); C = base(part, n).reshape(-1, 3)[ix]; pk = pic(T + '4K/%s_ChannelPack.png' % part, n); q = pk.reshape(-1, 3)[ix]; C = C * (1 + .16 * fb(P, 60, 4, SD + 21))[:, None]; low = ss(.22 - P[:, 2], 0, .20) * .75 if part == 'Legs' else None; C = dusty(C, P, Nn, SD + 22, .30, low); o = np.clip(ao.ravel()[ix] * 1.2, 0, 1); C = C * (.62 + .38 * o)[:, None]; save(srgb(put(np.clip(C, .002, .8))), part + '_c')
    h = (pk[..., 1] - .5) * 1.5; s = n / 1000 / 1.0; sx = 1.05 if part == 'Legs' else .9; gx, gy = np.gradient(h, axis=1) * sx, -np.gradient(h, axis=0) * sx; save(nrm(np.stack([-gx, -gy, np.ones_like(gx)], -1)) * .5 + .5, part + '_n'); save(put(np.stack([o, np.clip(.45 + .35 * q[:, 0], .3, .95), 0 * o], 1)), part + '_r'); log(part)
