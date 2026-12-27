"""Everything the graphics card needs to dress him live: the cloth's threads (coloured so that many can be pulled at once), what they touch,
and how skin, trousers and the shape he is for his clothes hang on his bones.   run with simenv python   ->  data/live/"""
import os, sys, json, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/live/"
import garments as G, xpbd as X, pc2, rig as R
from scipy.spatial import cKDTree
put = lambda n, a, t: np.asarray(a).astype(t).tofile(O + n + ".buf"); NS = 30; dt = 1. / 24 / NS; man = dict(substeps=NS * 24)
z = np.load(C + "anim.npz"); b = np.load(C + "body.npz"); fr = z["fr"]; V = z["V"].astype(float); vid = z["vid"]; rm = np.full(len(b["P"]), -1); rm[vid] = np.arange(len(vid)); F = rm[b["F"][b["grp"] == "body"]]; W = b["W"]; names = [str(n) for n in b["bones"]]
fing = W[:, [i for i, n in enumerate(names) if n.startswith("finger")]].sum(1)[vid] > .5; F = F[(F >= 0).all(1) & ~fing[F].any(1)]; T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); Pr = b["P"][vid]
sm = np.load(C + "serwal_mesh.npz"); sq, srest = sm["F"], sm["rest"]; cov = (abs(Pr[T][:, :, 0]).max(1) < .215) & (Pr[T][:, :, 2].min(1) > .180) & (Pr[T][:, :, 2].max(1) < .700); T = T[~cov]; used = np.unique(T); m = np.full(len(vid), -1); m[used] = np.arange(len(used)); st_ = np.concatenate([sq[:, [0, 1, 2]], sq[:, [0, 2, 3]]]); st_ = st_[(st_ >= 0).all(1)]
BT = np.concatenate([m[T], st_ + len(used)]); nb_ = len(used) + len(srest)

# ---------------------------------------------------------------- the cloth
pieces = G.outfit(V[0], b, vid); cl = X.Cloth(pieces, dt); n = cl.n; ds, hs = np.load(C + "daraa_sim.npz"), np.load(C + "hawli_sim.npz"); at = lambda f: np.concatenate([ds["V"][f - int(fr[0])], hs["V"][f - int(fr[0])]]).astype(float); print("points", n, "robe", len(pieces[0]["P0"]), "scarf", len(pieces[1]["P0"]))
pr, ln = G.stitches(at(-80), pieces, cl.piece, cl.rest); print("stitches", len(pr))
# whole-number places on the weave: walk along the threads
gi = np.zeros((n, 2), int); nxt = [{}, {}]
for f in cl.F: nxt[0][f[0]] = f[1]; nxt[0][f[3]] = f[2]; nxt[1][f[0]] = f[3]; nxt[1][f[1]] = f[2]
nbr = [[] for _ in range(n)]
for x in (0, 1):
    for a, c in nxt[x].items(): d = np.eye(2, dtype=int)[x]; nbr[a].append((c, d)); nbr[c].append((a, -d))
seen = np.zeros(n, bool)
for s0 in range(n):
    if seen[s0]: continue
    q = [s0]; seen[s0] = True
    while q:
        a = q.pop()
        for c, d in nbr[a]:
            if not seen[c]: seen[c] = True; gi[c] = gi[a] + d; q.append(c)
            else: assert (gi[c] == gi[a] + d).all()
for k in range(2): s_ = cl.piece == k; gi[s_] -= gi[s_].min(0); print("weave", gi[s_].max(0) + 1)


def classes(cons, key):
    """order by class; every class must share no point (else it is split)"""
    key = np.asarray(key); order, starts, k_ = [], [0], 0
    for c in np.unique(key):
        left = np.where(key == c)[0]
        while len(left):
            u = np.zeros(n, bool); take = []; rest = []
            for i in left:
                t = cons[i]
                if u[t].any(): rest.append(i)
                else: u[t] = True; take.append(i)
            order += take; starts.append(len(order)); left = rest
    return np.array(order), starts


