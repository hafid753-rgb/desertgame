"""which directions every bit of the game's hair can see, counted with rays past all of the film's 60,000 hairs and his head (rtenv)
-> data/boy/hair_see.buf  per point: place, how much the finish keeps of its light | 16 x 16 directions (octahedron, the head's own axes), two bits each: how many of 3 rays get out
-> data/boy/hair_lobes.buf  what one hair sends on, by angle round it (25) and by how far it leans towards the eye (12, 8 degrees apart): R, TT rgb | the rest rgb
usage: hair_see.py"""
import sys, json, struct, time, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; sys.path[:0] = [S + "/tz/src", S + "/gm/tools"]; O = S + "/gm/proj/game/film/data/boy/"; K = 3; N = 16; Q = 10; t0 = time.time()
from hair_sim import anchor
from hair_lobes import lobes
from embreex import rtcore_scene as rs
from embreex.mesh_construction import TriangleMesh
TH = np.radians(np.arange(12) * 8.); bins = 32; A = np.zeros((24, 25, 4), np.float32)
for q in range(bins):
    for i, th in enumerate(TH):
        l = lobes(min(.994 * (1 + 2 * ((q + .5) / bins - .5) * .18), .9999), .30, .23, .34, ior=1.48, n=801, th=min(th, np.radians(86))); A[i, :, 0] += np.array(l["R"])[:, 0] / bins; A[i, :, 1:] += np.array(l["TT"]) / bins; A[12 + i, :, :3] += (np.array(l["TRT"]) + np.array(l["rest"])) / bins
A.tofile(O + "hair_lobes.buf"); w = np.full(25, 2 * np.pi / 24); w[[0, -1]] /= 2; every = np.stack([(A[:12, :, :1] * w[None, :, None]).sum(1) + (A[:12, :, 1:] * w[None, :, None]).sum(1) + (A[12:, :, :3] * w[None, :, None]).sum(1)], 0)[0]; print("sent on in all, by lean 0 8 .. 88 degrees:", every.round(3).tolist()); c = np.cos(TH); print("an even sky:", ((every * c[:, None]).sum(0) / c.sum()).round(4))
rng = np.random.default_rng(6); man = json.load(open(O + "boy.json")); S_, T_, hb = anchor(); B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12)[440 - man["first"]].astype(float); Rk, X0 = hd[:9].reshape(3, 3), hd[9:]
z = np.load(S + "/gm/data/f0440.npz", allow_pickle=True); tohead = lambda W: ((((W - X0) @ Rk) + hb - T_) / S_) @ B; P = tohead(z["hair|P"].astype(float)); R = z["hair|R"].astype(float) / S_; SV = tohead(z["skin|V"].astype(float)); ST = z["skin|loop"][z["skin|tri"]]
n, M = P.shape[:2]; g = np.gradient(P, axis=1); g /= np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-12); e = np.cross(g, rng.normal(size=(n, 1, 3)) + 0 * P); e /= np.maximum(np.linalg.norm(e, axis=-1, keepdims=True), 1e-12); w = (R * np.pi / 2)[..., None]; V = np.stack([P - e * w, P + e * w], 2).reshape(-1, 3); o = (np.arange(n)[:, None] * M + np.arange(M - 1)[None]).ravel() * 2; F = np.concatenate([np.stack([o, o + 1, o + 2], 1), np.stack([o + 1, o + 3, o + 2], 1)])
sc = rs.EmbreeScene(); TriangleMesh(sc, SV.astype(np.float32), ST.astype(np.int32)); TriangleMesh(sc, V.astype(np.float32), F.astype(np.int32))
own = struct.unpack("<III", open(O + "hair.buf", "rb").read(12))[0]; at = np.arange(Q) * (M - 1) / (Q - 1); j = np.minimum(at.astype(int), M - 2); f = (at - j)[None, :, None]; X = (P[:own, j] * (1 - f) + P[:own, j + 1] * f).reshape(-1, 3)


def octa(u):                                                    # square -> direction
    p = u * 2 - 1; d = np.concatenate([p, 1 - np.abs(p).sum(-1, keepdims=True)], -1); m = d[..., 2] < 0; q = (1 - np.abs(d[..., [1, 0]])) * np.where(d[..., :2] >= 0, 1, -1); d[..., :2] = np.where(m[..., None], q, d[..., :2]); return d / np.linalg.norm(d, axis=-1, keepdims=True)


if __name__ == "__main__":
    see = np.zeros((len(X), N * N), np.uint8)
    for y in range(N):
        for x in range(N):
            for k in range(K): d = octa((np.array([x, y]) + rng.random((len(X), 2))) / N); see[:, y * N + x] += sc.run((X + d * .012).astype(np.float32), d.astype(np.float32), output=1)["geomID"] < 0
    print("points", len(X), "rays", len(X) * K * N * N // 10 ** 6, "million", round(time.time() - t0), "s; open: mean by place along the hair", (see.mean(1) / K).reshape(own, Q).mean(0).round(3))
    # near the scalp the film's finish holds the shine back (it takes the pixel for dry skin): .7 of it, by how much of the pixel is scalp
    from scipy.spatial import cKDTree
    sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nh = man["parts"]["head"]["fine"][1]; r = man["head_rest"]; hp = ((sk[:nh, :3] - np.array(r["T"])) / r["S"]) @ B; op = np.fromfile(O + "head_open.buf", np.float32); keep = 1 - .7 * .8 * op[cKDTree(hp).query(np.repeat(P[:own, 0], Q, 0))[1]]; print("kept by the finish 5/50/95%", np.percentile(keep, (5, 50, 95)).round(2))
    out = np.zeros((len(X), 20), np.float32); out[:, :3] = X; out[:, 3] = keep; b4 = see.reshape(len(X), 64, 4); out[:, 4:] = np.frombuffer((b4[..., 0] | b4[..., 1] << 2 | b4[..., 2] << 4 | b4[..., 3] << 6).astype(np.uint8).tobytes(), np.float32).reshape(len(X), 16); out.tofile(O + "hair_see.buf"); print("written", out.nbytes / 1e6, "MB")
