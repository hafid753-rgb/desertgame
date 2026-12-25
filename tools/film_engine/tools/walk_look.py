"""stick figures of the engine's walk, and what is wrong with it: walk_look.py walk.bin out.jpg first last step [side|back] [fps]"""
import os, sys, json, numpy as np, cv2
S = os.environ["FILM_WORK"]; m = json.load(open(S + "/gm/proj/game/film/data/live/live.json")); names = m["bones"]; ix = {n: i for i, n in enumerate(names)}
b = open(sys.argv[1], "rb").read(); n, k = np.frombuffer(b[:8], np.int32); w = k * 3 + 14 + 16; a = np.frombuffer(b[8:], np.float32).reshape(-1, w)[:n]; X = a[:, :k * 3].reshape(-1, k, 3); s = a[:, k * 3:]; fps = float(sys.argv[7]) if len(sys.argv) > 7 else 60.
C = [("root", "spine05"), ("spine05", "spine04"), ("spine04", "spine03"), ("spine03", "spine02"), ("spine02", "spine01"), ("spine01", "neck01"), ("neck01", "neck02"), ("neck02", "neck03"), ("neck03", "head")]
L = [("upperarm01", "lowerarm01"), ("lowerarm01", "wrist"), ("wrist", "finger3-1"), ("upperleg01", "lowerleg01"), ("lowerleg01", "foot"), ("foot", "toe1-1"), ("toe1-1", "toe1-2")]
def draw(im, i, o, px, view):
    h = s[i, 8]; c = s[i, 6:8]; ax = np.array([np.sin(h), -np.cos(h)]) if view == "side" else -np.array([np.cos(h), np.sin(h)]); f = lambda p: (int(o[0] + ((p[:2] - c) @ ax) * px), int(o[1] - (p[2] - s[i, 12]) * px))
    line = lambda p, q, col, t=2: cv2.line(im, f(p), f(q), col, t, cv2.LINE_AA)
    for p, q in L[:3]: line(X[i, ix[p + ".R"]], X[i, ix[q + ".R"]], (90, 90, 220)) if view == "side" else None
    for p, q in L[3:]: line(X[i, ix[p + ".R"]], X[i, ix[q + ".R"]], (90, 90, 220))
    for p, q in C: line(X[i, ix[p]], X[i, ix[q]], (230, 230, 230), 3)
    for p, q in L: line(X[i, ix[p + ".L"]], X[i, ix[q + ".L"]], (90, 220, 120))
    if view != "side":
        for p, q in L[:3]: line(X[i, ix[p + ".R"]], X[i, ix[q + ".R"]], (90, 90, 220))
    line(X[i, ix["upperarm01.L"]], X[i, ix["upperarm01.R"]], (160, 160, 160)); line(X[i, ix["upperleg01.L"]], X[i, ix["upperleg01.R"]], (160, 160, 160)); line(s[i, 0:3], s[i, 3:6], (255, 200, 90)); cv2.circle(im, f(X[i, ix["head"]] + [0, 0, .09]), int(.11 * px), (230, 230, 230), 1, cv2.LINE_AA)
    for q, col in ((14, (90, 220, 120)), (22, (90, 90, 220))): g = s[i, q:q + 3].copy(); g[2] = s[i, q + 3]; g0 = f(g + np.array([*ax, 0]) * .15); g1 = f(g - np.array([*ax, 0]) * .15); cv2.line(im, g0, g1, col, 1)
