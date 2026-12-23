"""where his neck piece lies over his chest the chest beneath it sees no light, and its triangles then show black beside the seam. Points covered that way gather their light
from the nearest open point instead -> data/boy/points.buf   neck_light.py   (bpyenv; frame 440, for neck and chest move together)"""
import bpy, json, struct, os, numpy as np, mathutils
from scipy.spatial import cKDTree
S = os.environ["FILM_WORK"]; O = S + "/gm/proj/game/film/data/boy/"; man = json.load(open(O + "boy.json")); z = np.load(S + "/gm/data/f0440.npz"); keep = S + "/gm/data/points_before.buf"
if not os.path.exists(keep): open(keep, "wb").write(open(O + "points.buf", "rb").read())
pt = np.fromfile(keep, np.uint32).reshape(-1, 2).copy(); f, L = man["parts"]["head"]["fine"], man["parts"]["low"]["fine"]
def rd(n): b = open(O + n + ".mesh", "rb").read(); nv, ni = struct.unpack("<II", b[4:12]); i = np.frombuffer(b[12 + nv * 8:12 + nv * 12], np.float32).astype(int); return i[np.frombuffer(b[12 + nv * 12:12 + nv * 12 + ni * 4], np.int32).reshape(-1, 3)]
sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12).astype(float); w = np.stack([sk[:, 3], sk[:, 7], sk[:, 8], sk[:, 9], sk[:, 10]], 1); bo = np.fromfile(O + "bones.buf", np.float32).reshape(-1, 60)[440 - man["first"]].astype(float).reshape(5, 3, 4)
P = np.zeros((man["fine"], 3)); N = np.zeros_like(P); bf = man["parts"]["body"]["fine"]; P[bf[0]:bf[0] + bf[1]] = z["body|V"]; q = np.zeros_like(z["body|V"], float); np.add.at(q, z["body|loop"], z["body|N"]); N[bf[0]:bf[0] + bf[1]] = q / (np.linalg.norm(q, axis=1, keepdims=True) + 1e-12)
P[f[0]:] = np.einsum("nb,bij,nj->ni", w, bo, np.concatenate([sk[:, :3], np.ones((len(sk), 1))], 1)); q = np.einsum("nb,bij,nj->ni", w, bo[:, :, :3], sk[:, 4:7]); N[f[0]:] = q / np.linalg.norm(q, axis=1, keepdims=True)
tree = lambda T: mathutils.bvhtree.BVHTree.FromPolygons([tuple(v) for v in P[T].reshape(-1, 3)], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(T))]); tr = np.fromfile(O + "tris.buf", np.uint32).reshape(-1, 4)[:, :3].astype(int); head = np.concatenate([rd("skin_face"), rd("skin_head"), tr[tr[:, 0] >= L[0]]]); body = np.concatenate([rd("body"), tr[(tr[:, 0] >= bf[0]) & (tr[:, 0] < bf[0] + bf[1])]])
for what, a, n, over, reach in (("chest under the neck", man["point_of"]["body"], man["parts"]["body"]["coarse"][1], tree(head), .045), ("neck under the chest", man["point_of"]["low"], L[1], tree(body), .045)):
    d = pt[a:a + n, 0].copy(); hid = np.zeros(n, bool)
    for i in np.where(P[d][:, 2] > .85)[0]:
        for t in ((0, 0), (.35, 0), (-.35, 0), (0, .35), (0, -.35)):
            v = N[d[i]] + np.array([t[0], t[1], 0]); h = over.ray_cast(tuple(P[d[i]] - N[d[i]] * .0005), tuple(v / np.linalg.norm(v)), reach)
            if h[0] is not None: hid[i] = True; break
    free = np.where(~hid & (P[d][:, 2] > .80))[0]; near = cKDTree(P[d][free]).query(P[d][hid])[1]; pt[a:a + n, 0][hid] = d[free[near]]; r = np.linalg.norm(P[d][hid] - P[d][free[near]], axis=1) * 100; print(what, hid.sum(), "points of", n, "; the open ones they now borrow from lie", r.mean().round(2), "cm away on average, at most", r.max().round(2), "; high up there are", len(free), "open ones")
pt.astype(np.uint32).tofile(O + "points.buf")
