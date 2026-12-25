"""His skin's light in the packed numbers, corrected by what the film's own frames show: face_fit.py [hold=9]   (bpyenv, after face_lamp.py)
Every point of light keeps its few numbers U (light = U @ c[frame]); they are moved, as little as needed, until they give what the film has at that point in all the frames in which it is seen.
data/face/lamp.npz (U) -> data/face/fit.npz (U; how well it does in frames that were left out)"""
import os, sys, json, glob, time, numpy as np, OpenEXR
S = os.environ["FILM_WORK"]; D = S + "/gm/data/face/"; K = dict(a.split("=") for a in sys.argv[1:] if "=" in a); t0 = time.time(); S_ = .0104
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-20)
z = np.load(D + "shape.npz"); g = np.load(D + "geo.npz"); L = np.load(D + "lamp.npz"); rows = {r["f"]: r for r in json.load(open(D + "frames.json"))}; id1 = g["id1"]; U0 = L["U"].astype(np.float32); C = L["C"].astype(np.float32); fr = list(L["frames"]); used = g["used"]; back = np.full(len(z["R0"]), -1); back[used] = np.arange(len(used)); near = used[g["near"][back[id1]]]; R0 = z["R0"].astype(np.float32); zf = list(z["fr"])
b_ = open(S + "/gm/proj/game/film/data/skin_lut.tex", "rb").read(); LUT = np.frombuffer(b_[12:], np.float16).reshape(26, 96, 3).astype(float)[24]; seen = lambda nv: np.stack([np.interp(nv, (np.arange(96) + .5) / 96, LUT[:, i]) for i in range(3)], -1)
files = {int(p[-8:-4]): p for p in glob.glob(S + "/tz/fin19/f_*.exr")}; F = [f for f in sorted(files) if f in fr and f in rows and f in zf]; hold = int(K.get("hold", 9)); n = len(id1); k = U0.shape[1]
Z = z["D"]; mean = np.einsum("fck,k->fc", C, np.abs(U0).mean(0) * 0 + U0.mean(0)); mean = np.maximum(mean, 1e-4); w_ = 1 / (mean + .2 * mean.mean()) ** 2; M = np.einsum("fc,fck,fcl->fkl", w_, C, C).astype(np.float32); ALL = M.sum(0)
A = np.zeros((n, k, k), np.float32); b = np.zeros((n, k), np.float32); seen_n = np.zeros(n, np.float32); test = []


def film(f):                                                     # what the film shows at each point of light: light, how much to trust it
    r = rows[f]; P = R0 + Z[zf.index(f)].astype(np.float32); p = P[id1]; N = unit(np.cross(P[near[:, 0]] - P[near[:, 1]], P[near[:, 2]] - P[near[:, 3]])); d = {}
    for q in OpenEXR.File(files[f]).parts:
        for a, v in q.channels.items():
            if a.split(".")[0] in ("dlight", "z", "ix"): d[a.split(".")[0]] = np.nan_to_num(v.pixels, posinf=1e9).astype(np.float32)
    H, W = d["z"].shape; Rh = np.array(r["head"]["R"]).reshape(3, 3); Rc = np.array(r["cam"]["R"]).reshape(3, 3); v = p - np.array(r["cam_head"], np.float32); e = unit(-v); w = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1) @ Rh.T @ Rc; dz = -w[:, 2]; fo = r["cam"]["lens"] / 36. * W; x = w[:, 0] / dz * fo + W / 2; y = H / 2 - w[:, 1] / dz * fo; nv = (N * e).sum(1); ok = (nv > .12) & (x > 2) & (x < W - 3) & (y > 2) & (y < H - 3)
    xi, yi = np.where(ok, x, 9).astype(int), np.where(ok, y, 9).astype(int); s = np.zeros((n, 3), np.float32); c = np.zeros(n, np.float32); dl = d["dlight"][..., :3]; tol = .0012 + .0006 / np.maximum(nv, .12) * dz * S_ * 4
    for j in (-1, 0, 1):
        for i in (-1, 0, 1): m = (np.abs(d["ix"][yi + j, xi + i] - 1) < .01) & (np.abs(d["z"][yi + j, xi + i] - dz * S_) < tol); s += dl[yi + j, xi + i] * m[:, None]; c += m
    foc, N_ = r["cam"]["focus"] * 1000, r["cam"]["fstop"]; fl = r["cam"]["lens"]; coc = fl * fl / (N_ * (foc - fl)) / 36 * W / 2 * np.abs(dz * S_ * 1000 - foc) / (dz * S_ * 1000); o = ok * (c >= 5) / (1 + (coc / 4) ** 2) * np.clip((nv - .12) / .25, 0, 1); return s / np.maximum(c, 1)[:, None] / np.maximum(seen(np.clip(nv, .02, 1)), 1e-3), o.astype(np.float32)


for q, f in enumerate(F):
    E, o = film(f); j = fr.index(f); on = np.where(o > .02)[0]
    if q % hold == hold // 2: test.append((f, E, o)); continue
    A[on] += o[on, None, None] * M[j]; b[on] += o[on, None] * ((E[on] * w_[j]) @ C[j]).astype(np.float32); seen_n[on] += o[on]
    if q % 30 == 0: print(f, len(on), "%.0f s" % (time.time() - t0), flush=True)
out = {}; best = None
for lam in (.01, .03, .1, .3):
    U = U0.copy(); R = lam * ALL
    for i in range(0, n, 2000): sl = slice(i, i + 2000); Ap = A[sl] + R[None] + 1e-6 * np.eye(k)[None] * np.trace(ALL) / k; U[sl] = np.linalg.solve(Ap.astype(np.float64), (b[sl] + U0[sl] @ (R + 1e-6 * np.eye(k) * np.trace(ALL) / k))[..., None].astype(np.float64))[..., 0]
    e0, e1 = [], []
    for f, E, o in test:
        j = fr.index(f); m = o > .1; l = E[m].mean(1); u0, u1 = (np.einsum("pk,ck->pc", u[m], C[j]).mean(1) for u in (U0, U)); e0.append(np.median(np.abs(u0 - l) / (l + .05 * l.mean()))); e1.append(np.median(np.abs(u1 - l) / (l + .05 * l.mean())))
    print("hold", lam, "frames left out: typical gap before %.3f after %.3f (worst %.3f -> %.3f)" % (np.mean(e0), np.mean(e1), max(e0), max(e1)), "%.0f s" % (time.time() - t0), flush=True); out[lam] = (np.mean(e1), U)
best = min(out, key=lambda q: out[q][0]); U = out[best][1]; print("taken", best, "points seen", int((seen_n > 1).sum()), "of", n); np.savez(D + "fit.npz", U=U.astype(np.float32), seen=seen_n, frames=np.array(F))
