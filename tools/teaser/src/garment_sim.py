"""Robe and scarf over the performance. usage: garment_sim.py [last_t] [tag]"""
import sys, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import xpbd as X, garments as G, dune; from scipy.spatial import cKDTree
C = G.C; last_t = float(sys.argv[1]) if len(sys.argv) > 1 else 25.5; tag = sys.argv[2] if len(sys.argv) > 2 else ""; NS = 30; dt = 1. / 24 / NS
z = np.load(C + "anim.npz"); b = np.load(C + "body.npz"); fr = z["fr"]; V = z["V"].astype(float); vid = z["vid"]; rm = np.full(len(b["P"]), -1); rm[vid] = np.arange(len(vid)); F = rm[b["F"][b["grp"] == "body"]]; W = b["W"]; names = [str(n) for n in b["bones"]]
fing = W[:, [i for i, n in enumerate(names) if n.startswith("finger")]].sum(1)[vid] > .5; F = F[(F >= 0).all(1) & ~fing[F].any(1)]; T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); used = np.unique(T); m = np.full(len(vid), -1); m[used] = np.arange(len(used)); Pr = b["P"][vid]
# the robe lies on the trousers, not on bare legs: the covered skin is taken out and the trousers (a little proud) put in its place
import pc2
sv, s0 = pc2.read(C + "serwal.pc2"); sq = np.load(C + "serwal_mesh.npz")["F"]; assert int(s0) == int(fr[0]) and len(sv) == len(V); cov = (abs(Pr[T][:, :, 0]).max(1) < .215) & (Pr[T][:, :, 2].min(1) > .180) & (Pr[T][:, :, 2].max(1) < .700); T = T[~cov]; used = np.unique(T); m = np.full(len(vid), -1); m[used] = np.arange(len(used)); st_ = np.concatenate([sq[:, [0, 1, 2]], sq[:, [0, 2, 3]]]); st_ = st_[(st_ >= 0).all(1)]; tb = X.Body(sv.astype(float), st_); sv = np.stack([q + .0035 * tb.nrm(q) for q in sv.astype(float)]); print("bare triangles", len(T), "covered", int(cov.sum()), "trousers", len(st_))
body = X.Body(np.concatenate([V[:, used], sv], 1), np.concatenate([m[T], st_ + len(used)]))
g = np.arange(-2.2, 2.2001, .02); gx, gy = np.meshgrid(g, g); H = dune.crest(gx, gy) - dune.dent(gx, gy)


def keys(t, *k): k = np.array(k, float); return np.interp(t, k[:, 0], k[:, 1])


def wind(t):
    """from the north-east: towards his left and back"""
    s = keys(t, (-5, 0), (-1.6, 0), (-.5, .7), (0, .8), (9.5, .9), (10.3, 1.5), (12, 1.0), (13.5, .9), (17., 1.2), (18.6, 1.5), (19.6, 2.1), (21, 2.0), (22.0, 3.4), (22.9, 2.7), (23.8, 3.5), (25.5, 3.0)); s *= 1 + .16 * np.sin(t * 1.3) + .10 * np.sin(t * 3.1 + 1.); return s * np.array([.82, .55, .10]) / np.linalg.norm([.82, .55, .10])


def tail_wind(t): return keys(t, (-.9, 0), (-.3, 4.2), (3., 3.6), (9.5, 3.6), (11.5, 4.4), (13.5, 3.8), (15.5, 4.0), (18., 2.8), (20., 2.0), (25.5, 1.5)) * (1 + .22 * np.sin(t * 2.1 + .4) + .14 * np.sin(t * 4.7))


rng = np.random.default_rng(3); modes = []
for lam, a in ((2.8, .36), (2.0, .34), (1.4, .32), (1.0, .28), (.8, .24), (.62, .18), (.5, .12), (.42, .08)):
    k = rng.normal(size=3); k /= np.linalg.norm(k); d = np.cross(k, rng.normal(size=3)); d /= np.linalg.norm(d); modes.append([*(k * 2 * np.pi / lam), *(d * a), rng.uniform(0, 6.28)])
