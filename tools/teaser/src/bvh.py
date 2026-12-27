"""Minimal BVH reader + FK (numpy). read(path) -> names, parents, offsets,
channels, motion (T, C), dt; fk(b) -> global positions (T,J,3), rotations."""
import numpy as np


def read(path):
    names, parents, offs, chans = [], [], [], []
    stack, cur = [], -1
    with open(path) as fh:
        lines = [l.strip() for l in fh]
    i = 0
    while i < len(lines):
        t = lines[i].split()
        if not t:
            i += 1; continue
        if t[0] in ("ROOT", "JOINT"):
            names.append(t[1]); parents.append(cur); offs.append(None); chans.append([]); cur = len(names) - 1; stack.append(cur)
        elif t[0] == "End":
            names.append(names[cur] + "_End"); parents.append(cur); offs.append(None); chans.append([]); cur = len(names) - 1; stack.append(cur)
        elif t[0] == "OFFSET":
            offs[cur] = [float(x) for x in t[1:4]]
        elif t[0] == "CHANNELS":
            chans[cur] = t[2:]
        elif t[0] == "}":
            stack.pop(); cur = stack[-1] if stack else -1
        elif t[0] == "Frames:":
            n = int(t[1]); dt = float(lines[i + 1].split()[2])
            M = np.array([[float(x) for x in l.split()] for l in lines[i + 2:i + 2 + n]])
            return dict(names=names, parents=np.array(parents), offs=np.array(offs, float), chans=chans, M=M, dt=dt)
        i += 1


def rot(ax, a):
    c, s = np.cos(a), np.sin(a); R = np.zeros(a.shape + (3, 3)); k = "XYZ".index(ax); i, j = (k + 1) % 3, (k + 2) % 3
    R[..., k, k] = 1; R[..., i, i] = c; R[..., j, j] = c; R[..., i, j] = -s; R[..., j, i] = s
    return R


def fk(b, frames=None):
    M = b["M"] if frames is None else b["M"][frames]
    T, J = len(M), len(b["names"]); L = np.tile(np.eye(3), (T, J, 1, 1)); P = np.zeros((T, J, 3)); G = L.copy(); X = P.copy(); c = 0
    for j in range(J):
        P[:, j] = b["offs"][j]
        for ch in b["chans"][j]:
            v = M[:, c]; c += 1
            if ch.endswith("position"): P[:, j, "XYZ".index(ch[0])] = v if j == 0 else v
            else: L[:, j] = L[:, j] @ rot(ch[0], np.radians(v))
    for j in range(J):
        p = b["parents"][j]
        if p < 0: G[:, j] = L[:, j]; X[:, j] = P[:, j]
        else: G[:, j] = G[:, p] @ L[:, j]; X[:, j] = X[:, p] + np.einsum("tij,tj->ti", G[:, p], P[:, j])
    return X, G
