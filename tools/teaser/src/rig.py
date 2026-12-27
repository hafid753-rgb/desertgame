"""Numpy rig for the boy's body (cache/body.npz): two-bone IK limbs, blended
spine, finger curls, linear-blend skinning. Blender axes, metres."""
import numpy as np
C = __file__.rsplit("/", 2)[0] + "/cache/"


def unit(v): v = np.asarray(v, float); return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def aa(axis, a):
    x, y, z = unit(axis); c, s = np.cos(a), np.sin(a); K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]]); return np.eye(3) + s * K + (1 - c) * K @ K


def log(R):
    c = np.clip((np.trace(R) - 1) / 2, -1, 1); a = np.arccos(c); v = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]])
    if a < 1e-7: return v * .5
    if np.pi - a < 1e-4: w = np.sqrt(np.maximum((np.diag(R) + 1) / 2, 0)); return unit(w) * a
    return v / (2 * np.sin(a)) * a


def exp(v): a = np.linalg.norm(v); return np.eye(3) if a < 1e-9 else aa(v, a)


def slerp(A, B, t): return A @ exp(log(A.T @ B) * t)


def basis(d, n):
    d = unit(d); n = np.asarray(n, float); n = unit(n - d * (n @ d)); return np.stack([d, n, np.cross(d, n)], 1)


def ik(a, t, l1, l2, pole):
    """middle joint for a two-bone chain a -> t, bending toward pole"""
    d = t - a; L = np.linalg.norm(d); L2 = np.clip(L, abs(l1 - l2) + 1e-4, (l1 + l2) * .9995); u = d / max(L, 1e-9); x = (l1 * l1 - l2 * l2 + L2 * L2) / (2 * L2); h = np.sqrt(max(l1 * l1 - x * x, 0)); p = np.asarray(pole, float); p = unit(p - u * (p @ u)); return a + u * x + p * h, a + u * L2


