"""what the film's back shot never showed of him: his eyes, lashes, brows and the stars under his skin, all in the head's own centimetres (x to his left, y up, z forward).
face_parts.py     (bpyenv; reads the film's frame 440, whose face he keeps)"""
import os, sys, json, struct, numpy as np, cv2
S = os.environ["FILM_WORK"]; C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/boy/"; sys.path.insert(0, S + "/tz/src")
import bpy, kidgeo as K, starmap, pearl
from kidgeo import ss, unit
from hair_sim import anchor
kid = K.Kid(C + "kid.npz"); S_, T_, hb = anchor(); B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); man = json.load(open(O + "boy.json")); z = np.load(S + "/gm/data/f0440.npz"); hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12)[440 - man["first"]].astype(float); Rk, X = hd[:9].reshape(3, 3), hd[9:]
head = lambda w: ((((np.asarray(w, float) - X) @ Rk) + hb - T_) / S_) @ B
V = head(z["skin|V"]); vn = kid.normals(V); print("skin", V.shape, "off the resting face by at most", np.linalg.norm(V - kid.R0, axis=1)[:len(V)].max().round(2), "cm")
R, RC, L = None, .800, .575


def rho(R, ph):
    cc = np.sqrt(R * R - L * L) - np.sqrt(RC * RC - L * L); q = np.clip(RC ** 2 - (cc * np.sin(ph)) ** 2, 0, None); rc = cc * np.cos(ph) + np.sqrt(q); k = .0055; return R + k * np.logaddexp(0, np.clip((rc - R) / k, -60, 60)) - .0015 * np.exp(-((ph - np.arcsin(L / R)) / .05) ** 2)


def lids(e, P):
    """cm below the upper lid's edge, cm above the lower one's, place along the opening 0..1"""
    q, q2 = (V[kid.fine_of[kid.loop[e + s]]] for s in ("up", "lo")); o, o2 = np.argsort(q[:, 0]), np.argsort(q2[:, 0]); return np.interp(P[:, 0], q[o, 0], q[o, 1]) - P[:, 1], P[:, 1] - np.interp(P[:, 0], q2[o2, 0], q2[o2, 1]), (P[:, 0] - q[:, 0].min()) / np.ptp(q[:, 0])


# ---------------------------------------------------------------- the eyeballs: only the front that lies in the opening; uv: from the middle of the iris, in iris radii
seg, VV, NN, UU, U2, II, o = 72, [], [], [], [], [], 0
for i, (e, c) in enumerate((("L", kid.eyeL), ("R", kid.eyeR))):
    R = c[3]; pl = np.arcsin(L / R); ph = np.concatenate([[0], np.linspace(0, pl * .86, 9)[1:], np.linspace(pl * .86, pl * 1.25, 9)[1:], np.linspace(pl * 1.25, np.radians(82), 14)[1:]]); r = rho(R, ph); th = np.arange(seg) * 2 * np.pi / seg; dr = (rho(R, ph + 1e-3) - rho(R, np.maximum(ph - 1e-3, 0))) / (1e-3 + np.minimum(ph, 1e-3)); tilt = np.arctan2(dr, r)
    ring = lambda a, k: np.stack([np.outer(k * np.sin(a), np.cos(th)), np.outer(k * np.sin(a), np.sin(th)), np.outer(k * np.cos(a), np.ones(seg))], -1).reshape(-1, 3)
    P, N = ring(ph, r), ring(ph - tilt, np.ones(len(ph))); d, d2, u = lids(e, P + c[:3]); near = (d > -.14) & (d2 > -.14) & (u > -.05) & (u < 1.05); g = np.arange(len(P)).reshape(len(ph), seg); a, b, c_, q = g[:-1], g[1:], np.roll(g[1:], -1, 1), np.roll(g[:-1], -1, 1); I = np.concatenate([np.stack([a, b, c_], -1).reshape(-1, 3), np.stack([a, c_, q], -1).reshape(-1, 3)]); I = I[near[I].any(1)]
    used, inv = np.unique(I, return_inverse=True); VV.append(P[used] + c[:3]); NN.append(N[used]); UU.append(P[used][:, :2] / L); U2.append(np.stack([np.full(len(used), i, float), P[used][:, 2]], 1)); II.append(inv.reshape(-1, 3) + o); o += len(used)
