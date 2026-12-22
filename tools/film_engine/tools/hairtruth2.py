"""the film's hair lit by single lamps, worked out with exact rays past all 60,000 hairs and Chiang's model hair by hair, against the film's own passes.
hairtruth.py frame film-name [rnd]   (rtenv; passes first written to npy by hairpass below with bpyenv)"""
import sys, os, json, numpy as np
np.set_printoptions(linewidth=230, precision=2, suppress=True)
S = __import__("os").environ["FILM_WORK"] + ""; f = int(sys.argv[1]); name = sys.argv[2]; Q = "/tmp/film_hp_%s.npz" % name; sys.path[:0] = [S + "/tz/src", S + "/gm/tools"]
if not os.path.exists(Q):
    from headcmp import load
    o = {}
    for l in ("all", "sky", "moon", "fill", "fire"):
        d = load(name, l); o["g_" + l] = d["glossd"][..., :3].astype(np.float32); o["d_" + l] = (d["dcol"] * d["dlight"])[..., :3].astype(np.float32); o["ix"] = d["ix.V"] if l == "all" else o["ix"]
    np.savez(Q, **o); print("passes kept"); raise SystemExit
import light, cams
from hair_sim import anchor
from hair_lobes import lobes
from embreex import rtcore_scene as rs
from embreex.mesh_construction import TriangleMesh
t = f / 24.; O = S + "/gm/proj/game/film/data/boy/"; man = json.load(open(O + "boy.json")); F0 = man["first"]; S_, T_, hb = anchor(); B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12).astype(float)
pose = lambda k: (hd[k - F0, :9].reshape(3, 3), hd[k - F0, 9:]); R4, X4 = pose(440); z = np.load(S + "/gm/data/f0440.npz", allow_pickle=True); tohead = lambda W, Rk, X: ((((W - X) @ Rk) + hb - T_) / S_) @ B
P = tohead(z["hair|P"].astype(float), R4, X4); R = z["hair|R"].astype(float) / S_; SV = tohead(z["skin|V"].astype(float), R4, X4); ST = z["skin|loop"][z["skin|tri"]]; Rk, X = pose(f); cam = cams.back(t); c = tohead(np.asarray(cam["c"], float)[None], Rk, X)[0]; turn = lambda d: (d @ Rk) @ B
d0 = np.load(Q); ix = d0["ix"]; h = (np.abs(ix - 2) < .01) | (np.abs(ix - 1) < .01); y, x = np.where(h); y0, y1, x0, x1 = y.min(), y.max() + 1, x.min(), x.max() + 1; W, H = 1920, 806; K = 5 if x1 - x0 < 75 else 3; rng = np.random.default_rng(2)
g = np.stack(np.meshgrid(np.arange(x0 * K, x1 * K), np.arange(y0 * K, y1 * K)), -1).reshape(-1, 2); px = (g + rng.random(g.shape)) / K; fpx = cam["lens"] / 36. * W; dv = np.stack([(px[:, 0] - W / 2) / fpx, -(px[:, 1] - H / 2) / fpx, -np.ones(len(px))], 1) @ np.asarray(cam["R"]).T; dv = turn(dv); dv /= np.linalg.norm(dv, axis=1, keepdims=True)
def ribbons(eye):
    n, M, _ = P.shape; tt = np.gradient(P, axis=1); v = (P - eye) if np.linalg.norm(eye) > 2 else np.broadcast_to(eye, P.shape); s = np.cross(tt, v); s /= np.maximum(np.linalg.norm(s, axis=-1, keepdims=True), 1e-12); a, b = P - s * R[..., None], P + s * R[..., None]; o = (np.arange(n)[:, None] * M + np.arange(M - 1)[None]).ravel() * 2
    return np.stack([a, b], 2).reshape(-1, 3).astype(np.float32), np.concatenate([np.stack([o, o + 1, o + 2], 1), np.stack([o + 1, o + 3, o + 2], 1)]).astype(np.int32)
