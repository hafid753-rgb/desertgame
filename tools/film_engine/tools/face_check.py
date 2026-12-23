"""The packed light of the close-up beside the film's own: face_check.py out.npz frame ...   (rtenv; the film's layers come from face_exr.py)"""
import sys, json, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_lit import *
z = np.load(D + "shape.npz"); g = np.load(D + "geo.npz"); L = np.load(D + "lamp.npz"); rows = {r["f"]: r for r in json.load(open(D + "frames.json"))}; n0 = len(z["R0"])
b_ = open(S + "/gm/proj/game/film/data/skin_lut.tex", "rb").read(); LUT = np.frombuffer(b_[12:], np.float16).reshape(26, 96, 3).astype(float)[24]; out = {}
for f in map(int, sys.argv[2:]):
    r = rows[f]; j = int(np.where(L["frames"] == f)[0][0]); e1 = np.maximum(np.einsum("pk,ck->pc", L["U"], L["C"][j]), 0); e = np.zeros((n0, 3)); e[g["used"]] = e1[g["ref"]].mean(1); q = np.load(D + "exr_%04d.npz" % f); H, W = q["dlight"].shape[:2]
    P, T, h, w, d, far = pixels(z, r, W, H); hit = (h >= 0) & (h < len(T)); t = T[np.where(hit, h, 0)]; img = (e[t] * w[..., None]).sum(2); N = unit((normals(P.astype(float), z["Ff"])[t] * w[..., None]).sum(2)); nv = np.clip(-(N * d).sum(-1), .02, 1); see = np.stack([np.interp(nv, (np.arange(96) + .5) / 96, LUT[:, i]) for i in range(3)], -1); img = np.where(hit[..., None], img * see, 0)
    k = hit & (np.abs(q["ix.V"] - 1) < .01) & (e[t].min(2).min(-1) >= 0) & np.isin(t, g["used"]).all(-1); F = q["dlight"][..., :3]; a = img[k].mean(0) / F[k].mean(0); m, fl = img[k].mean(1), F[k].mean(1); tone = lambda x: x / (x + np.median(fl)); print(f, "mine / film", a.round(3), "correlation", np.corrcoef(tone(m), tone(fl))[0, 1].round(4), "typical gap", np.median(np.abs(m - fl) / (fl + .05 * fl.mean())).round(3), int(k.sum()), flush=True); out["a%04d" % f] = img.astype(np.float16); out["f%04d" % f] = np.where(k[..., None], F, 0).astype(np.float16); out["m%04d" % f] = k
np.savez(sys.argv[1], **out)
