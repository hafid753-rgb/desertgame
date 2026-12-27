"""Casting: a boy of about twelve from the ICT face model (real scans).
An identity is solved for sparse feature wishes plus a random draw, then a
growth warp takes the adult to a child. usage: cast.py ict.npz out.npz [k=v ...]"""
import json, sys, numpy as np

d = np.load(sys.argv[1]); OUT = sys.argv[2]; P_ = dict(seed=3, sd=.24, child=.78, lipu=.15, lipl=.17, wing=.0, bridge=-.02, almond=.07, jaw=.13, cheek=.08, eye=1.0, nose=1., chin=0., brow=0., lam=.35, S0=.86, browy=-.10, tip=.05, eyew=.10, eyeh=.05, eyex=.075)
P_.update({k: float(v) for k, v in (a.split("=") for a in sys.argv[3:])}); p_ = type("P", (), P_)
V, ids, ex, names = d["V"], d["ids"].astype(np.float64), d["exprs"].astype(np.float64), list(d["names"]); LM = json.load(open(__file__.rsplit("/", 2)[0] + "/dl/ict-facekit/FaceXModel/vertex_indices.json"))["idx_to_landmark_verts"]; EYE = {"L": (21451, 23020), "R": (23021, 24590)}


def sphere(p):
    A = np.c_[2 * p, np.ones(len(p))]; s = np.linalg.lstsq(A, (p ** 2).sum(1), rcond=None)[0]; c = s[:3]; return c, np.sqrt(s[3] + c @ c)


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


# ---- identity
P = V[LM]; want = np.zeros_like(P); w = np.full(68, .55)
for i in range(48, 55): want[i, 1] += p_.lipu * (1 - abs(P[i, 0]) / 2.7); want[i, 2] += .7 * p_.lipu * (1 - abs(P[i, 0]) / 3.2); w[i] = 1.5
for i in range(55, 60): want[i, 1] -= p_.lipl * (1 - abs(P[i, 0]) / 2.7); want[i, 2] += .7 * p_.lipl * (1 - abs(P[i, 0]) / 3.2); w[i] = 1.5
for i in (31, 35): want[i, 0] += np.sign(P[i, 0]) * p_.wing; w[i] = 1.5
for i in (27, 28): want[i, 2] += p_.bridge; w[i] = 1.2
for i in (36, 45): want[i, 1] += p_.almond; want[i, 0] += np.sign(P[i, 0]) * .04; w[i] = 1.3
for i in (39, 42): want[i, 1] -= .02; w[i] = 1.2
for i in (4, 5, 6, 10, 11, 12): want[i, 0] -= np.sign(P[i, 0]) * p_.jaw * 2; w[i] = 1.1
for i in (1, 2, 14, 15): want[i, 0] += np.sign(P[i, 0]) * p_.cheek; w[i] = 1.
for i in range(17, 27): want[i, 1] += p_.browy; w[i] = 1.
for i in (20, 21, 22, 23): want[i, 1] -= .06
J = ids[:, LM, :].reshape(len(ids), -1).T * np.repeat(w, 3)[:, None]; b = (want * w[:, None]).ravel(); co = np.linalg.solve(J.T @ J + p_.lam * np.eye(len(ids)), J.T @ b); co += np.random.default_rng(int(p_.seed)).normal(0, p_.sd, len(co)); N0 = V + np.tensordot(co, ids, 1)

# ---- growth warp (ICT cm; x to his left, y up, z front), strength p_.child
cL, rL = sphere(N0[EYE["L"][0]:22221]); cR, rR = sphere(N0[EYE["R"][0]:23791]); A = np.array([0., (cL[1] + cR[1]) / 2, 9.2]); lmN = N0[LM]


def g(p, c, s): return np.exp(-.5 * (((p - c) / np.asarray(s, float)) ** 2).sum(1))


