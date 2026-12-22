"""How deep in the hair every bit of hair (and of scalp) lies, as a small volume in the head's own centimetres, and how much of every direction it still sees.
hair_vol.py solid   (bpyenv: where the head is)      hair_vol.py vol   (rtenv: thickness of hair, and what each strand sees)"""
import sys, json, struct, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/boy/"; D = S + "/gm/data/"; sys.path.insert(0, S + "/tz/src")
LO, STEP, N = np.array([-14.4, -7.2, -16.2]), .36, (80, 72, 80); Q = 10

if sys.argv[1] == "solid":
    import kidgeo; kid = kidgeo.Kid(C + "kid.npz"); g = np.stack(np.meshgrid(*[LO[k] + (np.arange(N[k]) + .5) * STEP for k in range(3)], indexing="ij"), -1); sd, _ = kid.sdist(g.reshape(-1, 3)); np.save(D + "head_solid.npy", sd.reshape(N).astype(np.float32)); print("inside", (sd < 0).mean(), sd.min(), sd.max()); raise SystemExit
from numba import njit, prange
b = open(O + "hair.buf", "rb").read(); n, M, K = struct.unpack("<III", b[:12]); P = np.frombuffer(b[12:12 + n * M * 16], np.float32).reshape(n, M, 4); R = P[..., 3].astype(float); P = P[..., :3].astype(float); print("strands", n, "x", M, "half width cm", R.min(), np.median(R), R.max(), "box", P.min((0, 1)).round(1), P.max((0, 1)).round(1)); many = 60000 / n

@njit(cache=True)
def splat(P, R, V, lo, h, many):
    for i in range(P.shape[0]):
        for j in range(P.shape[1] - 1):
            a, c = P[i, j], P[i, j + 1]; L = np.sqrt(((c - a) ** 2).sum()); w = 2 * (R[i, j] + R[i, j + 1]) / 2 * L * many * .7854 / h ** 3           # shadow it throws on average, per volume
            for q in range(3):
                x = (a + (c - a) * (q + .5) / 3 - lo) / h - .5; k = np.floor(x).astype(np.int64); f = x - k
                for u in range(8):
                    t0, t1, t2 = u & 1, (u >> 1) & 1, (u >> 2) & 1; p0, p1, p2 = k[0] + t0, k[1] + t1, k[2] + t2
                    if 0 <= p0 < V.shape[0] and 0 <= p1 < V.shape[1] and 0 <= p2 < V.shape[2]: V[p0, p1, p2] += w / 3 * (f[0] if t0 else 1 - f[0]) * (f[1] if t1 else 1 - f[1]) * (f[2] if t2 else 1 - f[2])

@njit(cache=True)
def tri(V, x0, x1, x2):
    a, b, c = int(np.floor(x0)), int(np.floor(x1)), int(np.floor(x2)); f, g, h = x0 - a, x1 - b, x2 - c; s = 0.
    for u in range(8):
        i, j, k = a + (u & 1), b + ((u >> 1) & 1), c + ((u >> 2) & 1)
        if 0 <= i < V.shape[0] and 0 <= j < V.shape[1] and 0 <= k < V.shape[2]: s += V[i, j, k] * (f if u & 1 else 1 - f) * (g if (u >> 1) & 1 else 1 - g) * (h if (u >> 2) & 1 else 1 - h)
    return s

@njit(cache=True)
def depth(V, p, d, lo, h):
    """thickness of hair (and head) from p on towards d"""
    t, s, w = .12, 0., .24
    for i in range(26):
        q = p + d * (t + w / 2); x = (q - lo) / h - .5
        if x[0] < -1 or x[1] < -1 or x[2] < -1 or x[0] > V.shape[0] or x[1] > V.shape[1] or x[2] > V.shape[2]: break
        s += tri(V, x[0], x[1], x[2]) * w; t += w; w *= 1.09
        if s > 9: break
    return s

@njit(parallel=True, cache=True)
def seen(V, X, dirs, Y, lo, h):
    out = np.zeros((len(X), Y.shape[1])); m = len(dirs)
    for i in prange(len(X)):
        for k in range(m): out[i] += np.exp(-depth(V, X[i], dirs[k], lo, h)) * Y[k]
    return out * 4 * np.pi / m

@njit(parallel=True, cache=True)
def under(V, X, Nn, dirs, lo, h):
    out = np.zeros(len(X)); m = len(dirs)
    for i in prange(len(X)):
        a = b = 0.
        for k in range(m):
            c = (dirs[k] * Nn[i]).sum()
            if c > .05: b += c; a += c * np.exp(-depth(V, X[i] + Nn[i] * .30, dirs[k], lo, h))
        out[i] = a / b
    return out

V = np.zeros(N); splat(P, R, V, LO, STEP, many); sd = np.load(D + "head_solid.npy"); dens = V[V > 0]; print("hair per cm: median", np.median(dens), "95%", np.percentile(dens, 95), "max", dens.max()); H = V.copy(); V = V + np.where(sd < -.30, 12., 0.)
g = (1 + 5 ** .5) / 2; m = 160; i = np.arange(m) + .5; z = 1 - 2 * i / m; a = 2 * np.pi * i / g; dirs = np.stack([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z], 1); x, y, z = dirs.T
Y = np.stack([.282095 + 0 * x, .488603 * y, .488603 * z, .488603 * x, 1.092548 * x * y, 1.092548 * y * z, .315392 * (3 * z * z - 1), 1.092548 * x * z, .546274 * (x * x - y * y)], 1)
at = np.arange(Q) * (M - 1) / (Q - 1); j = np.minimum(at.astype(int), M - 2); f = (at - j)[None, :, None]; X = (P[:, j] * (1 - f) + P[:, j + 1] * f).reshape(-1, 3); s = seen(V, X, dirs, Y, LO, STEP); print("points", X.shape, "share of all directions open: 5/50/95%", np.percentile(s[:, 0] / (.282095 * 4 * np.pi), (5, 50, 95)).round(3))
man = json.load(open(O + "boy.json")); sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nh = man["parts"]["head"]["fine"][1]; r = man["head_rest"]; B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); hp = ((sk[:nh, :3] - np.array(r["T"])) / r["S"]) @ B; hn = sk[:nh, 4:7].astype(float) @ B; Vs = H + np.where(sd < -.9, 12., 0.); u = under(Vs, hp, hn, dirs, LO, STEP); print("skin of the head: light let through 5/50/95%", np.percentile(u, (5, 50, 95)).round(3)); u.astype(np.float32).tofile(O + "head_open.buf")
pack = np.concatenate([X, np.zeros((len(X), 1)), s[:, :8], s[:, 8:], np.zeros((len(X), 3))], 1).astype(np.float32); pack.tofile(O + "hair_see.buf")
with open(O + "hair_vol.bin", "wb") as h: h.write(struct.pack("<III4f", *N, *LO, STEP)); np.stack([np.minimum(V, 14.), np.minimum(H, 14.)], -1).transpose(2, 1, 0, 3).astype(np.float16).tofile(h)
print("written", pack.shape, pack.nbytes / 1e6, "MB")
