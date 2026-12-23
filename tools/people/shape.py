"""Their heads on the scavenger's body: python3 shape.py <scavenger pipeline dir> [who ...] [look] -> <dir>/work/p_<who>.npy {V, J}"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN)
from lib import *
import face as FACE, fit as FIT
from cast import PEOPLE
who = [a for a in sys.argv[2:] if a in PEOPLE] or list(PEOPLE); f0 = np.load('work/fit.npy', allow_pickle=True).item(); L3 = lambda *a: np.array(a, float); BODY = ('Body_ReomMuscle', 'Body_ReomFat', 'Shoulders_', 'Arms_', 'Hands_', 'Torso_', 'Legs_', 'Neck_')


def head(d):
    W = {k: v for k, v in FACE.W.items() if k.startswith(BODY)}; W.update(d['face']); V = shape(W); J = joints(V); e, ch = J['eye.L_head'], J['chin_head']; r = np.random.default_rng(d['seed']); old = d['skin']['age']
    brush(V, L3(.043, e[1] + .012, e[2] - .062), (.026, .034, .030), (-.75, .62, 0), .0030 + .0014 * old); brush(V, L3(.029, e[1] - .008, e[2] - .058), (.009, .016, .018), (-.35, .9, 0), .0008 + .0014 * old); brush(V, L3(0, e[1] - .030, e[2] - .012), (.010, .020, .012), (0, -1, .1), .0016 * r.uniform(-.4, 1.2), False)
    q = V - e * [0, 1, 1]; f = np.clip((V[:, 2] - (ch[2] - .02)) / .05, 0, 1)
    for k in range(6): a = r.normal(size=3); a /= np.linalg.norm(a); ph = r.uniform(0, 6.28); n = r.normal(size=3); n /= np.linalg.norm(n); V += (np.sin(q @ a * 6.283 / r.uniform(.08, .16) + ph) * f)[:, None] * n * .00065
    return V


if __name__ == '__main__':
    R = reom(); got = {}
    for n in who:
        a = FIT.fit(head(PEOPLE[n])); m = np.clip((f0['V'][:, 2] - 1.50) / .055, 0, 1); m = (m * m * (3 - 2 * m)) * (np.abs(f0['V'][:, 0]) < .16); V = f0['V'] + (a['V'] - f0['V']) * m[:, None]; np.save('work/p_%s.npy' % n, dict(V=V, J=joints(V)), allow_pickle=True); got[n] = V; print('>>', n, 'top', V[:, 2].max().round(3), 'eye', joints(V)['eye.L_head'].round(3), flush=True)
    if 'look' in sys.argv:
        clear(); import view; hdF = [q for q, m in zip(R['F'], R['mi']) if m in (0, 3, 4)]
        for i, (n, V) in enumerate(got.items()): o = view.mesh(n, V + [i * .32, 0, 0], [q for q in hdF if V[q].mean(0)[2] > 1.45 and abs(V[q].mean(0)[0]) < .14], (.55, .40, .30, 1)); s = o.modifiers.new('s', 'SUBSURF'); s.render_levels = 1
        fs = view.shots('/tmp/ps', [(0, 1.68, .32 * len(got))], (300 * len(got), 420)); sheet(fs, '/tmp/ps_heads.jpg', 1)
