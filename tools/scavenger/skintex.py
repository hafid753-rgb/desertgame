"""Skin and eyes for the game: python3 skintex.py -> work/sk_*.png (colour, normal, occlusion-roughness) at 4K for the face, 2K for arms and eyes.
python3 skintex.py arms leaves the face as it is."""
import sys, numpy as np, time
from PIL import Image; from scipy.ndimage import gaussian_filter as G, zoom, map_coordinates
from embreex import rtcore_scene as rtcs; from embreex.mesh_construction import TriangleMesh
import noise3 as nz
Image.MAX_IMAGE_PIXELS = None; t0 = time.time(); log = lambda *a: print('>>', *a, round(time.time() - t0, 1), 's', flush=True); T = 'res/cmdb/characters/reom/textures/4K/'; lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4); srgb = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
R = np.load('work/reom.npy', allow_pickle=True).item(); f = np.load('work/fit.npy', allow_pickle=True).item(); V = f['V']; H = np.load('work/hair.npy', allow_pickle=True).item(); st = np.cumsum([0] + [len(q) for q in R['F']]); load = lambda p, m='RGB': np.asarray(Image.open(p).convert(m)).astype(np.float32) / 255
save = lambda a, p: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save('work/' + p, compress_level=1)


def tris_of(m):
    """Triangles of a material with their map coordinates."""
    F, U = [], []
    for i in np.nonzero(R['mi'] == m)[0]:
        q = R['F'][i]
        for k in range(1, len(q) - 1): F.append([q[0], q[k], q[k + 1]]); U.append([R['uv'][st[i]], R['uv'][st[i] + k], R['uv'][st[i] + k + 1]])
    return np.array(F), np.array(U)


def raster(F, U, vals, N):
    """Per-corner values spread over the map (N x N), holes filled outward."""
    from numba import njit
    @njit(cache=True)
    def go(P, C, out, w):
        n = out.shape[0]
        for i in range(len(P)):
            x0, y0, x1, y1, x2, y2 = P[i, 0, 0], P[i, 0, 1], P[i, 1, 0], P[i, 1, 1], P[i, 2, 0], P[i, 2, 1]; d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
            if abs(d) < 1e-9: continue
            for r in range(max(int(min(y0, y1, y2)), 0), min(int(max(y0, y1, y2)) + 2, n)):
                for c in range(max(int(min(x0, x1, x2)), 0), min(int(max(x0, x1, x2)) + 2, n)):
                    px, py = c + .5, r + .5; u = ((px - x0) * (y2 - y0) - (x2 - x0) * (py - y0)) / d; v = ((x1 - x0) * (py - y0) - (px - x0) * (y1 - y0)) / d
                    if u >= -.02 and v >= -.02 and u + v <= 1.02:
                        for k in range(C.shape[2]): out[r, c, k] = C[i, 0, k] * (1 - u - v) + C[i, 1, k] * u + C[i, 2, k] * v
                        w[r, c] = 1
    P = np.stack([U[..., 0] * N, (1 - U[..., 1]) * N], -1); out = np.zeros((N, N, vals.shape[2]), np.float32); w = np.zeros((N, N), np.float32); go(P.astype(np.float64), vals.astype(np.float64), out, w); from scipy.ndimage import distance_transform_edt as E; i = E(w == 0, return_distances=False, return_indices=True); return out[i[0], i[1]], w > 0


def scale_map(F, U, N=512):
    """How many map widths a metre of skin takes, across and up, everywhere."""
    p = V[F]; e1, e2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]; d1, d2 = U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]; det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; det = np.where(abs(det) < 1e-12, 1e-12, det); X = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) / det[:, None]; Y = (e2 * d1[:, :1] - e1 * d2[:, :1]) / det[:, None]; s = np.stack([1 / np.maximum(np.linalg.norm(X, axis=1), 1e-6), 1 / np.maximum(np.linalg.norm(Y, axis=1), 1e-6)], 1); m, w = raster(F, U, np.repeat(s[:, None], 3, 1), N); return np.stack([G(m[..., k], 4) for k in (0, 1)], -1)


def normals(h_mm, s, N, gain=1.0):
    """h in mm on the map -> OpenGL normal map."""
    S = np.stack([zoom(s[..., k], N / s.shape[0], order=1) for k in (0, 1)], -1) * N / 1000                    # texels per mm
    gx = np.gradient(h_mm, axis=1) * S[..., 0] * gain; gy = -np.gradient(h_mm, axis=0) * S[..., 1] * gain; n = np.stack([-gx, -gy, np.ones_like(gx)], -1); return nrm(n) * .5 + .5


