"""film on top, game below, named: label.py both.jpg out.jpg"""
import sys, cv2, numpy as np
a = cv2.imread(sys.argv[1]); h = a.shape[0] // 2; w = a.shape[1]; bar = 6; o = []
for q, n in ((a[:h], "FILM (Blender)"), (a[h:], "GAME (Godot engine)")):
    q = q.copy(); s = w / 1920.; cv2.putText(q, n, (int(28 * s), int(52 * s)), cv2.FONT_HERSHEY_DUPLEX, 1.05 * s, (235, 235, 235), max(1, int(1.6 * s)), cv2.LINE_AA); o.append(q)
cv2.imwrite(sys.argv[2], np.concatenate([o[0], np.full((bar, w, 3), 128, np.uint8), o[1]]), [1, 95])
