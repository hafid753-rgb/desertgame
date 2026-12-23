"""his front: the film's picture (tools/front_ref.py) and the game's (tests/match.gd view=... look=3), printed alike, left and right.   front_cmp.py FILM.npz GAME.raw-stem OUT.jpg [x0,y0,x1,y1 as shares] [scale] [gain]"""
import os, sys, numpy as np, cv2
S = os.environ["FILM_WORK"]; sys.path[:0] = [S + "/gm/tools", S + "/tz/src"]; from cmp import raw; import tone
f = np.load(sys.argv[1])["rgb"].astype(float) if sys.argv[1].endswith(".npz") else raw(sys.argv[1])[..., :3].astype(float); g = raw(sys.argv[2])[..., :3].astype(float); c = [float(q) for q in sys.argv[4].split(",")] if len(sys.argv) > 4 else [0, 0, 1, 1]; k = float(sys.argv[5]) if len(sys.argv) > 5 else 1.; m = float(sys.argv[6]) if len(sys.argv) > 6 else 1.; o = []
for a in (f, g):
    h, w = a.shape[:2]; b = a[int(c[1] * h):int(c[3] * h), int(c[0] * w):int(c[2] * w)]; p = (np.clip(tone.face(b * tone.EXPOSE * m), 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1]; o.append(cv2.resize(p, None, fx=k, fy=k, interpolation=cv2.INTER_CUBIC if k > 1 else cv2.INTER_AREA))
cv2.imwrite(sys.argv[3], np.concatenate(o, 1), [1, 94]); print("film", f.shape, f.mean((0, 1)).round(5), "game", g.shape, g.mean((0, 1)).round(5))