# ------------------------------------------------------------------ open sky on the face, with everything he wears on his head and neck
F, U = tris_of(3); hi = np.load('work/high.npy', allow_pickle=True).item(); sc = rtcs.EmbreeScene(); allF = np.array([[q[0], q[k], q[k + 1]] for q, m in zip(R['F'], R['mi']) if m in (0, 3, 4, 5, 7) for k in range(1, len(q) - 1)]); keep = [TriangleMesh(sc, V.astype(np.float32), allF.astype(np.int32))] + [TriangleMesh(sc, np.asarray(q['V'], np.float32), np.asarray(q['F'], np.int32)) for q in hi['parts'] if np.asarray(q['V'])[:, 2].max() > 1.45]
N_ = np.zeros_like(V); n = np.cross(V[allF[:, 1]] - V[allF[:, 0]], V[allF[:, 2]] - V[allF[:, 0]]); [np.add.at(N_, allF[:, k], n) for k in range(3)]; N_ = nrm(N_); K = 400; i_ = np.arange(K) + .5; z = np.sqrt(1 - i_ / K); r = np.sqrt(i_ / K); a = i_ * 2.399963; hemi = np.stack([r * np.cos(a), r * np.sin(a), z], 1)
def sky(P, Nn, far=.12):
    x = nrm(np.cross(Nn, np.where(np.abs(Nn[:, 2:3]) < .9, [[0, 0, 1.]], [[1., 0, 0]]))); y = np.cross(Nn, x); o = np.zeros(len(P))
    for s in range(0, len(P), 4000): v = slice(s, s + 4000); D = (hemi[None, :, :1] * x[v][:, None] + hemi[None, :, 1:2] * y[v][:, None] + hemi[None, :, 2:] * Nn[v][:, None]).reshape(-1, 3).astype(np.float32); O = np.repeat(P[v] + Nn[v] * .0009, K, 0).astype(np.float32); t = sc.run(O, D, dists=np.full(len(O), far, np.float32), query='DISTANCE').reshape(-1, K); o[v] = (np.minimum(t, far) / far).mean(1)
    return o
def ao_map(F, U, N=1024):
    c = np.stack([V[F], N_[F]], 2).reshape(len(F), 3, 6); m, w = raster(F, U, c, N); idx = np.nonzero(w.ravel())[0]; q = m.reshape(-1, 6)[idx]; o = np.ones(N * N, np.float32); o[idx] = sky(q[:, :3], nrm(q[:, 3:])); o = o.reshape(N, N); from scipy.ndimage import distance_transform_edt as E; i = E(~w, return_distances=False, return_indices=True); return G(o[i[0], i[1]], 1.2)
if 'arms' not in sys.argv:
    ao = ao_map(F, U); log('face sky', np.percentile(ao, [5, 50]))
    # ------------------------------------------------------------------ face
    C = lin(load('work/face_c.png')); rr = load('work/face_r.png', 'L'); h = np.asarray(Image.open('work/face_h.png')).astype(np.float32); h = h / (65535 if h.max() > 300 else 255) * 2 - 1; N = 4096; up = lambda m: zoom(m.astype(np.float32), N / m.shape[0], order=1); be, ha = up(G(H['beard_mask'], 3.0)), up(G(H['hair_mask'], 2.5)); yy, xx = np.mgrid[0:N, 0:N].astype(np.float32); P2 = np.stack([xx.ravel(), yy.ravel(), 0 * xx.ravel()], 1) / 16300.0      # about metres on the skin
    f1, f2, _ = nz.cells(P2, .62, 5); dot = np.clip(1 - f1.reshape(N, N) / .30, 0, 1); br = nz.fbm(P2, 9, 3, 6).reshape(N, N); g = np.clip(be * (1.0 + .5 * br), 0, 1); C = C * (1 - .34 * g[..., None] * np.array([.75, .85, .9])) ; C = C + (np.array([.030, .022, .018]) - C) * (.78 * dot * g)[..., None]; g2 = np.clip(ha * 1.25, 0, 1); C = C + (np.array([.030, .021, .017]) - C) * (.72 * g2)[..., None]
    aoU = up(ao); C = C * (1 - .30 * (1 - np.clip(aoU * 1.2, 0, 1)))[..., None]; save(srgb(C), 'sk_face_c.png'); s = scale_map(F, U); save(normals(h + .05 * dot * g, s, N, 1.15), 'sk_face_n.png'); save(np.stack([np.clip(aoU * 1.18, 0, 1), np.clip(rr + .10 * g, 0, 1), np.zeros_like(rr)], -1), 'sk_face_r.png'); log('face')
