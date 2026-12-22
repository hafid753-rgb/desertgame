"""contact sheet of finished pictures. usage: sheet.py out.jpg first last step cols width [dir] [x0,y0,x1,y1 as parts of the picture]"""
import sys, os, cv2, numpy as np
out, a, b, st, n, w = sys.argv[1], *[int(x) for x in sys.argv[2:7]]; d = sys.argv[7] if len(sys.argv) > 7 else "anim_png"; bx = [float(v) for v in sys.argv[8].split(",")] if len(sys.argv) > 8 else (0, 0, 1, 1); L = []
for f in range(a, b + 1, st):
    p = "%s/%04d.png" % (d, f)
    if not os.path.exists(p): continue
    i = cv2.imread(p); H, W = i.shape[:2]; i = i[int(bx[1] * H):int(bx[3] * H), int(bx[0] * W):int(bx[2] * W)]; i = cv2.resize(i, (w, int(round(w * i.shape[0] / i.shape[1]))), interpolation=cv2.INTER_AREA); cv2.putText(i, "%d  %.2f" % (f, f / 24.), (6, 16), 0, .45, (255, 255, 255), 1, cv2.LINE_AA); L.append(i)
h = L[0].shape[0]; r = (len(L) + n - 1) // n; S = np.zeros((h * r, w * n, 3), np.uint8)
for k, i in enumerate(L): S[k // n * h:k // n * h + h, k % n * w:k % n * w + w] = i
cv2.imwrite(out, S, [1, 92]); print(S.shape)
