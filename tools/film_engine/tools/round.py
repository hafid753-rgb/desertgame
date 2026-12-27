"""eighteen engine pictures round the sword -> two maps by direction, of the far desert that steel mirrors: round.tex (its light by moon and sky; a: how much of it is desert), round_n.tex (which way it faces x, y; how dark it is with distance). round.py [run]"""
import sys, struct, subprocess, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw, S
D = {0: "", 4: "k", 5: "n"}
if "run" in sys.argv:
    import os
    for k, n in D.items():
        for i in range(6): subprocess.run([S + "/gm/run.sh", S + "/gm/out/face%d%s" % (i, n), "face=%d" % i, "dbg=%d" % k], env=dict(os.environ, SCENE="round", LIMIT="200"), check=True)
W, H = 512, 256; u, v = np.meshgrid((np.arange(W) + .5) / W * 2 * np.pi, (.5 - (np.arange(H) + .5) / H) * np.pi); f = np.stack([np.cos(v) * np.cos(u), np.cos(v) * np.sin(u), np.sin(v)], -1); d = np.stack([f[..., 0], f[..., 2], -f[..., 1]], -1); out = {}
for g, name in D.items():
    o = np.zeros((H, W, 4), np.float32); best = np.full((H, W), -1.)
    for i, q in enumerate(((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))):
        q = np.array(q, float); up = np.array([0, 0, -1.]) if abs(q[1]) > .5 else np.array([0, 1., 0]); r = np.cross(q, up); r /= np.linalg.norm(r); up = np.cross(r, q); a = raw(S + "/gm/out/face%d%s" % (i, name)); n = a.shape[0]; z = d @ q; k = z > best; z_ = np.maximum(z, 1e-6); x = (d @ r / z_ + 1) * n / 2 - .5; y = (1 - d @ up / z_) * n / 2 - .5; s = cv2.remap(a, x.astype(np.float32), y.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE); o[k] = s[k]; best = np.maximum(best, z)
    out[g] = o
def put(n, a): b = open(S + "/gm/proj/game/film/data/%s.tex" % n, "wb"); b.write(struct.pack("<III", W, H, a.shape[-1])); a.astype(np.float16).tofile(b); b.close()
put("round", out[0]); c = np.maximum(out[5][..., 3:], 1e-3); n = np.clip(out[5][..., :3] / c * 2 - 1, -1, 1); k = out[4][..., :1] / np.maximum(out[4][..., 3:], 1e-3); m = np.concatenate([n[..., :2], k, np.ones_like(k)], -1)
for y in range(H - 2, -1, -1): e = out[5][y, :, 3] < .05; m[y][e] = m[y + 1][e]                       # above the skyline: go on as just below it, so that the edge does not fade
put("round_n", m); print("desert share by height", out[0][::32, :, 3].mean(1).round(2), "| 2.5 down, east: light", out[0][int((.5 + 2.5 / 180.) * H), W // 2, :3].round(4), "facing", n[int((.5 + 2.5 / 180.) * H), W // 2].round(2), "dark", k[int((.5 + 2.5 / 180.) * H), W // 2].round(3))
