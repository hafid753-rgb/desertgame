"""The leather holster for AGLS's pistols, modelled round the gun's own frame
(barrel +Z, sights +Y, his body on +X when it hangs on the right hip): a moulded
pouch open at the back, stitched along the bottom, a plate and two loops up to
the belt, a thumb strap over the hammer. -> game/art/shooter/holster.glb and its
leather (Poly Haven brown_leather, CC0) at 512 px.
Usage: python3 holster.py <clone of zuujis-cc0/polyhaven-textures-textiles-and-leather>"""
import os, sys
import numpy as np
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import kit
OUT = os.path.join(here, '../../game/art/shooter/')
kit.TILE.update(leather=0.16, brass=1.0, thread=1.0)
m = kit.Mesh('holster')


def ring(z, y0, y1, hw, n=28, r=0.35):
    """A rounded box section at z, from y0 (under the frame) to y1 (over the slide)."""
    a = np.linspace(0, 2 * np.pi, n, endpoint=False); e = 0.42
    c, s = np.cos(a), np.sin(a); x = np.sign(c) * np.abs(c) ** e * hw; y = np.sign(s) * np.abs(s) ** e
    return np.stack([x, (y0 + y1) / 2 + y * (y1 - y0) / 2, np.full(n, z)], 1)


SECT = [(0.028, 0.012, 0.0905, 0.0235), (0.034, 0.010, 0.0915, 0.0245), (0.05, 0.004, 0.0905, 0.0240), (0.075, 0.002, 0.0895, 0.0225), (0.092, 0.012, 0.0890, 0.0215), (0.108, 0.030, 0.0885, 0.0205),
        (0.15, 0.036, 0.0880, 0.0200), (0.20, 0.040, 0.0875, 0.0195), (0.248, 0.043, 0.0870, 0.0190), (0.256, 0.046, 0.0845, 0.0165)]


def loft(sections, inset=0.0, flip=False):
    R = [ring(z, y0 + inset, y1 - inset, hw - inset) for z, y0, y1, hw in sections]; P = np.vstack(R); n = len(R[0]); T = []
    for i in range(len(R) - 1):
        for k in range(n):
            a, b = i * n + k, i * n + (k + 1) % n; T += [[a, b, b + n], [a, b + n, a + n]]
    mid = np.repeat([[0, np.mean(r[:, 1]), 0] for r in R], n, 0); N = P - mid; N[:, 2] = 0
    return P, (-N if flip else N), np.array(T)


P, N, T = loft(SECT); m.add('leather', P, N, T, C=(0.92, 0.92, 0.92))
Pi, Ni, Ti = loft(SECT[:7], 0.0028, True); m.add('leather', Pi, Ni, Ti, C=(0.45, 0.42, 0.40))
a, b = ring(*SECT[0]), ring(SECT[0][0], SECT[0][1] + 0.0028, SECT[0][2] - 0.0028, SECT[0][3] - 0.0028); n = len(a)      # the mouth's edge
m.add('leather', np.vstack([a, b]), np.tile([0, 0, -1.0], (2 * n, 1)), [t for k in range(n) for t in ([k, (k + 1) % n, n + (k + 1) % n], [k, n + (k + 1) % n, n + k])], C=(0.6, 0.55, 0.5))
e = ring(*SECT[-1]); m.add('leather', np.vstack([e, [[0, 0.065, 0.259]]]), np.tile([0, 0, 1.0], (n + 1, 1)), [[k, (k + 1) % n, n] for k in range(n)], C=(0.8, 0.8, 0.8))
# the welt under the barrel and round the guard, with its stitching
W = [(0.030, 0.008), (0.052, 0.0), (0.078, -0.003), (0.098, 0.008), (0.114, 0.026), (0.155, 0.031), (0.205, 0.035), (0.252, 0.038)]
for i in range(len(W) - 1):
    (z0, y0), (z1, y1) = W[i], W[i + 1]
    d = 0.011
    q = np.array([[s * 0.0032, y, z] for s in (-1, 1) for z, y in ((z0, y0 + 0.004), (z1, y1 + 0.004), (z1, y1 - d), (z0, y0 - d))])
    m.flat('leather', q, [[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6], [3, 2, 6], [3, 6, 7]], C=(0.7, 0.68, 0.66))
