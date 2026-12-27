"""One corner of the close-up at the film's own size, film left, engine right: face_zoom.py PREFIX out.jpg frame x0 y0 w h [scale=2] [kind=all|gloss|light|diff] [ex=4]   (bpyenv)"""
import os, sys, numpy as np, cv2, OpenEXR
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/gm/tools"); sys.path.insert(0, S + "/tz/src"); from cmp import raw; from tone import agx, srgb
import passes
A = [a for a in sys.argv[1:] if "=" not in a]; K = dict(a.split("=") for a in sys.argv[1:] if "=" in a); f, x, y, w, h = map(int, A[2:7]); kind = K.get("kind", "all"); ex = float(K.get("ex", 4)); sc = float(K.get("scale", 2))
d = passes.read(S + "/tz/fin19/f_%04d.exr" % f)
if kind == "all": F = passes.join(d)[0] - next(d[k] for k in d if k.startswith("env"))[..., :3]
elif kind == "gloss": F = d["gloss"][..., :3]
elif kind == "glossd": F = d["glossd"][..., :3]
elif kind == "light": F = d["dlight"][..., :3]
else: F = d["dcol"][..., :3] * d["dlight"][..., :3]
a = raw(A[0] + "_%04d" % f)[..., :3].astype(np.float32); H, W = F.shape[:2]
if a.shape[:2] != (H, W): a = cv2.resize(a, (W, H), interpolation=cv2.INTER_LINEAR)
show = lambda q: cv2.resize((srgb(agx(np.maximum(q[y:y + h, x:x + w], 0) * ex, 1.12, 1.20)) * 255).clip(0, 255).astype(np.uint8)[..., ::-1], None, fx=sc, fy=sc, interpolation=cv2.INTER_NEAREST)
cv2.imwrite(A[1], np.concatenate([show(F), show(a)], 1), [1, 94])