VV, NN, UU, U2, II = (np.concatenate(q) for q in (VV, NN, UU, U2, II)); f = np.cross(VV[II[:, 1]] - VV[II[:, 0]], VV[II[:, 2]] - VV[II[:, 0]]); flip = np.einsum("ij,ij->i", f, NN[II[:, 0]]) < 0; II[flip] = II[flip][:, ::-1]
with open(O + "eyes.bin", "wb") as h: h.write(struct.pack("<4sIII", b"FMSH", len(VV), II.size, 1 | 32)); [q.astype(np.float32).tofile(h) for q in (VV, NN, UU, U2)]; II[:, ::-1].astype(np.int32).tofile(h)
print("eyes", len(VV), "points", len(II), "triangles; iris plane", [round(float(np.sqrt(c[3] ** 2 - L * L) - .085), 4) for c in (kid.eyeL, kid.eyeR)], "middles", kid.eyeL[:3].round(3), kid.eyeR[:3].round(3))

# ---------------------------------------------------------------- what they look like, seen straight on: white above, iris and pupil below; his left eye left. rgb: how much light it gives back; a: how far the wet shine is cut off by the lid (white), the ember of the pupil (iris)
n, lin = 128, lambda a: np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4); img = np.zeros((2 * n, 2 * n, 4), np.float32); PUP = .50
look = lambda a, u, v: cv2.remap(a, (u * a.shape[1] - .5).astype(np.float32), ((1 - v) * a.shape[0] - .5).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP).astype(float)
sd, idt = (cv2.imread(C + "eye/%s_det.png" % q)[..., ::-1].astype(np.float32) / 255 for q in ("sclera", "iris")); lidshade = lambda d, k, w: 1 - k * np.exp(-(np.clip(d, 0, None) / w) ** 1.6)
for i, (e, c) in enumerate((("L", kid.eyeL), ("R", kid.eyeR))):
    for j, reach in enumerate((2.3, 1.12)):
        g = ((np.arange(n) + .5) / n * 2 - 1) * reach; x, y = np.meshgrid(g, -g); r = np.hypot(x, y); s = np.clip(r * L / c[3], 0, .999); ph = np.arcsin(s); P = np.stack([x * L, y * L, np.cos(ph) * c[3]], -1).reshape(-1, 3) + c[:3]; d, d2, u = (q.reshape(n, n) for q in lids(e, P))
        if j == 0:
            uvs = np.stack([ph * x / np.maximum(r, 1e-6), ph * y / np.maximum(r, 1e-6)], -1) / np.radians(115) * .5 + .5; det = 2 * look(sd, uvs[..., 0], uvs[..., 1]); corner = ss(1.25, 2.3, np.abs(x))[..., None] * np.array([.10, .34, .40])
            col = np.array([.46, .395, .36]) * (1 - corner) * (.55 + .45 * det); f = lidshade(d, .70, .15) * (1 - .42 * np.exp(-np.clip(d2, 0, None) / .045)) * (1 - .34 * ss(.55, 1., np.abs(2 * u - 1))); a = ss(.025, .105, d)
        else:
            q = np.clip((r - PUP) / (1 - PUP), 0, 1); ang = (np.arctan2(y, x) / (2 * np.pi)) % 1.; det = 2 * look(idt, ang, q * .98 + .01); stops = np.array([[.030, .016, .010], [.105, .056, .030], [.118, .062, .033], [.098, .052, .028], [.070, .038, .022], [.030, .019, .014]]); at = [0, .14, .38, .62, .85, 1.0]; col = np.stack([np.interp(q, at, stops[:, k]) for k in range(3)], -1) * det
            edge = ss(1.10, .96, r)[..., None]; col = col * edge + np.array([.020, .013, .010]) * (1 - edge); inside = ss(PUP + .03, PUP - .03, r)[..., None]; col = col * (1 - inside) + .0035 * inside; f = lidshade(d, .74, .165); a = np.exp(-(r / (PUP * .62)) ** 2) * inside[..., 0]
        img[j * n:j * n + n, i * n:i * n + n] = np.concatenate([col * f[..., None], a[..., None]], -1)
