"""lays the game's sound under its own pictures: play_mix.py OUT.heard out.wav seconds [from]   (what OUT.heard says was heard, from game/film/sound)"""
import os, sys, subprocess as sp, numpy as np
from scipy.io import wavfile
S = os.environ["FILM_WORK"]; D = S + "/gm/proj/game/film/sound/"; SR = 48000; sec = float(sys.argv[3]); t0 = float(sys.argv[4]) if len(sys.argv) > 4 else 0.; n = int((sec + t0) * SR); out = np.zeros((n, 2)); ev = [l.split() for l in open(sys.argv[1])]
def load(q, c={}):
    if q not in c: b = sp.run(["ffmpeg", "-v", "error", "-i", D + q + ".ogg", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout; c[q] = np.frombuffer(b, np.float32).reshape(-1, 2).astype(float)
    return c[q]
t = np.arange(n) / SR
for q in ("wind", "sing"): e = [(float(a), float(v)) for a, w, v, _ in ev if w == q]; x = load(q); x = np.tile(x, (n // len(x) + 1, 1))[:n]; out += x * np.interp(t, [a for a, _ in e], [10 ** (v / 20) for _, v in e])[:, None]
for a, q, v, h in ev:
    if q in ("wind", "sing"): continue
    x = load(q); h = float(h); m = int(len(x) / h); x = np.stack([np.interp(np.arange(m) * h, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1) * 10 ** (float(v) / 20); i = int(float(a) * SR); m = min(m, n - i); out[i:i + m] += x[:m] if m > 0 else 0
out = np.clip(out[int(t0 * SR):], -.97, .97); print("peak %.2f" % np.abs(out).max()); wavfile.write(sys.argv[2], SR, (out * 32767).astype(np.int16))
