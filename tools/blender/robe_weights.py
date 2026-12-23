"""How the daraa goes with him, and the shirt he wears under it.

daraa_tailor.weight_poncho let the cloth follow the bones by where it lies in
space: the cloth over an arm by how far out it is, the chest by the shoulder
bone, the lower part by some 60 % of the thighs. So every swing of an arm in
the run took the white shirt sleeve out through the back of the robe, the chest
came through beside the neck, a lifted knee through the front, and a raised arm
tore spikes out of it. Here

  - cloth that lies on him moves just as his body right under it does; cloth
    far from him as before; in between the surface shares the change out evenly
    (a harmonic spread over the mesh), so it hangs from him in one soft sheet
  - below the belt the front goes with the thigh on its side (a lifted knee
    carries it), the back by less (it hangs free behind him)
  - the two faces of the cloth, 7 mm apart, move as one
  - his trunk is given the white of the shirt sleeves: what is seen in the wide
    neck and the open sides of the robe is his shirt. It and the sleeves are
    taken in a little where the robe covers them

Works on the finished game/art/boy/boy2.glb, once (it leaves a mark in the
file); build_boy2.py does the same to the file it writes. Then strap_weights.py,
which looks at the robe's weights.

    python3 robe_weights.py game/art/boy/boy2.glb
"""
import json
import struct
import sys

import numpy as np

from strap_weights import TYPES, WIDTH, largest

ON = 0.045        # metres: cloth this near to him lies on him
FREE = 0.18       # ... and beyond this it is not touched
SPREAD = 400      # rounds of sharing out between the two
SOFT = 6          # ... and over the edges of that
FRONT, BACK = 0.88, 0.62      # how far the robe goes with the thighs at the hem
LOWER = ("forearm", "hand", "f_", "thumb", "palm")
TRUNK = ("hips", "spine", "shoulder")
NECK = 1.275      # metres: up to here his skin is shirt
IN_BODY, IN_SLEEVE = 0.014, 0.007    # metres the shirt is taken in under the robe
MARK = "robe_goes_with_him"


