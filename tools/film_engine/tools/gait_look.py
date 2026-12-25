"""which of the free walking clips suits him: speed, step, how upright, how the arms go"""
import sys, glob, os, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); import rig as R, mocap, bvh
mocap.C = S + "/cmuw/"; rg = R.Rig()
for p in sorted(glob.glob(S + "/cmuw/*.bvh")):
    n = os.path.basename(p)[:-4]; b = bvh.read(p); T = len(b["M"]) * b["dt"]
    try: m = mocap.load(n, 0, T, rg=rg, tref=T * .5)
    except Exception as e: print(n, "?", e); continue
    P, L, Q = m["pelvis"], m["footL"], m["footR"]; d = P[-1] - P[0]; path = np.linalg.norm(np.diff(P[::12, :2], axis=0), axis=1).sum(); sp = path / T; f = unit = d[:2] / max(np.linalg.norm(d[:2]), 1e-9); a = (L - P)[:, :2] @ f; r = (Q - P)[:, :2] @ f; s = a - r; z = np.where((s[1:] > 0) != (s[:-1] > 0))[0]; up = lambda k: np.degrees(np.arctan2(-m[k][:, 1, 2], m[k][:, 2, 2])); st = np.diff(z) * b["dt"]
    print("%s %5.1f s  %.2f m/s  straight %.2f  half-steps %d of %.2f s  step %.2f m  pelvis z %.3f +- %.3f  toe lift L %.3f R %.3f  hands swing L %.2f R %.2f  chest %4.0f" % (n, T, sp, np.linalg.norm(d[:2]) / max(path, 1e-9), len(z), np.median(st) if len(st) else 0, sp * (np.median(st) if len(st) else 0), P[:, 2].mean(), P[:, 2].std(), np.ptp(m["footL"][:, 2]), np.ptp(m["footR"][:, 2]), np.ptp((m["handL"] - P)[:, :2] @ f), np.ptp((m["handR"] - P)[:, :2] @ f), np.median(up("chest_R"))))
