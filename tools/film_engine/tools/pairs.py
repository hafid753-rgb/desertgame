"""film left, game right, several moments: pairs.py out.jpg frame frame ... [prefix=...] [crop=x0,y0,x1,y1] [w=]"""
import os, sys, cv2, numpy as np
S = os.environ["FILM_WORK"]; o = dict(a.split("=") for a in sys.argv[2:] if "=" in a); fr = [int(a) for a in sys.argv[2:] if "=" not in a]; g = o.get("prefix", S + "/gm/out/shot/s"); W = int(o.get("w", 960)); R = []
for f in fr:
    x = [cv2.imread("%s/tz/fin_back/%04d.png" % (S, f)), cv2.imread("%s_%04d.png" % (g, f))]
    if "crop" in o: a = [int(v) for v in o["crop"].split(",")]; x = [q[a[1]:a[3], a[0]:a[2]] for q in x]
    x = [cv2.resize(q, (W, int(q.shape[0] * W / q.shape[1])), interpolation=cv2.INTER_AREA if q.shape[1] > W else cv2.INTER_CUBIC) for q in x]; [cv2.putText(q, "%s %d" % (n, f), (8, 18), 0, .5, (200, 200, 200), 1, cv2.LINE_AA) for q, n in zip(x, ("film", "game"))]; R.append(np.concatenate([x[0], np.full((x[0].shape[0], 6, 3), 90, np.uint8), x[1]], 1))
cv2.imwrite(sys.argv[1], np.concatenate(R), [1, 90])
