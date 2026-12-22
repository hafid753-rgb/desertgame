"""The film's performance, packed for the engine: what never changes (how points hang together) and what does (where they are, 24 times a second).
take.py [first last]   ->  proj/game/film/data/boy/
One list of points P holds everything that is drawn or traced: robe, scarf, trousers, body, head, head_low (a coarse head with its hair, only traced)."""
import sys, os, json, numpy as np, cv2
S = __import__("os").environ["FILM_WORK"] + ""; C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/boy/"; sys.path.insert(0, S + "/gm/tools"); sys.path.insert(0, S + "/tz/src")
import subdiv, pc2, kidgeo, hair_sim, cams, scipy.sparse as sp
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter1d
os.makedirs(O, exist_ok=True); a_ = [int(q) for q in sys.argv[1:] if q.isdigit()]; F0, F1 = (a_ + [304, 612])[:2] if len(a_) >= 2 else (304, 612)
G = lambda v: np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1).astype(np.float32); put = lambda n, a, t: np.asarray(a).astype(t).tofile(O + n + ".buf")
LEVEL = dict(daraa=1, hawli=2, serwal=1, body=1); COL = dict(daraa=(.050, .112, .230), hawli=(.53, .455, .33), serwal=(.03, .036, .062), body=(.27, .125, .07), head=(.25, .12, .07), hair=(.012, .009, .008)); PART = ["daraa", "hawli", "serwal", "body", "head", "low"]
z = np.load(C + "anim.npz"); k0 = int(z["fr"][0]); man = {"first": F0, "last": F1, "parts": {}, "colour": [COL[n] for n in ("daraa", "hawli", "serwal", "body", "hair")]}

# ---------------------------------------------------------------- cloth and body: a matrix from the simulated points to the drawn ones
rows, lift, ring_s, ring_p, coarse, keys, boxes, surf, trace_tri, trace_part, pts, nbs = [], [], [0], [], 0, [], [], [], [], [], [], []; nf = 0; nc = 0; ncs = {}
for n in ("daraa", "hawli", "serwal", "body"):
    q = np.load(C + n + "_mesh.npz"); F = q["F"].astype(np.int64); V, s = pc2.read(C + n + ".pc2"); V = np.asarray(V[F0 - int(s):F1 + 1 - int(s)], np.float32); c = V.shape[1]; M, F2 = subdiv.refine(F, c, LEVEL[n]); m = M.shape[0]
    if n in ("daraa", "hawli"): uv = np.zeros((c, 2)); uv[F.ravel()] = q["uv"].reshape(-1, 2)
    elif n == "serwal": uv = q["rest"][:, [0, 2]].astype(float)
    else: uv = np.zeros((c, 2)); uv[:, 0] = q["fing"]
    U = M @ uv; h = np.zeros(m)
    if n == "hawli": im = cv2.imread(C + "hawli_h.png", cv2.IMREAD_UNCHANGED).astype(float); im /= 65535 if im.max() > 255 else 255; h = (subdiv.bilinear(im if im.ndim == 2 else im.mean(2), U[:, 0] / 2.0, U[:, 1] / .28) - .42) * .0062
    rows.append(sp.hstack([sp.csr_matrix((m, nc)), M]) if nc else M); lift.append(h); st, pr = subdiv.rings(F2, m); ring_s += (st[1:].astype(np.int64) + ring_s[-1]).tolist() if False else (st[1:].astype(np.int64) + (len(np.concatenate(ring_p)) if ring_p else 0)).tolist(); ring_p.append(pr.astype(np.int64) + nf)
    T2 = np.concatenate([F2[:, [0, 1, 2]], F2[:, [0, 2, 3]]]); surf.append((n, T2, U, nf)); tq = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); trace_tri.append(tq + nf); trace_part.append(np.full(len(tq), PART.index(n)))
    lo, hi = V.min(1), V.max(1); sz = np.maximum(hi - lo, 1e-6); k = np.rint((V - lo[:, None]) / sz[:, None] * 65535).astype(np.uint16); keys.append(np.concatenate([k, np.full(k.shape[:2] + (1,), PART.index(n), np.uint16)], -1)); boxes.append(np.stack([lo, sz], 1)); man["parts"][n] = dict(coarse=[nc, c], fine=[nf, m]); print(n, "simulated", c, "drawn", m, "quantised to %.4f mm" % (sz.max() / 65535 * 500), flush=True)
    E = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 3]], F[:, [3, 0]], F[:, [0, 2]], F[:, [1, 3]]]); E = np.concatenate([E, E[:, ::-1]]); E = np.unique(E, axis=0); nbs.append((n, E, c)); nf += m; nc += c
