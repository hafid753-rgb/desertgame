"""The boy's body from MakeHuman's CC0 base mesh: child targets, skeleton with
full hands, skin weights. Blender axes (x left, -y front, z up), metres.
usage: body_build.py out.npz"""
import sys, gzip, json, numpy as np
D = __file__.rsplit("/", 2)[0] + "/dl/mpfb2/src/mpfb/data"; T = D + "/targets/"
V, F, grp = [], [], []; g = ""
for l in open(D + "/3dobjs/base.obj"):
    if l.startswith("v "): V.append([float(x) for x in l.split()[1:4]])
    elif l.startswith("g "): g = l.split()[1]
    elif l.startswith("f "): F.append([int(t.split("/")[0]) - 1 for t in l.split()[1:]]); grp.append(g)
V = np.array(V); V0 = V.copy()


def tgt(path, w):
    n = 0
    for l in gzip.open(T + path + ".target.gz", "rt"):
        if l[0] == "#" or not l.strip(): continue
        i, x, y, z = l.split(); V[int(i)] += w * np.array([float(x), float(y), float(z)]); n += 1
    return n


C, Bb = .80, .20                                       # child, a little toward the small-child shape: about nine
for age, a in (("child", C), ("baby", Bb)):
    tgt("macrodetails/african-male-" + age, a * .5); tgt("macrodetails/caucasian-male-" + age, a * .5)
    for m, w in (("averageweight", .45), ("minweight", .55)): tgt("macrodetails/universal-male-%s-averagemuscle-%s" % (age, m), a * w)
# MakeHuman is y up, decimetres, facing +z -> Blender z up facing -y
P = np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1) * .1
body = np.array([x == "body" for x in grp]); used = np.unique(np.concatenate([f for f, b in zip(F, body) if b])); H = np.ptp(P[used, 2]); s = 1.32 / H
P *= s; P[:, 2] -= P[used, 2].min(); print("raw height %.3f m, scaled %.3f" % (H, s))
vg = json.load(open(D + "/mesh_metadata/basemesh_vertex_groups.json")); cube = lambda n: P[np.concatenate([np.arange(a, b + 1) for a, b in vg[n]])].mean(0)
rig = json.load(open(D + "/rigs/standard/rig.default.json")); rig = rig.get("bones", rig)


def pt(e):
    st = e["strategy"]
    if st == "CUBE": return cube(e["cube_name"])
    if st == "MEAN": return P[e["vertex_indices"]].mean(0)
    if st == "VERTEX": return P[e["vertex_index"]]
    raise ValueError(st)


keep = [n for n in rig if not any(k in n for k in ("levator", "oculi", "orbicularis", "oris", "risorius", "special", "temporalis", "tongue", "jaw", "eye", "breast"))]
order = []
def add(n):
    if n in order: return
    if rig[n]["parent"]: add(rig[n]["parent"])
    order.append(n)
for n in keep: add(n)
head = np.array([pt(rig[n]["head"]) for n in order]); tail = np.array([pt(rig[n]["tail"]) for n in order]); roll = np.array([rig[n]["roll"] for n in order]); par = np.array([order.index(rig[n]["parent"]) if rig[n]["parent"] else -1 for n in order])
W = np.zeros((len(P), len(order)), np.float32); w = json.load(open(D + "/rigs/standard/weights.default.json"))["weights"]
for n, l in w.items():
    m = n
    while m not in order: m = rig[m]["parent"]                                    # face bones fold into the head
    for i, x in l: W[int(i), order.index(m)] += x
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
F4 = np.array([(f + [-1])[:4] for f in F]); np.savez_compressed(sys.argv[1], P=P, F=F4, grp=np.array(grp), bones=np.array(order), head=head, tail=tail, roll=roll, par=par, W=W)
j = lambda n: head[order.index(n)]
for n in ("root", "spine01", "neck01", "head", "upperarm01.L", "lowerarm01.L", "wrist.L", "upperleg01.L", "lowerleg01.L", "foot.L", "toe1-1.L"): print("%-14s" % n, j(n).round(3))
print("arm %.3f %.3f  leg %.3f %.3f" % (np.linalg.norm(j("lowerarm01.L") - j("upperarm01.L")), np.linalg.norm(j("wrist.L") - j("lowerarm01.L")), np.linalg.norm(j("lowerleg01.L") - j("upperleg01.L")), np.linalg.norm(j("foot.L") - j("lowerleg01.L"))), len(order), "bones")
