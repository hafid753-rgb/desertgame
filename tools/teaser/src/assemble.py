"""finished pictures + sound -> film. usage: assemble.py pngdir out.mp4 [step] [crf] [wav]
prints the flash count: pairs of opposite jumps of luminance (WCAG 2.3.1: at most three in any one second)"""
import sys, os, subprocess as sp, numpy as np, cv2


def flashes(files, fps):
    """general flash = a pair of opposing changes of >= 10% relative luminance, the darker below .80, over a quarter of any 341x256 window (here: a quarter of a 10 degree field, tested on a 1024x429 picture); red flash: saturated red, change of (R-G-B)*320 > 20"""
    L, R = [], []
    for p in files:
        i = cv2.resize(cv2.imread(p), (256, 107), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.; l = np.where(i <= .04045, i / 12.92, ((i + .055) / 1.055) ** 2.4); L.append(l @ np.array([.0722, .7152, .2126], np.float32)); b, g, r = l[..., 0], l[..., 1], l[..., 2]; s = r / np.maximum(r + g + b, 1e-4) >= .8; R.append(np.where(s, np.clip(r - g - b, 0, 1) * 320, 0))
    def count(X, step, dark=None):
        X = np.array(X); lo = hi = X[0].copy(); d = np.zeros(X[0].shape, np.int8); T = np.zeros((len(X),) + X[0].shape, bool)
        for k in range(1, len(X)):
            x = X[k]; up = (x - lo >= step) & (d <= 0) & ((lo < dark) if dark else True); dn = (hi - x >= step) & (d >= 0) & ((x < dark) if dark else True); T[k] = up | dn; d = np.where(up, 1, np.where(dn, -1, d)); hi = np.where(up | dn, x, np.maximum(hi, x)); lo = np.where(up | dn, x, np.minimum(lo, x))
        w = int(round(fps)); worst = 0.; at = 0; box = (85, 64)
        for k in range(len(X) - w + 1):
            n = T[k:k + w].sum(0) // 2; f = cv2.boxFilter((n > 3).astype(np.float32), -1, box, borderType=cv2.BORDER_REFLECT).max()
            if f > worst: worst, at = f, k
        w3 = max((float(cv2.boxFilter((T[k:k + w].sum(0) // 2).astype(np.float32), -1, box, borderType=cv2.BORDER_REFLECT).max()), k) for k in range(len(X) - w + 1)); return worst, at, w3
    for n, X, s, dk in (("light", L, .10, .80), ("red", R, 20., None)):
        w, at, m = count(X, s, dk); print("%s flashes: part of a field with more than 3 pairs in a second %.2f (limit .25) at %.2f s; most pairs, averaged over a field: %.2f at %.2f s" % (n, w, at / fps, m[0], m[1] / fps))


if __name__ == "__main__":
    d, out = sys.argv[1:3]; st = int(sys.argv[3]) if len(sys.argv) > 3 else 1; crf = sys.argv[4] if len(sys.argv) > 4 else "15"; wav = sys.argv[5] if len(sys.argv) > 5 else None
    fs = sorted(os.path.join(d, f) for f in os.listdir(d) if f.endswith(".png")); fps = 24 / st; print(len(fs), "pictures at", fps, "fps"); flashes(fs, fps)
    a = int(os.path.basename(fs[0])[:4]); c = ["ffmpeg", "-v", "error", "-y", "-framerate", str(fps), "-pattern_type", "glob", "-i", os.path.join(d, "*.png")] + (["-ss", str(a / 24.), "-i", wav] if wav else []) + ["-vf", "fps=24,scale=trunc(iw/2)*2:trunc(ih/2)*2:out_color_matrix=bt709:out_range=tv,format=yuv420p", "-c:v", "libx264", "-preset", "slow", "-crf", crf, "-tune", "grain" if float(crf) < 17 else "film", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart"] + (["-c:a", "aac", "-b:a", "256k", "-shortest"] if wav else []) + [out]; sp.run(c, check=True); print(out, os.path.getsize(out) // 1024, "kB")
