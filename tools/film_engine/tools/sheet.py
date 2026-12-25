# sheet.py OUT.jpg COLUMNS WIDTH file.raw ...: many finished game pictures on one sheet, each with its number
import sys, os, numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from cmp import raw
srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
out, n, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); q = []
for p in sys.argv[4:]:
    if p.endswith(".png"): a = cv2.imread(p)
    else: a = (srgb(np.clip(raw(p[:-4] if p.endswith(".raw") else p)[..., :3].astype(np.float32), 0, 1)) * 255 + .5).astype(np.uint8)[..., ::-1]
    a = cv2.resize(a, (w, int(round(a.shape[0] * w / a.shape[1]))), interpolation=cv2.INTER_AREA); a = np.ascontiguousarray(a)
    cv2.putText(a, os.path.basename(p).split("_")[-1].split(".")[0], (6, 16), cv2.FONT_HERSHEY_SIMPLEX, .5, (200, 200, 200), 1, cv2.LINE_AA); q.append(a)
while len(q) % n: q.append(np.zeros_like(q[0]))
cv2.imwrite(out, np.concatenate([np.concatenate(q[i:i + n], 1) for i in range(0, len(q), n)]), [1, 92])
