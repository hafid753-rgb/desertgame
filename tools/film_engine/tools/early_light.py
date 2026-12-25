"""The light on his clothes, hands and feet for every frame of the first shot, worked out once with rays, as few numbers: early_light.py [trace] [fit]   (rtenv, after early.py)
Every point that gathers light (tools/take.py: both faces of the cloth) gets, frame by frame, the soft light round it (three colours) and how much it sees of three lamps:
0 the ones behind him on his right, 1 behind him on his left, 2 the big one in front. Cloth and skin get different shares of the lamps, as in the film (light.py, set_face).
-> data/early.npz (raw), then proj/game/film/data/early/light.buf, open.buf, frames.buf, early.json"""
import sys, os, json, time, struct, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_lit import *
import pc2, scipy.sparse as sp
G = S + "/gm/proj/game/film/data/"; B_, E_ = G + "boy/", G + "early/"; man = json.load(open(B_ + "boy.json")); early = json.load(open(E_ + "early.json")); rows = {r["f"]: r for r in json.load(open(D + "frames.json"))}; buf = lambda n, t, d=B_: np.fromfile(d + n + ".buf", t); N = 305; t0 = time.time()
SKY = np.load(S + "/gm/data/sky_world.npy")[::4, ::4].astype(np.float64); MOONC = np.array([.42, .64, 1.]); ALB = np.array([(.050, .112, .230), (.53, .455, .33), (.03, .036, .062), (.27, .125, .07), (.012, .009, .008)]); lum = lambda c: float(np.dot(c, (.3, .5, .2)))


def lamps_of(f):                                                # -> for cloth, for the rest of him: [(slot or None, direction, colour, half its width)]; and the lamps on the sand
    r = rows[f]; t = f / 24.; far = float(ss(10.4, 11.6, t)); K, R, k_, r_, sand = [], [], [], [], []
    for l in r["lamps"]:
        if l["kind"] == "acc": continue
        d = dirn(l["az"], l["alt"]); e = l["e"] * SHARE[l["st"]]; c = np.array(l["c"]); h = l["an"] / 2; side = 0 if l["az"] > 0 else 1
        if l["kind"] == "key": k_.append((e, 2, d, c, h)); K.append((e * (.17 + .05 * far), 2, d, c, h)); a = max(abs(l["az"]), 64.); a = np.copysign(a, l["az"]) if far < .01 else a + (103 - a) * far; sand.append((dirn(a, 13 + 3 * far), c * e * (.60 + 1.1 * far), .03 - .015 * far))
        if l["kind"] == "fill": k_.append((e, None, d, c, h)); K.append((e * .40, None, d, c, h))
        if l["kind"] == "rim":
            r_.append((e, side, d, c, h)); R.append((e * (.8 if l["st"] == "dark" else .34), side, d, c, h))
            if l["st"] != "dark": sand.append((d, c * e * .06, h))
    if far > 0: r_.append((1.6 * far, 0, dirn(118, 26), MOONC, .03)); R.append((1.1 * far, 0, dirn(118, 26), MOONC, .03)); K.append((.52 * far, 2, dirn(76, 27), np.array([.56, .74, 1.]), .05)); k_.append((.50 * far, 2, dirn(66, 24), np.array([.62, .78, 1.]), .07))
    sand.append((dirn(104, 16), MOONC * (.20 + .82 * far), .01)); best = lambda L, n: sorted([q for q in L if q[0] > 2e-3], key=lambda q: -q[0])[:n]; keys = lambda L: ([q for q in best([q for q in L if q[1] == 2], 4)] + best([q for q in L if q[1] is None], 4)); pack = lambda L: [(s, d, c * e, h) for e, s, d, c, h in L]
    return pack(best(K, 4) + best(R, 5)), pack(keys(k_) + best(r_, 6)), sand


