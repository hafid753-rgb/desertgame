"""ICT-FaceKit (MIT, (c) 2020 USC ICT) -> one npz: neutral, identity modes,
expression deltas, faces, UVs. Coordinates in the OBJ's own units (cm)."""
import glob, os, sys
import numpy as np

SRC = sys.argv[1]
OUT = sys.argv[2]


def read_obj(path, want_faces=False):
    v, vt, f, ft, groups, mats = [], [], [], [], [], []
    g = m = ""
    with open(path) as fh:
        for ln in fh:
            if ln.startswith("v "):
                v.append([float(x) for x in ln.split()[1:4]])
            elif want_faces and ln.startswith("vt "):
                vt.append([float(x) for x in ln.split()[1:3]])
            elif want_faces and ln.startswith("f "):
                a = [p.split("/") for p in ln.split()[1:]]
                f.append([int(p[0]) - 1 for p in a])
                ft.append([int(p[1]) - 1 if len(p) > 1 and p[1] else -1 for p in a])
                groups.append(g); mats.append(m)
            elif want_faces and ln.startswith("g "):
                g = ln[2:].strip()
            elif want_faces and ln.startswith("usemtl "):
                m = ln[7:].strip()
    return np.array(v), np.array(vt), f, ft, groups, mats


base = os.path.join(SRC, "FaceXModel")
V, VT, F, FT, G, M = read_obj(os.path.join(base, "generic_neutral_mesh.obj"), True)
print("neutral", V.shape, "uv", VT.shape, "faces", len(F), "sizes", sorted(set(len(x) for x in F)))
print("materials", sorted(set(M)), "groups", sorted(set(G))[:10])
print("bbox", V.min(0), V.max(0))
exprs, names = [], []
for p in sorted(glob.glob(os.path.join(base, "*.obj"))):
    n = os.path.basename(p)[:-4]
    if n.startswith("identity") or n == "generic_neutral_mesh":
        continue
    E = read_obj(p)[0]
    names.append(n); exprs.append((E - V).astype(np.float32))
ids = [ (read_obj(os.path.join(base, "identity%03d.obj" % i))[0] - V).astype(np.float32) for i in range(100)]
mx = max(len(x) for x in F)
FA = np.full((len(F), mx), -1, np.int32); FTA = FA.copy()
for i, (a, b) in enumerate(zip(F, FT)):
    FA[i, :len(a)] = a; FTA[i, :len(b)] = b
mats = sorted(set(M))
np.savez_compressed(OUT, V=V, VT=VT, F=FA, FT=FTA, mat=np.array([mats.index(m) for m in M]),
                    mats=np.array(mats), exprs=np.array(exprs), names=np.array(names), ids=np.array(ids))
print(len(names), names)
