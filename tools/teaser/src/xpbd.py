"""Small-step XPBD cloth (numba): stretch, shear, bending, span limits, wind,
contact with friction against the animated body, the sand and the cloth itself."""
import numpy as np
from numba import njit, prange
J = dict(fastmath=True, cache=True)


def colour(cons, n):
    """greedy colouring so constraints of one colour share no vertex -> order, starts"""
    cons = np.asarray(cons); used = [set() for _ in range(n)]; c = np.zeros(len(cons), int)
    for k, t in enumerate(cons):
        i = 0; s = used[t[0]].union(*(used[v] for v in t[1:]))
        while i in s: i += 1
        c[k] = i
        for v in t: used[v].add(i)
    o = np.argsort(c, kind="stable"); st = np.concatenate([[0], np.cumsum(np.bincount(c))]); return o, st.astype(np.int64)


@njit(parallel=True, **J)
def solve_edges(p, w, E, L, a, st):
    for c in range(len(st) - 1):
        for k in prange(st[c], st[c + 1]):
            i, j = E[k, 0], E[k, 1]; ws = w[i] + w[j]
            if ws == 0.: continue
            d0 = p[i, 0] - p[j, 0]; d1 = p[i, 1] - p[j, 1]; d2 = p[i, 2] - p[j, 2]; l = np.sqrt(d0 * d0 + d1 * d1 + d2 * d2) + 1e-12; s = (l - L[k]) / (ws + a[k]) / l
            p[i, 0] -= w[i] * s * d0; p[i, 1] -= w[i] * s * d1; p[i, 2] -= w[i] * s * d2; p[j, 0] += w[j] * s * d0; p[j, 1] += w[j] * s * d1; p[j, 2] += w[j] * s * d2


@njit(parallel=True, **J)
def solve_spans(p, w, E, L, st):
    for c in range(len(st) - 1):
        for k in prange(st[c], st[c + 1]):
            i, j = E[k, 0], E[k, 1]; ws = w[i] + w[j]
            if ws == 0.: continue
            d0 = p[i, 0] - p[j, 0]; d1 = p[i, 1] - p[j, 1]; d2 = p[i, 2] - p[j, 2]; l2 = d0 * d0 + d1 * d1 + d2 * d2
            if l2 <= L[k] * L[k]: continue
            l = np.sqrt(l2); s = (l - L[k]) / ws / l
            p[i, 0] -= w[i] * s * d0; p[i, 1] -= w[i] * s * d1; p[i, 2] -= w[i] * s * d2; p[j, 0] += w[j] * s * d0; p[j, 1] += w[j] * s * d1; p[j, 2] += w[j] * s * d2


@njit(parallel=True, **J)
def solve_bend(p, w, T, a, st):
    for c in range(len(st) - 1):
        for k in prange(st[c], st[c + 1]):
            i, m, j = T[k, 0], T[k, 1], T[k, 2]; ws = .25 * (w[i] + w[j]) + w[m]
            if ws == 0.: continue
            s = 1. / (ws + a[k])
            for d in range(3): g = (.5 * (p[i, d] + p[j, d]) - p[m, d]) * s; p[i, d] -= .5 * w[i] * g; p[j, d] -= .5 * w[j] * g; p[m, d] += w[m] * g


@njit(parallel=True, **J)
def normals(p, F, vf_st, vf, N):
    fn = np.empty((len(F), 3))
    for k in prange(len(F)):
        a, b, c, d = F[k, 0], F[k, 1], F[k, 2], F[k, 3]; e0 = p[c, 0] - p[a, 0]; e1 = p[c, 1] - p[a, 1]; e2 = p[c, 2] - p[a, 2]; g0 = p[d, 0] - p[b, 0]; g1 = p[d, 1] - p[b, 1]; g2 = p[d, 2] - p[b, 2]
        fn[k, 0] = e1 * g2 - e2 * g1; fn[k, 1] = e2 * g0 - e0 * g2; fn[k, 2] = e0 * g1 - e1 * g0
    for i in prange(len(p)):
        x = y = z = 0.
        for k in range(vf_st[i], vf_st[i + 1]): f = vf[k]; x += fn[f, 0]; y += fn[f, 1]; z += fn[f, 2]
        l = np.sqrt(x * x + y * y + z * z) + 1e-15; N[i, 0] = x / l; N[i, 1] = y / l; N[i, 2] = z / l