modes = np.array(modes); pieces = G.outfit(V[0], b, vid); cl = X.Cloth(pieces, dt); print("particles", cl.n, "springs", len(cl.E), "bends", len(cl.T), "spans", len(cl.SP), flush=True)
hw = np.where(cl.piece == 1)[0]; hw = hw[cl.rest[hw, 0] > pieces[1]['meta']['wrap'] - .02]; robe = np.where(cl.piece == 0)[0]; MG = np.where(cl.piece == 0, .8, .22); lift_ = np.clip((cl.rest[hw, 0] - pieces[1]["meta"]["wrap"]) / pieces[1]["meta"]["tail"], .15, 1.)[:, None] ** .6; i1 = int(np.searchsorted(fr, round(last_t * 24))); out = np.zeros((i1 + 1, cl.n, 3), np.float32); out[0] = cl.x; TH, TS = .0045, .0088; r_c = TS + .006; cell = r_c; adv = np.zeros(3); hs, hv = cl.rest[hw, 0] - pieces[1]["meta"]["wrap"], cl.rest[hw, 1] / pieces[1]["meta"]["width"]; t0 = time.time(); Nb = body.nrm(body.V[0]); RHO = .15; ka = .5 * 1.2 * 1.25 / RHO; kt = .5 * 1.2 * .035 / RHO; stitched = False
for f in range(i1):
    B0, B1 = body.V[f], body.V[f + 1]; N1 = body.nrm(B1); mid = (B0 + B1) / 2; near = cKDTree(mid).query(cl.x, workers=4)[1].astype(np.int64); Bp = B0.copy(); tf = fr[f] / 24.
    settle = tf < -4.2; damp = 3.0 if settle else .12; vmax = float(np.interp(tf, [-5, -4.4, -4.1], [.5, .9, 7.]))
    if not stitched and tf >= -3.35:
        st = G.stitches(cl.x, pieces, cl.piece, cl.rest); stitched = True
        if len(st[0]): cl.pin_pairs(st[0], st[1], 25.); print("stitches", len(st[0]))
    MU = np.where(cl.piece == 0, float(np.interp(tf, [-4.2, -3.6, -.6, .4], [.45, 1.1, 1.1, .55])), .45)                                 # cloth on cloth holds while he sits down, so it stays over his knees
    k_ = float(np.clip((tf + 4.4) / 1.4, 0, 1)); k_ = k_ * k_ * (3 - 2 * k_); cl.SL[cl.tie] = cl.tie0 * (1 - k_) + cl.tie1 * k_                    # the folds draw in while it settles
    for s in range(NS):
        t = tf + s * dt; u = (s + 1) / NS; B = B0 + (B1 - B0) * u; BN = Nb + (N1 - Nb) * u
        if s % 3 == 0: U = wind(t); X.normals(cl.x, cl.F, cl.vf_st, cl.vf, cl.N); X.wind_at(cl.x, U, adv, modes, .55, cl.W)
        if s % 3 == 0 and -4.6 < t < -.6:                                                         # while he sits down, keep the scarf's end clear of the seat
            g_ = 5.5 * min(1., (t + 4.6) / .5, (-.6 - t) / .6); cl.W[hw] += g_ * np.array([.62, .74, .30])
        if s % 3 == 0:
            q_ = min(1., max(0., (t + 4.2) / .8)) * min(1., max(0., (-.7 - t) / .8))
            if q_ > 0: cl.W[robe] += q_ * np.array([.10, 1.5, -.1])                                     # a breath from the front lays the robe on his knees
            g2 = tail_wind(t)                                                                          # the gauze is a feather: its loose end rides the same breeze higher than the robe does
            if g2 > 0:
                cl.W[hw] += g2 * lift_ * np.array([.62 + .10 * np.sin(t * 1.7), .60 + .14 * np.sin(t * 1.1 + 2), .20 + .13 * np.sin(t * 2.3 + 1)])
                fl = sum(a * np.sin(6.2832 * (hs / lam - fq * t) + sk * hv + ph) for lam, fq, a, sk, ph in ((.80, 1.1, .9, .5, 2.6), (.46, 1.9, 1.0, 1.6, 0.), (.27, 3.1, .75, -2.3, 1.7), (.17, 4.6, .40, 3.1, 4.)))      # it flutters: ripples run down it to the loose end
                cl.W[hw] += (.50 * (g2 + .75 * np.linalg.norm(U)) * hs / hs.max())[:, None] * fl[:, None] * cl.N[hw]
        adv += U * dt * .62; X.advance(cl.x, cl.v, cl.p, cl.w, cl.N, cl.W, dt, ka, kt, damp, vmax)
        X.solve_spans(cl.p, cl.w, cl.SP, cl.SL, cl.ss); X.solve_bend(cl.p, cl.w, cl.T, cl.TA, cl.ts); X.solve_edges(cl.p, cl.w, cl.E, cl.L, cl.A, cl.es)
        if cl.extra: X.solve_edges(cl.p, cl.w, *cl.extra)
        if s % 5 == 0: X.bins(cl.p, cell, cl.size, cl.start, cl.items, cl.key); X.pairs(cl.p, cl.rest, cl.piece, cell, cl.size, cl.start, cl.items, r_c, TS * 1.55, cl.cand, cl.cnt)
        X.self_contact(cl.p, cl.x, cl.w, cl.cand, cl.cnt, TS, .5, cl.tmp); X.body_contact(cl.p, cl.x, cl.w, B, Bp, BN, body.T, body.vt_st, body.vt, body.vv_st, body.vv, near, TH, MU, .03, .06); X.ground_contact(cl.p, cl.x, cl.w, H, g[0], g[0], .02, .003, MG)
        X.finish(cl.x, cl.p, cl.v, cl.w, dt, cl.nb_st, cl.nb, .012, cl.tmp); Bp = B
    Nb = N1; out[f + 1] = cl.x
    if f % 24 == 0 or f == i1 - 1:
        d_ = cl.x - B1[near]; ins = ((d_ * N1[near]).sum(1) < -.004) & (np.linalg.norm(d_, axis=1) < .05); cnt_ = [int(ins[cl.piece == k].sum()) for k in range(len(pieces))]
        sp = np.linalg.norm(out[f + 1] - out[f], axis=1) * 24; e = np.linalg.norm(cl.x[cl.E[:, 0]] - cl.x[cl.E[:, 1]], axis=1) / np.maximum(cl.L, .004); print("t %6.2f  %4.0f s  z %.3f..%.3f  speed med %.2f max %.2f  stretch 99%% %.3f max %.2f  inside %s" % (tf, time.time() - t0, cl.x[:, 2].min(), cl.x[:, 2].max(), np.median(sp), sp.max(), np.percentile(e, 99), e.max(), cnt_), flush=True)
o = 0
for k, p in enumerate(pieces): n = len(p["P0"]); np.savez(C + p["name"] + tag + "_sim.npz", V=out[:, o:o + n], F=p["F"], rest=p["rest"], sew=np.array(p.get("sew", [])), n0=fr[0], h=p["h"], **p.get("meta", {})); o += n
print("done", out.shape, round(time.time() - t0), "s")
