"""where the game's moving shot strays from the film: means over a grid of 12 x 6 fields, every frame.  drift.py first last [prefix] -> prints the worst, writes /tmp/film_drift.npy"""
import os, sys, cv2, numpy as np
S = os.environ["FILM_WORK"]; a, b = int(sys.argv[1]), int(sys.argv[2]); g = sys.argv[3] if len(sys.argv) > 3 else S + "/gm/out/shot/s"; cv2.setNumThreads(1); lin = lambda i: np.where(i <= .04045, i / 12.92, ((i + .055) / 1.055) ** 2.4)
def grid(p): i = cv2.imread(p); return cv2.resize(lin(cv2.resize(i, (960, 403), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.), (12, 6), interpolation=cv2.INTER_AREA)[..., ::-1]
F = np.array([[grid("%s/tz/fin_back/%04d.png" % (S, f)), grid("%s_%04d.png" % (g, f))] for f in range(a, b + 1)]); np.save("/tmp/film_drift.npy", F); d = (F[:, 1] - F[:, 0]) / (F[:, 0] + .004); print("gap by row of fields (mean over time and width), r g b:\n", d.mean((0, 2)).round(3)); w = np.abs(d).max((1, 2, 3)); o = np.argsort(-w)[:14]
for i in sorted(o): y, x, c = np.unravel_index(np.abs(d[i]).argmax(), d[i].shape); print("frame", a + i, "field row %d col %d" % (y, x), "rgb"[c], "gap %+.2f" % d[i, y, x, c], "film", F[i, 0, y, x].round(4), "game", F[i, 1, y, x].round(4))
m = np.abs(d).mean((1, 2, 3)); print("mean gap over time:", [(a + i, round(float(m[i]), 3)) for i in range(0, len(m), max(len(m) // 24, 1))])