@njit(parallel=True, **J)
def wind_at(p, U, adv, modes, turb, out):
    s = np.sqrt(U[0] ** 2 + U[1] ** 2 + U[2] ** 2)
    for i in prange(len(p)):
        a = b = c = 0.
        for m in range(len(modes)): q = modes[m]; ph = np.sin(q[0] * (p[i, 0] - adv[0]) + q[1] * (p[i, 1] - adv[1]) + q[2] * (p[i, 2] - adv[2]) + q[6]); a += q[3] * ph; b += q[4] * ph; c += q[5] * ph
        out[i, 0] = U[0] + s * turb * a; out[i, 1] = U[1] + s * turb * b; out[i, 2] = U[2] + s * turb * c


@njit(parallel=True, **J)
def advance(x, v, p, w, N, W, dt, ka, kt, drag, vmax):
    """gravity + air: pressure along the normal, a little skin drag"""
    for i in prange(len(x)):
        if w[i] == 0.: p[i] = x[i]; continue
        r0, r1, r2 = W[i, 0] - v[i, 0], W[i, 1] - v[i, 1], W[i, 2] - v[i, 2]; sp = np.sqrt(r0 * r0 + r1 * r1 + r2 * r2); un = r0 * N[i, 0] + r1 * N[i, 1] + r2 * N[i, 2]; f = ka * sp * un; t = kt * sp + drag
        v[i, 0] += dt * (f * N[i, 0] + t * r0); v[i, 1] += dt * (f * N[i, 1] + t * r1); v[i, 2] += dt * (f * N[i, 2] + t * r2 - 9.81)
        s = np.sqrt(v[i, 0] ** 2 + v[i, 1] ** 2 + v[i, 2] ** 2)
        if s > vmax: v[i, 0] *= vmax / s; v[i, 1] *= vmax / s; v[i, 2] *= vmax / s
        p[i, 0] = x[i, 0] + dt * v[i, 0]; p[i, 1] = x[i, 1] + dt * v[i, 1]; p[i, 2] = x[i, 2] + dt * v[i, 2]


@njit(**J)
def closest(px, py, pz, a, b, c):
    """closest point of triangle abc to p -> barycentrics"""
    ab0, ab1, ab2 = b[0] - a[0], b[1] - a[1], b[2] - a[2]; ac0, ac1, ac2 = c[0] - a[0], c[1] - a[1], c[2] - a[2]; ap0, ap1, ap2 = px - a[0], py - a[1], pz - a[2]
    d1 = ab0 * ap0 + ab1 * ap1 + ab2 * ap2; d2 = ac0 * ap0 + ac1 * ap1 + ac2 * ap2
    if d1 <= 0 and d2 <= 0: return 1., 0., 0.
    bp0, bp1, bp2 = px - b[0], py - b[1], pz - b[2]; d3 = ab0 * bp0 + ab1 * bp1 + ab2 * bp2; d4 = ac0 * bp0 + ac1 * bp1 + ac2 * bp2
    if d3 >= 0 and d4 <= d3: return 0., 1., 0.
    vc = d1 * d4 - d3 * d2
    if vc <= 0 and d1 >= 0 and d3 <= 0: v = d1 / (d1 - d3 + 1e-20); return 1 - v, v, 0.
    cp0, cp1, cp2 = px - c[0], py - c[1], pz - c[2]; d5 = ab0 * cp0 + ab1 * cp1 + ab2 * cp2; d6 = ac0 * cp0 + ac1 * cp1 + ac2 * cp2
    if d6 >= 0 and d5 <= d6: return 0., 0., 1.
    vb = d5 * d2 - d1 * d6
    if vb <= 0 and d2 >= 0 and d6 <= 0: v = d2 / (d2 - d6 + 1e-20); return 1 - v, 0., v
    va = d3 * d6 - d5 * d4
    if va <= 0 and (d4 - d3) >= 0 and (d5 - d6) >= 0: v = (d4 - d3) / ((d4 - d3) + (d5 - d6) + 1e-20); return 0., 1 - v, v
    q = 1. / (va + vb + vc + 1e-30); return 1 - (vb + vc) * q, vb * q, vc * q


