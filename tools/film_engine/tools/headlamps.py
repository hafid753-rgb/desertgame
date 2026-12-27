"""his head, lamp by lamp: film with all 60,000 hairs (head_ref.py) against the game's dbg=11 pictures (skin red, skin blue, light of the hair)
headlamps.py film-name game-prefix [lamps] -> blocks of 6 x 6 pixels, thousandths"""
import sys, numpy as np
np.set_printoptions(linewidth=250, precision=2, suppress=True); from headcmp import load, raw
name, pre = sys.argv[1:3]; lamps = sys.argv[3].split(",") if len(sys.argv) > 3 else ["sky", "moon", "fill", "fire"]; ix = load(name, "all")["ix.V"]; h = (np.abs(ix - 2) < .01) | (np.abs(ix - 1) < .01); y, x = np.where(h); y0, y1, x0, x1 = y.min(), y.max() + 1, x.min(), x.max() + 1; B = 6 if x1 - x0 < 75 else 10; full = "full" in sys.argv
def blocks(v): return np.array([[v[yy:yy + B, xx:xx + B][h[yy:yy + B, xx:xx + B]].mean() if h[yy:yy + B, xx:xx + B].sum() > B * B * .5 else np.nan for xx in range(x0, x1, B)] for yy in range(y0, y1, B)])
for l in lamps:
    d = load(name, l); D = (d["dcol"] * d["dlight"])[..., :3]; G = d["glossd"][..., :3].mean(-1); hair = np.abs(ix - 2) < .01; a = raw(pre + l); print("=====", l, "whole head: skin red film %.3f game %.3f (%.2f) | skin blue %.3f %.3f (%.2f) | hair %.3f %.3f (%.2f)" % sum([(p[h].mean() * 1e3, q[h].mean() * 1e3, q[h].mean() / max(p[h].mean(), 1e-9)) for p, q in ((D[..., 0], a[..., 0]), (D[..., 2], a[..., 1]), (G, a[..., 2]))], ()))
    for n, p, q in (("skin red", D[..., 0], a[..., 0]), ("skin blue", D[..., 2], a[..., 1]), ("hair", G, a[..., 2])):
        rw = lambda v: np.array([v[yy:yy + B, x0:x1][h[yy:yy + B, x0:x1]].mean() * 1e3 if h[yy:yy + B, x0:x1].sum() > 20 else np.nan for yy in range(y0, y1, B)])
        if not full: print("  %-9s by height, film %s\n  %-9s            game %s" % (n, rw(p).round(2), "", rw(q).round(2))); continue
        P, Q = blocks(p * 1e3), blocks(q * 1e3)
        if full: print(n, "film | game\n", np.concatenate([P, np.full((len(P), 1), np.nan), Q], 1))
        else: r = lambda m: np.nanmean(m, 1); print("  %-9s by height, film %s\n  %-9s            game %s" % (n, r(P).round(2), "", r(Q).round(2)))
