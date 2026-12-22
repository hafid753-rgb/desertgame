"""his head only, one lamp at a time: light of the skin under the hair and light of the hair itself, film (all 60,000 hairs, head_ref.py) against the game
headcmp.py film-name lamp game-skin-raw game-hair-raw [c]    prints blocks of 6 x 6 pixels, thousandths"""
import sys, numpy as np, OpenEXR
np.set_printoptions(linewidth=230, precision=2, suppress=True)
S = __import__("os").environ["FILM_WORK"] + ""; sys.path.insert(0, S + "/gm/tools"); from cmp import raw


def ref(p):
    e = OpenEXR.File(p); o = {}
    for q in e.parts:
        for n, c in q.channels.items():
            k = n.rsplit(".", 1)[0] if n.endswith((".RGBA", ".RGB")) else n; o[n if n.endswith(".V") else k.split(".")[-1] if k.split(".")[-1] not in ("RGBA", "RGB") else k] = c.pixels
    return o


def load(name, lamp):
    import cmp as C; keep = C.S; e = OpenEXR.File(S + "/gm/ref/%s_%s.exr" % (name, lamp)); o = {}
    for q in e.parts:
        for n, c in q.channels.items(): o[n.replace(".RGBA", "").replace(".RGB", "")] = np.array(c.pixels, np.float32)
    return o


if __name__ == "__main__":
    name, lamp, pa, pg = sys.argv[1:5]; d = load(name, lamp); base = load(name, "all"); ix = base["ix.V"]
    D = (d["dcol"] * d["dlight"])[..., :3]; G = d["glossd"][..., :3]; a = raw(pa)[..., :3]; g = raw(pg)[..., :3]; h = (np.abs(ix - 2) < .01) | (np.abs(ix - 1) < .01); y, x = np.where(h); y0, y1, x0, x1 = y.min(), y.max() + 1, x.min(), x.max() + 1; print(name, lamp, "head", y0, y1, x0, x1); B = 6
    def blocks(v):
        r = []
        for yy in range(y0, y1, B): r.append([v[yy:yy + B, xx:xx + B][h[yy:yy + B, xx:xx + B]].mean() if h[yy:yy + B, xx:xx + B].sum() > B * B * .5 else np.nan for xx in range(x0, x1, B)])
        return np.array(r)
    c = (np.abs(ix - 1) < .01) * 1.; top = h.copy(); print("scalp share (film)\n", blocks(c))
    for k, n in ((0, "red"), (2, "blue")):
        A, Bk, C_, E = [blocks(v[..., k] * 1000) for v in (D, a, G, g)]
        print("%s: skin film | game\n" % n, np.concatenate([A, np.full((len(A), 1), np.nan), Bk], 1)); print("%s: hair film | game\n" % n, np.concatenate([C_, np.full((len(A), 1), np.nan), E], 1)); print("whole head %s: skin film %.3f game %.3f (%.2f)   hair film %.3f game %.3f (%.2f)" % (n, D[h][:, k].mean() * 1000, a[h][:, k].mean() * 1000, a[h][:, k].mean() / max(D[h][:, k].mean(), 1e-9), G[h][:, k].mean() * 1000, g[h][:, k].mean() * 1000, g[h][:, k].mean() / max(G[h][:, k].mean(), 1e-9)))