nplay = nf

# ---------------------------------------------------------------- the head: stiff, only the neck bends with the spine
kid = kidgeo.Kid(C + "kid.npz"); S_, T_, hb = hair_sim.anchor(); A = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]]); bz = np.load(C + "body.npz"); nm = [str(q) for q in bz["bones"]]; nb = [nm.index(n) for n in ("spine01", "neck01", "neck02", "neck03", "head")]; hj = bz["head"][nb]
D = gaussian_filter1d(z["headR"].astype(float), 1., axis=0); U_, _, Vt = np.linalg.svd(D); HD = U_ @ Vt; HX = gaussian_filter1d(z["headX"].astype(float), 1., axis=0)
def weights(V): h = V[:, 1] - (-6.9 - .20 * (V[:, 2] - 6.)); u = np.clip(1 + h / 9.0, 0, 1) * 4; w = np.zeros((len(V), 5)); lo = np.minimum(np.floor(u).astype(int), 3); f = u - lo; f = f * f * (3 - 2 * f); w[np.arange(len(V)), lo] = 1 - f; w[np.arange(len(V)), lo + 1] = f; return w
rest = lambda V: V @ A.T * S_ + T_
bh = kid.mat == kid.mats.index("M_BackHead"); sel = ((kid.mat == kid.mats.index("M_Face")) | bh) & (kid.F.max(1) < 11248); FH = kid.F[sel].astype(np.int64); uvh = kid.VT[np.maximum(kid.FT[sel], 0)] - np.where(bh[sel], 1., 0.)[:, None, None] * [1, 0]; used = np.unique(FH[FH >= 0]); rm = np.full(len(kid.N), -1); rm[used] = np.arange(len(used)); FH = np.where(FH >= 0, rm[FH], -1); VH = kid.N[used].astype(float); NH = subdiv.normals(rest(VH), FH)
t0 = FH[:, [0, 1, 2]]; ok = FH[:, 3] >= 0; TH = np.concatenate([t0, FH[ok][:, [0, 2, 3]]]); UH = np.concatenate([uvh[:, [0, 1, 2]], uvh[ok][:, [0, 2, 3]]]); MH = np.concatenate([bh[sel], bh[sel][ok]]).astype(int); surf.append(("head", TH, (UH, MH), nf)); man["parts"]["head"] = dict(fine=[nf, len(VH)]); skin_v, skin_n = [rest(VH)], [NH]; skin_w = [weights(VH)]; nhead = nf; nf += len(VH)
# a coarse head for the rays; where hair grows it stands out as far as the hair does
import bpy
bpy.ops.wm.read_factory_settings(use_empty=True); me = bpy.data.meshes.new("h"); me.from_pydata(VH.tolist(), [], [[int(i) for i in f if i >= 0] for f in FH]); o = bpy.data.objects.new("h", me); bpy.context.scene.collection.objects.link(o); mo = o.modifiers.new("d", "DECIMATE"); mo.ratio = .10; mo.use_collapse_triangulate = True; ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); VL = np.empty(len(ev.vertices) * 3, np.float32); ev.vertices.foreach_get("co", VL); VL = VL.reshape(-1, 3).astype(float); TL = np.array([list(p.vertices) for p in ev.polygons], np.int64)
import curls, head_guides
hz = np.load(S + "/gm/data/f0440.npz"); Rk, Xk = HD[440 - k0], HX[440 - k0]; hp = ((hz["hair|P"][:, ::4].reshape(-1, 3).astype(float) - Xk) @ Rk + hb - T_) / S_ @ A; NL = subdiv.normals(VL, np.c_[TL, np.full(len(TL), -1)]); tr = cKDTree(VL); dd, ii = tr.query(hp); out = ((hp - VL[ii]) * NL[ii]).sum(1); grow = np.array([np.percentile(out[ii == i], 60) if (ii == i).sum() > 30 else 0. for i in range(len(VL))]); grow = np.clip(grow, 0, 2.2); VL2 = VL + NL * grow[:, None]; NLw = subdiv.normals(rest(VL2), np.c_[TL, np.full(len(TL), -1)]); print("coarse head", len(VL), "points", len(TL), "triangles, hair on", (grow > 0).sum(), "of them, up to %.1f cm" % grow.max())
man["parts"]["low"] = dict(fine=[nf, len(VL)]); skin_v.append(rest(VL2)); skin_n.append(NLw); skin_w.append(weights(VL)); trace_tri.append(TL + nf); trace_part.append(np.where((grow[TL] > 0).sum(1) >= 2, 4, 3) | 256); trace_tri.append(TH + nhead); trace_part.append(np.full(len(TH), 3 | 512));      # 256: only for what looks round; 512: the head as it is, only for shadows
nlow = nf; nf += len(VL); E = np.concatenate([TL[:, [0, 1]], TL[:, [1, 2]], TL[:, [2, 0]]]); E = np.unique(np.concatenate([E, E[:, ::-1]]), axis=0); nbs.append(("low", E, len(VL)))
Q = np.concatenate(skin_v), np.concatenate(skin_n), np.concatenate(skin_w); put("skin", np.concatenate([Q[0], Q[2][:, :1], Q[1], Q[2][:, 1:2], Q[2][:, 2:5], np.zeros((len(Q[0]), 1))], 1), np.float32)            # rest, w0 | normal, w1 | w2 w3 w4 -
kk = np.arange(F0, F1 + 1) - k0; B = np.zeros((len(kk), 5, 3, 4)); Dn, Xn = z["D"][kk][:, nb].astype(float), z["X"][kk][:, nb].astype(float); B[:, :, :, :3] = Dn; B[:, :, :, 3] = Xn - np.einsum("fbij,bj->fbi", Dn, hj); B[:, 4, :, :3] = HD[kk]; B[:, 4, :, 3] = HX[kk] - np.einsum("fij,j->fi", HD[kk], hb); put("bones", B, np.float32)

