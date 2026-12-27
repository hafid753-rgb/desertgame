"""His performance as a puppeteer's strings (where pelvis, chest, head, hands and feet go, how the fingers curl), 24 a second, and his hair at rest with the shape
of his skull: what the engine needs to move him itself.   run with bpyenv python   ->  data/live/"""
import os, sys, json, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); sys.argv = sys.argv[:1]; O = S + "/gm/proj/game/film/data/live/"; C = S + "/tz/cache/"
import rig as R, anim, dune
put = lambda n, a, t=np.float32: np.asarray(a).astype(t).tofile(O + n + ".buf"); man = json.load(open(O + "live.json")); rg = anim.rg; z = np.load(C + "anim.npz")


def quat(M):
    v = R.log(M); a = np.linalg.norm(v); s = np.sin(a / 2) / a if a > 1e-9 else .5; return [*(v * s), np.cos(a / 2)]


ROT = ("pelvis_R", "chest_R", "head_R", "footL_R", "footR_R", "handL_R", "handR_R"); VEC = ("pelvis", "footL", "footR", "kneeL", "kneeR", "handL", "handR", "elbowL", "elbowR"); rows = []; fr = np.arange(290, 613); worst = 0.; last = {}
for f in fr:
    q = anim.pose(f / 24.); D, X = rg.pose(q); i = f - int(z["fr"][0]); worst = max(worst, abs(D - z["D"][i]).max(), abs(X - z["X"][i]).max()); r = []
    for k in ROT:
        a = np.array(quat(q[k]))
        if k in last and a @ last[k] < 0: a = -a
        last[k] = a; r += a.tolist()
    for k in VEC: r += list(map(float, q[k]))
    r += [float(q["clavL"][0]), float(q["clavL"][1]), float(q["clavR"][0]), float(q["clavR"][1])]
    for sd in "LR": c = q["curl" + sd]; r += [float(x) for k in range(1, 6) for x in c[k]] + [float(c["oppose"])]
    rows.append(r)
put("strings", rows); man["strings"] = dict(first=int(fr[0]), last=int(fr[-1]), width=len(rows[0]), rot=ROT, vec=VEC); print("strings", np.shape(rows), "rig against the film's own bones, worst", worst)
man["limb"] = {k: list(map(float, v)) for k, v in rg.L.items()}; man["hand"] = {sd: {k: np.asarray(v).tolist() for k, v in h.items()} for sd, h in rg.hand.items()}
sw = np.concatenate([np.array([np.r_[anim.sword(f / 24.)[1].reshape(-1), anim.sword(f / 24.)[0]] for f in fr])]); put("sword", sw)
man["fist"] = {str(k): v for k, v in anim.FIST.items()}; man["rest"] = {str(k): v for k, v in anim.REST.items()}; man["open"] = {str(k): v for k, v in anim.OPEN.items()}; man["origin"] = anim.O.tolist()

# hair
import kidgeo as K, head_guides, hair_sim
kid = K.Kid(C + "kid.npz"); h = head_guides.make(kid); g = np.load(C + "hair_guides.npy", mmap_mode="r"); print("hair", h.rest.shape, "against the film's: lean of a root", abs(g[304][:, 0] - h.rest[:, 0]).max()); put("hair_rest", np.concatenate([h.rest, np.repeat(h.seg[:, None, None], h.K, 1)], -1))
lo = np.minimum(h.rest.reshape(-1, 3).min(0), g[304:].reshape(-1, 3).min(0)) - 1.5; hi = np.maximum(h.rest.reshape(-1, 3).max(0), g[304:].reshape(-1, 3).max(0)) + 1.5; n = np.ceil((hi - lo) / .55).astype(int); ax = [lo[i] + (np.arange(n[i]) + .5) / n[i] * (hi - lo)[i] for i in range(3)]; P = np.stack(np.meshgrid(*ax, indexing="ij"), -1); d, nn = kid.sdist(P.reshape(-1, 3)); vol = np.concatenate([d[:, None], nn], 1).reshape(*n, 4).transpose(2, 1, 0, 3).astype(np.float16); vol.tofile(O + "skull.buf")
r2 = np.random.default_rng(9); ks = r2.normal(size=(6, 3)); ks = ks / np.linalg.norm(ks, axis=1, keepdims=True) * 2 * np.pi / np.array([26, 18, 13, 9, 7, 5])[:, None]; am = r2.normal(size=(6, 3)); am = am / np.linalg.norm(am, axis=1, keepdims=True) * np.array([.42, .36, .30, .24, .18, .14])[:, None]; ph = r2.uniform(0, 6.28, 6)
man["hair"] = dict(locks=int(h.rest.shape[0]), bits=int(h.K), skull=n.tolist(), lo=lo.tolist(), size=(hi - lo).tolist(), waves=np.concatenate([ks, ph[:, None], am, 0 * ph[:, None]], 1).tolist()); print("skull", n, vol.nbytes / 1e6, "MB")
put("hair_304", g[304]); json.dump(man, open(O + "live.json", "w")); print(list(man))
