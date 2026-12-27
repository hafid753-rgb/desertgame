"""close-ups: crops.py out.png x0 x1 y0 y1 zoom frame raw raw ...   (film first; all as finished pictures at 1920)"""
import sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw, S
o, x0, x1, y0, y1, z, f = sys.argv[1], *[int(q) for q in sys.argv[2:8]]; enc = lambda a: np.where(a <= .0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - .055)
P = [cv2.imread(S + "/gm/ref/look_%04d_1920.png" % f)] + [(np.clip(enc(np.clip(raw(n)[..., :3], 0, 1)), 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1] for n in sys.argv[8:]]; c = [cv2.resize(p[y0:y1, x0:x1], None, fx=z, fy=z, interpolation=cv2.INTER_CUBIC) for p in P]; k = 2 if len(c) > 3 else len(c); c += [c[0] * 0] * (-len(c) % k); cv2.imwrite(o, np.concatenate([np.concatenate(c[i:i + k], 1) for i in range(0, len(c), k)], 0))