# ---------------------------------------------------------------- points that gather light (both faces of a cloth), their neighbours, and how the drawn points read them
lo_id = {}; pv, ps = [], []; where = {}
for n, E, c in nbs:
    f0 = man["parts"][n]["fine"][0]
    for side in ((0, 1) if n in ("daraa", "hawli") else (0,)): where[(n, side)] = sum(len(q) for q in pv); pv.append(np.arange(c) + f0); ps.append(np.full(c, side))
pv, ps = np.concatenate(pv), np.concatenate(ps); np_ = len(pv); nl = [[] for _ in range(np_)]
for n, E, c in nbs:
    for side in ((0, 1) if n in ("daraa", "hawli") else (0,)):
        w = where[(n, side)]
        for a, b in E: nl[a + w].append(b + w)
nbm = np.full((np_, 8), 0xffffffff, np.uint32)
for i, q in enumerate(nl): nbm[i, :min(8, len(q))] = q[:8]
put("points", np.stack([pv, ps], 1), np.uint32); put("near", nbm, np.uint32); back = {n: where[(n, 1)] - where[(n, 0)] for n in ("daraa", "hawli")}; man["back"] = back; first = {n: where[(n, 0)] for n in ("daraa", "hawli", "serwal", "body", "low")}; man["point_of"] = first
Mp = sp.vstack([sp.hstack([r, sp.csr_matrix((r.shape[0], nc - r.shape[1]))]) for r in rows]).tocsr(); put("csr_start", Mp.indptr, np.uint32); put("csr_i", Mp.indices, np.uint32); put("csr_w", Mp.data, np.float32)
# head points read the three nearest coarse ones
d3, i3 = cKDTree(rest(VL)).query(rest(VH), k=3); w3 = 1 / np.maximum(d3, 1e-5) ** 2; w3 /= w3.sum(1, keepdims=True); put("head_i", i3 + first["low"], np.uint32); put("head_w", w3, np.float32); man["hair_near"] = True
put("ring_start", ring_s, np.uint32); put("ring", np.concatenate(ring_p), np.uint32); put("lift", np.concatenate(lift), np.float32); K_ = np.concatenate(keys, 1); K_.tofile(O + "keys.buf"); put("boxes", np.stack(boxes, 1), np.float32)