def scene(eye): sc = rs.EmbreeScene(); TriangleMesh(sc, SV.astype(np.float32), ST.astype(np.int32)); TriangleMesh(sc, *ribbons(eye)); return sc
r = scene(c).run(np.tile(c.astype(np.float32), (len(dv), 1)), dv.astype(np.float32), output=1); on = r["geomID"] == 1; n, M = P.shape[:2]; seg = r["primID"][on] % (n * (M - 1)); i, j = seg // (M - 1), seg % (M - 1); hit = c + dv[on] * r["tfar"][on][:, None]; tan = P[i, j + 1] - P[i, j]; tan /= np.linalg.norm(tan, axis=1, keepdims=True); wo = -dv[on]
rnd = rng.random(n); RN = float(sys.argv[3]) if len(sys.argv) > 3 else .18; bins = 16; TH = np.radians([0, 15, 30, 45, 55, 65, 75, 83]); L = [[lobes(min(.994 * (1 + 2 * ((q + .5) / bins - .5) * RN), .9999), .30, .23, .34, ior=1.48, n=401, th=a_) for a_ in TH] for q in range(bins)]; TB = {k: np.array([[np.array(q[k]) for q in e] for e in L]) for k in ("R", "TT", "TRT", "rest")}; b = np.minimum((rnd[i] * bins).astype(int), bins - 1); v = L[0][0]["v"]
al = lambda a, o_, v_: np.exp(-(1 - np.cos(a + o_)) / v_) / np.sqrt(2 * np.pi * v_ * np.maximum(np.cos(a) * np.cos(o_), .02))
PARTS = {}
def bsdf(wi):
    si, so = (tan * wi).sum(1), (tan * wo).sum(1); ti, to = np.arcsin(np.clip(si, -1, 1)), np.arcsin(np.clip(so, -1, 1)); pi_, po = wi - tan * si[:, None], wo - tan * so[:, None]; cp = (pi_ * po).sum(1) / np.maximum(np.linalg.norm(pi_, axis=1) * np.linalg.norm(po, axis=1), 1e-9); ph = np.arccos(np.clip(cp, -1, 1)) / np.pi * 24; k = np.minimum(ph.astype(int), 23); w = (ph - k)[:, None]; y_ = np.interp(np.abs(to), TH, np.arange(len(TH))); e0 = np.minimum(y_.astype(int), len(TH) - 2); w2 = (y_ - e0)[:, None]; T = lambda q: (TB[q][b, e0, k] * (1 - w) + TB[q][b, e0, k + 1] * w) * (1 - w2) + (TB[q][b, e0 + 1, k] * (1 - w) + TB[q][b, e0 + 1, k + 1] * w) * w2
    r_, t_ = T("R") * al(ti, to - .07, v)[:, None], T("TT") * al(ti, to + .035, v / 4)[:, None]; PARTS["R"], PARTS["TT"] = r_, t_
    return T("R") * al(ti, to - .07, v)[:, None] + T("TT") * al(ti, to + .035, v / 4)[:, None] + T("TRT") * al(ti, to + .14, 4 * v)[:, None] + T("rest") * al(ti, to, 4 * v)[:, None]
lamps = dict(moon=[(light.dirn(60, 23), np.array([.42, .64, 1.]) * .72, .03)], fill=[(light.dirn(-140, 35), np.array([.40, .60, 1.]) * .11 * .883, .4)], fire=[(light.path(e, light.prog(e, t)), np.array(light.colour(e, t)) * e["p"] * float(light.power(e, t)) * light.GAIN, e["soft"]) for e in light.active(t)])
BL = 6 if K == 5 else 10; hh = h[y0:y1, x0:x1]
def rows(v):                                                   # by height, over head pixels
    return np.array([v[q:q + BL][hh[q:q + BL]].mean() * 1e3 if hh[q:q + BL].sum() > 20 else np.nan for q in range(0, y1 - y0, BL)])
def topix(val, m=None): a = np.zeros(len(dv)); w_ = np.zeros(len(dv)); a[np.where(on)[0]] = val; return a.reshape(y1 - y0, K, x1 - x0, K).mean((1, 3))
raw_ = np.fromfile(O + "hair_see.buf", np.float32).reshape(-1, 20); see = np.frombuffer(raw_[:, 4:].tobytes(), np.uint8).reshape(-1, 8, 8) / 255.; mine = i < len(raw_) // 10; g_ = np.minimum((j + .5) * 9 / 39., 8.999); g0 = g_.astype(int); gf = g_ - g0
def wrapped(p, y_, x_):
    x_, y_ = x_.copy(), y_.copy(); m = (x_ < 0) | (x_ > 7); y_ = np.where(m, 7 - y_, y_); x_ = np.clip(x_, 0, 7); m = (y_ < 0) | (y_ > 7); x_ = np.where(m, 7 - x_, x_); y_ = np.clip(y_, 0, 7); return see[p, y_, x_]