@njit(parallel=True, **J)
def body_contact(p, x, w, B, Bp, BN, T, vt_st, vt, vv_st, vv, near, th, mu, deep, reach):
    """push out of the body; friction against the moving skin (Bp = skin one substep ago)"""
    for i in prange(len(p)):
        if w[i] == 0.: continue
        n = near[i]; px, py, pz = p[i, 0], p[i, 1], p[i, 2]; best = (px - B[n, 0]) ** 2 + (py - B[n, 1]) ** 2 + (pz - B[n, 2]) ** 2
        if best > reach * reach: continue
        for _ in range(4):
            m = n
            for k in range(vv_st[n], vv_st[n + 1]):
                q = vv[k]; d = (px - B[q, 0]) ** 2 + (py - B[q, 1]) ** 2 + (pz - B[q, 2]) ** 2
                if d < best: best = d; m = q
            if m == n: break
            n = m
        near[i] = n; bd = 1e9; bt = -1; b0 = b1 = b2 = 0.
        for k in range(vt_st[n], vt_st[n + 1]):
            t = vt[k]; u, v, s = closest(px, py, pz, B[T[t, 0]], B[T[t, 1]], B[T[t, 2]]); c0 = u * B[T[t, 0], 0] + v * B[T[t, 1], 0] + s * B[T[t, 2], 0]; c1 = u * B[T[t, 0], 1] + v * B[T[t, 1], 1] + s * B[T[t, 2], 1]; c2 = u * B[T[t, 0], 2] + v * B[T[t, 1], 2] + s * B[T[t, 2], 2]; d = (px - c0) ** 2 + (py - c1) ** 2 + (pz - c2) ** 2
            if d < bd: bd = d; bt = t; b0, b1, b2 = u, v, s
        if bt < 0: continue
        i0, i1, i2 = T[bt, 0], T[bt, 1], T[bt, 2]; c = [0., 0., 0.]; co = [0., 0., 0.]; nn = [0., 0., 0.]
        for d in range(3): c[d] = b0 * B[i0, d] + b1 * B[i1, d] + b2 * B[i2, d]; co[d] = b0 * Bp[i0, d] + b1 * Bp[i1, d] + b2 * Bp[i2, d]; nn[d] = b0 * BN[i0, d] + b1 * BN[i1, d] + b2 * BN[i2, d]
        l = np.sqrt(nn[0] ** 2 + nn[1] ** 2 + nn[2] ** 2) + 1e-12; nn = [nn[0] / l, nn[1] / l, nn[2] / l]; dist = np.sqrt(bd); side = (px - c[0]) * nn[0] + (py - c[1]) * nn[1] + (pz - c[2]) * nn[2]
        if side >= 0:
            if dist >= th: continue
            if dist > 1e-5: nn = [(px - c[0]) / dist, (py - c[1]) / dist, (pz - c[2]) / dist]
            push = th - dist
        else:
            if dist > deep: continue
            push = th + dist
            if dist > 1e-5: nn = [-(px - c[0]) / dist, -(py - c[1]) / dist, -(pz - c[2]) / dist]
            push = min(push, .003)                                                            # come back out gently
        px += nn[0] * push; py += nn[1] * push; pz += nn[2] * push
        # tangential slip relative to the skin
        r0 = (px - x[i, 0]) - (c[0] - co[0]); r1 = (py - x[i, 1]) - (c[1] - co[1]); r2 = (pz - x[i, 2]) - (c[2] - co[2]); rn = r0 * nn[0] + r1 * nn[1] + r2 * nn[2]; r0 -= rn * nn[0]; r1 -= rn * nn[1]; r2 -= rn * nn[2]; s = np.sqrt(r0 * r0 + r1 * r1 + r2 * r2)
        if s > 1e-12: k = min(1., mu[i] * push / s); px -= k * r0; py -= k * r1; pz -= k * r2
        p[i, 0] = px; p[i, 1] = py; p[i, 2] = pz


