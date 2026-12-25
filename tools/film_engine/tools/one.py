"""One raw picture from the engine as a jpg or png: one.py in.raw out.jpg [width]"""
import sys, os, numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cmp import raw
srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
im = (srgb(np.clip(raw(sys.argv[1][:-4])[..., :3].astype(np.float32), 0, 1)) * 255 + .5).astype(np.uint8)[..., ::-1]
if len(sys.argv) > 3:
    k = int(sys.argv[3]); h, w = im.shape[:2]
    im = cv2.resize(im, (k, round(h * k / w / 2) * 2), interpolation=cv2.INTER_AREA if k < w else cv2.INTER_LANCZOS4)
cv2.imwrite(sys.argv[2], im, [cv2.IMWRITE_JPEG_QUALITY, 94])