with open(O + "eyes.tex", "wb") as h: h.write(struct.pack("<III", 2 * n, 2 * n, 4)); img.astype(np.float16).tofile(h)

# ---------------------------------------------------------------- lashes and brows: fewer, each so much thicker
rng = np.random.default_rng(5)
for name, parts, keep in (("lash", ("lash_up", "lash_lo", "lash_up.001", "lash_lo.001"), .5), ("brow", ("brow", "brow.001"), .40)):
    P, W = [], []
    for q in parts: p = head(z[q + "|P"].reshape(-1, 3)).reshape(z[q + "|P"].shape); w = z[q + "|R"] / S_; k = np.sort(rng.permutation(len(p))[:int(len(p) * keep)]); s = slice(None, None, 2); P.append(p[k][:, s]); W.append(np.broadcast_to(w, p.shape[:2])[k][:, s] / keep ** .95)
    m = max(q.shape[1] for q in P); assert all(q.shape[1] == m for q in P); P, W = np.concatenate(P), np.concatenate(W)
    with open(O + name + ".hair", "wb") as h: h.write(struct.pack("<4sII", b"HAIR", *P.shape[:2])); np.concatenate([P, W[..., None]], -1).astype(np.float32).tofile(h)
    print(name, P.shape, "half width mm", (W.min() * 10).round(3), (W.max() * 10).round(3))

# ---------------------------------------------------------------- the stars he carries under his skin: place, radius | facing, how it trembles | colour, named or not
c = starmap.on_face(kid); t, w = pearl.hit(kid, c["xy"]); m = t >= 0; c = {q: v[m] for q, v in c.items()}; big = c["i"] >= 0; rng = np.random.default_rng(12); n_ = len(c["d"]); ph, rnd = rng.uniform(0, 6.28, n_), rng.random(n_)
rad = np.where(big, .0085 + .0300 * c["d"] / .85, .0070 + .0300 * c["d"] / .85); p, tx, ty, nn = kid.frame(V, t[m], w[m], vn); bv = np.clip(c["bv"], -.2, 1.6)[:, None]; tint = 1 + (bv - .4) * np.array([.14, .0, -.18])
np.concatenate([p + nn * .006, rad[:, None], nn, (ph + 6.2832 * np.floor(rnd * 64))[:, None], tint, big[:, None]], 1).astype(np.float32).tofile(O + "face_stars.buf"); print("stars", n_, "named", int(big.sum()), "radius mm", (rad.min() * 10).round(3), (rad.max() * 10).round(3))

# ---------------------------------------------------------------- whose light they borrow: the skin just under each eye, and in the middle of each brow
sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nh, nl = man["parts"]["head"]["fine"][1], man["parts"]["low"]["fine"][1]; hs = ((sk[-nl - nh:-nl, :3].astype(float) - T_) / S_) @ B; from scipy.spatial import cKDTree
at = lambda q: int(cKDTree(hs).query(q)[1]) + man["parts"]["head"]["fine"][0]; man["face"] = dict(eye=[[*map(float, c[:3])] for c in (kid.eyeL, kid.eyeR)], plane=[float(np.sqrt(c[3] ** 2 - L * L) - .085) for c in (kid.eyeL, kid.eyeR)], lim=[float(np.arcsin(L / c[3])) for c in (kid.eyeL, kid.eyeR)], under=[at(c[:3] + [0, -1.25, 1.2]) for c in (kid.eyeL, kid.eyeR)], brow=[at(c[:3] + [0, 1.9, 1.6]) for c in (kid.eyeL, kid.eyeR)])
print("head points", hs.shape, hs.min(0).round(2), hs.max(0).round(2), man["face"], [hs[i - man["parts"]["head"]["fine"][0]].round(2) for i in man["face"]["under"] + man["face"]["brow"]]); json.dump(man, open(O + "boy.json", "w"))
