"""What he wears under the robe when he plays: an undershirt with short sleeves, painted on his own body (in the film the robe never opens so far).
For every drawn point of his body: its place at rest, and how far inside the shirt it lies (.5 is the hem, 1/.04 a metre)     ->  data/live/shirt.buf"""
import os, sys, json, numpy as np
D = os.environ.get("DATA", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../proj/game/film/data/")); lj = json.load(open(D + "live/live.json")); bj = json.load(open(D + "boy/boy.json"))
r = np.fromfile(D + "live/skin.buf", np.float32).reshape(-1, 16)[:lj["body"]]; P = r[:, :3].astype(float); o = r[:, 11].astype(int); ids = np.stack([o % 128, (o // 128) % 128, o // 16384], 1); main = ids[np.arange(len(P)), r[:, 8:11].argmax(1)]
names = lj["bones"]; arm = np.array([n.split(".")[0] in ("shoulder01", "upperarm01", "upperarm02", "lowerarm01", "lowerarm02", "wrist") or n.startswith(("finger", "metacarpal")) for n in names])[main]
x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
u = np.clip((.02 - y) / .07, 0, 1); u = u * u * (3 - 2 * u); neck = (np.hypot(x / .068, np.maximum(1.088 - z, 0) / (.032 + .058 * u)) - 1) * .068           # the round of the neck: lower in front
sleeve = np.where(arm, .118 - ((x - .105) * .72 + (1.03 - z) * .69), 1.)
w = np.clip(.5 + np.minimum(np.minimum(neck, sleeve), z - .53) / .04, 0, 1)
c0, cn = bj["parts"]["body"]["coarse"]; f0, fn = bj["parts"]["body"]["fine"]
cs = np.fromfile(D + "boy/csr_start.buf", np.uint32); ci = np.fromfile(D + "boy/csr_i.buf", np.uint32); cw = np.fromfile(D + "boy/csr_w.buf", np.float32); out = np.zeros((fn, 4), np.float32); V = np.concatenate([P, w[:, None]], 1)
for i in range(fn):
    a, b = cs[f0 + i], cs[f0 + i + 1]; j = ci[a:b].astype(int) - c0; k = cw[a:b]
    assert (j >= 0).all() and (j < cn).all(); out[i] = (V[j] * k[:, None]).sum(0) / k.sum()
out.tofile(D + "live/shirt.buf"); q = out[:, 3] > .5; print(fn, "points,", int(q.sum()), "in the shirt; from", out[q, :3].min(0).round(3), "to", out[q, :3].max(0).round(3)); print("left bare, highest:", out[~q & (out[:, 2] > .9), :3].min(0).round(3), out[~q, :3].max(0).round(3))
if len(sys.argv) > 1:
    import cv2
    im = np.zeros((700, 1500, 3), np.uint8)
    for s, (u, sg) in enumerate(((0, 1), (0, -1), (1, 1))):
        d = out[:, 1] * -sg if u == 0 else out[:, 0]; e = np.argsort(d)
        for i in e:
            px = int(250 + s * 500 + out[i, u] * 560); py = int(690 - out[i, 2] * 600); t = (d[i] - d.min()) / (np.ptp(d)); c = np.array([150, 90, 50] if out[i, 3] > .5 else [90, 130, 200]) * (.35 + .65 * t); cv2.circle(im, (px, py), 2, c.tolist(), -1)
    cv2.imwrite(sys.argv[1], im)
