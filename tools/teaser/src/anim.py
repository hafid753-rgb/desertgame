"""The boy's performance, 24 fps. Film time 0..25.5 s; the cloth pre-roll runs
from -5 s (standing, arms out) down into the seat.
Seat and rise: CMU mocap 140_08 (3.35 -> 5.35 s), settling into 111_06's stand.
"""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import rig as R, mocap, dune
from rig import unit, aa, slerp, exp, log
FPS = 24; T0, T1 = -5.0, 25.5; rg = R.Rig(); O = np.array([.03, -.33, 0.])                  # mocap space -> world


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def smoother(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t ** 3 * (t * (6 * t - 15) + 10)


class Curve:
    """monotone-ish cubic through (t, value) keys, zero slope at the ends"""
    def __init__(s, *k): s.t = np.array([a for a, _ in k], float); s.v = np.array([np.asarray(b, float) for _, b in k])
    def __call__(s, t):
        T, V = s.t, s.v; i = int(np.clip(np.searchsorted(T, t) - 1, 0, len(T) - 2)); h = T[i + 1] - T[i]; u = np.clip((t - T[i]) / h, 0, 1)
        def m(j):
            if j <= 0 or j >= len(T) - 1: return np.zeros_like(V[0])
            a, b = (V[j] - V[j - 1]) / (T[j] - T[j - 1]), (V[j + 1] - V[j]) / (T[j + 1] - T[j]); q = np.where(a * b > 0, 2 * a * b / np.where(a + b == 0, 1, a + b), 0); return q
        return V[i] * (2 * u ** 3 - 3 * u ** 2 + 1) + V[i + 1] * (3 * u ** 2 - 2 * u ** 3) + h * (m(i) * (u ** 3 - 2 * u ** 2 + u) + m(i + 1) * (u ** 3 - u ** 2))


A = mocap.load("140_08", 3.2, 6.0, fps=120, rg=rg, tref=5.6); Bm = mocap.load("111_06", 9.6, 11.9, rg=rg); BIAS = {"pelvis_R": np.radians(21.), "chest_R": np.radians(-1.), "head_R": np.radians(18.)}
# the clip bones' own forward tilt in a neutral stand is removed; signals are smoothed a little
from scipy.ndimage import gaussian_filter1d


def prep(m):
    for k, b in BIAS.items(): m[k] = np.array([Rm @ aa([1, 0, 0], b) for Rm in m[k]])
    for k in ("pelvis", "footL", "footR", "handL", "handR", "kneeL", "kneeR"): m[k] = gaussian_filter1d(m[k], 5, axis=0)


prep(A); prep(Bm)


def at(m, k, t):
    f = np.interp(t, m["t"], np.arange(len(m["t"]))); i = int(np.clip(f, 0, len(m["t"]) - 2)); u = f - i; a, b = m[k][i], m[k][i + 1]; return slerp(a, b, u) if k.endswith("_R") else a * (1 - u) + b * u


# ---- the sword (origin at the grip's centre, +z to the tip, x along the edges)
BLADE, GRIP_Z = .90, .648; PLANT = np.array([-.312, -.428])
def sword_basis(d, edge): d = unit(d); e = np.asarray(edge, float); e = unit(e - d * (e @ d)); return np.stack([e, np.cross(d, e), d], 1)


PZ = float(dune.crest(PLANT[0], PLANT[1])); lean = unit([.034, -.058, -1.]); P0 = np.array([PLANT[0], PLANT[1], PZ]) - lean * GRIP_Z
# it resists, gives, comes free, then swings low and back to his right
SW_POS = Curve((18.55, P0), (18.95, P0 - lean * .012), (19.22, P0 - lean * .075 + [-.004, 0, 0]), (19.62, P0 - lean * .235 + [-.022, .012, 0]), (19.98, P0 - lean * .275 + [-.040, .022, 0]), (20.55, [-.380, -.390, .790]), (21.25, [-.338, -.432, .606]), (21.75, [-.330, -.432, .580]), (22.5, [-.330, -.430, .588]), (25.6, [-.332, -.428, .586]))
SW_DIR = Curve((18.55, lean), (19.62, lean + [-.015, .02, 0]), (19.98, [-.07, .10, -.99]), (20.55, [-.42, .25, -.87]), (21.25, [-.705, .40, -.585]), (21.75, [-.720, .41, -.555]), (22.6, [-.708, .40, -.575]), (23.6, [-.734, .408, -.540]), (24.42, [-.759, .416, -.501]), (25.6, [-.770, .42, -.480]))
SW_EDGE = Curve((18.55, [-.72, -.69, 0.]), (19.6, [-.70, -.71, 0]), (20.55, [-.20, -.85, -.40]), (21.25, [.344, -.503, -.794]), (22.75, [.344, -.503, -.794]), (23.72, [-.059, -.853, -.519]), (24.42, [-.447, -.892, -.063]), (25.55, [-.549, -.828, .108]))      # and at the end he turns the blade until it mirrors the great one (h between the eye and the fire, solved for 24.42 s)


def sword(t):
    if t <= 18.55:
        w = ss(15.0, 15.7, t) * (1 - ss(17.3, 18.3, t)); wob = .022 * w * np.sin((t - 15) * 2.7) + .018 * ss(14.62, 14.74, t) * np.exp(-max(t - 14.7, 0) * 5) * np.sin((t - 14.62) * 24)           # it gives as he leans on it
        d = unit(lean + np.array([wob, .5 * wob - .014 * w, 0])); base = P0 + lean * GRIP_Z; return base - d * GRIP_Z, sword_basis(d, [-.72, -.69, 0.])
    sway = .007 * np.sin((t - 21) * 1.55) * ss(21.4, 23., t); return SW_POS(t) + [0, 0, sway * .5], sword_basis(SW_DIR(t) + np.array([sway, 0, sway]), SW_EDGE(t))


def grip(sd, pos, Rs, fs, dev=np.radians(28)):
    """fist round the grip, thumb to the pommel; fs = where the forearm wants the fingers to point"""
    H = rg.hand[sd]; d = Rs[:, 2]; fs = unit(fs); fp = unit(fs - d * (fs @ d)); a = np.clip(np.arctan2(fs @ d, np.linalg.norm(fs - d * (fs @ d))), -dev, dev); f = fp * np.cos(a) + d * np.sin(a); k = -d * np.cos(a) + fp * np.sin(a); n = np.cross(f, k) * (1 if sd == "L" else -1)
    Rh = np.stack([f, k, n], 1) @ H["B"].T; off = (H["mcp"] - H["w"]) - H["f"] * .010 + H["n"] * .021; return pos - Rh @ off, Rh


def hand_rot(sd, f, n):
    H = rg.hand[sd]; f = unit(f); n = np.asarray(n, float); n = unit(n - f * (n @ f)); k = np.cross(n, f) * (-1 if sd == "R" else 1); k = np.cross(f, n) * (1 if sd == "L" else -1) * -1; B = np.stack([f, k, n], 1)
    if np.linalg.det(B) * np.linalg.det(H["B"]) < 0: B[:, 1] *= -1
    return B @ H["B"].T


FIST = {1: (.35, .55, .65), 2: (1.00, 1.45, .85), 3: (1.05, 1.50, .85), 4: (1.08, 1.50, .85), 5: (1.10, 1.45, .80), "oppose": .55}
REST = {1: (.12, .18, .15), 2: (.22, .38, .22), 3: (.30, .46, .26), 4: (.36, .52, .30), 5: (.42, .55, .32), "oppose": .15}
OPEN = {1: (-.10, .05, .05), 2: (.10, .22, .12), 3: (.14, .26, .14), 4: (.18, .30, .16), 5: (.22, .32, .18), "oppose": .25}
def mixc(a, b, w): return {k: (tuple(np.array(a[k]) * (1 - w) + np.array(b[k]) * w) if k != "oppose" else a[k] * (1 - w) + b[k] * w) for k in a}


# film time -> clip time of the rise; he is slow to start, then commits
RISE = Curve((14.95, 3.35), (15.75, 3.72), (16.65, 4.36), (17.55, 5.00), (18.25, 5.42))
# the head leads every move: yaw (+ his left), pitch (+ down), world space
HEADYAW = Curve((0, -.13), (3.3, -.10), (5.3, 0.), (12.4, 0.), (12.95, 0.), (13.70, -.95), (15.05, -.86), (15.9, -.34), (17.2, -.04), (18.45, -.42), (19.5, -.46), (20.5, -.60), (21.3, -.36), (22.3, .02), (25.6, .05))
HEADPIT = Curve((0, .035), (3.6, .040), (6.2, .025), (9.7, .020), (10.8, -.05), (12.4, -.22), (13.0, -.18), (13.75, .16), (15.0, .20), (16.0, .12), (17.2, .05), (18.5, .30), (19.4, .20), (20.4, .24), (21.2, .16), (22.4, -.26), (25.6, -.36))
FEET = {"L": np.array([.135, .02, 0]), "R": np.array([-.155, -.035, 0])}; STEP = (20.45, 21.10, np.array([-.045, -.135, 0]))      # he settles his weight with a small step
SQUASH = Curve((17.9, 0.), (18.55, -.030), (18.95, -.036), (19.35, .004), (19.75, .002), (20.3, -.010), (21.35, -.030), (22.2, -.010), (25.6, -.010))    # pelvis height: loads, drives up, takes the blade's weight
SHIFT = Curve((17.6, [0, 0]), (18.55, [-.030, .026]), (19.5, [.012, .030]), (20.35, [-.040, .012]), (21.0, [-.020, -.055]), (21.7, [-.014, -.078]), (25.6, [-.012, -.078]))
TILT = Curve((17.3, [0, 0, 0]), (18.05, [.10, -.09, -.10]), (18.55, [.17, -.13, -.16]), (18.95, [.19, -.15, -.18]), (19.55, [-.03, .10, -.12]), (20.2, [.00, .05, -.10]), (21.25, [.07, -.115, -.14]), (22.2, [-.01, -.055, -.06]), (25.6, [-.02, -.050, -.05]))  # chest: forward, roll to his left(+), yaw


ELBOW = Curve((0, [-.65, .35, -.55]), (13.4, [-.70, .35, -.50]), (14.6, [-.85, .30, -.35]), (15.5, [-.85, .45, -.10]), (16.4, [-.75, .62, .22]), (17.3, [-.72, .68, .16]), (18.2, [-.66, .74, -.05]), (18.95, [-.70, .68, .05]), (19.6, [-.66, .55, .42]), (20.1, [-.66, .60, .35]), (20.7, [-.60, .80, .05]), (21.4, [-.42, .93, .0]), (25.6, [-.42, .93, .0]))


def ground(x, y): return float(dune.crest(x, y))


def foot(sd, t):
    f = FEET[sd] + O; lift = 0.; tw = .16 if sd == "L" else -.20
    if sd == "L" and t > STEP[0]: u = smoother(STEP[0], STEP[1], t); f = f + STEP[2] * u; lift = .050 * np.sin(np.pi * np.clip((t - STEP[0]) / (STEP[1] - STEP[0]), 0, 1)) ** 1.4
    g = ground(f[0], f[1]); sl = (ground(f[0], f[1] + .05) - ground(f[0], f[1] - .05)) / .10; pit = 0.
    if lift: pit = .30 * np.sin(2 * np.pi * np.clip((t - STEP[0]) / (STEP[1] - STEP[0]), 0, 1)) * -1                     # heel leaves first, heel lands first
    return np.array([f[0], f[1], g + rg.j("foot.L")[2] - .012 + lift]), aa([1, 0, 0], np.arctan(sl) + pit) @ aa([0, 0, 1], tw)


def trunk(t):
    tc = float(RISE(max(t, 14.95))); tb = 10.55 + (max(t, 17.5) - 17.5) * .17; st = smoother(17.45, 18.55, t); sit = 1 - ss(14.95, 15.9, t); br = np.sin(t * 2 * np.pi / 3.4)
    P, Rp, Rc = at(A, "pelvis", tc), at(A, "pelvis_R", tc), at(A, "chest_R", tc)
    if t > 14.95: v = log(Rc); Rc = exp(v * [1., .30, .45]); v = log(Rp); Rp = exp(v * [1., .45, .6]); P = P * [.55, 1, 1] + at(A, "pelvis", 3.35) * [.45, 0, 0]       # the clip's own sideways lurch, tamed
    Rc = slerp(Rc, aa([1, 0, 0], np.radians(25)) @ aa([0, 1, 0], np.radians(-2)), sit); Rp = slerp(Rp, aa([1, 0, 0], np.radians(-32)), sit)
    P = P * (1 - st) + (at(Bm, "pelvis", tb) + [.004, .03, -.012]) * st; Rp = slerp(Rp, slerp(at(Bm, "pelvis_R", tb), np.eye(3), .5), st); Rc = slerp(Rc, slerp(at(Bm, "chest_R", tb), np.eye(3), .5), st)
    ease = ss(15.9, 16.9, t) * (1 - ss(17.9, 18.8, t)); Rc = aa([1, 0, 0], -.21 * ease) @ Rc; P = P + O + [0, .045 * ease, 0]; P[2] += ground(P[0], P[1]) * sit + ground(O[0], O[1]) * (1 - sit) - .058 * sit
    reach = ss(13.55, 14.50, t) * (1 - ss(15.7, 17.1, t)); P[0] -= .012 * reach; P[1] -= .030 * reach; Rc = aa([0, 0, 1], .16 * reach) @ aa([0, 1, 0], -.12 * reach) @ aa([1, 0, 0], .33 * reach) @ Rc                              # leans to it, right shoulder leading
    if t > 17.3: P[2] += float(SQUASH(t)); P[:2] += SHIFT(t); f, r, y = TILT(t); Rc = aa([0, 0, 1], y) @ aa([0, 1, 0], r) @ aa([1, 0, 0], f) @ Rc; Rp = aa([0, 0, 1], y * .45) @ aa([0, 1, 0], -r * .35) @ aa([1, 0, 0], f * .25) @ Rp
    if t > STEP[0]: u = ss(STEP[0], 21.6, t); P[2] += (ground(P[0], P[1]) - ground(O[0], O[1])) * .5 * u
    P[0] += .005 * np.sin(t * .9 + 1) * ss(21.5, 23, t); Rc = aa([1, 0, 0], np.radians(-.9) * br) @ Rc; return P, Rp, Rc, br


def pose(t):
    P, Rp, Rc, br = trunk(t); pre = 1 - smoother(-3.6, -1.6, t); u = 1 - pre
    if pre > 0:                                                                            # cloth pre-roll: stands with arms out, sinks into the seat
        z0 = ground(O[0], O[1]); stand = np.array([O[0], O[1] + .02, .668 + z0]); mid = np.array([O[0], O[1] + .16, .40 + z0]); P = (1 - u) ** 2 * stand + 2 * u * (1 - u) * mid + u * u * P; Rp = slerp(np.eye(3), Rp, u); Rc = slerp(np.eye(3), Rc @ aa([1, 0, 0], .5 * np.sin(np.pi * u)), u)
    q = dict(pelvis=P, pelvis_R=Rp, chest_R=Rc); up = smoother(16.2, 18.4, t); hy, hp = float(HEADYAW(max(t, 0))), float(HEADPIT(max(t, 0))); drift = .020 * np.sin(t * .8) + .012 * np.sin(t * 1.7 + 1)
    Rh = aa([0, 0, 1], hy + drift) @ aa([1, 0, 0], hp + .010 * np.sin(t * 1.1)) @ aa([0, 1, 0], .04 * np.sin(t * .5) + .12 * hy); q["head_R"] = slerp(Rh, Rc, .10 + .75 * pre)
    for sd in "LR": q["foot" + sd], q["foot%s_R" % sd] = foot(sd, t); q["toe" + sd] = 0.; q["knee" + sd] = [(.24 if sd == "L" else -.26), -1., .5 * (1 - up)]
    tb = 10.55 + (max(t, 17.5) - 17.5) * .17; pull = ss(18.5, 19.4, t) * (1 - ss(19.9, 20.9, t)); r = smoother(13.45, 14.58, t); q["clavR"] = (.17 * r * (1 - up) + .16 * pull - .07 * up * (1 - pull), .14 * r * (1 - up)); q["clavL"] = (.02 * br - .02 * up, 0)
    D, X = rg.pose({**q, "handL": P + [.3, 0, 0], "handR": P + [-.3, 0, 0], "handL_R": np.eye(3), "handR_R": np.eye(3), "elbowL": [0, 1, 0], "elbowR": [0, 1, 0]}); kn = {sd: X[rg.ix["lowerleg01." + sd]] for sd in "LR"}; sh = {sd: X[rg.ix["upperarm01." + sd]] for sd in "LR"}
    # left arm: lies across the knees -> pushes off the left knee -> balances -> hangs
    hug = kn["L"] * .42 + kn["R"] * .58 + [.02, -.050, .062]; RhL = hand_rot("L", [-.86, -.30, -.40], [.12, .55, -.80]); push = kn["L"] + [.012, -.012, .074]; RhP = hand_rot("L", [-.22, -.90, -.35], [0, .15, -1]); a, b = ss(14.9, 15.7, t), ss(16.0, 17.7, t)
    bal = Curve((17.9, [0, 0, 0]), (18.8, [.035, -.03, .02]), (19.6, [.085, .02, .055]), (20.6, [.075, -.05, .045]), (21.5, [.020, .015, .005]), (22.4, [0, 0, 0]), (25.6, [0, 0, 0]))(t); hang = sh["L"] + unit([.20, -.10, -1.]) * sum(rg.L["armL"]) * .965 + bal + [0, .006 * np.sin(t * .9), 0]; RhH = hand_rot("L", unit([.16, -.24, -1]) + bal * 2.5, [-.90, .30, -.1])
    q["handL"] = (hug * (1 - a) + push * a) * (1 - b) + hang * b + np.array([.05, -.03, 0]) * np.sin(np.pi * b); q["handL_R"] = slerp(slerp(RhL, RhP, a), RhH, b); v_ = q["handL"] - sh["L"]; ln = np.linalg.norm(v_); lm = sum(rg.L["armL"]) * .975; q["handL"] = sh["L"] + v_ / ln * (ln if ln < lm - .03 else lm - .03 * np.exp(-(ln - lm + .03) / .03)); q["elbowL"] = unit(np.array([.75, .25, -.45]) * (1 - b) + np.array([.40, .95, -.1]) * b); q["curlL"] = mixc(REST, OPEN, a * (1 - b) + .6 * ss(18.8, 19.6, t) * (1 - ss(20.8, 21.8, t)))
    # right arm: on the knee -> reaches -> the fist closes on the grip and never leaves it
    sp, Rs = sword(t); low = ss(19.9, 21.2, t); pole = unit(ELBOW(t)); FW = unit([-.22, -.97, 0.]); fs = FW
    for _ in range(4): gW, gR = grip("R", sp, Rs, fs); E, W = R.ik(sh["R"], gW, *rg.L["armR"], pole); fa = unit(W - E); fs = unit(FW * (1 - low) * .6 + fa * (.4 + .6 * low))
    knR = kn["R"] + [-.012, -.060, .060]; RkR = hand_rot("R", [.18, -.80, -.55], [0, .45, -.85]); arc = np.array([-.045, .06, .10]) * np.sin(np.pi * r) ** 1.2; over = np.array([-.012, .012, 0]) * np.sin(np.pi * ss(14.2, 14.75, t)); q["handR"] = knR * (1 - r) + gW * r + arc + over; q["handR_R"] = slerp(RkR, gR, ss(.10, .92, r))
    cl = ss(14.40, 14.76, t); q["curlR"] = mixc(mixc(REST, OPEN, ss(13.5, 14.1, t)), FIST, cl); q["elbowR"] = pole
    if pre > 0:
        for sd in "LR": sg = 1 if sd == "L" else -1; wA = P + (rg.j("wrist." + sd) - (rg.j("upperleg01.L") + rg.j("upperleg01.R")) / 2) + [sg * .06, .05, .10]; v = ss(.25, 1, u); q["hand" + sd] = wA * (1 - v) + q["hand" + sd] * v + np.array([sg * .10, -.12, .05]) * np.sin(np.pi * v); q["hand%s_R" % sd] = slerp(np.eye(3), q["hand%s_R" % sd], v); q["elbow" + sd] = unit(np.array([sg * .3, .9, -.2]) * (1 - v) + q["elbow" + sd] * v)
    return q


def angle(a, b): return float(np.degrees(np.arccos(np.clip(unit(a) @ unit(b), -1, 1))))


def audit(fr, qs, Ds, Xs):
    """contact and joint sanity, once every half second"""
    print("   t   reachR wristR reachL wristL footR  tip-above-sand  pelvis-z")
    for i, f in enumerate(fr):
        t = f / FPS
        if t < 0 or (f % 12 and not (t > 13 and f % 6 == 0)): continue
        if 1 < t < 12.4: continue
        q, D, X = qs[i], Ds[i], Xs[i]; e = {}; p, Rs = sword(t); tip = p + Rs[:, 2] * BLADE
        for sd in "LR": W = X[rg.ix["wrist." + sd]]; e["r" + sd] = np.linalg.norm(W - q["hand" + sd]); fa = W - X[rg.ix["lowerarm01." + sd]]; e["w" + sd] = angle(fa, D[rg.ix["wrist." + sd]] @ rg.hand[sd]["f"])
        eR = np.linalg.norm(X[rg.ix["foot.R"]] - q["footR"]) + np.linalg.norm(X[rg.ix["foot.L"]] - q["footL"]); print("%6.2f  %5.3f  %4.0f   %5.3f  %4.0f   %5.3f   %6.3f   %6.3f" % (t, e["rR"], e["wR"], e["rL"], e["wL"], eR, tip[2] - ground(tip[0], tip[1]), q["pelvis"][2]))


def frames(t0=T0, t1=T1, fps=FPS): return np.arange(int(round(t0 * fps)), int(round(t1 * fps)) + 1)


if __name__ == "__main__":
    fr = frames(); body = np.unique(rg.F[rg.grp == "body"]); body = body[body >= 0]; out = np.zeros((len(fr), len(body), 3), np.float32); HD, HX, SP, SR, CD, CX, Ds, Xs, Q = [], [], [], [], [], [], [], [], []; h, c = rg.ix["head"], rg.ix["spine01"]
    for i, f in enumerate(fr):
        q = pose(f / FPS); D, X = rg.pose(q); Q.append(q); out[i] = rg.skin(D, X, body); p, Rs = sword(f / FPS); HD.append(D[h]); HX.append(X[h]); CD.append(D[c]); CX.append(X[c]); SP.append(p); SR.append(Rs); Ds.append(D.astype(np.float32)); Xs.append(X.astype(np.float32))
    np.savez(R.C + "anim.npz", fr=fr, V=out, vid=body, headR=HD, headX=HX, chestR=CD, chestX=CX, swP=SP, swR=SR, D=np.array(Ds), X=np.array(Xs)); print(out.shape, "frames", fr[0], fr[-1]); v = np.linalg.norm(np.diff(out, axis=0), axis=2).max(1) * FPS; print("fastest vertex m/s per second:", [float(round(v[i:i + 24].max(), 2)) for i in range(0, len(v), 24)])
    ac = np.linalg.norm(np.diff(out, 2, axis=0), axis=2).max(1) * FPS * FPS; k = np.argsort(-ac)[:12]; print("sharpest accelerations (t, m/s2):", [(round(float(fr[j + 1] / FPS), 2), round(float(ac[j]), 1)) for j in sorted(k)]); X_ = np.array(Xs); a2 = np.linalg.norm(np.diff(X_, 2, axis=0), axis=2) * FPS * FPS; b2 = np.argsort(-a2.ravel())[:200]; seen = {}
    for j in b2:
        i, n = divmod(int(j), X_.shape[1]); key = (round(float(fr[i + 1] / FPS), 1), rg.names[n].split("-")[0]); seen.setdefault(key, round(float(a2[i, n]), 1))
    print("joint accelerations:", [(k, v) for k, v in list(seen.items()) if k[0] > 0][:14]); audit(fr, Q, Ds, Xs)
