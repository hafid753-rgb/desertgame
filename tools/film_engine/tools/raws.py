"""Turns raw pictures into PNG while they are being drawn and throws the raw ones away (they are 7 MB each at 1440): raws.py DIR [stop-file]
A picture is taken when the next one exists or it has not grown for four seconds. Ends when DIR/a.heard exists (the run is over) or the stop-file does."""
import sys, os, time, glob, numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cmp import raw
d = sys.argv[1]; srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); rng = np.random.default_rng(1)
while True:
    over = os.path.exists(d + "/a.heard") or len(sys.argv) > 2 and os.path.exists(sys.argv[2]); q = sorted(glob.glob(d + "/a_*.raw"))
    for i, f in enumerate(q):
        if i == len(q) - 1 and not over and time.time() - os.path.getmtime(f) < 4: continue
        im = srgb(np.clip(raw(f[:-4])[..., :3].astype(np.float32), 0, 1)) * 255; im += rng.random(im.shape, np.float32)      # (a little noise instead of steps)
        if cv2.imwrite(f[:-4] + ".png", np.clip(im, 0, 255).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_PNG_COMPRESSION, 3]): os.remove(f)
    if over: break
    time.sleep(3)
print(len(glob.glob(d + "/a_*.png")), "pictures")