a, c = cl.E[:, 0], cl.E[:, 1]; d = gi[c] - gi[a]; flip = (d[:, 0] < 0) | ((d[:, 0] == 0) & (d[:, 1] < 0)); a, c = np.where(flip, c, a), np.where(flip, a, c); d = gi[c] - gi[a]; kind = np.where(d[:, 1] == 0, 0, np.where(d[:, 0] == 0, 1, np.where(d[:, 1] > 0, 2, 3))); sew = cl.L == .0005; print("links", len(a), "of them sewn", sew.sum()); par = np.where(kind == 1, gi[a][:, 1], gi[a][:, 0]) % 2; key = np.where(sew, 99, kind * 2 + par); E = np.stack([a, c], 1); oe, se = classes(E, key)
S_ = cl.SP; a, c = S_[:, 0], S_[:, 1]; d = gi[c] - gi[a]; tie = np.zeros(len(S_), bool); tie[cl.tie] = True; x = np.abs(d).argmax(1); ln_ = np.abs(d).max(1); lo = np.minimum(gi[a][np.arange(len(a)), x], gi[c][np.arange(len(a)), x]); key = np.where(tie, 100 + (ln_ > 20) * 10 + (lo // 6) % 2, (ln_ > 10) * 4 + x * 2 + (lo // np.maximum(ln_, 1)) % 2); SL = cl.SL.copy(); SL[cl.tie] = cl.tie1; os_, ss = classes(S_, key)
t = cl.T; d = gi[t[:, 2]] - gi[t[:, 0]]; x = np.abs(d).argmax(1); key = x * 3 + gi[t[:, 0]][np.arange(len(t)), x] % 3; ot, st = classes(t, key)
pr = np.array(pr); op, sp = classes(pr, np.zeros(len(pr), int)); pa = 1. / 25. / dt ** 2
print("groups: links", len(se) - 1, "spans", len(ss) - 1, "bends", len(st) - 1, "stitches", len(sp) - 1)
lk = lambda P, L, A: np.concatenate([np.asarray(P, np.uint32).view(np.float32).reshape(-1, 2), np.stack([L, A], 1).astype(np.float32)], 1); links = np.concatenate([lk(E[oe], cl.L[oe], cl.A[oe]), lk(S_[os_], SL[os_], 0 * SL[os_]), lk(pr[op], np.array(ln)[op], np.full(len(op), pa))]); put("links", links, np.float32); man["links"] = se; man["spans"] = [q + se[-1] for q in ss]; man["stitches"] = [q + se[-1] + ss[-1] for q in sp]
put("bends", np.concatenate([np.asarray(t[ot], np.uint32).view(np.float32).reshape(-1, 3), cl.TA[ot][:, None].astype(np.float32)], 1), np.float32); man["bends"] = st
csr = [cl.vf_st, cl.vf, cl.nb_st, cl.nb]; off = np.r_[0, np.cumsum([len(q) for q in csr])]; put("weave", np.concatenate(csr), np.uint32); man["weave"] = off[:4].tolist(); put("quads", cl.F, np.uint32)
wrap, tail, width = (pieces[1]["meta"][k] for k in ("wrap", "tail", "width")); along = np.where(cl.piece == 1, cl.rest[:, 0] - wrap, -9.); put("rest", np.concatenate([cl.rest[:, :2], cl.piece[:, None], cl.w[:, None]], 1), np.float32); man.update(points=int(n), robe=int(len(pieces[0]["P0"])), wrap=float(wrap), tail=float(tail), width=float(width), neck=None)

# drawn points: two sewn edges meet half way
for k, (nm, q, o) in enumerate((("daraa", ds, 0), ("hawli", hs, len(pieces[0]["P0"])))):
    pair = np.stack([np.arange(len(q["rest"]))] * 2, 1); rm_ = np.arange(len(q["rest"]))
    for a, c in q["sew"].reshape(-1, 2): pair[a] = a, c; rm_[c] = a
    use = np.unique(rm_[q["F"]]); mp = pair[use] + o; man.setdefault("drawn", []).append(mp) if False else None; globals()["mp%d" % k] = mp
mp = np.concatenate([mp0, mp1]); rs = np.concatenate([ds["rest"], hs["rest"]]); col = np.zeros(len(mp)); r0 = ds["rest"][mp0[:, 0]]; col[:len(mp0)] = (abs(r0[:, 0]) < .20) & (r0[:, 1] > -.16) & (r0[:, 1] < .13); put("drawn", np.concatenate([mp, col[:, None], 0 * col[:, None]], 1), np.uint32); man["drawn"] = len(mp); print("drawn points", len(mp0), len(mp1), "collar", int(col.sum()))
qw = hs["F"]; qw = qw[(hs["rest"][:, 0] < wrap + .10)[qw].all(1)] + len(pieces[0]["P0"]); put("wound", qw, np.uint32); man["wound"] = len(qw)

# ---------------------------------------------------------------- skin
def top6(w): o = np.argsort(-w, 1)[:, :6]; v = np.take_along_axis(w, o, 1); return o, v / v.sum(1, keepdims=True)
def normals(P, T): f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); N = np.zeros_like(P); [np.add.at(N, T[:, i], f) for i in range(3)]; return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-15)
ss_ = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); bm = np.load(C + "body_mesh.npz"); rest, BF = bm["rest"], bm["F"]; tr = cKDTree(b["P"]); dd, bi = tr.query(rest); assert dd.max() < 1e-9; wb = W[bi]; g = lambda *k: wb[:, [i for i, q in enumerate(names) if q.startswith(k)]].sum(1); tk = np.clip(g("spine", "clavicle", "shoulder", "pelvis", "root", "breast") + g("upperarm") + g("upperleg"), 0, 1); tk = tk * np.maximum(ss_(.075, .100, abs(rest[:, 0])), ss_(.90, .84, rest[:, 2])) * ss_(1.09, 1.07, rest[:, 2])
t_ = np.concatenate([BF[:, [0, 1, 2]], BF[:, [0, 2, 3]]]); t_ = t_[(t_ >= 0).all(1)]; Nb = normals(rest, t_)
hd = [i for i, q in enumerate(names) if q == "x"]; sgr = b["F"][b["grp"] == "helper-tights"]; zc = np.array([b["P"][f[f >= 0], 2].mean() for f in sgr]); xc = np.array([abs(b["P"][f[f >= 0], 0]).mean() for f in sgr]); su = np.unique(sgr[(zc > .175) & (zc < .70) & (xc < .24)]); su = su[su >= 0]; assert len(su) == len(srest); ws = W[su]; Ns = normals(srest, st_)
P_ = np.concatenate([rest, srest, Pr[used], srest]); N_ = np.concatenate([Nb, Ns, normals(Pr, np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]))[used], Ns]); W_ = np.concatenate([wb, ws, W[vid[used]], ws]); off_ = np.concatenate([-.0075 * tk, 0 * srest[:, 0], 0. * used, 0 * srest[:, 0] + .0035]); o, w = top6(W_); print("skinned points: body", len(rest), "trousers", len(srest), "shape for the clothes", nb_)
rec = np.zeros((len(P_), 16), np.float32); rec[:, :3] = P_; rec[:, 3] = off_; rec[:, 4:7] = N_; rec[:, 8:11] = w[:, :3]; rec[:, 11] = (o[:, 0] + o[:, 1] * 128 + o[:, 2] * 16384).astype(np.float32); rec[:, 12:15] = w[:, 3:]; rec[:, 15] = (o[:, 3] + o[:, 4] * 128 + o[:, 5] * 16384).astype(np.float32); put("skin", rec, np.float32); man.update(body=len(rest), serwal=len(srest), shape=int(nb_), bare=int(len(used)))
bd = X.Body(np.zeros((1, nb_, 3)), BT); csr = [bd.vt_st, bd.vt, bd.vv_st, bd.vv]; off = np.r_[0, np.cumsum([len(q) for q in csr])]; put("shape", np.concatenate(csr), np.uint32); man["shape_at"] = off[:4].tolist(); put("shape_tris", np.c_[BT, 0 * BT[:, :1]], np.uint32)

