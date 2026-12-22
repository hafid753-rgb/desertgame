"""the rest of him: sword in its own axes, hair in the head's axes with its moving guides, and the ground the light bounces off.  boy_data.py [sword] [hair] [ground]"""
import sys, os, json, struct, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/boy/"; sys.path.insert(0, S + "/gm/tools"); sys.path.insert(0, S + "/tz/src")
what = sys.argv[1:] or ["sword", "hair", "ground"]; man = json.load(open(O + "boy.json")); F0, F1 = man["first"], man["last"]; G = lambda v: np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1).astype(np.float32)


def tex(path, a): a = np.asarray(a, np.float32); a = a[..., None] if a.ndim == 2 else a; h, w, c = a.shape; b = open(path, "wb"); b.write(struct.pack("<III", w, h, c)); a.astype(np.float16).tofile(b); b.close()


if "sword" in what:
    z = np.load(S + "/gm/data/f0440.npz"); an = np.load(C + "anim.npz"); k = 440 - int(an["fr"][0]); p, R = an["swP"][k].astype(float), an["swR"][k].astype(float); groups = dict(steel=["blade"], brass=["guard", "band", "band.001", "band.002", "pommel"], leather=["grip"])
    for m, ps in groups.items():
        VV, NN, UU, II, o = [], [], [], [], 0
        for q in ps:
            L = z[q + "|loop"]; key = [L[:, None].astype(np.int64), np.round(z[q + "|N"] * 2000).astype(np.int64)]; uv = z[q + "|uv"] if q + "|uv" in z.files else np.zeros((len(L), 2), np.float32); key.append(np.round(uv * 1e6).astype(np.int64)); _, fi, inv = np.unique(np.concatenate(key, 1), axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); VV.append((z[q + "|V"][L[fi]] - p) @ R); NN.append(z[q + "|N"][fi] @ R); UU.append(uv[fi]); II.append(inv[z[q + "|tri"]] + o); o += len(fi)
        V, N, U, I = (np.concatenate(x) for x in (VV, NN, UU, II)); h = open(O + "sword_%s.bin" % m, "wb"); h.write(struct.pack("<4sIII", b"FMSH", len(V), I.size, 1)); G(V).tofile(h); G(N).tofile(h); U.astype(np.float32).tofile(h); I[:, ::-1].astype(np.int32).tofile(h); h.close(); print(m, len(V), "points", V.min(0).round(3), V.max(0).round(3))
if "hair" in what:
    import kidgeo, head_guides
    kid = kidgeo.Kid(C + "kid.npz"); h = head_guides.make(kid); g = np.load(C + "hair_guides.npy", mmap_mode="r"); z = np.load(S + "/gm/data/f0440.npz"); n = 15000; R = z["hair|R"]; h.x = g[440].astype(float); P = h.strands(); a = np.load(C + "anim.npz"); from hair_sim import anchor
    S_, T_, hb = anchor(); B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); W = P[:n] @ B.T * S_ + T_; hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12)[440 - F0]; Rk, X = hd[:9].reshape(3, 3), hd[9:]; W = (W - hb) @ Rk.T + X; print("strands rebuilt: gap to the film mm", np.abs(W - z["hair|P"][:n]).max() * 1e3)
    M = P.shape[1]; U = h.i + h.f; d = np.gradient(h.P0, h.u, axis=1) / np.maximum(h.lam, .1)[:, None, None]                 # how the strand runs, for each step along its guide
    with open(O + "hair.buf", "wb") as f: f.write(struct.pack("<III", n, M, h.x.shape[0])); np.concatenate([h.P0[:n], (R[:n] / S_)[..., None]], -1).astype(np.float32).tofile(f); d[:n].astype(np.float32).tofile(f); np.stack([np.repeat(h.ci[:n, None], M, 1), U[:n]], -1).astype(np.float32).tofile(f)
    D = (g[F0:F1 + 1] - h.rest[None]).astype(np.float32); s = np.abs(D).max((1, 2, 3)); print("guides", D.shape, "largest lean cm", s.max().round(2)); q = np.rint(D / s[:, None, None, None] * 32767).astype(np.int16); np.concatenate([q, np.zeros(q.shape[:-1] + (1,), np.int16)], -1).tofile(O + "guides.buf"); s.astype(np.float32).tofile(O + "guides_s.buf"); man["guides"] = list(D.shape[1:3])
    # the few strands of lash and brow never show from behind; the coarse head point nearest each strand's middle lends it its light
    sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nl = man["parts"]["low"]["fine"][1]; from scipy.spatial import cKDTree
    i = cKDTree(sk[-nl:, :3]).query((h.P0[:n, M // 2].astype(float) @ B.T * S_ + T_))[1]; i.astype(np.uint32).tofile(O + "hair_low.buf")
if "ground" in what:
    z = np.load(S + "/gm/data/desert_near.npz"); P, N = z["P"], z["N"]; tex(O + "ground.tex", np.concatenate([P[..., 2:], N[..., :2], z["ok"][..., None].astype(np.float32)], -1)); b = open(S + "/gm/proj/game/film/data/terr_near.pack", "rb").read(); m = struct.unpack("<I", b[4:8])[0]; at = 8; V = []
    for _ in range(m): v, q = struct.unpack("<II", b[at:at + 8]); at += 8; V.append(np.frombuffer(b[at:at + v * 12], np.float32).reshape(-1, 3)); at += v * 24 + q * 4
    V = np.concatenate(V); H = np.load(S + "/gm/data/hor_near.npy"); assert len(V) == len(H); from scipy.spatial import cKDTree
    x, y = np.meshgrid(-9.8 + (np.arange(320) + .5) * 19.6 / 320, -4.9 + (np.arange(240) + .5) * 14.7 / 240); d, i = cKDTree(np.stack([V[:, 0], -V[:, 2]], 1)).query(np.stack([x.ravel(), y.ravel()], 1)); print("ground map", P.shape, "z", P[..., 2].min(), P[..., 2].max(), "horizon point off by up to", d.max().round(3)); far = np.load(S + "/gm/data/horizon.npy").astype(np.float32); print("far horizon", far.shape, far.min(), far.max())
    with open(O + "horizon.buf", "wb") as f: far.reshape(-1)[:720].tofile(f); H[i].astype(np.uint8).tofile(f)
json.dump(man, open(O + "boy.json", "w")); print({f: round(os.path.getsize(O + f) / 1e6, 1) for f in sorted(os.listdir(O))})
