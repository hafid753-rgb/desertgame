"""What the film's own layers say on every pixel of his eyes -> data/face/eyepx.npz, for face_eye.py's check: face_eyepx.py FRAME ...   (bpyenv)"""
import os, sys, numpy as np, OpenEXR, warnings; warnings.filterwarnings("ignore")
S = os.environ["FILM_WORK"]; O = {}
for f in map(int, sys.argv[1:]):
    d = {}
    for p in OpenEXR.File(S + "/tz/fin19/f_%04d.exr" % f).parts:
        for a, v in p.channels.items():
            k = a.split("."); d[k[0] if k[-1] in ("RGB", "RGBA", "V") and k[0] not in ("z", "ix") else a] = np.nan_to_num(v.pixels, posinf=1e9).astype(np.float32)
    y, x = np.where(np.rint(d["ix.V"]) == 7); O["%d|px" % f] = np.stack([x, y], 1).astype(np.int16)
    for k in ("dlight", "dcol", "transd", "emit", "glossd"): O["%d|%s" % (f, k)] = d[k][y, x][..., :3].astype(np.float16)
np.savez(S + "/gm/data/face/eyepx.npz", **O)
