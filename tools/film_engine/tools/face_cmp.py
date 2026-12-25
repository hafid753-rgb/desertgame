"""The engine's close-up beside the film's: face_cmp.py PREFIX out.jpg frame ... [w=960] [kind=all|diff|gloss|light|col] [crop=x0,y0,x1,y1 (shares of the picture)] [ex=4]   (bpyenv; film above, engine below)"""
import os, sys, numpy as np, cv2
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/gm/tools"); sys.path.insert(0, S + "/tz/src"); from cmp import raw; from tone import agx, srgb
import passes
K = dict(a.split("=") for a in sys.argv[3:] if "=" in a); F = [int(a) for a in sys.argv[3:] if a.isdigit()]; kind = K.get("kind", "all"); ex = float(K.get("ex", 4)); out = []


def film(f, W, H):
    q = np.load(S + "/gm/data/face/exr_%04d.npz" % f); d = {k: q[k] for k in q.files}; ix = np.rint(d["ix.V"]); m = (ix != 1)[..., None]
    if kind == "all": o = passes.join(d)[0] - d["env"][..., :3]
    elif kind == "diff": o = d["dcol"] * d["dlight"]
    elif kind == "gloss": o = d["glossd"]
    elif kind == "light": o = d["dlight"]
    else: o = d["dcol"]
    o = np.maximum(o, 0); o = cv2.resize(o.astype(np.float32), (W, H), interpolation=cv2.INTER_AREA) if o.shape[:2] != (H, W) else o; return o, cv2.resize(d["ix.V"], (W, H), interpolation=cv2.INTER_NEAREST), cv2.resize(d["z.V"], (W, H), interpolation=cv2.INTER_NEAREST)


for f in F:
    a = raw(sys.argv[1] + "_%04d" % f); a = a.astype(np.float32); W = 960
    if a.shape[1] != W: a = cv2.resize(a, (W, round(a.shape[0] * W / a.shape[1])), interpolation=cv2.INTER_AREA)
    H = a.shape[0]; b, ix, z = film(f, W, H); c = a[..., :3]
    print("--", f, "covers %.3f" % (a[..., 3] > .5).mean())
    for n, m in (("skin", np.abs(ix - 1) < .01), ("eyes", np.abs(ix - 7) < .01), ("hair", np.abs(ix - 2) < .01)):
        m = m & (a[..., 3] > .99) & (z < 4)
        if m.sum() < 30: continue
        A, B = c[m], b[m]; l = B.mean(1); hi, lo = l > np.percentile(l, 80), l < np.percentile(l, 40); la = A.mean(1); t = lambda x: x / (x + np.median(l) + 1e-6)
        print("%-5s %6d px engine %s film %s ratio %s bright %s dark %s  like %.3f  off %.3f" % (n, m.sum(), A.mean(0).round(4), B.mean(0).round(4), (A.mean(0) / np.maximum(B.mean(0), 1e-6)).round(3), (A[hi].mean(0) / np.maximum(B[hi].mean(0), 1e-6)).round(2), (A[lo].mean(0) / np.maximum(B[lo].mean(0), 1e-6)).round(2), np.corrcoef(t(la), t(l))[0, 1], np.median(np.abs(la - l) / (l + .05 * l.mean()))))
    show = lambda x: (srgb(agx(x * ex, 1.12, 1.20)) * 255).clip(0, 255).astype(np.uint8)[..., ::-1] if kind != "col" else (np.clip(x, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)[..., ::-1]
    p = np.concatenate([show(b), show(c)], 0)
    if "crop" in K: x0, y0, x1, y1 = [float(v) for v in K["crop"].split(",")]; s = lambda q: q[int(y0 * H):int(y1 * H), int(x0 * W):int(x1 * W)]; p = np.concatenate([s(show(b)), s(show(c))], 0)
    out.append(p)
cv2.imwrite(sys.argv[2], np.concatenate(out, 1), [1, 93])
