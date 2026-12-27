"""how the film's skin takes one lamp (moon alone), by how it faces the lamp, from its own pixels: head and hands apart, against the game.   skinfit.py film-name"""
import sys, numpy as np
np.set_printoptions(linewidth=200, precision=3, suppress=True); from headcmp import load, raw, S
name = sys.argv[1]; sys.path.insert(0, S + "/tz/src"); import light
d = load(name, "moon"); ix = load(name, "all")["ix.V"]; E = np.array([.42, .64, 1.]) * .72 / np.pi; n = raw(S + "/gm/out/live/N5")[..., :3] * 2 - 1; ln = np.linalg.norm(n, axis=-1, keepdims=True); ok = np.abs(ln[..., 0] - 1) < .05; n = n / np.maximum(ln, 1e-6); nl = n @ light.dirn(60, 23); got = raw(S + "/gm/out/live/N6")[..., 0]; col = raw(S + "/gm/out/live/N1")[..., :3]; mine = raw(S + "/gm/out/live/N2")[..., :3]; D = (d["dcol"] * d["dlight"])[..., :3]; dc = d["dcol"][..., :3]
for k, nm in ((1, "head"), (6, "hands, feet")):
    m = (np.abs(ix - k) < .01) & ok & (col.sum(-1) > .02); e = m.copy()
    for a in (0, 1):
        for s in (1, -1): e &= np.roll(m, s, a)
    print("==", nm, "pixels", e.sum(), "colour film", dc[e].mean(0), "game", col[e].mean(0), "ratio", (col[e].mean(0) / dc[e].mean(0)).round(2))
    print("  nl         px  lit   film light/(E/pi)          per colour of game    | game")
    for a in np.arange(-.5, 1., .1):
        q = e & (nl >= a) & (nl < a + .1)
        if q.sum() < 12: continue
        print("  %5.2f..%4.2f %4d %.2f  %s   %s | %s" % (a, a + .1, q.sum(), got[q].mean(), (d["dlight"][..., :3][q].mean(0) / E), D[q].mean(0) / E / np.maximum(col[q].mean(0), 1e-6), mine[q].mean(0) / E / np.maximum(col[q].mean(0), 1e-6)))
