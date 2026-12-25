"""the random numbers behind the film's desert, for land/land.glslinc: noise, his old footprints, the tongues of sand; and the radii of the rings"""
import os, sys, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); import terrain as T
r = np.concatenate([.05 + .15 * np.arange(400), 60 * 1.0034 ** np.arange(0, int(np.log(420 / 60) / np.log(1.0034))), 420 * 1.0068 ** np.arange(0, 372)]); r[0] = 0.; assert len(r) == 1345 and abs(r[23] - 3.5) < 1e-9 and (np.diff(r) > 0).all(), (len(r), r[23])
t = np.zeros((64, 4), np.float32)
for i, (x, y, a, k, sd) in enumerate(T.TRACKS): t[i * 2] = x, y, np.cos(a), np.sin(a); t[i * 2 + 1] = k * np.exp(-max(y - .6, 0) / 9.), sd, 0, 0
rng = np.random.default_rng(77); f = np.zeros((420, 4), np.float32)
for i in range(210): big = i < 60; w = rng.uniform(.10, .26) if big else rng.uniform(.035, .11); x0 = rng.uniform(-11.5, 11.5); y0 = -rng.uniform(1.0, 9.) if not big else -rng.uniform(.9, 5.5); L = rng.uniform(1.2, 5.) if big else rng.uniform(.5, 2.4); k = rng.uniform(.55, 1.25) * (1. if big else .62); s0 = rng.uniform(0, 99); f[i * 2] = w, x0, y0, L; f[i * 2 + 1] = k, s0, 0, 0
with open(S + "/gm/proj/game/film/data/land.buf", "wb") as h: T._P.astype(np.int32).tofile(h); np.stack([np.cos(T._G), np.sin(T._G)], 1).astype(np.float32).tofile(h); t.tofile(h); f.tofile(h); r.astype(np.float32).tofile(h)
print("footprints", len(T.TRACKS), "rings", len(r), r[[1, 23, 399, 400, 972, 973, 1344]])
