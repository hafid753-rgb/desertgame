"""turns the engine's raw pictures of a moving shot into png as they come and clears them away: mv_png.py prefix (out/shot/s) -- stops when prefix.done exists and nothing is left"""
import sys, os, glob, time, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw
srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); cv2.setNumThreads(1)
while True:
    q = sorted(glob.glob(sys.argv[1] + "_*.raw")); end = os.path.exists(sys.argv[1] + ".done")
    for p in q if end else q[:-1]:
        a = srgb(np.clip(raw(p[:-4])[..., :3], 0, 1)); cv2.imwrite(p[:-4] + ".part.png", (a * 255 + .5).astype(np.uint8)[..., ::-1], [16, 4]); os.replace(p[:-4] + ".part.png", p[:-4] + ".png"); os.remove(p)
    if end and not glob.glob(sys.argv[1] + "_*.raw"): break
    time.sleep(6)
