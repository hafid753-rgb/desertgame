"""Measures his eyes in every light, after the grade, and writes the factors that bring them to the clip's colours.
usage: eyecal.py [rounds] [W] [SPP]"""
import sys, json, os, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); D = __file__.rsplit("/", 2)[0]
import film, comp, eyelook as EL, tone, mathutils, head_bl as H
N = int(sys.argv[1]) if len(sys.argv) > 1 else 2; W = int(sys.argv[2]) if len(sys.argv) > 2 else 1920; SPP = int(sys.argv[3]) if len(sys.argv) > 3 else 12
FR = {"flash_m": 36, "pearl_m": 47, "ice_m": 71, "midnight_m": 87, "violet": 114, "rose": 133, "gold": 149, "ember": 159, "flash": 183, "dim": 203, "pearl": 232, "cool": 268}
ONLY = [q for q in sys.argv[4:]]; FR = {k: v for k, v in FR.items() if not ONLY or k in ONLY}
F = film.Film("face", W, SPP, hair=4000, fuzz=0, mblur=False); sc = F.sc; r = sc.render; H_ = r.resolution_y; path = D + "/cache/eye/cal.json"; cal = json.load(open(path)) if os.path.exists(path) else {}
def place(e):
    cv = F.camview; E = F.head.eyes[e]; m = sc.objects["HEAD"].matrix_world; q = E.c + E.axis() * (E.zl - .05); w = np.array(m @ mathutils.Vector(H.B(q).tolist())); v = cv["R"].T @ (w - cv["c"]); fo = cv["lens"] / 36 * W; return -v[0] / v[2] * fo + W / 2, v[1] / v[2] * fo + H_ / 2, .00575 * F.S_ / .01 / -v[2] * fo
def norm(img, cx, cy, R, n=300): X, Y = np.meshgrid(np.linspace(-2, 2, n), np.linspace(-1.2, 1.2, int(n * .6))); return cv2.remap(img, (cx + X * R).astype(np.float32), (cy + Y * R).astype(np.float32), cv2.INTER_AREA if R > 75 else cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE), X, -Y
for it in range(N):
    for st, f in FR.items():
        s = st.split("_")[0]; EL.CAL = cal; F.frame(f); P = {e: place(e) for e in "RL"}; x0 = max(min(p[0] - 2.6 * p[2] for p in P.values()), 0); x1 = min(max(p[0] + 2.6 * p[2] for p in P.values()), W); y0 = max(min(p[1] - 1.7 * p[2] for p in P.values()), 0); y1 = min(max(p[1] + 1.7 * p[2] for p in P.values()), H_)
        r.use_border = True; r.use_crop_to_border = False; r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0 / W, x1 / W, 1 - y1 / H_, 1 - y0 / H_; p = D + "/out/cal.exr"; F.render(f, p); img = (np.clip(comp.finish_face(p, f), 0, 1) * 255).astype(np.float32); line = "%d %-10s" % (it, st)
        for e, side in (("R", "near"), ("L", "far")):
            a, X, Y = norm(img, *P[e]); R = np.hypot(X, Y); T = EL.L[s][side]; pu = EL.dynamics(f / 24.)[0]; med = lambda m: np.median(a[m], 0) if m.sum() > 20 else None; q = pu + (1 - pu) * EL.RHO; C = cal.setdefault(st, {}).setdefault(side, {})
            for k, m, tg in (("iris", (R > q[2]) & (R < q[4]) & (Y < .15), np.mean(T["iris"][2:5], 0)), ("scl", (abs(Y + .02) < .22) & (R > 1.28) & (R < 1.62) & ((X < 0) if side == "near" else (X > 0)), (lambda z: z * .72 + z.mean() * np.array([1.012, 1., .988]) * .28)(np.array(T["scl"][0 if side == "near" else 1], float))), ("pup", (R < pu * .8) & (Y < -.12), np.array(T["pup"]) * .74)):
                v = med(m)
                if v is None or (k == "pup" and s == "flash"): continue
                k0 = np.array(C.get(k, [1.] * 3)); g = np.clip((tone.inv(np.round(tg)) + 2e-5) / (tone.inv(np.round(np.maximum(v, 3))) + 2e-5), .25, 3.) if k != "pup" else np.maximum(1 + (tone.inv(np.round(tg)) - tone.inv(np.round(np.maximum(v, 3)))) / np.maximum(tone.inv(T["pup"]) * k0, 1e-5), .1); C[k] = [float(z) for z in np.clip(k0 * g ** .9, .06, 6.)]; line += "  %s %s %s/%s" % (side[0], k, " ".join("%3d" % z for z in v), " ".join("%3d" % z for z in tg))
        print(line, flush=True); json.dump(cal, open(path, "w"))