@njit(parallel=True, **J)
def ground_contact(p, x, w, H, x0, y0, cell, th, mu):
    ny, nx = H.shape
    for i in prange(len(p)):
        if w[i] == 0.: continue
        fx = min(max((p[i, 0] - x0) / cell, 0.), nx - 1.001); fy = min(max((p[i, 1] - y0) / cell, 0.), ny - 1.001); a, b = int(fx), int(fy); u, v = fx - a, fy - b; h00, h10, h01, h11 = H[b, a], H[b, a + 1], H[b + 1, a], H[b + 1, a + 1]; h = (h00 * (1 - u) + h10 * u) * (1 - v) + (h01 * (1 - u) + h11 * u) * v; d = p[i, 2] - h - th
        if d >= 0: continue
        gx = ((h10 - h00) * (1 - v) + (h11 - h01) * v) / cell; gy = ((h01 - h00) * (1 - u) + (h11 - h10) * u) / cell; l = np.sqrt(gx * gx + gy * gy + 1); n0, n1, n2 = -gx / l, -gy / l, 1 / l; push = -d * n2
        p[i, 0] += n0 * push; p[i, 1] += n1 * push; p[i, 2] += n2 * push; r0 = p[i, 0] - x[i, 0]; r1 = p[i, 1] - x[i, 1]; r2 = p[i, 2] - x[i, 2]; rn = r0 * n0 + r1 * n1 + r2 * n2; r0 -= rn * n0; r1 -= rn * n1; r2 -= rn * n2; s = np.sqrt(r0 * r0 + r1 * r1 + r2 * r2)
        if s > 1e-12: k = min(1., mu[i] * push / s); p[i, 0] -= k * r0; p[i, 1] -= k * r1; p[i, 2] -= k * r2


