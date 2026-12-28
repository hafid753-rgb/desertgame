"""Which paint must a wall have in the game to look, beside a white wall, as it
does on a photograph? The game's sun is low and golden and its picture has a
curve of its own: a terracotta wall with the paint of the real one came out
orange and nearly as bright as the white one beside it. So this is measured:

1. python3 tools/town/tone.py patches <folder>       125 paints on one wall (a row for row.gd)
2. godot --path . -s tools/town/row.gd -- <pictures> <folder> "12.5,5.5,-16.5,12.5,5.5,0,50"
3. python3 tools/town/tone.py solve <picture>.png    looks for the paint that gives the photographs' colour, for every
   paint of study.py, and writes the rule through all of them to tone.json: log(paint / white) = M log(real paint / white)

To be done again when the light, the picture's curve (look.gd) or the walls' shader change."""
import json
import os
import sys

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
LEVELS = [0.03, 0.12, 0.30, 0.55, 0.86]
WHITE = 'f3efe6'                                            # what the photographs' white walls are painted with
HALF = 0.65                                                 # so much of the way: the rest is the evening's own colour


def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(l):
    return np.where(l <= 0.0031308, l * 12.92, 1.055 * np.maximum(l, 1e-9) ** (1 / 2.4) - 0.055)


def hexa(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255


def tone(h, k=1.0):
    """The paint (0..1, as on a screen) for a real one; k: how much of the way."""
    p = np.maximum(lin(hexa(h) if isinstance(h, str) else h), 0.004)
    w = lin(hexa(WHITE))
    M = np.array(json.load(open(os.path.join(here, 'tone.json')))) if tone.M is None else tone.M
    tone.M = M
    q = np.log(p / w)
    return srgb(np.clip(w * np.exp((1 - HALF * k) * q + HALF * k * (M @ q)), 0.004, 0.95))


tone.M = None


def patches(out):
    sys.path[:0] = [here, os.path.join(here, '../ruins')]
    import blocks
    from shape import Out
    o = Out()
    for i in range(125):
        x, y = i % 25, 3.0 + i // 25
        c = srgb(np.array([LEVELS[i // 25], LEVELS[(i // 5) % 5], LEVELS[i % 5]]))
        o.add('Wall', [[x, y, 0], [x + 1, y, 0], [x + 1, y + 1, 0], [x, y + 1, 0]], [0, 0, -1], [[0, 2, 1], [0, 3, 2]], [[1, 2.5], [0, 2.5], [0, 3.5], [1, 3.5]], (*c, 0.4), (20, 77, 0, 0), [-1, 0, 0])
    o.add('Floor', [[-1, 0, -1], [-1, 0, 0], [0, 0, 0], [0, 0, -1]], [0, 1, 0], [[0, 1, 2], [0, 2, 3]], [[0, 0], [0, 1], [1, 1], [1, 0]], (1, 1, 1, 1), (160, 0, 0, 0), [1, 0, 0])
    os.makedirs(out, exist_ok=True)
    blocks.write(out + '/00_open.ruin', o, dict(props=[], doors=[], loot=[], rooms=[]), None, None)
    open(out + '/row.txt', 'w').write('0 1')


def solve(picture):
    from PIL import Image
    from scipy.interpolate import RegularGridInterpolator
    from scipy.optimize import minimize
    import study
    im = np.asarray(Image.open(picture).convert('RGB')).astype(float) / 255
    H, W_ = im.shape[:2]
    f = H / 2 / np.tan(np.radians(25.0)) / 16.5
    D = np.zeros((5, 5, 5, 3))
    for i in range(125):
        x, y = W_ / 2 - (i % 25 + 0.5 - 12.5) * f, H / 2 - (3.5 + i // 25 - 5.5) * f
        w = int(f * 0.36)
        D[i // 25, (i // 5) % 5, i % 5] = im[int(y - w):int(y + w), int(x - w):int(x + w)].reshape(-1, 3).mean(0)
    g = [RegularGridInterpolator((np.log(LEVELS),) * 3, D[..., c], bounds_error=False, fill_value=None) for c in range(3)]
    show = lambda p: np.array([q(np.log(np.clip(p, 0.012, 0.95)))[0] for q in g])
    white = lin(hexa(WHITE))
    A, B = [], []
    names = sorted({h for fam in study.FAMILIES.values() for k in ('paint', 'trim') for h in fam[k]})
    for h in names:
        p = lin(hexa(h))
        want = show(white) * (hexa(h) / hexa(WHITE))
        r = minimize(lambda q: ((show(np.exp(q)) - want) ** 2).sum() + 0.0006 * ((q - np.log(p)) ** 2).sum(), np.log(p * 0.7), method='Nelder-Mead', options=dict(maxiter=600, xatol=1e-3, fatol=1e-7))
        q = np.clip(np.exp(r.x), 0.012, 0.95)
        if q.min() > 0.0125:
            A.append(np.log(p / white))
            B.append(np.log(q / white))
    M = np.linalg.lstsq(np.array(A), np.array(B), rcond=None)[0].T
    open(os.path.join(here, 'tone.json'), 'w').write(json.dumps(M.round(4).tolist()) + '\n')
    tone.M = M
    print('M =', M.round(3).tolist(), 'missed by', np.sqrt(np.mean((np.array(A) @ M.T - np.array(B)) ** 2)).round(3))
    i255 = lambda a: tuple(int(v) for v in np.round(a * 255))
    for h in names:
        print(h, 'on the photograph beside white', i255(show(white) * hexa(h) / hexa(WHITE)), 'with its own paint', i255(show(lin(hexa(h)))), 'with', ''.join('%02x' % v for v in i255(tone(h))), i255(show(lin(tone(h)))))


if __name__ == '__main__':
    dict(patches=patches, solve=solve)[sys.argv[1]](sys.argv[2])
