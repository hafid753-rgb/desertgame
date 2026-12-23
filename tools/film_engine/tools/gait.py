"""One walking cycle out of a CMU capture, in the boy's size, as curves over the phase: 0 = the left foot comes down flat.   gait.py [clip]   ->  data/live/gait.json"""
import os, sys, json, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); import rig as R, mocap, bvh
from scipy.ndimage import gaussian_filter1d as gf
mocap.C = S + "/cmuw/"; rg = R.Rig(); clip = sys.argv[1] if len(sys.argv) > 1 else "07_04"; N = 64; b = bvh.read(mocap.C + clip + ".bvh"); T = len(b["M"]) * b["dt"]; m = mocap.load(clip, 0, T, rg=rg, tref=T * .5); dt = b["dt"]; t = m["t"]
P = m["pelvis"]; d = (P[-1] - P[0])[:2]; a = np.arctan2(d[0], -d[1]); Z = R.aa([0, 0, 1], -a)                                       # he walks to -y
X = {k: (m[k] - P[0] * [1, 1, 0]) @ Z.T for k in ("pelvis", "footL", "footR", "toeL", "toeR", "handL", "handR", "shL", "shR", "elbowL", "elbowR", "kneeL", "kneeR")}; G = {k: Z @ m[k] @ Z.T for k in ("pelvis_R", "chest_R", "head_R", "footL_R", "footR_R")}; print("turned by %.1f deg" % np.degrees(a), "left is on", np.sign(np.median((X["footL"] - X["footR"])[:, 0])))
for k in X: X[k] = gf(X[k], 4, axis=0)
fwd = {sd: -X["foot" + sd][:, 1] for sd in "LR"}; v = {sd: gf(np.gradient(fwd[sd], dt), 3) for sd in "LR"}; speed = np.median(np.gradient(-X["pelvis"][:, 1], dt)); print("speed %.3f m/s" % speed)
# a foot stands while it hardly moves; the middle of that is when it is flat
def stands(sd):
    s = v[sd] < .28 * speed; o = []; i = 0
    while i < len(s):
        if s[i]:
            j = i
            while j + 1 < len(s) and s[j + 1]: j += 1
            if (j - i) * dt > .18: o.append((i, j))
            i = j + 1
        else: i += 1
    return o
