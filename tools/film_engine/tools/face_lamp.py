"""The light on his face for every moment of the close-up, as few numbers: face_lamp.py [parts]   (rtenv, after face_light.py, face_sss.py and face_geo.py)
-> data/face/lamp.npz:  E = U @ c[frame]: light that comes out of the skin (over PI, before the way it is seen); open = V @ s[frame, lamp]: how much of each lamp a point sees; lamps by slot: a lamp keeps its slot as long as it burns"""
import sys, json, struct, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_lit import *
from scipy.sparse import load_npz, csr_matrix
KE, KV = 48, 48; KIND = dict(key=0, fill=1, rim=2, acc=3); PART = dict(key=1., fill=.85, rim=1.13, sky=1., sand=.31, own=.3, scarf=.4, flash=.82)


def named(r):                                                    # as lamps() in face_lit.py, with a name for each
    o = {}; n = {}; far = float(ss(10.4, 11.6, r["f"] / 24.))
    for l in r["lamps"]:
        k = (l["st"], l["kind"]); n[k] = n.get(k, -1) + 1; e = l["e"] * (1. if l["kind"] == "acc" else SHARE[l["st"]]) * (PART["flash"] if k == ("flash", "key") else 1.); t = r.get("run", {}).get(l["st"], 0)
        if e > 5e-4: o[k + (n[k],)] = (dirn(l["az"], l["alt"]), np.array(l["c"]) * e, l["an"] / 2, l["kind"])
    if far > 0: o[("moon", "rim", 0)] = (dirn(118, 26), np.array([.42, .64, 1.]) * 1.6 * far, .03, "rim"); o[("moon", "key", 0)] = (dirn(66, 24), np.array([.62, .78, 1.]) * .5 * far, .07, "key")
    return o


