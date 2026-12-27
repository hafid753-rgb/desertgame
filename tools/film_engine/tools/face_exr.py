"""the film's layers of a close-up frame as numbers: face_exr.py frame ... [w=960] -> data/face/exr_0072.npz (bpyenv)"""
import os, sys, numpy as np, cv2, OpenEXR
S = os.environ["FILM_WORK"]; w = next((int(a[2:]) for a in sys.argv if a.startswith("w=")), 960)
for f in [int(a) for a in sys.argv[1:] if a.isdigit()]:
    d = {}
    for q in OpenEXR.File(S + "/tz/fin19/f_%04d.exr" % f).parts:
        for k, v in q.channels.items(): d[k] = np.nan_to_num(v.pixels.astype(np.float32), posinf=1e10)
    h = round(806 * w / 1920); o = {k: cv2.resize(v[..., :3] if v.ndim == 3 else v, (w, h), interpolation=cv2.INTER_AREA if v.ndim == 3 else cv2.INTER_NEAREST) for k, v in d.items()}; np.savez(S + "/gm/data/face/exr_%04d.npz" % f, **o); print(f, {k: v.shape for k, v in o.items()} if f == int([a for a in sys.argv[1:] if a.isdigit()][0]) else "")