if __name__ == "__main__":
    i0, i1, st = int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]); view = sys.argv[6] if len(sys.argv) > 6 else "side"; fr = list(range(i0, i1, st)); cols = 10; W, H, px = 190, 300, 170; rows = (len(fr) + cols - 1) // cols; im = np.full((rows * H, cols * W, 3), 25, np.uint8)
    for j, i in enumerate(fr): o = (j % cols * W + W // 2, j // cols * H + H - 40); draw(im, i, o, px, view); cv2.putText(im, "%d %.2f" % (i, s[i, 9] % 1), (j % cols * W + 6, j // cols * H + 16), 0, .42, (200, 200, 200), 1, cv2.LINE_AA)
    cv2.imwrite(sys.argv[2], im)
    # numbers
    t = np.arange(n) / fps; v = s[:, 11]; print("speed", v[::30].round(2)); print("steps come down at", t[s[:, 13] > 0].round(2))
    for sd, q in (("L", 14), ("R", 22)):
        f = X[:, ix["foot." + sd]]; toe = X[:, ix["toe1-1." + sd]]; down = s[:, q + 4] == 0; sl = np.linalg.norm(np.diff(f, axis=0), axis=1); print(sd, "ankle slides while it stands: worst %.2f mm a picture" % (sl[down[1:] & down[:-1]].max() * 1000), "| ankle off its target: worst %.1f mm (standing %.1f)" % (np.linalg.norm(f - s[:, q:q + 3], axis=1).max() * 1000, np.linalg.norm(f - s[:, q:q + 3], axis=1)[down].max() * 1000)); l = np.linalg.norm(f - X[:, ix["upperleg01." + sd]], axis=1) / sum(m["limb"]["leg" + sd]); kn = X[:, ix["lowerleg01." + sd]]; print("   leg as long as it goes: %.3f..%.3f; most stretched at %.2f s" % (l.min(), l.max(), t[l.argmax()])); ac = np.linalg.norm(np.diff(kn, 2, axis=0), axis=1) * fps * fps; print("   knee's hardest jerk %.0f m/s2 at %.2f s; ankle's %.0f at %.2f" % (ac.max(), t[ac.argmax() + 1], (np.linalg.norm(np.diff(f, 2, axis=0), axis=1) * fps * fps).max(), t[np.linalg.norm(np.diff(f, 2, axis=0), axis=1).argmax() + 1])); hd = X[:, ix["wrist." + sd]]; print("   hand off its target %.1f mm; hardest jerk %.0f m/s2" % (np.linalg.norm(hd - s[:, q + 5:q + 8], axis=1).max() * 1000, (np.linalg.norm(np.diff(hd, 2, axis=0), axis=1) * fps * fps).max()))
    r = X[:, ix["root"]]; print("hips over the ground", (r[:, 2] - s[:, 12])[::30].round(3)); ac = np.linalg.norm(np.diff(X[:, ix["head"]], 2, axis=0), axis=1) * fps * fps; print("head's hardest jerk %.1f m/s2 at %.2f s; hips' %.1f at %.2f" % (ac.max(), t[ac.argmax() + 1], (np.linalg.norm(np.diff(r, 2, axis=0), axis=1) * fps * fps).max(), t[np.linalg.norm(np.diff(r, 2, axis=0), axis=1).argmax() + 1]))
    if len(sys.argv) > 8:
        c = np.full((420, 1500, 3), 25, np.uint8); u = lambda f, lo, hi: [np.array([[int(20 + i / n * 1460), int(400 - (f[i] - lo) / (hi - lo) * 380)] for i in range(len(f))])]
        cv2.polylines(c, u(r[:, 2] - np.interp(t, t[::1], s[:, 12]), .5, .75), False, (90, 220, 220), 2); cv2.polylines(c, u(X[:, ix["foot.L"], 2] - s[:, 12], -.4, .4), False, (90, 220, 120), 1); cv2.polylines(c, u(X[:, ix["foot.R"], 2] - s[:, 12], -.4, .4), False, (90, 90, 220), 1); a_ = np.gradient(np.gradient(r[:, 2], t), t); cv2.polylines(c, u(np.clip(a_, -20, 20), -20, 20), False, (200, 120, 200), 1)
        for q in t[s[:, 13] > 0]: cv2.line(c, (int(20 + q * fps / n * 1460), 0), (int(20 + q * fps / n * 1460), 420), (70, 70, 70), 1)
        cv2.imwrite(sys.argv[8], c)
