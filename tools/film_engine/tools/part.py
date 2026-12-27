"""close look at one part, before the lens: part.py raw frame x0 x1 y0 y1 (at 1920) zoom exposure out.png   film | game | game - film (blue: game darker, red: game brighter)"""
import sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw, film, S
sys.path.insert(0, S + "/tz/src"); import passes
a = raw(sys.argv[1])[..., :3]; f = int(sys.argv[2]); x0, x1, y0, y1, z = [int(q) for q in sys.argv[3:8]]; e = float(sys.argv[8]); d = film(f); full, _ = passes.join({k: v for k, v in d.items()}, dry=(.30, .07)); T = full - d["env"][..., :3]; W = a.shape[1]
if W != 1920: T = cv2.resize(T, (W, a.shape[0]), interpolation=cv2.INTER_AREA); k = W / 1920.; x0, x1, y0, y1 = [int(q * k) for q in (x0, x1, y0, y1)]
g = lambda q: (np.clip(q * e, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)[..., ::-1]; D = (a - T).mean(-1); h = np.zeros(a.shape); h[..., 0] = np.maximum(D, 0); h[..., 2] = np.maximum(-D, 0); r = [cv2.resize(g(q[y0:y1, x0:x1]), None, fx=z, fy=z, interpolation=cv2.INTER_NEAREST) for q in (T, a, h)]; cv2.imwrite(sys.argv[9], np.concatenate(r, 1))
