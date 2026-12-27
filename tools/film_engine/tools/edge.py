"""how soft edges are: film against game pictures.  edge.py frame raw...   (the far skyline: 10-90 % width in pixels, and the mean profile)"""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw, film
f = int(sys.argv[1]); d = film(f); T = (d["dcol"] * d["dlight"] + d["glossd"] + d["emit"])[..., :3].sum(-1); ix = d["ix.V"]; H, W = T.shape
sky = np.abs(ix) < .01; top = np.where((~sky).any(0), (~sky).argmax(0), -1)                          # first row that is not sky, per column
cols = [x for x in range(8, W - 8) if top[x] > 12 and top[x] < H - 12 and abs(ix[top[x], x] - 4) < .01 and np.abs(ix[top[x]:top[x] + 8, x] - 4).max() < .01 and abs(int(top[x + 3]) - int(top[x - 3])) <= 1]
def prof(A, n=6):
    P = []
    for x in cols:
        y = top[x]; s = A[y - 8:y + 9, x]; hi = np.median(s[-6:]); lo = np.median(s[:5])
        if hi - lo < 1e-3: continue
        q = (s - lo) / (hi - lo); c = np.where((q[:-1] < .5) & (q[1:] >= .5))[0]
        if len(c) == 0: continue
        c = c[0]; u = c + (.5 - q[c]) / (q[c + 1] - q[c]); g = np.arange(-n, n + .01, .25) + u; P.append(np.interp(g, np.arange(len(q)), q))
    P = np.array(P); m = np.median(P, 0); g = np.arange(-n, n + .01, .25); a, b = np.interp([.1, .9], np.maximum.accumulate(m), g); return len(P), b - a, m
print(len(cols), "columns"); r = [("film", T)] + [(p.rsplit("/", 1)[-1], raw(p)[..., :3].sum(-1)) for p in sys.argv[2:]]
for n, A in r: k, w, m = prof(A); print("%-14s n %4d  10-90%% width %.2f px  " % (n, k, w), m[12:37:2].round(2))
