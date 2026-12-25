"""film | engine before | engine now: three.py out.jpg frame new.raw-stem old-prefix x0,y0,x1,y1 [...] (crops at zoom so that three fit in 1920)"""
import os, sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw
S = os.environ["FILM_WORK"]; srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); f = int(sys.argv[2])
new = cv2.imread(sys.argv[3]) if sys.argv[3].endswith(".png") else (srgb(np.clip(raw(sys.argv[3])[..., :3], 0, 1)) * 255 + .5).astype(np.uint8)[..., ::-1]; X = [cv2.imread("%s/tz/fin_back/%04d.png" % (S, f)), cv2.imread("%s_%04d.png" % (sys.argv[4], f)), new]; R = []
for c in sys.argv[5:]:
    x0, y0, x1, y1 = map(int, c.split(",")); z = 636 / (x1 - x0); R.append(np.concatenate([np.pad(cv2.resize(q[y0:y1, x0:x1], (636, int((y1 - y0) * z)), interpolation=cv2.INTER_NEAREST if z > 2 else cv2.INTER_AREA if z < 1 else cv2.INTER_CUBIC), ((2, 2), (2, 2), (0, 0)), constant_values=110) for q in X], 1))
cv2.imwrite(sys.argv[1], np.concatenate(R), [1, 95])