class Rig:
    def __init__(s):
        z = np.load(C + "body.npz"); s.P, s.F, s.grp = z["P"], z["F"], z["grp"]; s.names = [str(b) for b in z["bones"]]; s.ix = {n: i for i, n in enumerate(s.names)}; s.h, s.t, s.par, s.W = z["head"], z["tail"], z["par"], z["W"].astype(np.float64)
        s.top = np.argsort(-s.W, 1)[:, :6]; s.tw = np.take_along_axis(s.W, s.top, 1); s.tw /= s.tw.sum(1, keepdims=True); j = lambda n: s.h[s.ix[n]]; s.j = j; s.L = {}
        for sd in "LR":
            s.L["arm" + sd] = (np.linalg.norm(j("lowerarm01." + sd) - j("upperarm01." + sd)), np.linalg.norm(j("wrist." + sd) - j("lowerarm01." + sd))); s.L["leg" + sd] = (np.linalg.norm(j("lowerleg01." + sd) - j("upperleg01." + sd)), np.linalg.norm(j("foot." + sd) - j("lowerleg01." + sd)))
        # rest frames of hands: f along the fingers, n out of the palm, k across toward the thumb
        s.hand = {}
        for sd in "LR":
            w = j("wrist." + sd); m = [j("finger%d-1.%s" % (i, sd)) for i in (2, 3, 4, 5)]; f = unit(np.mean(m, 0) - w); k = m[0] - m[3]; k = unit(k - f * (k @ f)); n = np.cross(f, k) * (1 if sd == "L" else -1)
            tip = s.t[s.ix["finger3-3." + sd]]; s.hand[sd] = dict(w=w, f=f, k=k, n=n, B=np.stack([f, k, n], 1), mcp=np.mean(m, 0)); s.hand[sd]["curl"] = float((tip - np.mean(m, 0)) @ n)

    def pose(s, q):
        """q: dict of controls in world space ->  D (per-bone world rotation from rest), X (bone heads)"""
        D = np.tile(np.eye(3), (len(s.names), 1, 1)); X = s.h.copy(); ix, j = s.ix, s.j; Dp, Dc, Dh = q["pelvis_R"], q["chest_R"], q["head_R"]; done = np.zeros(len(s.names), bool)
        root = ix["root"]; hip = (j("upperleg01.L") + j("upperleg01.R")) / 2
        spine = {"root": 0., "pelvis.L": 0., "pelvis.R": 0., "spine05": .06, "spine04": .28, "spine03": .52, "spine02": .78, "spine01": 1.}
        for n, w in spine.items(): D[ix[n]] = slerp(Dp, Dc, w); done[ix[n]] = True
        for n, w in (("neck01", .22), ("neck02", .48), ("neck03", .74), ("head", 1.)): D[ix[n]] = slerp(Dc, Dh, w); done[ix[n]] = True
        X[root] = q["pelvis"] + Dp @ (j("root") - hip)
        def place(n): b = ix[n]; p = s.par[b]; X[b] = X[p] + D[p] @ (s.h[b] - s.h[p]); return X[b]
        for n in ("spine05", "spine04", "spine03", "spine02", "spine01", "neck01", "neck02", "neck03", "head", "pelvis.L", "pelvis.R"): place(n)
        for sd in "LR":
            sg = 1 if sd == "L" else -1; place("clavicle." + sd); lift, fwd = q.get("clav" + sd, (0., 0.)); Dk = Dc @ aa([0, 1, 0], -sg * lift) @ aa([0, 0, 1], -sg * fwd); D[ix["clavicle." + sd]] = Dk; place("shoulder01." + sd); D[ix["shoulder01." + sd]] = Dk; A = place("upperarm01." + sd)
            H = s.hand[sd]; Rh = q["hand%s_R" % sd]; l1, l2 = s.L["arm" + sd]; E, Wp = ik(A, q["hand" + sd], l1, l2, q["elbow" + sd]); r1, r2 = j("lowerarm01." + sd) - j("upperarm01." + sd), j("wrist." + sd) - j("lowerarm01." + sd); rn = np.cross(r1, r2); pn = np.cross(E - A, Wp - E); pn = pn if np.linalg.norm(pn) > 1e-7 else np.cross(E - A, q["elbow" + sd])
            D1 = basis(E - A, pn) @ basis(r1, rn).T; D2 = basis(Wp - E, pn) @ basis(r2, rn).T
            # wrist turn shared along the forearm, shoulder turn along the upper arm
            tw = D2.T @ Rh; ax = unit(r2); v = log(tw); tz = v @ ax; D2b = D2 @ aa(ax, tz * .55) if abs(tz) > 1e-6 else D2
            tw1 = log(Dk.T @ D1); a1 = unit(r1); D1a = D1 @ aa(a1, -(tw1 @ a1) * .45)
            D[ix["upperarm01." + sd]] = D1a; D[ix["upperarm02." + sd]] = D1; place("upperarm02." + sd); D[ix["lowerarm01." + sd]] = D2; X[ix["lowerarm01." + sd]] = E; D[ix["lowerarm02." + sd]] = D2b; place("lowerarm02." + sd); D[ix["wrist." + sd]] = Rh; X[ix["wrist." + sd]] = Wp
            c = q.get("curl" + sd, {}); 
            for i in range(1, 6):
                Dp_ = Rh; mc = "metacarpal%d.%s" % (i - 1, sd)
                if mc in ix: D[ix[mc]] = Rh; place(mc)
                ang = c.get(i, (.25, .35, .25)); f0 = unit(s.t[ix["finger%d-1.%s" % (i, sd)]] - s.h[ix["finger%d-1.%s" % (i, sd)]]); axf = unit(np.cross(H["n"], f0)) if i > 1 else None
                for q_ in range(1, 4):
                    b = "finger%d-%d.%s" % (i, q_, sd)
                    if b not in ix: continue
                    place(b)
                    if i > 1: Dp_ = Dp_ @ aa(axf, -ang[q_ - 1] * 1.) if False else Dp_ @ aa(axf, ang[q_ - 1] * -1.)
                    else:
                        ta = c.get("thumb_axis"); f1 = unit(s.t[ix[b]] - s.h[ix[b]]); axt = unit(np.cross(H["n"], f1)) if q_ == 1 or ta is None else ta; Dp_ = Dp_ @ aa(axt, -ang[q_ - 1])
                        if q_ == 1 and "oppose" in c: Dp_ = Dp_ @ aa(H["f"], c["oppose"] * sg)
                    D[ix[b]] = Dp_
            # legs
            A = place("upperleg01." + sd); l1, l2 = s.L["leg" + sd]; Kn, An = ik(A, q["foot" + sd], l1, l2, q["knee" + sd]); r1, r2 = j("lowerleg01." + sd) - j("upperleg01." + sd), j("foot." + sd) - j("lowerleg01." + sd); rn = np.array([-1., 0, 0]); pn = -np.cross(Kn - A, An - Kn) if False else np.cross(Kn - A, An - Kn); pn = pn if np.linalg.norm(pn) > 1e-6 else np.cross(Kn - A, -np.asarray(q["knee" + sd], float)); rr = np.cross(r1, r2)
            rr = rr if rr[0] * 1 != 0 else rn; rr = np.array([np.sign(rr[0]) * 1., 0, 0]) if np.linalg.norm(rr) < 2e-3 else rr
            if np.sign(rr[0]) != np.sign(pn[0]) and abs(pn[0]) > .3 * np.linalg.norm(pn): rr = -rr
            D1 = basis(Kn - A, pn) @ basis(r1, rr).T; D2 = basis(An - Kn, pn) @ basis(r2, rr).T
            for n in ("upperleg01.", "upperleg02."): D[ix[n + sd]] = D1; place(n + sd) if n[-2] == "2" else None
            D[ix["lowerleg01." + sd]] = D2; X[ix["lowerleg01." + sd]] = Kn; D[ix["lowerleg02." + sd]] = D2; place("lowerleg02." + sd); D[ix["foot." + sd]] = q["foot%s_R" % sd]; X[ix["foot." + sd]] = An; tb = q.get("toe" + sd, 0.)
            for i in range(1, 6):
                for q_ in range(1, 4):
                    b = "toe%d-%d.%s" % (i, q_, sd)
                    if b in ix: place(b); D[ix[b]] = q["foot%s_R" % sd] @ aa([1, 0, 0], -tb if q_ == 1 else -tb)
        return D, X

    def skin(s, D, X, idx=None):
        P = s.P if idx is None else s.P[idx]; top = s.top if idx is None else s.top[idx]; w = s.tw if idx is None else s.tw[idx]; T = X - np.einsum("bij,bj->bi", D, s.h)
        out = np.zeros_like(P)
        for k in range(top.shape[1]): b = top[:, k]; out += w[:, k, None] * (np.einsum("nij,nj->ni", D[b], P) + T[b])
        return out
