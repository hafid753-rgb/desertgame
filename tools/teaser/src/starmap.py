"""The stars he wears, shared by his face and the sky: the real Big Dipper on
his right cheek, Cassiopeia on his left, the Little Dipper on his brow, with
the faint stars that really stand around them. Sizes follow magnitude; no
lines. Star data: d3-celestial (BSD-3, (c) 2015 Olaf Frohn)."""
import numpy as np
C = __file__.rsplit("/", 2)[0] + "/cache/"
HIP = {"dipper": [67301, 65378, 62956, 59774, 58001, 53910, 54061], "cass": [8886, 6686, 4427, 3179, 746], "umi": [11767, 85822, 82080, 77055, 72607, 75097, 79822]}
#            two anchors on the face (cm, seen from the front; x+ = his left): which star sits where
PIN = {"dipper": ((0, (-5.12, 1.62)), (6, (-1.98, .06))), "cass": ((0, (1.70, .92)), (4, (4.95, 1.30))), "umi": ((0, (-.10, 7.55)), (4, (.52, 4.55)))}
REACH = {"dipper": 21., "cass": 14., "umi": 15.}; FAINT = {"dipper": 5.8, "cass": 5.8, "umi": 5.9}; MANY = {"dipper": 27, "cass": 25, "umi": 15}


def _proj(ra, de, ra0, de0):
    """gnomonic, as the eye sees it: north up, east to the left"""
    ra, de, ra0, de0 = map(np.radians, (ra, de, ra0, de0)); c = np.sin(de0) * np.sin(de) + np.cos(de0) * np.cos(de) * np.cos(ra - ra0); x = np.cos(de) * np.sin(ra - ra0) / c; y = (np.cos(de0) * np.sin(de) - np.sin(de0) * np.cos(de) * np.cos(ra - ra0)) / c; return np.degrees(np.stack([-x, y], -1)), c


def size(mag, named):
    """diameter, mm"""
    return np.where(named, .84 * 10 ** (-.095 * (np.asarray(mag, float) - 1.8)), .40 * 10 ** (-.10 * (np.asarray(mag, float) - 3.5)))


def build():
    """-> dict(xy cm, d mm, mag, bv, set, i (place in its figure, -1 = field))"""
    z = np.load(C + "stars.npz"); ix = {int(h): i for i, h in enumerate(z["ids"])}; out = {k: [] for k in ("xy", "mag", "bv", "set", "i")}
    for n, H in HIP.items():
        k = np.array([ix[h] for h in H]); v = np.stack([np.cos(np.radians(z["de"][k])) * np.cos(np.radians(z["ra"][k])), np.cos(np.radians(z["de"][k])) * np.sin(np.radians(z["ra"][k])), np.sin(np.radians(z["de"][k]))], 1).mean(0); ra0, de0 = np.degrees(np.arctan2(v[1], v[0])), np.degrees(np.arcsin(v[2] / np.linalg.norm(v)))
        p, _ = _proj(z["ra"][k], z["de"][k], ra0, de0); (a, A), (b, B) = PIN[n]; m = complex(*(np.array(B) - A)) / complex(*(p[b] - p[a])); T = lambda q: np.stack([((q[:, 0] + 1j * q[:, 1] - complex(*p[a])) * m).real + A[0], ((q[:, 0] + 1j * q[:, 1] - complex(*p[a])) * m).imag + A[1]], 1)
        f, c = _proj(z["ra"], z["de"], ra0, de0); near = (c > np.cos(np.radians(REACH[n]))) & (z["mag"] < FAINT[n]); near[k] = False; j = np.where(near)[0]; j = j[np.argsort(z["mag"][j])]
        for q, idx, tag in ((T(p), k, np.arange(len(k))), (T(f[j]), j, np.full(len(j), -1))): out["xy"].append(q); out["mag"].append(z["mag"][idx]); out["bv"].append(z["bv"][idx]); out["set"] += [n] * len(idx); out["i"].append(tag)
    o = {k: np.concatenate(v) if k != "set" else np.array(v) for k, v in out.items()}; o["d"] = size(o["mag"], o["i"] >= 0); return o


def on_face(kid):
    """the chart with only the stars that land on open skin, well spread"""
    o = build(); x, y = o["xy"].T; lm = kid.lm; ok = np.ones(len(x), bool)
    for e, s in ((kid.eyeL, 1), (kid.eyeR, -1)): ok &= ((x - e[0]) / 1.62) ** 2 + ((y - e[1] + .02) / .80) ** 2 > 1; ok &= ~((np.abs((x - e[0]) * s) < 2.35) & (y - e[1] > 1.15) & (y - e[1] < 2.35))      # not on the eye, not in the brow
    ok &= ((x / 2.6) ** 2 + ((y - lm[62][1]) / 1.25) ** 2 > 1) & (np.abs(x) < 6.0) & (y < 8.2) & (y > -3.6) & ~((np.abs(x) < 1.35) & (y < lm[30][1] + .5) & (y > lm[33][1] - .4)); keep = []; cnt = {n: 0 for n in HIP}
    for i in np.lexsort((o["mag"], o["i"] < 0)):
        if o["i"][i] >= 0: keep.append(i); continue
        if not ok[i] or cnt[o["set"][i]] >= MANY[o["set"][i]]: continue
        if any(np.hypot(*(o["xy"][i] - o["xy"][j])) < (.30 if o["i"][j] < 0 else .42) for j in keep): continue
        keep.append(i); cnt[o["set"][i]] += 1
    keep = np.array(keep); return {k: v[keep] for k, v in o.items()}


def _sets():
    o = build(); return tuple((n, [(float(o["xy"][i][0]), float(o["xy"][i][1]), float(o["d"][i])) for i in np.where((o["set"] == n) & (o["i"] >= 0))[0]]) for n in HIP)


SETS = _sets(); DIPPER, CASS, UMI = (L for _, L in SETS)
