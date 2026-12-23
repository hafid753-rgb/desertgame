"""Plans the way of the lens through a fight that is already known: lens_way.py IN.where OUT.view [from to]
Those who fight must be in the picture, nobody close in front of the lens or right behind him; it looks towards the moon and the Milky Way when it can, and turns slowly."""
import sys, numpy as np
L = [l.split() for l in open(sys.argv[1])]; t = np.array([float(l[0]) for l in L]); part = [l[1] for l in L]; him = np.array([[float(l[2]), float(l[3])] for l in L]); N = len(t)
foes = [dict((int(q.split(",")[0]), q.split(",")[1:]) for q in l[5:]) for l in L]; ids = sorted({k for f in foes for k in f})
a0 = float(sys.argv[3]) if len(sys.argv) > 3 else t[part.index("meet")]; a1 = float(sys.argv[4]) if len(sys.argv) > 4 else t[-1]; I = np.arange(np.searchsorted(t, a0), np.searchsorted(t, a1) + 1, 2); I = I[I < N]; n = len(I); dt = 2 / 24.
F = np.full((len(ids), N, 2), np.nan); W = np.zeros((len(ids), N)); T = np.zeros((len(ids), N)); Z = np.ones((len(ids), N))
for i in range(N):
    for c, k in enumerate(ids):
        q = foes[i].get(k)
        if q is None: continue
        F[c, i] = float(q[0]), float(q[1]); s = q[3]; Z[c, i] = float(q[2]); T[c, i] = float(q[5])
        W[c, i] = {"DEAD": .9, "TELEGRAPH": 1., "ATTACK": 1.2, "STAGGER": 1.}.get(s, .45)
W = np.maximum(W, T * 1.1)
def soft(x, s, ax=-1):                                                # a little ahead of what happens as well as after it
    r = int(4 * s * 24); k = np.exp(-.5 * (np.arange(-r, r + 1) / (s * 24)) ** 2); k /= k.sum(); y = np.moveaxis(x, ax, -1); p = np.pad(y, [(0, 0)] * (y.ndim - 1) + [(r, r)], mode="edge"); return np.moveaxis(np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), -1, p), -1, ax)
W = soft(W, .30); target = np.zeros((N, 2)); last = him[0]
for i in range(N):
    c = np.where(T[:, i] > 0)[0]; d = F[c[0], i] - him[i] if len(c) else np.zeros(2); l = np.hypot(*d); target[i] = d * min(1, 5 / max(l, 1e-6)) * (.30 if len(c) else 0)
P = him + soft(target, .5, 0); P = soft(P, .22, 0)
A = np.radians(np.arange(0, 360, 5)); D = np.array([3.2, 3.7, 4.2, 4.8]); way = np.stack([np.sin(A), -np.cos(A)], 1); right = np.stack([-np.cos(A), -np.sin(A)], 1)            # (the picture's right side: his right when he goes that way)
ss = lambda a, b, x: (lambda u: u * u * (3 - 2 * u))(np.clip((x - a) / (b - a), 0, 1))
BEST = np.radians(-50.); C = np.zeros((n, len(A), len(D)))
for m, i in enumerate(I):
    for e, d in enumerate(D):
        h = him[i] - P[i]; ah = d + way @ h; rh = right @ h; ph = np.degrees(np.arctan2(rh, ah)); C[m, :, e] += 1.5 * (np.maximum(0, np.abs(ph) - 16) / 10) ** 2 + .22 * (d - 3.45) ** 2
        for c in range(len(ids)):
            f = F[c, i]
            if np.isnan(f[0]): continue
            f = f - P[i]; a = d + way @ f; r = right @ f; p = np.degrees(np.arctan2(r, a)); w = W[c, i]; seen = ss(37, 29, np.abs(p)) * ss(1.0, 1.6, a)
            C[m, :, e] += 3.0 * w * (1 - seen) + 2.0 * ss(2.4, 1.3, a) * ss(60, 34, np.abs(p)) * (a > -.5)                              # out of the picture; right before the lens
            C[m, :, e] += (1.6 * ss(13, 5, np.abs(p - ph)) * (a < ah) + .9 * ss(7, 2, np.abs(p - ph)) * (a >= ah)) * max(w, .4) * ss(.5, 1.2, np.hypot(*(F[c, i] - him[i])))  # he hides him; he is hidden behind him
    C[m] += (.75 * (1 - np.cos(A - BEST)) + .9 * ss(np.radians(75), np.radians(130), np.abs((A - BEST + np.pi) % (2 * np.pi) - np.pi)))[:, None]