def ramp(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main(path):
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    g = json.loads(raw[20:20 + n])
    if g["asset"].get("extras", {}).get(MARK):
        print("robe: done already")
        return
    blob = bytearray(raw[20 + n:])

    def view(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v or v["byteStride"] == np.dtype(TYPES[a["componentType"]]).itemsize * WIDTH[a["type"]]
        return np.frombuffer(blob, TYPES[a["componentType"]], a["count"] * WIDTH[a["type"]],
                             8 + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], -1)

    names = [g["nodes"][q]["name"] for q in g["skins"][0]["joints"]]

    def part(p):
        at = p["attributes"]
        v, nn, j, w = view(at["POSITION"]), view(at["NORMAL"]), view(at["JOINTS_0"]), view(at["WEIGHTS_0"])
        full = 1.0 if w.dtype == np.float32 else float(np.iinfo(w.dtype).max)
        A = np.zeros((len(v), len(names)))
        for k in range(4):
            np.add.at(A, (np.arange(len(v)), j[:, k]), w[:, k] / full)
        return v, nn, j, w, full, A, view(p["indices"]).reshape(-1, 3).astype(np.int64), view(at["COLOR_0"])

    mesh = next(m for m in g["meshes"] if len(m["primitives"]) == 2 and m["name"].startswith("Poncho"))
    him = g["meshes"][next(q["mesh"] for q in g["nodes"] if q.get("name") == "MannyQuinn")]
    v, nn, j, w, full, A, f, col = part(mesh["primitives"][0])
    bv, bn, _, _, _, bA, bf, bcol = part(him["primitives"][0])
    col_of = lambda *what: [i for i, q in enumerate(names) if any(x in q for x in what)]

    robe = largest(v.astype(float), f)
    inrobe = np.zeros(len(v), bool)
    inrobe[robe] = True
    # one point for all that lie in the same place (seams), and their neighbours
    _, first, inv = np.unique(np.round(v[robe] / 2e-4).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    P, N = v[robe][first].astype(float), nn[robe][first].astype(float)
    m = len(P)
    back = np.full(len(v), -1)
    back[robe] = inv
    t = back[f[inrobe[f[:, 0]]]]
    e = np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = e[e[:, 0] != e[:, 1]]
    e = np.vstack([e, e[:, ::-1]])
    ew = 1.0 / (np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1) + 0.002)
    # ... and through the cloth: the nearest point of its other face
    other = facing(P, N)
    thro = np.flatnonzero(other >= 0)
    e = np.vstack([e, np.stack([thro, other[thro]], 1), np.stack([other[thro], thro], 1)])
    ew = np.concatenate([ew, np.full(2 * len(thro), 1500.0)])
    tot = np.maximum(np.bincount(e[:, 0], ew, m), 1e-9)
    share = lambda x: np.bincount(e[:, 0], ew * x[e[:, 1]], m) / tot

    # --- on him: the weights of his own skin right under it --------------------
    B = A[robe][first]
    W = bA.copy()
    skin = (W[:, col_of("neck", "head", "jaw", "eye", "hand", "f_", "thumb", "shin", "foot", "toe")].sum(1) < 0.4) & (bv[:, 1] > 0.86)
    for side in ("L", "R"):                      # the robe ends at the elbow's share: a bent forearm comes out from under it
        low = [i for i in col_of(*LOWER) if names[i].endswith("." + side)]
        W[:, names.index("DEF-upper_arm." + side)] += W[:, low].sum(1)
        W[:, low] = 0.0
    top = names.index("DEF-spine.003")
    up = col_of("neck", "head", "jaw", "eye")
    W[:, top] += W[:, up].sum(1)
    W[:, up] = 0.0
    S, W = bv[skin].astype(float), W[skin]
    near, o = nearest(P, S, 6)
    q = 1.0 / (near + 0.004) ** 2
    q /= q.sum(1, keepdims=True)
    want = np.einsum("ik,ikj->ij", q, W[o])
    d = near[:, 0]
    d = np.where(P[:, 1] < 0.92, np.maximum(d, FREE * ramp(0.92, 0.84, P[:, 1])), d)      # below the belt the legs decide
    on, between = d < ON, (d >= ON) & (d < FREE)
    x = np.where(on, 1.0, 0.0)
    x[between] = 1.0 - (d[between] - ON) / (FREE - ON)
    for _ in range(SPREAD):
        x[between] = share(x)[between]
    for _ in range(SOFT):
        x = 0.5 * x + 0.5 * share(x)
    for c in np.flatnonzero(want.max(0) > 0.0):
        y = want[:, c]
        for _ in range(60):
            y[~on] = share(y)[~on]
    out = np.maximum(B + (want - B) * x[:, None], 0.0)

    # --- below the belt: with the thighs ---------------------------------------
    legs = [names.index("DEF-thigh.L"), names.index("DEF-thigh.R")]
    f_ = ramp(-0.08, 0.08, P[:, 2])
    goes = f_ * FRONT * ramp(1.0, 0.80, P[:, 1]) + (1.0 - f_) * BACK * ramp(0.97, 0.78, P[:, 1])
    goes *= 1.0 - ramp(0.20, 0.30, np.abs(P[:, 0]))              # (what hangs from the arms hangs from the arms)
    has = out[:, legs].sum(1)
    goes = np.maximum(goes, has)
    out *= ((1.0 - goes) / np.maximum(1.0 - has, 1e-6))[:, None]
    left = ramp(-0.10, 0.10, P[:, 0])
    out[:, legs[0]], out[:, legs[1]] = goes * left, goes * (1.0 - left)

    for c in np.flatnonzero(out.max(0) > 0.0):
        for _ in range(4):
            out[:, c] = 0.5 * out[:, c] + 0.5 * share(out[:, c])
    best = np.argsort(-out, axis=1)[:, :4]
    y = np.take_along_axis(out, best, 1)
    y /= y.sum(1, keepdims=True)
    if full > 1.0:
        y = np.round(y * full)
        y[:, 0] = full - y[:, 1:].sum(1)             # the four must add up exactly
    j[robe] = best[inv]
    w[robe] = y[inv]

    # --- the shirt -------------------------------------------------------------
    sleeves = np.flatnonzero(~inrobe & (A[:, col_of("upper_arm", "forearm")].sum(1) > 0.3) & (col[:, :3].min(1) > 0.5 * col.max()))
    white = col[sleeves].astype(float).mean(0)
    trunk = (bA[:, col_of(*TRUNK)].sum(1) > 0.35) & (bv[:, 1] < NECK) | (bA[:, col_of("thigh")].sum(1) > 0.5)
    bcol[trunk] = white.round() if bcol.dtype != np.float32 else white
    for vv, nn_, ff, who, deep in ((bv, bn, bf, bA[:, col_of(*TRUNK, "upper_arm", "forearm")].sum(1) > 0.5, IN_BODY),
                                   (v, nn, f, np.isin(np.arange(len(v)), sleeves), IN_SLEEVE)):
        k = np.flatnonzero(who)
        c = covered(vv[k].astype(float), nn_[k].astype(float), P)
        _, u = np.unique(np.round(vv[k] / 2e-4).astype(np.int64), axis=0, return_inverse=True)       # (a seam's points go together)
        u = u.ravel()
        num = np.bincount(u)
        c = (np.bincount(u, c) / num)[u]
        dirn = np.stack([np.bincount(u, nn_[k][:, a]) / num for a in range(3)], 1)
        dirn /= np.maximum(np.linalg.norm(dirn, axis=1), 1e-9)[:, None]
        vv[k] -= (dirn[u] * (deep * ramp(0.55, 0.95, c))[:, None]).astype(vv.dtype)

    g["asset"].setdefault("extras", {})[MARK] = 1
    head = json.dumps(g, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    open(path, "wb").write(raw[:8] + struct.pack("<I", 20 + len(head) + len(blob)) + struct.pack("<I", len(head)) + raw[16:20] + head + bytes(blob))
    print("robe: %d points now go with him; %d points of his trunk are shirt" % (len(robe), trunk.sum()))


def nearest(p, s, k, step=2000):
    """distance to, and number of, the k nearest of the points s for each of p"""
    d, o = [], []
    for i in range(0, len(p), step):
        r = np.sqrt(np.maximum((p[i:i + step] ** 2).sum(1)[:, None] + (s ** 2).sum(1)[None] - 2.0 * p[i:i + step] @ s.T, 0.0))
        q = np.argpartition(r, k - 1, axis=1)[:, :k]
        z = np.take_along_axis(r, q, 1)
        a = np.argsort(z, axis=1)
        d.append(np.take_along_axis(z, a, 1))
        o.append(np.take_along_axis(q, a, 1))
    return np.vstack(d), np.vstack(o)


def facing(p, n, step=2000):
    """for each point of the cloth the nearest one of its other face (-1: none within 12 mm)"""
    out = np.full(len(p), -1)
    for i in range(0, len(p), step):
        r = np.sqrt(np.maximum((p[i:i + step] ** 2).sum(1)[:, None] + (p ** 2).sum(1)[None] - 2.0 * p[i:i + step] @ p.T, 0.0))
        r[n[i:i + step] @ n.T > -0.4] = 9.0
        q = r.argmin(1)
        ok = r[np.arange(len(q)), q] < 0.012
        out[i:i + step][ok] = q[ok]
    return out


def covered(p, n, cloth):
    """share of the ways out from p (a cone round the normal n) that meet the cloth within 25 cm"""
    h = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
    t = np.cross(h, n)
    t /= np.maximum(np.linalg.norm(t, axis=1), 1e-9)[:, None]
    b = np.cross(n, t)
    ways = [(0.0, 0.0)] + [(a, q) for a in (0.45, 0.9) for q in np.arange(6) * np.pi / 3.0]
    out = np.zeros(len(p))
    for i in range(len(p)):
        r = cloth - p[i]
        r = r[(r ** 2).sum(1) < 0.0625]
        for a, q in ways:
            u = n[i] * np.cos(a) + (t[i] * np.cos(q) + b[i] * np.sin(q)) * np.sin(a)
            s = r @ u
            out[i] += bool((((r ** 2).sum(1) - s * s < 0.012 ** 2) & (s > 0.0)).any())
    return out / len(ways)


if __name__ == "__main__":
    main(sys.argv[1])