# ---------------------------------------------------------------- triangles for the rays, in the order of a balanced tree that stays tight in every pose
def pose(f):
    k = f - F0; P = np.zeros((nf, 3)); x = np.concatenate([keys[j][k][:, :3] / 65535. * boxes[j][k][1] + boxes[j][k][0] for j in range(4)]); P[:nplay] = Mp @ x; bm = B[k]; P[nplay:] = np.einsum("nb,bij,nj->ni", Q[2], bm[:, :, :3], Q[0]) + Q[2] @ bm[:, :, 3]; return P
TT, TP = np.concatenate(trace_tri), np.concatenate(trace_part); cen = np.concatenate([pose(f)[TT].mean(1) for f in range(F0 + 2, F1, 38)], 1); DEPTH = 14; order = np.arange(len(TT)); stack = [(0, len(TT), 0, 0)]
NT = len(TT); cut = lambda i, L: (i * NT) >> L
def split(L, i):
    a, b = cut(i, L), cut(i + 1, L)
    if L == DEPTH or b - a < 2: return
    o = order[a:b]; c = cen[o]; ax = int(np.argmax(c.max(0) - c.min(0))); m = cut(2 * i + 1, L + 1) - a
    if 0 < m < b - a: order[a:b] = o[np.argpartition(c[:, ax], m)]
    split(L + 1, 2 * i); split(L + 1, 2 * i + 1)
split(0, 0); TT, TP = TT[order], TP[order]; f2p = np.full(nf, 0xffffffff, np.uint32); fr = ps == 0; f2p[pv[fr]] = np.where(fr)[0]; put("tris", np.concatenate([TT, TP[:, None]], 1), np.uint32); put("point_of", f2p, np.uint32); man.update(tris=NT, depth=DEPTH, points=np_, fine=nf, play=nplay, coarse=nc, key_stride=nc)

# ---------------------------------------------------------------- what is drawn: triangles, pattern, number of the point
import struct
def mesh(name, T, uv, vid): h = open(O + name + ".mesh", "wb"); h.write(struct.pack("<4sII", b"BMSH", len(vid), T.size)); np.asarray(uv, np.float32).tofile(h); np.asarray(vid, np.float32).tofile(h); T[:, ::-1].astype(np.int32).tofile(h); h.close()
for n, T, u, o0 in surf:
    if n != "head": mesh(n, T, u, np.arange(len(u)) + o0); continue
    UH, MH = u
    for m, nn in ((0, "skin_face"), (1, "skin_head")): t = T[MH == m]; uu = UH[MH == m]; key = np.concatenate([t.reshape(-1, 1), np.round(uu.reshape(-1, 2) * 1e6).astype(np.int64)], 1); _, fi, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); mesh(nn, inv.reshape(-1, 3), uu.reshape(-1, 2)[fi], t.ravel()[fi] + o0)
sw = [dict(p=z["swP"][k].tolist(), R=z["swR"][k].tolist()) for k in kk]; put("sword", np.concatenate([z["swR"][kk].reshape(-1, 9), z["swP"][kk]], 1), np.float32); put("head", np.concatenate([HD[kk].reshape(-1, 9), HX[kk]], 1), np.float32); man["head_rest"] = dict(S=S_, T=T_.tolist(), hb=hb.tolist())
old = json.load(open(O + "boy.json")) if os.path.exists(O + "boy.json") else {}; man = {**{k: v for k, v in old.items() if k not in man}, **man}; json.dump(man, open(O + "boy.json", "w")); print({k: v for k, v in man.items() if k not in ("colour",)}); print("files MB:", {f: round(os.path.getsize(O + f) / 1e6, 1) for f in sorted(os.listdir(O))})
np.save(S + "/gm/data/pose440.npy", pose(440))
