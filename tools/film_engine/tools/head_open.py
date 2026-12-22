"""how much light the hair lets through to every point of his head, counted with rays past the film's own 60,000 hairs (rtenv)
-> data/boy/head_open.buf: one number a point (share of an even sky)     usage: head_open.py [rays]"""
import sys, json, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; sys.path.insert(0, S + "/tz/src"); O = S + "/gm/proj/game/film/data/boy/"
from hair_sim import anchor
from embreex import rtcore_scene as rs
from embreex.mesh_construction import TriangleMesh
K = int(sys.argv[1]) if len(sys.argv) > 1 else 512; rng = np.random.default_rng(5); man = json.load(open(O + "boy.json")); S_, T_, hb = anchor(); B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12)[440 - man["first"]].astype(float); Rk, X = hd[:9].reshape(3, 3), hd[9:]
z = np.load(S + "/gm/data/f0440.npz", allow_pickle=True); tohead = lambda W: ((((W - X) @ Rk) + hb - T_) / S_) @ B
P = tohead(z["hair|P"].astype(float)); R = z["hair|R"].astype(float) / S_; SV = tohead(z["skin|V"].astype(float)); ST = z["skin|loop"][z["skin|tri"]]
sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nh = man["parts"]["head"]["fine"][1]; r = man["head_rest"]; hp = ((sk[:nh, :3] - np.array(r["T"])) / r["S"]) @ B; hn = sk[:nh, 4:7].astype(float) @ B; hn /= np.maximum(np.linalg.norm(hn, axis=1, keepdims=True), 1e-9)
n, M = P.shape[:2]; g = np.gradient(P, axis=1); g /= np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-12); e = np.cross(g, rng.normal(size=(n, 1, 3)) + 0 * P); e /= np.maximum(np.linalg.norm(e, axis=-1, keepdims=True), 1e-12); w = (R * np.pi / 2)[..., None]        # flat ribbons turned every way round, widened so that on average they shade like round hairs
V = np.stack([P - e * w, P + e * w], 2).reshape(-1, 3); o = (np.arange(n)[:, None] * M + np.arange(M - 1)[None]).ravel() * 2; F = np.concatenate([np.stack([o, o + 1, o + 2], 1), np.stack([o + 1, o + 3, o + 2], 1)])
hair = rs.EmbreeScene(); TriangleMesh(hair, V.astype(np.float32), F.astype(np.int32)); skin = rs.EmbreeScene(); TriangleMesh(skin, SV.astype(np.float32), ST.astype(np.int32)); a = np.cross(hn, [.31, .22, .92]); a /= np.linalg.norm(a, axis=1, keepdims=True); b = np.cross(hn, a); bare = np.zeros(nh); real = np.zeros(nh); g_ = (np.arange(K) + .5) / K; gold = np.arange(K) * .61803398875
for k in range(K):
    rr = np.sqrt(g_[k]); ph = 6.28318 * ((gold[k] + rng.random(nh)) % 1); D = a * (rr * np.cos(ph))[:, None] + b * (rr * np.sin(ph))[:, None] + hn * np.sqrt(1 - g_[k]); d = D.astype(np.float32)
    j = rng.normal(0, .06, (nh, 2)); q = hp + a * j[:, :1] + b * j[:, 1:]                                                     # a little to the side each time: a point stands for its surroundings
    free = skin.run((q + hn * .06).astype(np.float32), d, output=1)["geomID"] < 0; t = hair.run((q + hn * .02).astype(np.float32), d, output=1)["geomID"] < 0; bare += free; real += free & t
u = real / np.maximum(bare, 1); old = np.fromfile(O + "head_open.buf", np.float32); print("points", nh, "rays", K, "| before 5/50/95%", np.percentile(old, (5, 50, 95)).round(3), "| now", np.percentile(u, (5, 50, 95)).round(3)); np.save(S + "/gm/data/head_open_before.npy", old) if not __import__("os").path.exists(S + "/gm/data/head_open_before.npy") else None; u.astype(np.float32).tofile(O + "head_open.buf")