@njit(**J)
def bins(p, cell, size, start, items, key):
    n = len(p)
    for i in range(size + 1): start[i] = 0
    for i in range(n):
        a = int(np.floor(p[i, 0] / cell)); b = int(np.floor(p[i, 1] / cell)); c = int(np.floor(p[i, 2] / cell)); key[i] = ((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) & (size - 1); start[key[i] + 1] += 1
    for i in range(size): start[i + 1] += start[i]
    fill = start[:size].copy()
    for i in range(n): items[fill[key[i]]] = i; fill[key[i]] += 1


@njit(parallel=True, **J)
def pairs(p, rest, piece, cell, size, start, items, r, dself, out, cnt):
    """neighbour candidates within r, skipping points that are neighbours on the cloth"""
    M = out.shape[1]; r2 = r * r
    for i in prange(len(p)):
        a = int(np.floor(p[i, 0] / cell)); b = int(np.floor(p[i, 1] / cell)); c = int(np.floor(p[i, 2] / cell)); k = 0; seen = [-1] * 27; ns = 0
        for da in range(-1, 2):
            for db in range(-1, 2):
                for dc in range(-1, 2):
                    h = (((a + da) * 73856093) ^ ((b + db) * 19349663) ^ ((c + dc) * 83492791)) & (size - 1); dup = False
                    for q in range(ns):
                        if seen[q] == h: dup = True; break
                    if dup: continue
                    seen[ns] = h; ns += 1
                    for q in range(start[h], start[h + 1]):
                        j = items[q]
                        if j == i: continue
                        d = (p[i, 0] - p[j, 0]) ** 2 + (p[i, 1] - p[j, 1]) ** 2 + (p[i, 2] - p[j, 2]) ** 2
                        if d > r2: continue
                        if piece[i] == piece[j] and (rest[i, 0] - rest[j, 0]) ** 2 + (rest[i, 1] - rest[j, 1]) ** 2 < dself * dself: continue
                        if k < M: out[i, k] = j; k += 1
        cnt[i] = k


@njit(parallel=True, **J)
def self_contact(p, x, w, out, cnt, th, mu, dp):
    for i in prange(len(p)):
        a = b = c = 0.; n = 0
        if w[i] > 0.:
            for k in range(cnt[i]):
                j = out[i, k]; d0 = p[i, 0] - p[j, 0]; d1 = p[i, 1] - p[j, 1]; d2 = p[i, 2] - p[j, 2]; l2 = d0 * d0 + d1 * d1 + d2 * d2
                if l2 >= th * th: continue
                l = np.sqrt(l2) + 1e-9; f = w[i] / (w[i] + w[j]); s = (th - l) / l * f; push = (th - l) * f; a += d0 * s; b += d1 * s; c += d2 * s; n += 1
                r0 = (p[i, 0] - x[i, 0]) - (p[j, 0] - x[j, 0]); r1 = (p[i, 1] - x[i, 1]) - (p[j, 1] - x[j, 1]); r2 = (p[i, 2] - x[i, 2]) - (p[j, 2] - x[j, 2]); q0, q1, q2 = d0 / l, d1 / l, d2 / l; rn = r0 * q0 + r1 * q1 + r2 * q2; r0 -= rn * q0; r1 -= rn * q1; r2 -= rn * q2; t = np.sqrt(r0 * r0 + r1 * r1 + r2 * r2)
                if t > 1e-12: g = min(.5, mu * push / t); a -= r0 * g; b -= r1 * g; c -= r2 * g
        g = 1. / max(1., n * .5); dp[i, 0] = a * g; dp[i, 1] = b * g; dp[i, 2] = c * g
    for i in prange(len(p)): p[i, 0] += dp[i, 0]; p[i, 1] += dp[i, 1]; p[i, 2] += dp[i, 2]


@njit(parallel=True, **J)
def finish(x, p, v, w, dt, nb_st, nb, smooth, vn):
    """velocities from positions, with a little internal friction (neighbours drag each other)"""
    for i in prange(len(x)):
        for d in range(3): v[i, d] = (p[i, d] - x[i, d]) / dt; x[i, d] = p[i, d]
    for i in prange(len(x)):
        k = nb_st[i + 1] - nb_st[i]
        for d in range(3):
            s = 0.
            for q in range(nb_st[i], nb_st[i + 1]): s += v[nb[q], d]
            vn[i, d] = v[i, d] + smooth * (s / max(k, 1) - v[i, d])
    for i in prange(len(x)):
        for d in range(3): v[i, d] = vn[i, d] if w[i] > 0 else 0.


def csr(lists): st = np.concatenate([[0], np.cumsum([len(l) for l in lists])]).astype(np.int64); return st, np.array([q for l in lists for q in l], np.int64)


class Cloth:
    """pieces: list of dict(P0, rest (n,2), F quads, h, rho, bend, spans) with grid lines in rest space"""
    def __init__(s, pieces, dt):
        TI, TL = [], []; s.dt = dt; off = 0; X, R, F, E, L, A, T, TA, SP, SL, piece, w, ex = [], [], [], [], [], [], [], [], [], [], [], [], []
        for k, g in enumerate(pieces):
            n = len(g["P0"]); r = g["rest"][:, :2]; h = g["h"]; f = g["F"]; X.append(g["P0"]); R.append(r); F.append(f + off); piece += [k] * n; area = np.zeros(n); qa = .5 * abs(np.cross(np.c_[r[f[:, 2]] - r[f[:, 0]], np.zeros(len(f))], np.c_[r[f[:, 3]] - r[f[:, 1]], np.zeros(len(f))])[:, 2])
            for c in range(4): np.add.at(area, f[:, c], qa / 4)
            area = np.maximum(area, .3 * h * h); wi = 1. / (g["rho"] * area); wi[g.get("pin", np.zeros(0, int))] = 0.; w.append(wi)
            e = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 3]], f[:, [3, 0]]]), 1), axis=0); dg = np.concatenate([f[:, [0, 2]], f[:, [1, 3]]]); d = np.linalg.norm
            for q, k_ in ((e, g["k_stretch"]), (dg, g["k_shear"])): E.append(q + off); L.append(d(r[q[:, 0]] - r[q[:, 1]], axis=1)); A.append(np.full(len(q), 1. / k_))
            for q in g.get("sew", []): E.append(np.array([q]) + off); L.append(np.array([.0005])); A.append(np.array([1. / 40.]))
            # straight triples and spans along the weave
            nxt = {}
            for a, b in np.concatenate([f[:, [0, 1]], f[:, [3, 2]]]): nxt[(0, a)] = b
            for a, b in np.concatenate([f[:, [0, 3]], f[:, [1, 2]]]): nxt[(1, a)] = b
            tr = [(a, b, nxt[(x, b)]) for (x, a), b in nxt.items() if (x, b) in nxt]; T.append(np.array(tr) + off); TA.append(np.full(len(tr), h * h / (4 * g["bend"])))
            for sp in g.get("spans", (5, 15)):
                for x in (0, 1):
                    for (y, a) in list(nxt):
                        if y != x: continue
                        b = a; m = 0; ln = 0.
                        while m < sp and (x, b) in nxt: q = nxt[(x, b)]; ln += d(r[q] - r[b]); b = q; m += 1
                        if m == sp: SP.append((a + off, b + off)); SL.append(ln * 1.012)
            for a, b, l in g.get("ties", []): TI.append(len(SP)); TL.append(l); SP.append((a + off, b + off)); SL.append(d(r[a] - r[b]))
            off += n
        s.x = np.concatenate(X).astype(float).copy(); s.n = off; s.rest = np.concatenate(R).astype(float); s.F = np.concatenate(F).astype(np.int64); s.piece = np.array(piece); s.w = np.concatenate(w); s.v = np.zeros_like(s.x); s.p = s.x.copy(); s.N = np.zeros_like(s.x); s.W = np.zeros_like(s.x); s.tmp = np.zeros_like(s.x)
        E, L, A = np.concatenate(E), np.concatenate(L), np.concatenate(A) / dt ** 2; o, s.es = colour(E, off); s.E, s.L, s.A = E[o].astype(np.int64), L[o], A[o]; T, TA = np.concatenate(T), np.concatenate(TA) / dt ** 2; o, s.ts = colour(T, off); s.T, s.TA = T[o].astype(np.int64), TA[o]
        SP, SL = np.array(SP), np.array(SL); o, s.ss = colour(SP, off); s.SP, s.SL = SP[o].astype(np.int64), SL[o]; inv = np.empty(len(o), np.int64); inv[o] = np.arange(len(o)); s.tie = inv[np.array(TI, np.int64)] if TI else np.zeros(0, np.int64); s.tie0, s.tie1 = s.SL[s.tie].copy(), np.array(TL); vf = [[] for _ in range(off)]; nb = [set() for _ in range(off)]
        for k, f in enumerate(s.F):
            for c in range(4): vf[f[c]].append(k); nb[f[c]].update((f[(c + 1) % 4], f[(c + 3) % 4]))
        s.vf_st, s.vf = csr(vf); s.nb_st, s.nb = csr([sorted(q) for q in nb]); s.size = 1 << 17; s.start = np.zeros(s.size + 1, np.int64); s.items = np.zeros(off, np.int64); s.key = np.zeros(off, np.int64); s.cand = np.zeros((off, 28), np.int64); s.cnt = np.zeros(off, np.int64); s.extra = None

    def pin_pairs(s, P, L, k):
        """extra stitches (i, j) of length L"""
        P = np.asarray(P); o, st = colour(P, s.n); s.extra = (P[o].astype(np.int64), np.asarray(L, float)[o], np.full(len(P), 1. / k / s.dt ** 2), st)


class Body:
    def __init__(s, V, T):
        s.V = V; s.T = T.astype(np.int64); n = V.shape[1]; vt = [[] for _ in range(n)]; nb = [set() for _ in range(n)]
        for k, t in enumerate(T):
            for c in range(3): vt[t[c]].append(k); nb[t[c]].update((t[(c + 1) % 3], t[(c + 2) % 3]))
        s.vt_st, s.vt = csr(vt); s.vv_st, s.vv = csr([sorted(q) for q in nb])

    def nrm(s, P):
        T = s.T; f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); N = np.zeros_like(P)
        for c in range(3): np.add.at(N, T[:, c], f)
        return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-15)
