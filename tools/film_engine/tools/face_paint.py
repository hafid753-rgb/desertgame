"""two things only seen from the front.  face_paint.py   (bpyenv, after skin_bake.py, take.py, face_parts.py)
the neck piece's lower edge goes under his chest (it stood two millimetres proud of it)   -> boy/skin.buf
his brows, as dark as all their hairs together, go into the skin's colour: single hairs finer than a pixel would only glitter   -> skin_face.tex"""
import os, json, struct, sys, numpy as np, cv2
from scipy.spatial import cKDTree
S = os.environ["FILM_WORK"]; D = S + "/gm/proj/game/film/data/"; O = D + "boy/"; sys.path.insert(0, S + "/tz/src"); man = json.load(open(O + "boy.json")); hr = man["head_rest"]; B = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
for n, k in ((D + "skin_face.tex", "skin_face_before.tex"), (O + "skin.buf", "skin_before.buf")):
    if not os.path.exists(S + "/gm/data/" + k): open(S + "/gm/data/" + k, "wb").write(open(n, "rb").read())
sk = np.fromfile(S + "/gm/data/skin_before.buf", np.float32).reshape(-1, 12).copy(); q = ((sk[:, :3].astype(float) - np.array(hr["T"])) / hr["S"]) @ B; w = ss(-11.8, -14.2, q[:, 1]) * ss(-1.5, 1.5, q[:, 2]); n = sk[:, 4:7].astype(float); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
sk[:, :3] -= (n * (w * 1.0 * hr["S"])[:, None]).astype(np.float32); sk.tofile(O + "skin.buf"); print("neck: moved", (w > .01).sum(), "points of", len(sk), "by up to", w.max().round(2), "cm")
# the brows
kid = np.load(S + "/tz/cache/kid.npz"); import bpy, kidgeo; kd = kidgeo.Kid(S + "/tz/cache/kid.npz"); z = np.load(S + "/gm/data/f0440.npz"); hd = np.fromfile(O + "head.buf", np.float32).reshape(-1, 12)[440 - man["first"]].astype(float); Rk, X = hd[:9].reshape(3, 3), hd[9:]; head = lambda W: ((((np.asarray(W, float) - X) @ Rk) + np.array(hr["hb"]) - np.array(hr["T"])) / hr["S"]) @ B
b = open(O + "skin_face.mesh", "rb").read(); nv, ni = struct.unpack("<II", b[4:12]); uv = np.frombuffer(b[12:12 + nv * 8], np.float32).reshape(-1, 2).astype(float); vid = np.frombuffer(b[12 + nv * 8:12 + nv * 12], np.float32).astype(int) - man["parts"]["head"]["fine"][0]; P = q[vid]; T = np.frombuffer(b[12 + nv * 12:12 + nv * 12 + ni * 4], np.int32).reshape(-1, 3)
N = 1024; tau = np.zeros((N, N)); t = cKDTree(P); front = P[:, 2] > 4
for nme in ("brow", "brow.001"):
    s = head(z[nme + "|P"].reshape(-1, 3)).reshape(z[nme + "|P"].shape); r = z[nme + "|R"] / hr["S"]; m = 6; f = np.linspace(0, 1, m, endpoint=False); A, Bq = s[:, :-1], s[:, 1:]; pts = (A[:, :, None] * (1 - f)[None, None, :, None] + Bq[:, :, None] * f[None, None, :, None]).reshape(-1, 3); L = np.repeat(np.linalg.norm(Bq - A, axis=-1).ravel() / m, m); rad = np.repeat((.5 * (np.broadcast_to(r, s.shape[:2])[:, :-1] + np.broadcast_to(r, s.shape[:2])[:, 1:])).ravel(), m)
    d, i = t.query(pts, k=4); # place in the picture: a plane through the nearest corners
    J = np.zeros((len(pts), 2)); 
    for a in range(0, len(pts), 4096):
        c = slice(a, a + 4096); Pi, Ui = P[i[c]][:, :, :2], uv[i[c]]; wi = 1 / (d[c] + .02); mP = (Pi * wi[..., None]).sum(1) / wi.sum(1)[:, None]; mU = (Ui * wi[..., None]).sum(1) / wi.sum(1)[:, None]; dP, dU = Pi - mP[:, None], Ui - mU[:, None]; M = np.einsum("nk,nki,nkj->nij", wi, dP, dP) + np.eye(2) * 1e-5; K = np.einsum("nk,nki,nkj->nij", wi, dP, dU); J[c] = mU + np.einsum("ni,nij->nj", pts[c][:, :2] - mP, np.linalg.solve(M, K))
    dens = 1024 * np.median(np.linalg.norm(uv[T[:, 0]] - uv[T[:, 1]], axis=1) / (np.linalg.norm(P[T[:, 0]] - P[T[:, 1]], axis=1) + 1e-9)); np.add.at(tau, (np.clip(((1 - J[:, 1]) * N).astype(int), 0, N - 1), np.clip((J[:, 0] * N).astype(int), 0, N - 1)), 2 * rad * L * dens * dens); print(nme, "texels a centimetre", round(dens, 1))
tau = cv2.GaussianBlur(tau, (0, 0), 3.2); cov = 1 - np.exp(-tau * .95); print("brows cover at most", cov.max().round(2), "in the middle", np.percentile(cov[cov > .05], [25, 50, 75]).round(2))
v = np.frombuffer(open(S + "/gm/data/skin_face_before.tex", "rb").read()[12:], np.float16).reshape(1024, 1024, 3).astype(np.float32); o = v * (1 - cov[..., None]) + np.array([.020, .0135, .010]) * cov[..., None]
with open(D + "skin_face.tex", "wb") as h: h.write(struct.pack("<III", 1024, 1024, 3)); o.astype(np.float16).tofile(h)
cv2.imwrite("/tmp/film_face_paint.jpg", (np.clip(np.where(o <= .0031308, 12.92 * o, 1.055 * np.maximum(o, 1e-9) ** (1 / 2.4) - .055), 0, 1) * 255).astype(np.uint8)[150:420, 150:880, ::-1])