st = {sd: stands(sd) for sd in "LR"}; print({sd: [(round(t[i], 2), round(t[j], 2)) for i, j in st[sd]] for sd in "LR"})
plant = {sd: [float(np.median(fwd[sd][i:j + 1])) for i, j in st[sd]] for sd in "LR"}; print("plants", plant)
# cycles from one standing of the left foot to the next that lie wholly inside the capture
cyc = [(st["L"][k][0], st["L"][k + 1][0]) for k in range(len(st["L"]) - 1) if st["L"][k][0] > 1]; print("cycles", [(round(t[i], 2), round(t[j], 2), round((j - i) * dt, 2)) for i, j in cyc]); ph = (np.arange(N)) / N; cur = {}
def take(f): return np.mean([np.interp(i + ph * (j - i), np.arange(len(t)), f) for i, j in cyc], 0)
period = np.mean([(j - i) * dt for i, j in cyc]); stride = np.mean([-(X["pelvis"][j, 1] - X["pelvis"][i, 1]) for i, j in cyc]); print("period %.3f s, stride %.3f m" % (period, stride))
def loop(c): e = c - np.linspace(0, 1, N, endpoint=False) * 0; return e
# every foot: how far on its way from this print to the next, how high, how it is tipped
rest = rg.j("foot.L")[2]
def pitch(Rm): f = Rm @ np.array([0, -1., 0]); return np.arctan2(f[:, 2], np.hypot(f[:, 0], f[:, 1]))                             # + toes up
out = {}
for sd in "LR":
    pr, hh, pp, lat, yaw = [], [], [], [], []; Pi = pitch(G["foot%s_R" % sd]); flat = np.median(np.concatenate([Pi[i + (j - i) // 3:i + 2 * (j - i) // 3 + 1] for i, j in st[sd]])); zf = np.median(np.concatenate([X["foot" + sd][i + (j - i) // 3:i + 2 * (j - i) // 3 + 1, 2] for i, j in st[sd]]))
    for i, j in cyc:
        q = i + ph * (j - i); f = np.interp(q, np.arange(len(t)), fwd[sd]); k = [n for n, (a0, a1) in enumerate(st[sd])]; pl = np.array(plant[sd]); c = [(st[sd][n][0] + st[sd][n][1]) / 2 for n in k]; which = np.array([max([n for n in k if c[n] <= x], default=0) for x in q]); s = np.array([(f[y] - pl[n]) / (pl[n + 1] - pl[n]) + n if n + 1 < len(pl) else (f[y] - pl[n]) / stride + n for y, n in enumerate(which)]); pr.append(s - (0 if sd == "L" else 0)); hh.append(np.interp(q, np.arange(len(t)), X["foot" + sd][:, 2]) - zf); pp.append(np.interp(q, np.arange(len(t)), Pi) - flat); lat.append(np.interp(q, np.arange(len(t)), X["foot" + sd][:, 0] - gf(X["pelvis"][:, 0], 60)))
    base = np.floor(np.array([p[0] + .5 for p in pr])); pr = np.mean([p - o for p, o in zip(pr, base)], 0); out[sd] = dict(go=pr, up=np.mean(hh, 0), tip=np.mean(pp, 0), side=np.mean(lat, 0)); print(sd, "flat %.1f deg" % np.degrees(flat), "stands %.2f of the cycle" % (np.mean([(j - i) * dt for i, j in st[sd]]) / period))
    print("  go ", pr[::4].round(2)); print("  up ", out[sd]["up"][::4].round(3)); print("  tip", np.degrees(out[sd]["tip"][::4]).round(0)); print("  side", out[sd]["side"][::4].round(3))
np.savez("/tmp/film_gait_%s.npz" % clip, **{sd + k: v_ for sd in "LR" for k, v_ in out[sd].items()}, period=period, stride=stride)
line = np.polyfit(t, X["pelvis"][:, 0], 1); lean = lambda k, i: np.array([R.log(q)[i] for q in G[k]])
z0 = X["pelvis"][:, 2]; print("pelvis z", take(z0)[::4].round(3)); print("pelvis side", take(X["pelvis"][:, 0] - np.polyval(line, t))[::4].round(3)); along = -X["pelvis"][:, 1]; print("pelvis ahead", (take(along - speed * 0) - np.mean([along[i] for i, j in cyc]) - ph * stride)[::4].round(3))
for k in ("pelvis_R", "chest_R", "head_R"): print(k, "pitch/roll/yaw deg", *[np.degrees(take(lean(k, i)))[::8].round(1) for i in (0, 1, 2)])
for sd in "LR": h = X["hand" + sd] - X["sh" + sd]; print("hand", sd, "ahead", take(-h[:, 1])[::4].round(3), "side", take(h[:, 0])[::8].round(3), "down", take(h[:, 2])[::8].round(3))

# ---------------------------------------------------------------- made round (the end meets the beginning), both feet alike, and written down
def roll(c, k): return np.interp((np.arange(N) / N + k) % 1., np.arange(N + 1) / N, np.r_[c, c[0]])
def closed(c): return c                                                                      # (averages of whole cycles)
sh = (np.mean([(st["R"][k][0] - st["L"][k][0]) for k in range(min(len(st["L"]), len(st["R"]))) if st["R"][k][0] > st["L"][k][0]] or [np.mean([st["R"][k + 1][0] - st["L"][k][0] for k in range(len(cyc))])]) * dt / period) % 1.; print("the right foot comes %.3f of a cycle later" % sh)
gR = out["R"]["go"].copy(); gR = np.interp((np.arange(N) / N + sh) % 1., np.arange(N + 1) / N, np.r_[gR, gR[0] + 1]) + ((np.arange(N) / N + sh) >= 1) - 1; gL = out["L"]["go"]; go = (gL + gR) / 2; w = np.arange(N) / N; go = go - go[0] * (1 - w) + (1 - np.interp(1., [w[-2], w[-1], 1.], [go[-2], go[-1], 2 * go[-1] - go[-2]])) * 0; go[: int(.28 * N)] *= np.linspace(0, 1, int(.28 * N)) ** 2; go = np.clip(go, 0, 1); go = np.maximum.accumulate(go); go = go / 1.; last = go[-1]; go = np.where(w > .8, go + (w - .8) / .2 * max(0, 1 - last - .012), go)
up = (out["L"]["up"] + roll(out["R"]["up"], sh)) / 2; up -= np.median(up[int(.08 * N): int(.30 * N)]); up = np.where(w < .30, np.maximum(up, 0) * (w > .2), up); up = np.maximum(up, 0); tip = (out["L"]["tip"] + roll(out["R"]["tip"], sh)) / 2; tip = tip - np.median(tip[int(.1 * N): int(.3 * N)])
smooth = lambda c, s_=1.2: gf(np.r_[c, c, c], s_)[N:2 * N]
go = np.clip(gf(np.r_[go - 1, go, go + 1], 1.)[N:2 * N], 0, 1); up = smooth(up); tip = smooth(tip); reach = float(np.mean([plant["L"][k] - along[st["L"][k][0]] for k in range(len(cyc))])); wide = float(np.median((X["footL"] - X["footR"])[:, 0]) / 2); hip = float(take(z0).mean() - np.median([np.median(X["footL"][i:j, 2]) for i, j in st["L"]]))
fl = lambda c: smooth(c - c.mean()); ah = take(along); ah = ah - ah[0] - w * stride; g_ = dict(clip=clip, n=N, period=float(period), stride=float(stride), reach=reach, wide=wide, hip=hip, go=go.tolist(), up=up.tolist(), tip=tip.tolist(), bob=fl(take(z0)).tolist(), sway=fl(take(X["pelvis"][:, 0] - np.polyval(line, t))).tolist(), ahead=fl(ah).tolist(), **{k: [fl(take(lean(k, i))).tolist() for i in range(3)] for k in ("pelvis_R", "chest_R", "head_R")}, handL=fl(take(-(X["handL"] - X["shL"])[:, 1])).tolist(), handR=fl(take(-(X["handR"] - X["shR"])[:, 1])).tolist())
print("foot goes", go[::4].round(2), "\nup", up[::4].round(3), "\ntip", np.degrees(tip[::4]).round(0)); print("lands %.3f m ahead of the hips, feet %.3f m apart from the middle, hips %.3f above the ankle" % (reach, wide, hip)); print({k: (round(min(v_), 3), round(max(v_), 3)) for k, v_ in g_.items() if isinstance(v_, list) and not isinstance(v_[0], list)}); json.dump(g_, open(S + "/gm/proj/game/film/data/live/gait.json", "w"))