# ---------------------------------------------------------------- his bones
man["bones"] = names; man["par"] = b["par"].tolist(); put("bone_rest", np.concatenate([b["head"], b["tail"]], 1), np.float32)
# the performance he starts from, for comparing: cloth, its speed, bones
for f in (304, 440, 612):
    A = at(f); put("start_%d" % f, np.concatenate([A, (A - at(f - 1)) * 24], 1), np.float32)
i0 = 304 - int(fr[0]); put("bones_film", np.concatenate([z["D"][i0:].reshape(len(fr) - i0, len(names), 9), z["X"][i0:]], -1), np.float32); man["film"] = [304, int(fr[-1])]
rng = np.random.default_rng(3); modes = []                                    # the wind's own numbers, as in garment_sim.py
for lam, a in ((2.8, .36), (2.0, .34), (1.4, .32), (1.0, .28), (.8, .24), (.62, .18), (.5, .12), (.42, .08)): k = rng.normal(size=3); k /= np.linalg.norm(k); d = np.cross(k, rng.normal(size=3)); d /= np.linalg.norm(d); modes.append([*(k * 2 * np.pi / lam), rng.uniform(0, 6.28), *(d * a), 0.])
man["modes"] = np.array(modes).round(7).tolist(); json.dump(man, open(O + "live.json", "w"), default=lambda q: q.tolist() if hasattr(q, "tolist") else int(q)); print({k: v for k, v in man.items() if k not in ("bones", "par", "modes")})
