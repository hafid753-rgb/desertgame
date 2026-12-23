"""His face for the engine's close-up: which points, how they hang together, and the few shapes that carry all its movement: face_geo.py [shapes]   (bpyenv, after face_dump.py and face_bake.py)
-> data/face/geo.npz"""
import os, sys, json, time, numpy as np
S = os.environ["FILM_WORK"]; D = S + "/gm/data/face/"; sys.path.insert(0, S + "/tz/src"); import kidgeo as K
KS = int(sys.argv[1]) if len(sys.argv) > 1 else 32; t0 = time.time(); z = np.load(D + "shape.npz"); R0, Ff, vn = z["R0"], z["Ff"], z["vn"]; rows = json.load(open(D + "frames.json")); hz = np.load(D + "hairs.npz"); at = np.load(D + "attr.npz")
see = np.zeros(len(R0), bool)
for r in rows[::4]: v = np.array(r["cam_head"]) - R0; v /= np.linalg.norm(v, axis=1, keepdims=True); see |= (v * vn).sum(1) > -.12
see &= K.hairline(R0) < 1.2; q = see[Ff].any(1); F = Ff[q]; used = np.unique(F); rm = np.full(len(R0), -1); rm[used] = np.arange(len(used)); F1 = rm[F]; n = len(used); n1all = int(Ff[:, 0].max()) + 1; fmin = int(Ff[:, 2].min()); print("quads", len(F), "points", n)
# where each point reads its light: itself, the two ends of its edge or the four corners of its square on the once refined head
ref = np.zeros((len(R0), 4), np.int64); ref[:n1all] = np.arange(n1all)[:, None]; o = np.argsort(Ff[:, 2], kind="stable"); c4 = Ff[o][:, 0].reshape(-1, 4); ref[Ff[o][::4, 2]] = c4; ed = np.unique(np.concatenate([Ff[:, [1, 0]], Ff[:, [3, 0]]]), axis=0); eid, st, cn = np.unique(ed[:, 0], return_index=True, return_counts=True); a = ed[st, 1]; b = ed[st + cn - 1, 1]; ref[eid] = np.stack([a, b, a, b], 1); ref = ref[used]; id1 = np.unique(ref); r1 = np.full(n1all, -1); r1[id1] = np.arange(len(id1)); ref1 = r1[ref]; print("light points", len(id1))
# four neighbours round each point, so that a normal is one cross product
nx, pv = [{} for _ in range(n)], None
for k in range(4):
    for v, x, p in zip(F1[:, k].tolist(), F1[:, (k + 1) % 4].tolist(), F1[:, (k + 3) % 4].tolist()): nx[v][x] = p
near = np.zeros((n, 4), np.int64)
for v in range(n):
    d = nx[v]; ends = set(d.values()); s = next((x for x in d if x not in ends), next(iter(d))); ring = [s]
    while ring[-1] in d and d[ring[-1]] not in ring: ring.append(d[ring[-1]])
    m = len(ring); near[v] = (ring[0], ring[2], ring[1], ring[3]) if m == 4 else (ring[1], ring[0], ring[2], ring[0]) if m == 3 else (ring[0], v, ring[-1], v) if m == 2 else (ring[0], ring[m // 2], ring[max(1, round(m * .25))], ring[round(m * .75) % m])
P = R0[used].astype(float); nn = np.cross(P[near[:, 0]] - P[near[:, 1]], P[near[:, 2]] - P[near[:, 3]]); flip = (nn * vn[used]).sum(1) < 0; near[flip] = near[flip][:, [1, 0, 2, 3]]; nn[flip] *= -1; nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-12); c = (nn * vn[used]).sum(1); print("normals against the film's: worst 1 % / 0.1 %", np.degrees(np.arccos(np.clip(np.percentile(c, (1, .1)), -1, 1))).round(1), "%.0f s" % (time.time() - t0), flush=True)
# all that moves: skin, lashes, brows, wet lines
keys = [k for k in hz.files]; H = [hz[k] for k in keys]; shp = [h.shape[1:-1] for h in H]; H = np.concatenate([h.reshape(len(h), -1, 3) for h in H], 1).astype(np.float32); X = np.concatenate([R0[used] + z["D"][:, used].astype(np.float32), H], 1); fr = z["fr"]; w8 = np.ones(X.shape[1]); w8[np.concatenate([P[:, 1] < -5.5, np.zeros(H.shape[1], bool)])] = .3; mean = X.mean(0); Y = (X - mean) * np.sqrt(w8)[None, :, None]; G = np.zeros((len(X), len(X)))
for i in range(0, X.shape[1], 20000): q_ = Y[:, i:i + 20000].reshape(len(X), -1); G += q_ @ q_.T
w, V = np.linalg.eigh(G); W = V[:, ::-1][:, :KS]; W = W / np.abs(W).max(0); B = np.stack([np.linalg.lstsq(W, X[:, :, c] - mean[:, c], rcond=None)[0] for c in range(3)], -1)                                                     # frames x shapes, shapes x points x 3
sc = np.maximum(np.abs(B).max((0, 2)), 1e-6); q8 = np.rint(B / sc[None, :, None] * 127).astype(np.int8); worst = np.zeros(X.shape[1])
for j in range(len(X)): e = np.linalg.norm(mean + np.einsum("k,kpc->pc", W[j], q8 / 127. * sc[None, :, None]) - X[j], axis=1); worst = np.maximum(worst, e)
f_ = P[:, 1] > -5.5; print("shapes", KS, "gap cm: face 50/99/99.9/100 %", np.percentile(worst[:n][f_], (50, 99, 99.9, 100)).round(4), "neck", np.percentile(worst[:n][~f_], (50, 100)).round(4), "hairs", np.percentile(worst[n:], (50, 99, 100)).round(4), "%.0f s" % (time.time() - t0), flush=True)
film = np.zeros(len(R0), np.float32); film[at["film_used"]] = at["film"]; fn = vn.copy(); d3 = at["film_n"]; fn[at["film_used"]] = np.stack([d3[:, 0], d3[:, 2], -d3[:, 1]], 1); fn = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9); print("broad normals against his own", np.degrees(np.arccos(np.clip((fn * vn).sum(1)[at["film_used"]], -1, 1))).mean().round(1), "degrees")
np.savez(D + "geo.npz", used=used, F=F1, uv=z["uvf"][q], mat=z["mif"][q], ref=ref1, id1=id1, near=near, mean=mean.astype(np.float32), shape=q8, scale=sc.astype(np.float32), weight=W.astype(np.float32), frames=fr, film=film[used], film_n=fn[used].astype(np.float32), keys=np.array(keys), key_shape=np.array([list(s) + [1] * (2 - len(s)) for s in shp]), margin=z["margin"][used], under=z["under"][used]); print("written", n, "+", X.shape[1] - n, "%.0f s" % (time.time() - t0))
