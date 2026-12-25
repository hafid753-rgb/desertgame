"""His face in the close-up lit from light.npz, beside the film's own light: face_lit.py stem frame ... (rtenv; the film's layers come from exr.py, written with bpyenv)"""
import sys, json, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_light import *
SHARE = dict(pearl=.92, cool=.92, ice=.80, flash=.86, violet=.88, rose=.62, gold=.46, ember=.46, dim=.62, midnight=.42, dark=1.); SKIN = np.array([.27, .125, .07]); SAND = np.array([.434, .283, .177])
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
def dirn(az, alt): a, e = np.radians(az), np.radians(alt); return np.stack([-np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)], -1)


def lamps(r):                                                    # what falls on his skin: direction (world), colour, strength, half the width, kind
    o = []; far = float(ss(10.4, 11.6, r["f"] / 24.))
    for l in r["lamps"]:
        e = l["e"] * (1. if l["kind"] == "acc" else SHARE[l["st"]])
        if e > 2e-3: o.append((dirn(l["az"], l["alt"]), np.array(l["c"]), e, l["an"] / 2, l["kind"]))
    if far > 0: o += [(dirn(118, 26), np.array([.42, .64, 1.]), 1.6 * far, .03, "rim"), (dirn(66, 24), np.array([.62, .78, 1.]), .5 * far, .07, "key")]
    return o


def headdir(r, d): b = np.asarray(d) @ np.array(r["head"]["R"]).reshape(3, 3); return np.stack([b[..., 0], b[..., 2], -b[..., 1]], -1)
def around(dirs, d, h, soft=.045):                               # a lamp as wide as h spread over the directions: weights that add up to the light it gives a surface that faces it
    a = np.arccos(np.clip(dirs @ d, -1, 1)); h = max(h, .055); w = ss(h + soft, h - soft, a); x = np.maximum(dirs @ d, 0) * 4 * np.pi / len(dirs); return w / max((w * x).sum(), 1e-9) * (1 + np.cos(h)) / 2


SKY = None
def surround(r, dirs):                                           # sky and sand round him
    global SKY
    if SKY is None: SKY = np.load(S + "/gm/data/sky_world.npy")[::4, ::4].astype(np.float64)
    R = np.array(r["head"]["R"]).reshape(3, 3); w = np.stack([dirs[:, 0], -dirs[:, 2], dirs[:, 1]], 1) @ R.T; q = w * [-1, -1, 1]; h, wd = SKY.shape[:2]; u = (np.arctan2(q[:, 1], -q[:, 0]) / (2 * np.pi) + .5) % 1.; v = np.arctan2(q[:, 2], np.hypot(q[:, 0], q[:, 1])) / np.pi + .5
    L = SKY[np.clip(((1 - v) * h).astype(int), 0, h - 1), np.clip((u * wd).astype(int), 0, wd - 1)] * .22; E = np.zeros(3); far = float(ss(10.4, 11.6, r["f"] / 24.))
    for l in r["lamps"]:
        if l["kind"] == "key": az = l["az"]; e = l["e"] * SHARE[l["st"]]; rk = max(abs(az), 64.); rk = rk + (103 - rk) * far; E += np.array(l["c"]) * e * (.60 + 1.1 * far) * np.sin(np.radians(13 + 3 * far))
        if l["kind"] == "rim" and l["st"] != "dark": E += np.array(l["c"]) * l["e"] * SHARE[l["st"]] * .06 * np.sin(np.radians(l["alt"]))
    E += np.array([.42, .64, 1.]) * (.20 + .82 * far) * np.sin(np.radians(16)); up = SKY[: h // 2].reshape(-1, 3).mean(0) * .22 * np.pi; g = SAND * (E + up) / np.pi * .9; return np.where(w[:, 2:3] > 0, L, g), g


class Skin:
    def __init__(s, K=48, blur=(9, 2, 0), bounce=True):
        q = np.load(D + "light.npz"); s.dirs, s.id, s.ring, s.own = q["dirs"], q["id"], q["ring"], q["own"]; T = q["T"].astype(np.float32); s.n1 = int(s.ring.max()) + 1; s.cloth = q["cloth"]
        G = (T.T @ T).astype(np.float64); w, V = np.linalg.eigh(G); s.V = V[:, ::-1][:, :K].astype(np.float32); s.left = w[::-1][K:].clip(0).sum() / w.sum(); s.C = T @ s.V; cs = q["cos"].astype(np.float32) * (4 * np.pi / len(s.dirs)); s.K = K
        from scipy.sparse import csr_matrix, diags, coo_matrix
        a, k = np.where(s.own >= 0); s.B = csr_matrix((cs[a, k] / np.pi, (a, s.own[a, k])), (len(s.id), len(s.id))); s.CB = [s.C + sum_ for sum_ in (0., 0., 0.)]
        if bounce: b1 = s.B @ s.C; b2 = s.B @ b1; s.CB = [s.C + r * b1 + r * r * b2 for r in SKIN]; s.cl = [s.cloth + r * (s.B @ s.cloth) for r in SKIN]
        rm = np.full(s.n1, -1); rm[s.id] = np.arange(len(s.id)); e = np.concatenate([s.ring[:, [i, (i + 1) % 4]] for i in range(4)] + [s.ring[:, [0, 2]], s.ring[:, [1, 3]]]); e = rm[e]; e = e[(e >= 0).all(1)]; e = np.unique(np.concatenate([e, e[:, ::-1]]), axis=0); s.e = e; s.rm = rm
    def spread(s, P, sig, C):                                    # light wanders under the skin: sums of soft spots, sig in cm
        from scipy.spatial import cKDTree; from scipy.sparse import coo_matrix, diags
        p = P[s.id]; o = 0.
        for sg, w in sig:
            if sg < .02: o = o + w * C; continue
            t = cKDTree(p).sparse_distance_matrix(cKDTree(p), 2.6 * sg, output_type="coo_matrix"); m = coo_matrix((np.exp(-t.data ** 2 / (2 * sg * sg)) * s.area[t.col], (t.row, t.col)), t.shape).tocsr(); o = o + w * (diags(1 / np.maximum(np.asarray(m.sum(1)).ravel(), 1e-9)) @ (m @ C))
        return o


def pixels(z, r, W, H):                                          # what every pixel of the picture sees of his skin: triangle, weights
    P = z["R0"] + z["D"][int(np.where(z["fr"] == r["f"])[0][0])].astype(np.float32); Ff = z["Ff"]; T = np.concatenate([Ff[:, [0, 1, 2]], Ff[:, [0, 2, 3]]]); sc = rtcs.EmbreeScene(); TriangleMesh(sc, P[T].astype(np.float32)); R = np.array(r["cam"]["R"]).reshape(3, 3); c = np.array(r["cam_head"]); f = r["cam"]["lens"] / 36.
    x, y = (np.arange(W) + .5) / W - .5, (.5 - (np.arange(H) + .5) / H) * H / W; X, Y = np.meshgrid(x, y); d = unit(np.stack([X, Y, -f * np.ones_like(X)], -1)) @ R.T; d = headdir(r, d); q = sc.run(np.repeat(c[None], W * H, 0).astype(np.float32), d.reshape(-1, 3).astype(np.float32), query="INTERSECT", output=1); h = q["primID"].reshape(H, W); u, v = q["u"].reshape(H, W), q["v"].reshape(H, W); return P, T, h, np.stack([1 - u - v, u, v], -1), d, q["tfar"].reshape(H, W)


def smooth_vn(P, F): return normals(P.astype(float), F)