def look(p, d, e=None):
    d = d / np.abs(d).sum(1, keepdims=True); u = np.where(d[:, 2:] >= 0, d[:, :2], (1 - np.abs(d[:, [1, 0]])) * np.where(d[:, :2] >= 0, 1, -1)); q = (u * .5 + .5) * 8 - .5; a = np.floor(q).astype(int); f = q - a; w = lambda dx, dy: wrapped(p, a[:, 1] + dy, a[:, 0] + dx)
    if e is None: return (w(0, 0) * (1 - f[:, 0]) + w(1, 0) * f[:, 0]) * (1 - f[:, 1]) + (w(0, 1) * (1 - f[:, 0]) + w(1, 1) * f[:, 0]) * f[:, 1]
    if e < 0: return w((f[:, 0] > .5) * 1, (f[:, 1] > .5) * 1)
    g = lambda *k: np.log(w(*k) + e)
    return np.exp((g(0, 0) * (1 - f[:, 0]) + g(1, 0) * f[:, 0]) * (1 - f[:, 1]) + (g(0, 1) * (1 - f[:, 0]) + g(1, 1) * f[:, 0]) * f[:, 1]) - e
skin = rs.EmbreeScene(); TriangleMesh(skin, SV.astype(np.float32), ST.astype(np.int32)); m4 = 1. / max(mine.mean(), 1e-9)
for l, ls in lamps.items():
    A = {k: np.zeros((on.sum(), 3)) for k in ("R exact", "TT exact", "R map", "TT map", "lit exact", "lit map", "exact, all hairs", "exact, these hairs", "map 8x8", "map x skull", "nearest", "log .05", "log .01", "log .003", "log .01 x skull")}
    for D, E, soft in ls:
        wl = turn(D); wl /= np.linalg.norm(wl); a_ = np.cross(wl, [.3, .8, .5]); a_ /= np.linalg.norm(a_); b_ = np.cross(wl, a_); sc = scene(wl)
        for q in range(4):
            rr = np.sqrt(rng.random(on.sum())) * soft; pp = 6.2832 * rng.random(on.sum()); wi = wl + a_ * (rr * np.cos(pp))[:, None] + b_ * (rr * np.sin(pp))[:, None]; wi /= np.linalg.norm(wi, axis=1, keepdims=True); o_ = (hit + wi * .012).astype(np.float32); free = sc.run(o_, wi.astype(np.float32), output=1)["geomID"] < 0; F_ = E * bsdf(wi) / 4; A["exact, all hairs"] += F_ * free[:, None]; A["exact, these hairs"] += F_ * (free & mine)[:, None] * m4
            p = i * 10 + g0; ok = np.where(mine)[0]; mp = np.zeros(on.sum()); mp[ok] = look(p[ok], wi[ok]) * (1 - gf[ok]) + look(p[ok] + 1, wi[ok]) * gf[ok]; hd_ = skin.run(o_, wi.astype(np.float32), output=1)["geomID"] < 0; A["map 8x8"] += F_ * mp[:, None] * m4; q4 = E / 4; A["R exact"] += q4 * PARTS["R"] * free[:, None]; A["TT exact"] += q4 * PARTS["TT"] * free[:, None]; A["R map"] += q4 * PARTS["R"] * mp[:, None] * m4; A["TT map"] += q4 * PARTS["TT"] * mp[:, None] * m4; A["lit exact"] += free[:, None] / 4e3; A["lit map"] += mp[:, None] * m4 / 4e3; A["map x skull"] += F_ * (mp * hd_)[:, None] * m4
            for nm, e_ in (("nearest", -1), ("log .05", .05), ("log .01", .01), ("log .003", .003)): mq = np.zeros(on.sum()); mq[ok] = look(p[ok], wi[ok], e_) * (1 - gf[ok]) + look(p[ok] + 1, wi[ok], e_) * gf[ok]; A[nm] += F_ * mq[:, None] * m4; A["log .01 x skull"] += F_ * (mq * hd_)[:, None] * m4 if nm == "log .01" else 0.
    G = d0["g_" + l][y0:y1, x0:x1]; print("=====", l, "grey, by height; film", rows(G.mean(-1)))
    for k in A: print("  %-20s %s" % (k, rows(topix(A[k].mean(1)))))
