"""strip of close-ups of him from moving frames: sheet.py prefix f0 f1 step out.jpg [x0 x1 y0 y1 zoom]"""
import sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw
p, a, b, st, o = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]; enc = lambda a: np.where(a <= .0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - .055); r = []
q = [int(v) for v in sys.argv[6:]]
for f in range(a, b + 1, st):
    x = (np.clip(enc(np.clip(raw("%s_%04d" % (p, f))[..., :3], 0, 1)), 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1]
    if q: x = cv2.resize(x[q[2]:q[3], q[0]:q[1]], None, fx=q[4], fy=q[4], interpolation=cv2.INTER_CUBIC)
    x = x.copy(); cv2.putText(x, str(f), (6, 18), 0, .55, (255, 255, 255), 1); r.append(x)
n = max(1, int(round((len(r) * r[0].shape[0] / r[0].shape[1] * 1.4) ** .5))); r += [r[0] * 0] * (-len(r) % n); cv2.imwrite(o, np.concatenate([np.concatenate(r[i:i + n], 1) for i in range(0, len(r), n)], 0), [1, 92])