if __name__ == "__main__":
    t0 = time.time(); rows = json.load(open(D + "frames.json")); nf = len(rows); q = np.load(D + "light.npz"); T0 = q["T"].astype(np.float32); dirs, own, cs, cloth = q["dirs"], q["own"], q["cos"].astype(np.float32), q["cloth"]; dw = 4 * np.pi / len(dirs); n1 = len(T0); id1 = np.load(D + "geo.npz")["id1"]
    a, k = np.where(own >= 0); B = csr_matrix((cs[a, k] * dw / np.pi, (a, own[a, k])), (n1, n1)); M = [load_npz(D + "sss_%d.npz" % c)[id1] for c in range(3)]; ex = np.load(D + "sss.npz"); A = ex["A"]; b_ = open(S + "/gm/proj/game/film/data/skin_lut.tex", "rb").read(); LUT = np.frombuffer(b_[12:], np.float16).reshape(26, 96, 3).astype(float)[24]; ref = np.stack([np.interp(np.clip(ex["nv"][id1], .02, 1), (np.arange(96) + .5) / 96, LUT[:, i]) for i in range(3)], -1)
    Vis = np.where(cs[id1] > .004, T0[id1] / np.maximum(cs[id1] * dw, 1e-6), 0).astype(np.float32); on = (cs[id1] > .004).astype(np.float32); names = [named(r) for r in rows]
    # a lamp keeps its slot while it burns (and one frame before and after)
    runs = {}
    for j, o in enumerate(names):
        for k in o: runs.setdefault(k, []).append(j)
    seg = []
    for k, v in runs.items():
        s = v[0]; p = s
        for x in v[1:] + [10 ** 6]:
            if x > p + 3: seg.append((s, p, k)); s = x
            p = x
    seg.sort(); slots = []; put = {}
    for s, e, k in seg:
        i = next((i for i, last in enumerate(slots) if last < s - 1), None)
        if i is None: slots.append(e); i = len(slots) - 1
        else: slots[i] = e
        for j in range(s, e + 1): put[(j, k)] = i
    NS = len(slots); print("lamps kept apart by", NS, "slots", len(seg), "burnings"); lam = np.zeros((nf, NS, 8), np.float32)
    E = np.zeros((nf, len(id1), 3), np.float32); share = np.zeros((nf, NS, len(id1)), np.float16)
    for j, r in enumerate(rows):
        L = np.zeros((len(dirs), 3))
        for k, (d, c, h, kd) in names[j].items():
            i = put[(j, k)]; hd = headdir(r, d); w = around(dirs, hd, h); lam[j, i] = (*d, *c, h, KIND[kd]); W_ = w[None].astype(np.float32); share[j, i] = (Vis @ w.astype(np.float32)) / np.maximum(on @ w.astype(np.float32), 1e-3 * w.sum())
            if kd != "acc": L += w[:, None] * c * PART[kd]
        env, g = surround(r, dirs); R = np.array(r["head"]["R"]).reshape(3, 3); up = (np.stack([dirs[:, 0], -dirs[:, 2], dirs[:, 1]], 1) @ R.T)[:, 2:] > 0; L += env * np.where(up, PART["sky"], PART["sand"]); e = T0 @ L.astype(np.float32); sc_ = PART["scarf"] * .3 * e[ex["nv"] > .5].mean(0) * np.array([.53, .455, .33]) / np.pi
        for c in range(3): x = e[:, c] + cloth[:, 0] * sc_[c] + cloth[:, 1] * sc_[c] * .25; b1 = B @ x; x = x + PART["own"] * A[:, c] * b1; E[j, :, c] = M[c] @ x / ref[:, c] / np.pi * (1.068, 1.059, 1.127)[c]
        if j % 60 == 0: print(j, "%.0f s" % (time.time() - t0), flush=True)
    for i in range(NS):                                          # before and after it burns a lamp stands where it stood last
        on_ = np.where(lam[:, i, 6] > 0)[0]
        for j in range(nf):
            if lam[j, i, 6] == 0: n_ = on_[np.abs(on_ - j).argmin()]; lam[j, i, :3] = lam[n_, i, :3]; lam[j, i, 6:] = lam[n_, i, 6:]; share[j, i] = share[n_, i]
    X = E.transpose(1, 0, 2).reshape(len(id1), -1); wt = 1 / (X.mean(1, keepdims=True) + .004); G = (X * wt).T @ (X * wt); w, V = np.linalg.eigh(G.astype(np.float64)); V = V[:, ::-1][:, :KE].astype(np.float32); U = X @ V; r_ = U @ V.T - X; print("light in", KE, "numbers a point: gap", np.abs(r_ * wt).mean().round(4), "99.9 %", np.percentile(np.abs(r_ * wt)[::7], 99.9).round(3)); C = V.reshape(nf, 3, KE); s = np.abs(U).max(0); U /= s; C = C * s
    Y = share.reshape(-1, len(id1)).T.astype(np.float32); act = (lam[:, :, 3:6].max(-1) > 1e-3).ravel(); G = Y[:, act].T @ Y[:, act]; w, Q = np.linalg.eigh(G.astype(np.float64)); Q = Q[:, ::-1][:, :KV].astype(np.float32); w = w[::-1][:KV]; V2 = Y[:, act] @ Q / np.sqrt(w)[None].astype(np.float32); cc = V2.T @ Y; print("what each point sees of a lamp in", KV, "numbers: gap", np.abs(V2 @ cc[:, act] - Y[:, act]).mean().round(4), "99 %", np.percentile(np.abs(V2 @ cc[:, act] - Y[:, act])[::5], 99).round(3)); s = np.abs(V2).max(0); V2 /= s; cc = (cc.T * s).reshape(nf, NS, KV)
    np.savez(D + "lamp.npz", U=U.astype(np.float32), C=C.astype(np.float32), V=V2.astype(np.float32), S=cc.astype(np.float32), lamps=lam, frames=np.array([r["f"] for r in rows]), names=np.array(["%s %s %d: %d-%d" % (*k, s, e) for s, e, k in seg])); print("%.0f s" % (time.time() - t0))
