"""every surface's light behaviour as small tables the shaders read -> data/brdf.json"""
import json, numpy as np
exec(open(__import__("os").environ["FILM_WORK"] + "/gm/tools/fit_brdf.py").read().split("if __name__")[0])
P = __import__("os").environ["FILM_WORK"] + "/gm/proj/game/film/data/"


def fit(q, i, w, tint, alb, sig, x0=(.9, .3, -.9, -.1), free_ch=False):
    R = q["R"][i]; VE, LE, PH = q["VE"], q["LE"], q["PH"]; up = LE > 0; T = []; tint, alb = np.array(tint, float), np.array(alb, float); e = []
    for j, ve in enumerate(VE):
        Y = R[j][up][:, :, 0]; L = [[dirs(ve, le, ph) for ph in PH] for le in LE[up]]; O = np.array([[[ON(*L[p][k], sig, alb[c]) for c in range(3)] for k in range(len(PH))] for p in range(len(L))])
        def f(x): m = O * alb * x[0] + np.array([[LTC(*L[p][k], np.exp(x[2]), x[3]) for k in range(len(PH))] for p in range(len(L))])[..., None] * x[1] * w * tint; return ((m - Y) / (Y.mean(1, keepdims=True) * .5 + .5 * Y + 1e-4)).ravel()
        r = least_squares(f, x0, bounds=([0, 0, -5, -5], [2, 9, 3, 5])); x0 = r.x; T.append([float(r.x[0]), float(r.x[1]), float(np.exp(r.x[2])), float(r.x[3])]); e.append(round(float(np.sqrt((r.fun ** 2).mean())), 4))
    return T, e


o = {}; mix = lambda a, b: np.array(a) * .6 + np.array(b) * .4; tint = lambda a: [min(1, c * .6 + .4) for c in a]
q = np.load(D + "gonio_daraa.npz"); o["cos"] = np.sin(np.radians(q["VE"])).tolist(); a, b = (.056, .128, .250), (.040, .097, .204); T, e = fit(q, 0, .26, tint(a), mix(a, b), .6); o["daraa"] = (np.array(T) / [.94, .94, 1, 1]).tolist(); print("daraa", e)
q = np.load(D + "gonio_hawli.npz"); a, b = (.58, .50, .37), (.49, .41, .29); T, e = fit(q, 0, .16, tint(a), mix(a, b), .6); o["hawli"] = (np.array(T) / [.78, .78, 1, 1]).tolist(); print("hawli", e)
q = np.load(D + "gonio_sand.npz"); c = np.array([.415, .2525, .1387]); o["sand"] = []; o["sand_near"] = [float(1 / (1 + (d / 2.4) ** 2)) for d in q["D"]]
for i in range(4): T, e = fit(q, i, .10, (1, 1, 1), c, .85, x0=(.95, .4, -.5, -.2)); o["sand"].append(T); print("sand", q["D"][i], e, np.round(T, 3).tolist())
q = np.load(D + "gonio_body.npz"); R = q["R"][0]; VE, LE, PH = q["VE"], q["LE"], q["PH"]; s = np.sin(np.radians(LE)); print("body pi*diffuse/cos, VE rows, LE cols (ph 90):\n", (R[:, :, 3, 0, 0] / s * np.pi).round(3), "\n dcol", R[:, 3, 3, 1].round(3).tolist(), "\n gloss VE14", R[2, :, :, 2, 0].round(4).tolist())
g = np.load(D + "gonio_sand.npz")["R"]; print("sand gloss D6 VE14", g[2, 2, :, :, 2, 0].round(4).tolist()); 
for i in (0, 1):                                      # looking down on the grains from close by the velvet term is too small to pin down: take its shape from farther off
    for j in (4, 5, 6): o["sand"][i][j] = [o["sand"][i][j][0]] + [o["sand"][2][j][1] * .5] + o["sand"][2][j][2:]
th = (np.arange(24) + .5) / 24 * np.pi / 2; ph = (np.arange(48) + .5) / 48 * np.pi * 2; TH, PH_ = np.meshgrid(th, ph, indexing="ij"); dw = np.sin(TH) * (np.pi / 48) * (2 * np.pi / 48)
def whole(T, alb, sig):
    """share of even light from all round that comes back: the plain part (times the colour) and the velvet part (times its weight)"""
    r = []
    for t, ve in zip(T, np.degrees(np.arcsin(o["cos"]))):
        v = np.array([np.cos(np.radians(ve)), 0, np.sin(np.radians(ve))]); a = b = 0.
        for i in range(24):
            for j in range(48): l = np.array([np.sin(TH[i, j]) * np.cos(PH_[i, j]), np.sin(TH[i, j]) * np.sin(PH_[i, j]), np.cos(TH[i, j])]); a += ON(v, l, sig, alb) * dw[i, j]; b += LTC(v, l, t[2], t[3]) * dw[i, j]
        r.append([a * t[0], b * t[1]])
    return r
o["daraa_soft"] = whole(o["daraa"], .1156, .6); o["hawli_soft"] = whole(o["hawli"], .464, .6); o["sand_soft"] = [whole(t, .2525, .85) for t in o["sand"]]; o["skin_soft"] = [[x, 0.] for x in (.783, .805, .842, .878, .911, .928, .932)]; print("soft", np.round(o["daraa_soft"], 3).tolist(), np.round(o["sand_soft"][3], 3).tolist())
json.dump(o, open(P + "brdf.json", "w"))
