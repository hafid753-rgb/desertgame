#!/usr/bin/env python3
"""The faces of the ruins that hide what stands behind them: every triangle of
the walls of at least MIN square metres, block by block, for the game's
occlusion culling (RuinBlock.hides). They are the drawn walls' own triangles,
so nothing is ever hidden that could be seen. The town's real buildings hide
what is behind them in the same way.

  python3 tools/ruins/hides.py        for the .ruin files of game/shooter/ruins/city
                                      and of every game/shooter/town/landmarks/<name>:
                                      a hides.bin beside them

hides.bin: "HIDE", the header's length, the corners' length unpacked and packed
(uint32 each), the header (json: block -> [first corner, corners]), the corners
(float32 x y z, zstd)."""
import glob
import json
import os
import struct

import numpy as np
import zstandard

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "shooter", "ruins", "city")
REAL = os.path.join(HERE, "..", "..", "town", "landmarks")
MIN = 0.7


def walls(path):
    b = open(path, "rb").read()
    nh, nr, nz = struct.unpack("<III", b[4:16])
    head = json.loads(b[16:16 + nh])
    raw = zstandard.ZstdDecompressor().decompress(b[16 + nh:16 + nh + nz], max_output_size=nr) if nr else b""
    out = []
    for s in head["surfaces"]:
        if s["name"] != "Wall":
            continue
        p = np.frombuffer(raw[s["P"][0]:sum(s["P"])], np.float32).reshape(-1, 3)
        t = np.frombuffer(raw[s["T"][0]:sum(s["T"])], np.int32).reshape(-1, 3)
        a = 0.5 * np.linalg.norm(np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]]), axis=1)
        out.append(p[t[a >= MIN]].reshape(-1, 3))
    return np.concatenate(out) if out else np.zeros((0, 3), np.float32)


def write(folder):
    head, parts, at = {}, [], 0
    for f in sorted(glob.glob(os.path.join(folder, "*.ruin"))):
        name = os.path.basename(f)[:-5]
        if name.startswith("far_"):                             # (what a landmark is from far off stands where its near part does)
            continue
        v = walls(f)
        if len(v):
            head[name] = [at, len(v)]
            parts.append(v)
            at += len(v)
    raw = np.concatenate(parts).astype("<f4").tobytes()
    packed = zstandard.ZstdCompressor(level=19).compress(raw)
    h = json.dumps(head, separators=(",", ":")).encode()
    with open(os.path.join(folder, "hides.bin"), "wb") as o:
        o.write(b"HIDE" + struct.pack("<III", len(h), len(raw), len(packed)) + h + packed)
    print("%s: %d blocks, %d triangles, %.2f MB" % (os.path.basename(folder), len(head), at // 3, len(packed) / 1e6))


def main():
    write(os.path.normpath(HERE))
    for d in sorted(glob.glob(os.path.join(REAL, "*", ""))):
        write(os.path.normpath(d))


if __name__ == "__main__":
    main()