def warp(p):
    c_ = p_.child; q = p.copy(); r = p - A; y = r[:, 1]; up = ss(1., 7., y)
    q[:, 1] = A[1] + np.where(y > 0, y * (1 + .070 * c_ * up), y * (1 - .045 * c_)); k = 1 + .070 * c_ * ss(1.5, 6., y) - .070 * c_ * ss(-3., -10.5, y); neck = ss(-11., -15.5, y) * (1 - ss(-19., -23.5, y)); k = k - .145 * neck; k = k + .045 * c_ * ss(2., -4., p[:, 2]) * ss(-6, 0, y); q[:, 0] = p[:, 0] * k
    q[:, 2] = p[:, 2] + (p[:, 2] - 1.5) * (.050 * c_ * ss(.5, 5., y) * ss(9., 2., p[:, 2])) - (p[:, 2] + 1.) * .17 * neck
    tip = lmN[30]; n = g(p, tip + [0, .3, -.2], (1.25, 1.35, 1.6)); q[:, 2] -= .40 * c_ * p_.nose * n; q[:, 1] += p_.tip * n; q[:, 0] -= p[:, 0] * .05 * n; q[:, 2] -= .22 * c_ * g(p, lmN[28], (.75, 1.2, 1.))
    for sx in (-1, 1): q[:, 2] -= .20 * c_ * g(p, [sx * 2.9, 6., 10.2], (1.7, .75, 1.3))
    q[:, 2] += .34 * c_ * g(p, [0, 9.6, 9.6], (3.4, 1.9, 2.))
    for sx in (-1, 1):
        c = g(p, [sx * 4., -1.2, 9.3], (1.6, 1.7, 1.7)); q[:, 0] += sx * .14 * c_ * c; q[:, 2] += .28 * c_ * c; c2 = g(p, [sx * 4.3, -4., 8.], (1.4, 1.5, 1.6)); q[:, 0] += sx * .10 * c_ * c2; q[:, 2] += .10 * c_ * c2
    ch = g(p, lmN[8] + [0, .7, 0], (1.7, 1.3, 1.5)); q[:, 2] -= (.22 * c_ - p_.chin) * ch; q[:, 1] += .18 * c_ * ch; m = g(p, [0, lmN[62][1], lmN[62][2]], (3., 1.3, 1.8)); q[:, 0] -= p[:, 0] * .05 * c_ * m
    for c0 in (cL, cR):                                                       # a wider opening: lids slide round the eyeball (angles stretch, radius does not)
        v = p - c0; r_ = np.linalg.norm(v, axis=1); f = 1 - ss(1.75, 3.7, np.linalg.norm(v * [1, 1., .8], axis=1)); f = f * ss(-2.6, .4, v[:, 2]) * p_.eye; a = np.arctan2(v[:, 0], v[:, 2]); e = np.arcsin(np.clip(v[:, 1] / np.maximum(r_, 1e-9), -1, 1)); a2, e2 = a * (1 + p_.eyew * f), e * (1 + p_.eyeh * f); q += np.stack([np.sin(a2) * np.cos(e2) - np.sin(a) * np.cos(e), np.sin(e2) - np.sin(e), np.cos(a2) * np.cos(e2) - np.cos(a) * np.cos(e)], 1) * r_[:, None]; q[:, 0] += p_.eyex * f * v[:, 0]
    return q


N = warp(N0) * p_.S0; EX = np.array([(warp(N0 + e) * p_.S0 - N) for e in ex]); cL2, rL2 = sphere(N[EYE["L"][0]:22221]); cR2, rR2 = sphere(N[EYE["R"][0]:23791]); lm = N[LM]
# a child has no deep tear trough: relax the groove from the inner corner down the cheek
F_ = d["F"]; adj = [set() for _ in range(len(N))]
for f in F_[F_.max(1) < 9409]:
    f = [int(i) for i in f if i >= 0]
    for a, b in zip(f, f[1:] + f[:1]): adj[a].add(b); adj[b].add(a)
for sx, ic in ((1, 42), (-1, 39)):
    a = lm[ic] + [-sx * .22, -.18, 0]; b = a + [sx * 1.05, -1.25, 0]; ab = (b - a)[:2]; t = np.clip(((N[:9409, :2] - a[:2]) @ ab) / (ab @ ab), 0, 1); ds = np.linalg.norm(N[:9409, :2] - a[:2] - t[:, None] * ab, axis=1); lidd = np.min([np.linalg.norm(N[:9409] - lm[j], axis=1) for j in ((42, 43, 46, 47) if sx > 0 else (36, 38, 39, 40, 41))], 0); m = np.exp(-(ds / .42) ** 2) * (N[:9409, 2] > 5) * ss(.30, .60, lidd); ii = np.where(m > .02)[0]
    for _ in range(12): q = np.array([N[list(adj[i])].mean(0) for i in ii]); N[ii] += .5 * m[ii, None] * (q - N[ii])
    N[ii, 2] += .030 * m[ii]
lm = N[LM]
print("|c| %.2f  face h %.1f  bizyg %.1f  bigonial %.1f  mouth %.1f  nose h %.1f w %.1f  eye w %.2f  IPD %.2f  R %.3f  brow-eye %.2f  head w %.1f" % (np.abs(co).max(), lm[27][1] - lm[8][1], lm[16][0] - lm[0][0], lm[12][0] - lm[4][0], lm[54][0] - lm[48][0], lm[27][1] - lm[33][1], lm[35][0] - lm[31][0], lm[45][0] - lm[42][0], cL2[0] - cR2[0], rL2, lm[24][1] - cL2[1], np.ptp(N[(N[:, 1] > lm[27][1] + 1)][:, 0])))
np.savez_compressed(OUT, N=N, EX=EX.astype(np.float32), names=np.array(names), F=d["F"], FT=d["FT"], VT=d["VT"], mat=d["mat"], mats=d["mats"], lm=np.array(LM), eyeL=np.r_[cL2, rL2], eyeR=np.r_[cR2, rR2], co=co)