def slots(L):                                                    # three lamps out of all that burn: where each stands, what it gives to something that faces it, how wide it is
    o = np.zeros((3, 7))
    for s in range(3):
        q = [(d, c, h) for i, d, c, h in L if i == s]
        if not q: o[s, 2] = 1; continue
        w = np.array([lum(c) for _, c, _ in q]); d = unit(sum(a * b[0] for a, b in zip(w, q))); o[s, :3] = d; o[s, 3:6] = sum(c * (1 + np.cos(h)) / 2 * float(e @ d) for e, c, h in q); o[s, 6] = np.sqrt(sum(a * (b[2] ** 2 + np.arccos(np.clip(b[0] @ d, -1, 1)) ** 2) for a, b in zip(w, q)) / w.sum())
    return o


def axes(d): x = unit(np.cross(d, [0, 0, 1.]) if abs(d[2]) < .9 else np.cross(d, [1., 0, 0])); return x, np.cross(d, x)
def grid():                                                      # the sand round him
    b = open(B_ + "ground.tex", "rb").read(); w, h, c = struct.unpack("<3I", b[:12]); a = np.frombuffer(b[12:], np.float16).reshape(h, w, c)[..., 0].astype(np.float32); x, y = -9.8 + (np.arange(w) + .5) * 19.6 / w, -4.9 + (np.arange(h) + .5) * 14.7 / h; i, j = np.where(abs(x) < 3.2)[0], np.where(abs(y) < 3.2)[0]; X, Y = np.meshgrid(x[i], y[j]); P = np.stack([X, Y, a[np.ix_(j, i)]], -1).reshape(-1, 3); n = len(i); k = np.arange(len(j) * n).reshape(len(j), n); q = np.stack([k[:-1, :-1], k[:-1, 1:], k[1:, 1:], k[1:, :-1]], -1).reshape(-1, 4); T = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); nn = unit(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])); nn *= np.sign(nn[:, 2:]); return P[T].astype(np.float32), nn


class Him:                                                       # where every point is, frame by frame
    def __init__(s):
        M = sp.csr_matrix((buf("csr_w", np.float32), buf("csr_i", np.uint32).astype(np.int64), buf("csr_start", np.uint32).astype(np.int64)), (man["play"], man["coarse"])); s.at = np.full(man["fine"], -1); u, n = [], 0; s.part = []
        for k, a in enumerate(("daraa", "hawli", "serwal", "body")): f0, c = man["parts"][a]["fine"][0], man["parts"][a]["coarse"][1]; u.append(np.arange(f0, f0 + c)); s.at[u[-1]] = np.arange(n, n + c); n += c; s.part += [k] * c
        s.M = M[np.concatenate(u)]; s.n = n; low, nl = man["parts"]["low"]["fine"]; s.at[low:low + nl] = np.arange(n, n + nl); s.nl = nl; s.part = np.array(s.part + [4] * nl); q = buf("skin", np.float32).reshape(-1, 12)[-nl:]; s.rest, s.w = q[:, :3], np.concatenate([q[:, 3:4], q[:, 7:8], q[:, 8:11]], 1); s.bones = buf("bones", np.float32, E_).reshape(-1, 5, 3, 4)
        t = buf("tris", np.uint32).reshape(-1, 4); t = t[(t[:, 3] >> 8) != 2]; s.F = s.at[t[:, :3].astype(np.int64)]; s.kind = (t[:, 3] & 255).astype(int); assert s.F.min() >= 0; s.V = []
        for a in ("daraa", "hawli", "serwal", "body"): V, f0 = pc2.read(C + a + ".pc2"); s.V.append(np.asarray(V[-int(f0):N - int(f0)], np.float32))
        h = np.load(C + "hawli_mesh.npz"); u = np.zeros(len(h["V0"])); u[h["F"].ravel()] = h["uv"].reshape(-1, 2)[:, 0]; tail = np.zeros(n + nl, bool); o = man["parts"]["daraa"]["coarse"][1]; tail[o:o + len(u)] = u > early["tail"]; s.tail = tail; s.short = ~tail[s.F].any(1); p = buf("points", np.uint32).reshape(-1, 2).astype(np.int64); s.pt, s.side = s.at[p[:, 0]], np.where(p[:, 1] == 1, -1., 1.); s.np = len(p); s.first = np.full(n + nl, 0); s.first[s.pt[s.side > 0]] = np.where(s.side > 0)[0]; s.back = np.array([man["back"]["daraa"], man["back"]["hawli"], 0, 0, 0]); sw = buf("sword", np.float32, E_).reshape(-1, 12)[0]; s.sword = s.blade(sw[:9].reshape(3, 3), sw[9:])
    def blade(s, R, p):
        o = []
        for lo, hi in (((-.0245, -.0022, .054), (.0245, .0022, .90)), ((-.044, -.008, .040), (.044, .008, .063)), ((-.0138, -.0112, -.09), (.0138, .0112, .042))):
            c = np.array([[(lo, hi)[i][0], (lo, hi)[j][1], (lo, hi)[k][2]] for i in (0, 1) for j in (0, 1) for k in (0, 1)]) @ R.T + p; f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]; o += [c[[a, b, d]] for a, b, d, e in f] + [c[[a, d, e]] for a, b, d, e in f]
        return np.array(o, np.float32)
    def pose(s, f): x = np.concatenate([v[f] for v in s.V]).astype(np.float64); b = s.bones[f].astype(float); return np.concatenate([s.M @ x, np.einsum("nb,bij,nj->ni", s.w, b[:, :, :3], s.rest) + s.w @ b[:, :, 3]])