# ------------------------------------------------------------------ arms and hands
N = 2048; sm = lambda a: a.reshape(N, 2, N, 2, -1).mean((1, 3)).squeeze(); F, U = tris_of(5); a, b, c = lin(load(T + 'LightSkin_Arms_BaseColor.jpg')), lin(load(T + 'DarkSkin_Arms_BaseColor.jpg')), load(T + 'Arms_ChannelPack.png'); A_ = sm((a * .28 + b * .72)) * np.array([.90, .91, .82]); c = sm(c); mm, w = raster(F, U, V[F], N); q = mm.reshape(-1, 3); d1, d2 = nz.fbm(q, 40, 5, 7).reshape(N, N), nz.fbm(q, 6, 4, 8).reshape(N, N); tip = np.clip((np.abs(mm[..., 0]) - .60) / .06, 0, 1); dirt = np.clip(.25 + .6 * d1 + .4 * d2, 0, 1) * (.35 + .4 * tip); hv = c[..., 1] - G(c[..., 1], 12); cr = np.clip(-hv * 14, 0, 1); A_ = A_ + (np.array([.10, .065, .04]) - A_) * np.clip(dirt * .55 + cr * .55 * (.4 + tip), 0, .85)[..., None]
# his nails: ten small islands of their own; short, dull, dirt under the edge
from scipy.ndimage import distance_transform_edt as E_, label as lab_
nl = (U[..., 0].min(1) > .754); mk = raster(F[nl], U[nl], V[F[nl]], N)[1] > 0; lb, k_ = lab_(mk); dt = E_(mk); top = np.maximum(np.array([dt[lb == i].max() if i else 1 for i in range(k_ + 1)]), 1)[lb]; e = np.clip(dt / top, 0, 1); grey = A_.mean(-1, keepdims=True); nail = (np.array([.300, .178, .122]) * (grey / np.maximum(grey[mk].mean(), 1e-6)) ** .6 * (1 + .18 * d2)[..., None]); rim = np.clip((.24 + .10 * d1 - e) / .22, 0, 1) * .7; nail = nail + (np.array([.045, .030, .020]) - nail) * rim[..., None]; wide = (E_(~mk) < 5).astype(np.float32); near = E_(~mk, return_distances=False, return_indices=True); A_ = np.where(wide[..., None] > 0, nail[near[0], near[1]], A_); log('nails', k_)
ao = ao_map(F, U, 512); aoU = zoom(ao, 4, order=1); save(srgb(A_), 'sk_arms_c.png'); save(normals(c[..., 1] * 1.6, scale_map(F, U), N), 'sk_arms_n.png'); save(np.stack([np.clip(aoU * 1.15, 0, 1), np.clip(c[..., 0] + .12 * dirt, 0, 1), 0 * aoU], -1), 'sk_arms_r.png'); log('arms')
# ------------------------------------------------------------------ eyes
def grade(p, sat, val, n): x = lin(load(p)); l = (x * [.2126, .7152, .0722]).sum(-1, keepdims=True); x = np.clip((l + (x - l) * sat) * val, 0, 1); return np.asarray(Image.fromarray((srgb(x) * 255).astype(np.uint8)).resize((n, n), Image.LANCZOS)).astype(np.float32) / 255
o = np.asarray(Image.open(T + 'EyeSclera_Cornea_Opacity.jpg').convert('L').resize((1024, 1024), Image.LANCZOS)).astype(np.float32) / 255; e = grade(T + 'EyeSclera_BaseColor.jpg', .55, .58, 1024); save(np.concatenate([e, o[..., None]], -1), 'sk_eye_c.png'); ir = grade(T + 'Iris_BaseColor_Edit.jpg', 1.05, .34, 512); yy, xx = np.mgrid[0:512, 0:512] / 511 - .5; rr_ = np.hypot(xx, yy); ir = ir * np.clip((rr_ - .135) / .03, 0, 1)[..., None] * (1 - .75 * np.clip((rr_ - .36) / .12, 0, 1) ** 1.5)[..., None]; save(ir, 'sk_iris_c.png'); log('DONE skintex')