nA, nD = len(A), len(D); step = np.arange(-3, 4); turn = np.radians(step * 5) / dt; J = np.full((n, nA, nD), 1e9); B = np.zeros((n, nA, nD, 2), int); s0 = float(sys.argv[5]) if len(sys.argv) > 5 else -.98
J[0] = C[0] * dt + 60 * (1 - np.cos(A - s0))[:, None] + 5 * np.abs(D - 3.2)[None]
for m in range(1, n):
    for e in range(nD):
        best = np.full(nA, 1e9); arg = np.zeros((nA, 2), int)
        for g in range(max(0, e - 1), min(nD, e + 2)):
            for q, s in enumerate(step):
                v = np.roll(J[m - 1, :, g], s) + dt * (1.15 * turn[q] ** 2 + .8 * abs(e - g) / dt * .7); b = v < best; best = np.where(b, v, best); arg[b] = np.stack([(np.arange(nA) - s) % nA, np.full(nA, g)], 1)[b]
        J[m, :, e] = best + C[m, :, e] * dt; B[m, :, e] = arg
k = np.unravel_index(np.argmin(J[-1]), J[-1].shape); path = [k]
for m in range(n - 1, 0, -1): k = tuple(B[m][k]); path.append(k)
path = np.array(path[::-1]); th = np.unwrap(A[path[:, 0]]); th += np.round((s0 - th[0]) / (2 * np.pi)) * 2 * np.pi; di = D[path[:, 1]]; tt = t[I]
def smooth(y, s): r = int(4 * s / dt); k = np.exp(-.5 * (np.arange(-r, r + 1) * dt / s) ** 2); k /= k.sum(); q = np.concatenate([2 * y[0] - y[r:0:-1], y, np.full(r, y[-1])]); return np.convolve(q, k, "valid")
th = smooth(th, .38); di = smooth(np.concatenate([di]), .55); th[0:1] = s0
if "after" in part:                                                  # when it is over it draws back slowly and round him a little
    e = np.clip((tt - t[part.index("after")] - .7) / 4.6, 0, 1); e = e * e * (3 - 2 * e); th = th + .26 * e; di = di + 1.5 * e
with open(sys.argv[2], "w") as o:
    for x in zip(tt, th, di): o.write("%.4f %.5f %.4f\n" % x)
sp = np.abs(np.diff(th)) / dt; print("%d places, turns at most %.2f rad/s; heading (degrees) and distance:" % (n, sp.max()))
for m in range(0, n, 6):
    i = I[m]; w = np.array([np.sin(th[m]), -np.cos(th[m])]); r = np.array([-np.cos(th[m]), -np.sin(th[m])]); s = ""
    for c, kk in enumerate(ids):
        if not np.isnan(F[c, i, 0]): f = F[c, i] - P[i]; a = di[m] + w @ f; s += "  %d%s %4.0f%% %.1fm" % (kk, "*" if T[c, i] else " ", 100 * (r @ f) / a * .625 if a > .1 else 999, a)
    h = him[i] - P[i]; print("%6.2f %7.1f %5.2f  him %4.0f%% |%s" % (tt[m], np.degrees(th[m]), di[m], 100 * (r @ h) / (di[m] + w @ h) * .625, s))
