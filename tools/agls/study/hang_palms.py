"""AGLS study tool: where AGLS's hang holds the mannequin's hands, from the
ledge point (AglsClimbing.PALM_REF). Forward kinematics of the hang idles in
the exported climbing set (the mannequin's own skeleton and clips), with the
mannequin placed as AGLS places it on a ledge:
  - the capsule centre 30 cm out from the ledge point and 65 cm under it
    (ConvertLedgeToCapPositionC: DefCapsuleSizeC.X, CapsuleUpOffsetC);
  - the mesh 92 cm under the capsule centre (ALS_Base_CharacterBP,
    CharacterMesh0 RelativeLocation Z -92).
Prints, per clip, the wrists and the palms (the point between the middle and
ring knuckles, HandcraftFingers.palm) as (up, into the wall) from the ledge
point, in m, and each palm's frame (Handcraft's: x wrist to palm, z the palm
normal, x cross (index - little knuckle)) as (along, up, into) unit vectors.
Usage: python3 -I hang_palms.py game/art/third_party/agls/agls_climb.glb"""
import json, struct, sys
import numpy as np

CAP_OUT, CAP_UNDER, MESH_UNDER = 0.30, 0.65, 0.92
CLIPS = ["CMC_Climb_Hanging_Idle_Loop", "CMC_Climb_FreeHangIdleLoop01"]


def load(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    js = json.loads(d[20:20 + n])
    o = 20 + n
    size = struct.unpack("<I", d[o:o + 4])[0]
    return js, d[o + 8:o + 8 + size]


def accessor(js, blob, i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
    arr = np.frombuffer(blob, np.float32, a["count"] * k, bv.get("byteOffset", 0) + a.get("byteOffset", 0))
    return arr.reshape(a["count"], k) if k > 1 else arr


def quat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def pose(js, blob, clip, t=0.0):
    """World positions of every named node at time t (glTF space: Y up, the
    mannequin facing +Z, metres)."""
    anim = next(a for a in js["animations"] if a["name"] == clip)
    over = {}
    for ch in anim["channels"]:
        s = anim["samplers"][ch["sampler"]]
        ti, vo = accessor(js, blob, s["input"]), accessor(js, blob, s["output"])
        over[(ch["target"]["node"], ch["target"]["path"])] = np.array(vo[min(np.searchsorted(ti, t), len(ti) - 1)], float)
    nodes = js["nodes"]
    parent = {c: i for i, nd in enumerate(nodes) for c in nd.get("children", [])}
    memo = {}

    def world(i):
        if i not in memo:
            nd = nodes[i]
            m = np.eye(4)
            m[:3, :3] = quat(over.get((i, "rotation"), nd.get("rotation", [0, 0, 0, 1]))) * over.get((i, "scale"), np.array(nd.get("scale", [1, 1, 1]), float))
            m[:3, 3] = over.get((i, "translation"), nd.get("translation", [0, 0, 0]))
            memo[i] = world(parent[i]) @ m if i in parent else m
        return memo[i]
    return {nd.get("name"): world(i)[:3, 3] for i, nd in enumerate(nodes)}


def main(path):
    js, blob = load(path)
    ledge = np.array([0.0, CAP_UNDER + MESH_UNDER, CAP_OUT])   # from the mesh root
    for clip in CLIPS:
        p = pose(js, blob, clip)
        rel = lambda v: (round(float(v[1] - ledge[1]), 4), round(float(v[2] - ledge[2]), 4))
        palms = [(p["middle_01_" + s] + p["ring_01_" + s]) * 0.5 for s in "lr"]
        print(clip)
        print("  wrists (up, into): L %s R %s" % (rel(p["hand_l"]), rel(p["hand_r"])))
        print("  palms  (up, into): L %s R %s  mean %s" % (rel(palms[0]), rel(palms[1]), rel((palms[0] + palms[1]) * 0.5)))
        for s, pm in zip("lr", palms):
            x = pm - p["hand_" + s]
            x /= np.linalg.norm(x)
            z = np.cross(x, p["index_01_" + s] - p["pinky_01_" + s])
            z /= np.linalg.norm(z)
            # glTF: up +Y, into the wall +Z, along = up x into = +X
            fr = lambda v: tuple(round(float(c), 3) for c in (v[0], v[1], v[2]))
            print("  %s palm frame (along, up, into): x %s z %s" % (s.upper(), fr(x), fr(z)))


if __name__ == "__main__":
    main(sys.argv[1])