def trace():
    H = Him(); land, land_n = grid(); EV, SE, SL, SEEN = np.zeros((N, H.np, 3), np.float16), np.zeros((N, H.np, 3), np.uint8), np.zeros((N, 2, 3, 7), np.float32), np.zeros((N, H.np), bool); cloth = H.part[H.pt] < 3; rg = np.random.default_rng(3); prev = np.zeros((H.np, 3)); sky_up = None; print("points", H.np, "triangles", len(H.F), "sand", len(land), "%.0f s" % (time.time() - t0), flush=True); nr = 0
    for f in range(N) if len(sys.argv) < 3 else [int(q) for q in sys.argv[2:]]:
        P = H.pose(f); F, kind = (H.F, H.kind) if f >= 216 else (H.F[H.short], H.kind[H.short]); X = P[F]; fn = np.cross(X[:, 1] - X[:, 0], X[:, 2] - X[:, 0]); vn = np.stack([np.bincount(F.ravel(), np.repeat(fn[:, i], 3), len(P)) for i in range(3)], 1); vn = unit(vn); fn = unit(fn); sc = rtcs.EmbreeScene(); TriangleMesh(sc, np.concatenate([X.astype(np.float32), H.sword, land])); nb, ns = len(F), len(H.sword); p, n = P[H.pt], vn[H.pt] * H.side[:, None]
        c = rows[f]["cam"]; v = (p - np.array(c["c"])) @ np.array(c["R"]).reshape(3, 3); z = np.maximum(-v[:, 2], 1e-3); fo = c["lens"] / 36.; seen = (v[:, 2] < -.02) & (abs(v[:, 0]) / z * fo < .62) & (abs(v[:, 1]) / z * fo < .33); seen &= ~(H.tail[H.pt] & (f < 216)); SEEN[f] = seen
        LK, LR, sand = lamps_of(f); direct, even = np.zeros((H.np, 3)), np.zeros((H.np, 3))
        for g, L in ((cloth, LK), (~cloth, LR)):
            sl = slots(L); SL[f, 0 if L is LK else 1] = sl; got, tot, true = np.zeros((3, H.np)), np.zeros((3, H.np)), np.zeros((3, H.np, 3)); idx = np.where(g)[0]
            for s, d, col, h in L:
                x, y = axes(d); full = 8 if h > .5 else 5
                for w_, m in ((idx[seen[idx]], full), (idx[~seen[idx]], 2)):
                    if len(w_) == 0: continue
                    u, a = rg.random(len(w_)), rg.random(len(w_)) * 2 * np.pi; V = np.zeros(len(w_))
                    for j in range(m):
                        ct = 1 - ((j + u) / m) * (1 - np.cos(h)); st = np.sqrt(1 - ct * ct); b = a + j * 2.399963; w = d * ct[:, None] + x * (st * np.cos(b))[:, None] + y * (st * np.sin(b))[:, None]; cs = (w * n[w_]).sum(1); o = np.where(cs > 0)[0]; vis = np.zeros(len(w_)); vis[o] = sc.run((p[w_[o]] + n[w_[o]] * .0012 + w[o] * .002).astype(np.float32), w[o].astype(np.float32), query="OCCLUDED") < 0; nr += len(o); V += vis * np.maximum(cs, 0) / m
                        if s is not None: k = np.where(cs > 0, cs + .1, 0) * lum(col) / m; got[s, w_] += vis * k; tot[s, w_] += k
                    if s is None: even[w_] += col * V[:, None]
                    else: true[s, w_] += col * V[:, None]
            for s in range(3):
                see = np.where(tot[s, idx] > 1e-6, got[s, idx] / np.maximum(tot[s, idx], 1e-6), 0); q = sl[s, 3:6] * (see * np.maximum(n[idx] @ sl[s, :3], 0))[:, None]; even[idx] += true[s, idx] - q; direct[idx] += true[s, idx]; SE[f, idx, s] = np.rint(np.where(tot[s, idx] > 1e-6, 1 + see * 254, 0))                 # 0: faces away, nothing known
            direct[idx] += 0
        # all round: sky, the sand with what stands on it, his own clothes
        E_s = [(d, c_ * np.maximum(d[2], 0)) for d, c_, h in sand]; env_up = SKY[: SKY.shape[0] // 2].reshape(-1, 3).mean(0) * .22 * np.pi; rad = prev + direct / np.pi; big = max(range(len(sand)), key=lambda i: sand[i][1].sum() * max(sand[i][0][2], 0)); rest_ = sum((c_ * max(d[2], 0) for i, (d, c_, h) in enumerate(sand) if i != big), np.zeros(3))
        soft = np.zeros((H.np, 3)); 
        for w_, m in ((np.where(seen)[0], 14), (np.where(~seen)[0], 3)):
            if len(w_) == 0: continue
            nn = n[w_]; a = np.where(abs(nn[:, 2:]) < .9, [[0, 0, 1.]], [[1., 0, 0]]); x = unit(np.cross(nn, a)); y = np.cross(nn, x); u, b0 = rg.random(len(w_)), rg.random(len(w_)) * 2 * np.pi
            for j in range(m):
                q = (j + u) / m; st = np.sqrt(q); b = b0 + j * 2.399963; w = x * (st * np.cos(b))[:, None] + y * (st * np.sin(b))[:, None] + nn * np.sqrt(1 - q)[:, None]; R = sc.run((p[w_] + nn * .0012).astype(np.float32), w.astype(np.float32), query="INTERSECT", output=1); nr += len(w_); h = R["primID"]; L = np.zeros((len(w_), 3)); o = h < 0
                if o.any(): L[o] = np.where(w[o, 2:3] > -.02, heaven(w[o]), 0) + np.where(w[o, 2:3] > -.02, 0, SAND * (env_up + rest_ + sand[big][1] * max(sand[big][0][2], 0)) / np.pi * .6)
                i = np.where((h >= 0) & (h < nb))[0]; t = h[i]; back = (fn[t] * w[i]).sum(1) > 0; v0 = F[t, 0]; k = kind[t]; L[i] = ALB[np.minimum(k, 4)] * rad[H.first[v0] + np.where(back & (k < 2), H.back[np.minimum(k, 4)], 0)]
                i = np.where((h >= nb) & (h < nb + ns))[0]; L[i] = .02 * sand[big][1]; i = np.where(h >= nb + ns)[0]
                if len(i): t = h[i] - nb - ns; q_ = p[w_[i]] + w[i] * R["tfar"][i][:, None] + land_n[t] * .003; d, c_, _ = sand[big]; nl = np.maximum(land_n[t] @ d, 0); lit = sc.run(q_.astype(np.float32), np.repeat(d[None], len(i), 0).astype(np.float32), query="OCCLUDED") < 0; nr += len(i); up = rg.standard_normal((len(i), 3)); up = unit(up / np.maximum(np.linalg.norm(up, axis=1, keepdims=True), 1e-9) + land_n[t] * 1.02); ao = sc.run(q_.astype(np.float32), up.astype(np.float32), query="OCCLUDED") < 0; nr += len(i); L[i] = SAND * (c_ * (nl * lit)[:, None] + (env_up + rest_) * ao[:, None]) / np.pi
                soft[w_] += L / m
        prev = soft + even / np.pi if f == 0 else .5 * prev + .5 * (soft + even / np.pi); EV[f] = soft + even / np.pi
        if f % 10 == 0: print(f, "seen", int(seen.sum()), "rays %.0f M" % (nr / 1e6), "light %.4f" % EV[f][seen].astype(float).mean(), "%.0f s" % (time.time() - t0), flush=True)
    np.savez(S + "/gm/data/early.npz", even=EV, see=SE, slots=SL, seen=SEEN); print("done %.0f s" % (time.time() - t0))


def smooth(X, near, H, w):                                      # a little of what the points beside it got (X: points x numbers, w: how much each number is worth)
    n = near.shape[1]; a, k = np.where(near < len(X)); W = sp.csr_matrix((np.ones(len(a), np.float32), (a, near[a, k])), (len(X), len(X))) + sp.identity(len(X), np.float32) * 2; W = W.astype(np.float32); c = np.asarray(W @ w); X *= w; X = np.asarray(W @ X); X /= np.maximum(c, 1e-6); c /= np.asarray(W.sum(1), np.float32); return X, c


def few(X, W, K, turns=8, floor=None):                                       # X (points x moments) as U @ C, W: how much every number matters
    n, m = X.shape; rel = np.einsum("ij,ij->i", W, X) / np.maximum(W.sum(1), 1e-6); s = (1 / np.maximum(rel, .3 * rel.mean())).astype(np.float32) if floor is None else np.ones(n, np.float32); Y = X; Y *= s[:, None]; g = np.zeros((m, m))
    for i in range(0, n, 4000): q = Y[i:i + 4000] * W[i:i + 4000]; g += q.T @ q
    w, V = np.linalg.eigh(g.astype(np.float64)); C_ = V[:, ::-1][:, :K].T.astype(np.float32).copy(); out = None
    for it in range(turns):
        U = np.zeros((n, K), np.float32)
        for i in range(0, n, 1500): j = slice(i, i + 1500); A = np.einsum("pm,km,lm->pkl", W[j], C_, C_, optimize=True); b = (W[j] * Y[j]) @ C_.T; A += np.eye(K, dtype=np.float32) * (1e-4 * np.trace(A, axis1=1, axis2=2)[:, None, None] / K + 1e-7); U[j] = np.linalg.solve(A.astype(np.float64), b[..., None].astype(np.float64))[..., 0]
        A = np.zeros((m, K * K)); b = np.zeros((m, K))
        for i in range(0, n, 3000): j = slice(i, i + 3000); u = U[j]; A += W[j].T.astype(np.float64) @ (u[:, :, None] * u[:, None, :]).reshape(len(u), -1); b += (W[j] * Y[j]).T.astype(np.float64) @ u
        A = A.reshape(m, K, K); A += np.eye(K) * (1e-5 * np.trace(A, axis1=1, axis2=2)[:, None, None] / K + 1e-7); C_ = np.linalg.solve(A, b[..., None])[..., 0].T.astype(np.float32); q, r = np.linalg.qr(C_.T); C_ = q.T.astype(np.float32); U = U @ r.T.astype(np.float32); print("  turn", it, "gap %.4f" % (sum(float((np.abs(U[i:i + 4000] @ C_ - Y[i:i + 4000]) * W[i:i + 4000]).sum()) for i in range(0, n, 16000)) / sum(float(W[i:i + 4000].sum()) for i in range(0, n, 16000))), flush=True)
    out = sum(float((np.abs(U[i:i + 4000] @ C_ - Y[i:i + 4000]) * W[i:i + 4000]).sum()) for i in range(0, n, 4000)) / float(W.sum()); Y /= s[:, None]
    return U / s[:, None], C_, out


def fit(KE=32, KV=32):
    z = np.load(S + "/gm/data/early.npz"); SL, SEEN = z["slots"], z["seen"]; n = SEEN.shape[1]; T_ = S + "/gm/data/early_%s.npz"; one = lambda k: k in sys.argv or not {"light", "open", "rows"} & set(sys.argv); near = buf("near", np.uint32).reshape(-1, 8).astype(np.int64); near[near == 0xffffffff] = 1 << 40; early_ = json.load(open(E_ + "early.json"))
    W = np.where(SEEN, 1., .02).astype(np.float32)
    if one("light"):
        X = z["even"].transpose(1, 0, 2).reshape(n, -1).astype(np.float32); w3 = np.repeat(W.T[:, :, None], 3, 2).reshape(n, -1); X, _ = smooth(X, near, None, np.ones_like(w3)); U, C_, e = few(X, w3, KE); r = np.concatenate([np.abs(U[i:i + 4000] @ C_ - X[i:i + 4000])[w3[i:i + 4000] > .5] for i in range(0, n, 4000)]); np.savez(T_ % "light", U=U, C=C_); print("soft light in", KE, "numbers a point: gap %.4f of its size, mean gap %.6f of %.6f, 99 %% %.5f" % (e, r.mean(), X[w3 > .5].mean(), np.percentile(r[::29], 99)), "%.0f s" % (time.time() - t0), flush=True); del X, w3, r
    if one("open"):
        SE = z["see"].transpose(1, 0, 2).reshape(n, -1); k_ = np.maximum((SE > 0) * np.repeat(W.T[:, :, None], 3, 2).reshape(n, -1), np.float32(1e-4)); Y = SE.astype(np.float32); Y -= 1; Y /= 254; np.maximum(Y, 0, out=Y); del SE; Y, k_ = smooth(Y, near, None, k_); on = (SL[:, 0, :, 3:6].max(-1) > 1e-4).reshape(-1); k_ = np.where(on[None], np.maximum(k_, np.float32(1e-3)), np.float32(1e-4)); V, S__, e = few(Y, k_, KV, floor=1); r = np.concatenate([np.abs(V[i:i + 4000] @ S__ - Y[i:i + 4000])[k_[i:i + 4000] > .5] for i in range(0, n, 4000)]); np.savez(T_ % "open", V=V, S=S__); print("lamps in", KV, "numbers: gap mean %.4f, 99 %% %.3f" % (r.mean(), np.percentile(r[::29], 99)), "%.0f s" % (time.time() - t0), flush=True)
    if not one("rows"): return
    q = np.load(T_ % "light"); U, C_ = q["U"], q["C"]; q = np.load(T_ % "open"); V, S__ = q["V"], q["S"]; KE, KV = U.shape[1], V.shape[1]
    a = np.abs(U).max(0); U = U / a; C_ = C_ * a[:, None]; b = np.abs(V).max(0); V = V / b; S__ = S__ * b[:, None]; C_ = C_.reshape(KE, N, 3).transpose(1, 2, 0); S__ = S__.reshape(KV, N, 3).transpose(1, 2, 0); np.rint(U * 32767).astype(np.int16).tofile(E_ + "light.buf"); np.rint(V * 127).clip(-127, 127).astype(np.int8).tofile(E_ + "open.buf"); R = []
    sky9 = json.load(open(G + "sky_sh.json")); up = np.array(sky9["up"], float) * .5; irr = np.array(sky9["irr"], float) * .5
    y9 = lambda d: np.array([.282095, .488603 * d[1], .488603 * d[2], .488603 * d[0], 1.092548 * d[0] * d[1], 1.092548 * d[1] * d[2], .315392 * (3 * d[2] ** 2 - 1), 1.092548 * d[0] * d[2], .546274 * (d[0] ** 2 - d[1] ** 2)])
    k9 = np.array([.282095] + [.488603] * 3 + [1.092548] * 2 + [.315392, 1.092548, .546274]) * np.array([1.] + [2 / 3] * 3 + [.25] * 5)
    for f in range(N):
        LK, LR, sand = lamps_of(f); r = rows[f]; far = float(ss(10.4, 11.6, f / 24.)); E = irr[0] + irr[2] + irr[6] * 2 + sum(c * max(d[2], 0) for d, c, h in sand) / np.pi; sh = []
        for L in (LK, LR):
            a = up.copy(); a[0] += SAND * E * 1.7725 * .8; a[2] -= SAND * E * 1.53499 * .8
            for s, d, c, h in L:
                if s is None: a += y9(d)[:, None] * c * np.array([1.] + [(1 + np.cos(h)) / 2] * 3 + [np.cos(h) * (1 + np.cos(h)) / 2] * 5)[:, None]
            sh.append((a * k9[:, None]).ravel())
        caps = np.zeros((6, 7)); caps[:, 2] = 1; q = [(d, c, h) for s, d, c, h in LR if h > .08]; q = sorted(q, key=lambda q: -lum(q[1]) / (1 - np.cos(q[2])))[:6]
        for i, (d, c, h) in enumerate(q): caps[i] = [*d, *c, h]
        sharp = np.zeros((2, 7)); sharp[:, 2] = 1; q = [(d, c, h) for s, d, c, h in LR if h <= .08]
        for i, (d, c, h) in enumerate(q[:2]): sharp[i] = [*d, *c, h]
        ground = np.zeros((3, 7)); ground[:, 2] = 1; q = sorted(sand[:-1], key=lambda q: -lum(q[1]) * max(q[0][2], 0)); q = [sand[-1]] + q[:2]
        for i, (d, c, h) in enumerate(q): ground[i] = [*d, *c, h]
        wide = np.zeros((3, 3)); fa = np.zeros((3, 3)); kf = (.05 + .05 * far) / (.60 + 1.1 * far); fa[0] = MOONC * (.05 + .17 * far)
        for i, (d, c, h) in enumerate(q): fa[i] = fa[i] if i == 0 else c * (kf if h < .05 else 0.)
        R.append(np.concatenate([SL[f].ravel(), *sh, caps.ravel(), sharp.ravel(), ground.ravel(), fa.ravel(), np.array(r["glow"]) * .010 * (1 + far), C_[f].ravel(), S__[f].ravel()]))
    R = np.array(R, np.float32); R.tofile(E_ + "frames.buf"); col = {}; o = 0
    for k, m in (("cloth", 21), ("rest", 21), ("sh_cloth", 27), ("sh_rest", 27), ("caps", 42), ("sharp", 14), ("sand", 21), ("far", 9), ("haze", 3), ("light", 3 * KE), ("open", 3 * KV)): col[k] = o; o += m
    assert o == R.shape[1]; early_.update(rows=N, row=o, col=col, parts=KE, shares=KV); json.dump(early_, open(E_ + "early.json", "w")); print("row", o, col, {f: round(os.path.getsize(E_ + f) / 1e6, 1) for f in ("light.buf", "open.buf", "frames.buf")}, "%.0f s" % (time.time() - t0))


def heaven(w): q = w * [-1, -1, 1]; h, wd = SKY.shape[:2]; u = (np.arctan2(q[:, 1], -q[:, 0]) / (2 * np.pi) + .5) % 1.; v = np.arctan2(q[:, 2], np.hypot(q[:, 0], q[:, 1])) / np.pi + .5; return SKY[np.clip(((1 - v) * h).astype(int), 0, h - 1), np.clip((u * wd).astype(int), 0, wd - 1)] * .22


if __name__ == "__main__":
    if "trace" in sys.argv or len(sys.argv) < 2: trace()
    if "fit" in sys.argv or len(sys.argv) < 2: fit()
