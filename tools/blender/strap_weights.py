"""The sword's strap follows the daraa it lies on, not the arm it passes.

build_boy2.py gave the strap (build_baldric) the weights of the nearest point of
the BODY: under the left arm that is the forearm, so with every swing of the arm
a loop of the strap flew up behind his shoulder. Here each point of the strap
takes the weights of the cloth right under it, without the arms' and legs' share
(the cloth hangs over the arms too; the strap is drawn tight round the trunk).

It also was laid round the robe as that hangs over the lifted arms of the rest
pose, .38 m out from the middle at his left side; with his arms down that loop
stood off him like a hoop. drawn_tight() takes it in to the ribs: there it runs
under the arm and the wide sleeve, as a sword belt does.

Works on the finished game/art/boy/boy2.glb (nothing else in the file changes);
build_boy2.py uses the same two rules when the boy is built anew.

    python3 strap_weights.py game/art/boy/boy2.glb
"""
import json
import struct
import sys

import numpy as np

LIMBS = ("arm", "hand", "f_", "thumb", "thigh", "shin", "foot", "toe")
NEAR = 12        # robe points each strap point listens to
SOFT = 0.012     # metres: how sharply the nearest ones win
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
TRUNK = 0.11     # metres to his left up to where it lies on the front (and on the back) of the robe


def drawn_tight(side, front):
    """where a point of the strap lies when it is drawn in to his ribs. `side`: metres to his left, `front`: metres to the front"""
    side, front = np.asarray(side, float), np.asarray(front, float)
    d = np.maximum(side - TRUNK, 0.0)
    s = np.clip((side - 0.06) / 0.14, 0.0, 1.0)
    s = s * s * (3.0 - 2.0 * s)
    return np.where(d > 0.0, TRUNK + 0.2 * d + 0.024 * (1.0 - np.exp(-d / 0.03)), side), front * np.where(front > 0.0, 1.0 - 0.25 * s, 1.0 - 0.03 * s)


def main(path):
    raw = bytearray(open(path, "rb").read())
    n = struct.unpack("<I", raw[12:16])[0]
    g = json.loads(raw[20:20 + n])
    base = 20 + n + 8

    def view(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v or v["byteStride"] == np.dtype(TYPES[a["componentType"]]).itemsize * WIDTH[a["type"]]
        return np.frombuffer(raw, TYPES[a["componentType"]], a["count"] * WIDTH[a["type"]],
                             base + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], -1)

    mesh = next(m for m in g["meshes"] if len(m["primitives"]) == 2 and m["name"].startswith("Poncho"))
    cloth, skin = [p for p in mesh["primitives"]]
    part = lambda p: (view(p["attributes"]["POSITION"]), view(p["attributes"]["JOINTS_0"]), view(p["attributes"]["WEIGHTS_0"]), view(p["indices"]).reshape(-1, 3))
    rv, rj, rw, rf = part(cloth)
    sv, sj, sw, sf = part(skin)
    robe = largest(rv, rf)
    strap = largest(sv, sf)
    if sv[strap, 0].max() > 0.30:                      # (once only)
        sn = view(skin["attributes"]["NORMAL"])
        x, y, z = sv[strap].astype(float).T             # (x to his left, y up, z to the front)
        h = 1e-4
        x1, z1 = drawn_tight(x, z)
        a, b = drawn_tight(x + h, z), drawn_tight(x, z + h)
        m = np.stack([np.stack([(a[0] - x1) / h, (b[0] - x1) / h], -1), np.stack([(a[1] - z1) / h, (b[1] - z1) / h], -1)], 1)
        t = np.linalg.inv(m).transpose(0, 2, 1) @ sn[strap][:, [0, 2], None].astype(float)
        nn = np.stack([t[:, 0, 0], sn[strap, 1], t[:, 1, 0]], 1)
        sn[strap] = nn / np.linalg.norm(nn, axis=1, keepdims=True)
        sv[strap] = np.stack([x1, y, z1], 1)
        print("strap: drawn in from %.2f to %.2f m at his left side" % (x.max(), x1.max()))
    full = 1.0 if sw.dtype == np.float32 else float(np.iinfo(sw.dtype).max)
    J = len(g["skins"][0]["joints"])
    P, A = rv[robe].astype(float), np.zeros((len(robe), J))
    for k in range(4):
        np.add.at(A, (np.arange(len(robe)), rj[robe, k]), rw[robe, k] / (1.0 if rw.dtype == np.float32 else float(np.iinfo(rw.dtype).max)))
    names = [g["nodes"][j]["name"] for j in g["skins"][0]["joints"]]
    A[:, [any(q in n for q in LIMBS) for n in names]] *= 1e-6
    for i in strap:
        d = np.linalg.norm(P - sv[i], axis=1)
        near = np.argsort(d)[:NEAR]
        a = (A[near] / (d[near] - d[near[0]] + SOFT)[:, None] ** 2).sum(0)
        top = np.argsort(-a)[:4]
        w = a[top] / a[top].sum()
        sj[i] = top
        sw[i] = np.round(w * full) if full > 1.0 else w
        if full > 1.0:                                 # the four must add up exactly
            sw[i, 0] = full - int(sw[i, 1]) - int(sw[i, 2]) - int(sw[i, 3])
    open(path, "wb").write(raw)
    print("strap: %d points now follow the cloth under them, as far as it follows the trunk" % len(strap))


def largest(v, f):
    """the points of the largest piece that hangs together"""
    _, inv = np.unique(np.round(v / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    inv = inv.ravel()
    e = inv[f]
    lab = np.arange(inv.max() + 1)
    while True:
        m = lab[e].min(1)
        new = lab.copy()
        for k in range(3):
            np.minimum.at(new, e[:, k], m)
        new = new[new]
        if (new == lab).all():
            break
        lab = new
    lab = lab[inv]
    return np.flatnonzero(lab == np.bincount(lab).argmax())


if __name__ == "__main__":
    main(sys.argv[1])