pts = np.array([[z, y - 0.0065] for z, y in W]); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
for s in np.arange(0.004, L[-1] - 0.004, 0.0062):
    z, y = np.interp(s, L, pts[:, 0]), np.interp(s, L, pts[:, 1]); z2, y2 = np.interp(s + 0.0040, L, pts[:, 0]), np.interp(s + 0.0040, L, pts[:, 1])
    for x in (-0.0036, 0.0036):
        m.rod('thread', (x, y, z), (x, y2, z2), 0.0007, sides=5, C=(1, 1, 1))
# the plate on his side, up past the hammer to the belt
G = np.array([[[0.0215 + 0.004 * np.sin(np.pi * u) - 0.002, y, z] for y in np.linspace(0.018 + 0.010 * u, 0.086 - 0.004 * u, 6)] for u, z in zip(np.linspace(0, 1, 9), np.linspace(0.10, -0.075, 9))])
m.sheet('leather', G, C=(0.82, 0.8, 0.78), thick=0.0035)
for y in (0.034, 0.066):          # loops over the belt
    A = np.linspace(-np.pi / 2, np.pi / 2, 9)
    pth = [(0.021, -0.012)] + [(0.0245 + 0.0125 * (1 + np.sin(t)) / 2 * 0.0 + 0.012 * np.cos(t) * 0.0, -0.012) for t in []]
    loop = np.array([[0.0265, -0.004], [0.0275, -0.03], [0.0285, -0.062], [0.0315, -0.071], [0.0360, -0.066], [0.0375, -0.03], [0.0345, -0.002]])
    G = np.array([[[x, y + w, z] for w in np.linspace(-0.0125, 0.0125, 4)] for x, z in loop]); m.sheet('leather', G, C=(0.72, 0.7, 0.68), both=True)
    m.lathe('brass', [(0.0, 0.0022), (0.0022, 0.0018), (0.0036, 0.0)], c=(0, 0, 0), sides=10, C=(1, 1, 1)) if False else None
# the thumb strap over the back of the slide
S = np.array([[0.0235, 0.052, 0.022], [0.0225, 0.066, 0.004], [0.0170, 0.084, -0.016], [0.0060, 0.0935, -0.024], [-0.0060, 0.0935, -0.024], [-0.0170, 0.084, -0.014], [-0.0232, 0.068, 0.008], [-0.0240, 0.056, 0.030]])
G = np.array([[p + np.array([0, w * 0.55, w * 0.83]) for w in np.linspace(-0.0075, 0.0075, 4)] for p in S]); m.sheet('leather', G, C=(0.75, 0.72, 0.7), both=True)
for x, y, z in ((-0.0248, 0.058, 0.040), (-0.0248, 0.075, 0.046), (-0.0248, 0.022, 0.046)):      # studs on the outside
    a = np.linspace(0, 2 * np.pi, 13)[:-1]; rim = np.stack([np.full(12, x), y + 0.0036 * np.sin(a), z + 0.0036 * np.cos(a)], 1); top = np.array([[x - 0.0022, y, z]])
    m.add('brass', np.vstack([rim, top]), np.vstack([np.stack([np.full(12, -0.5), np.sin(a), np.cos(a)], 1), [[-1, 0, 0]]]), [[k, (k + 1) % 12, 12] for k in range(12)])
b = kit.Book(); b.put(m); b.save(OUT + 'holster.glb')
src = sys.argv[1] + '/brown_leather/1k/brown_leather_'
Image.open(src + 'albedo_1k.jpg').convert('RGB').resize((512, 512), Image.LANCZOS).save(OUT + 'leather_colour.jpg', quality=88)
Image.open(src + 'nor_gl_1k.jpg').convert('RGB').resize((512, 512), Image.LANCZOS).save(OUT + 'leather_normal.jpg', quality=92)
Image.open(src + 'arm_1k.jpg').convert('RGB').resize((512, 512), Image.LANCZOS).save(OUT + 'leather_orm.jpg', quality=88)
