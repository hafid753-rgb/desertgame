"""The light in the rooms, baked: for every quarter of a metre of wall, floor
and ceiling how much of the sky it sees, and how much sunlight the other
surfaces throw on it (two bounces, Embree). The sun and the sky are the
level's (shooter.gd _zeina_light); the sun itself stays the game's own light."""
import math
import os

import cv2
import numpy as np
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh

here = os.path.dirname(os.path.abspath(__file__))
TS = 0.25                                       # metres a texel
PITCH, YAW = math.radians(-18), math.radians(-129)
SUN = np.array([math.sin(YAW) * math.cos(PITCH), -math.sin(PITCH), math.cos(YAW) * math.cos(PITCH)])
SUNLIGHT = np.array([1.0, 0.710, 0.418]) * 3.1
ALBEDO = np.array([0.50, 0.43, 0.34])
_sky = None


def sky():
    """The sky's mean light by direction: a small picture of the panorama's upper half, its sun left out."""
    global _sky
    if _sky is None:
        im = cv2.imread(os.path.join(here, '../../game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr'), cv2.IMREAD_UNCHANGED)[:, :, ::-1]
        im = np.minimum(im, 3.0)
        top = im[:im.shape[0] // 2]
        th = (np.arange(top.shape[0]) + 0.5) / top.shape[0] * math.pi / 2
        w = np.sin(th) * np.cos(th)
        _sky = (top.mean(1) * w[:, None]).sum(0) / w.sum()
    return _sky


def pack(charts, width=1024):
    """Shelves of rectangles; gives (corner in metres per chart, sheet in texels)."""
    nx = [int(math.ceil(c.w / TS)) + 2 for c in charts]
    ny = [int(math.ceil(c.h / TS)) + 2 for c in charts]
    order = sorted(range(len(charts)), key=lambda i: -ny[i])
    at = np.zeros((len(charts), 2), int)
    x = y = shelf = 0
    for i in order:
        if x + nx[i] > width:
            x, y, shelf = 0, y + shelf, 0
        at[i] = (x, y)
        x += nx[i]
        shelf = max(shelf, ny[i])
    H = (y + shelf + 3) // 4 * 4
    return at, nx, ny, (width, max(H, 4))


class Tracer:
    def __init__(self, tris):
        self.tri = np.asarray(tris, np.float32).reshape(-1, 3, 3)
        self.scene = rtcs.EmbreeScene()
        self.mesh = TriangleMesh(self.scene, self.tri)
        e = np.cross(self.tri[:, 1] - self.tri[:, 0], self.tri[:, 2] - self.tri[:, 0])
        self.n = e / np.maximum(np.linalg.norm(e, axis=1, keepdims=True), 1e-9)       # (Godot's winding: this looks into the solid)

    def hit(self, o, d):
        r = self.scene.run(o.astype(np.float32), d.astype(np.float32), query='INTERSECT', output=1)
        return r['primID'], r['tfar']

    def dark(self, o, d):
        return self.scene.run(o.astype(np.float32), d.astype(np.float32), query='OCCLUDED') != -1 if False else self.hit(o, d)[0] >= 0


def hemisphere(n, rng):
    """n directions round +z, more of them the nearer they are to it."""
    i = np.arange(n)
    u = (i + rng.random()) / n
    a = i * 2.399963 + rng.random() * 6.283
    r = np.sqrt(u)
    return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - u)], 1)


def basis(n):
    n = np.asarray(n, float)
    a = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
    t = np.cross(a, n)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    return t, np.cross(n, t)


def gather(tr, P, N, rays, rng, chunk=6000):
    """At each place: the share of the sky seen, the light thrown on it, the share of rays that met a back."""
    m = len(P)
    see, throw, back = np.zeros(m, np.float32), np.zeros((m, 3), np.float32), np.zeros(m, np.float32)
    S = sky()
    for a in range(0, m, chunk):
        p, n = P[a:a + chunk], N[a:a + chunk]
        k = len(p)
        t, b = basis(n)
        H = hemisphere(rays, rng)
        turn = rng.random(k) * 6.283
        c, s = np.cos(turn), np.sin(turn)
        x = H[None, :, 0] * c[:, None] - H[None, :, 1] * s[:, None]
        y = H[None, :, 0] * s[:, None] + H[None, :, 1] * c[:, None]
        d = x[..., None] * t[:, None] + y[..., None] * b[:, None] + H[None, :, 2, None] * n[:, None]
        d = d.reshape(-1, 3)
        o = np.repeat(p, rays, 0)
        prim, far = tr.hit(o, d)
        miss = prim < 0
        up = miss & (d[:, 1] > 0.0)
        see[a:a + chunk] = up.reshape(k, rays).mean(1)
        h = np.nonzero(~miss)[0]
        L = np.zeros((k * rays, 3), np.float32)
        L[miss & ~up] = ALBEDO * (SUNLIGHT * SUN[1] + S) * 0.8                # the open ground
        if len(h):
            q = o[h] + d[h] * far[h, None]
            ng = tr.n[prim[h]]
            facing = (ng * d[h]).sum(1) > 0                                  # its front looks at us
            ng = np.where(facing[:, None], -ng, ng)
            bk = np.zeros(k * rays, np.float32)
            bk[h] = ~facing
            back[a:a + chunk] = bk.reshape(k, rays).mean(1)
            q = q + ng * 0.01
            cs = np.clip(ng @ SUN, 0, None)
            lit = np.zeros(len(h), np.float32)
            w = np.nonzero(cs > 0.01)[0]
            if len(w):
                lit[w] = cs[w] * (tr.hit(q[w], np.broadcast_to(SUN, (len(w), 3)).copy())[0] < 0)
            # one more step: does this place see the sky, or a sunlit one?
            t2, b2 = basis(ng)
            u = rng.random(len(h))
            f = rng.random(len(h)) * 6.283
            r = np.sqrt(u)
            d2 = (r * np.cos(f))[:, None] * t2 + (r * np.sin(f))[:, None] * b2 + np.sqrt(1 - u)[:, None] * ng
            pr2, far2 = tr.hit(q, d2)
            m2 = pr2 < 0
            L2 = np.zeros((len(h), 3), np.float32)
            L2[m2 & (d2[:, 1] > 0)] = S
            L2[m2 & (d2[:, 1] <= 0)] = ALBEDO * (SUNLIGHT * SUN[1] + S) * 0.8
            g = np.nonzero(~m2)[0]
            if len(g):
                n2 = tr.n[pr2[g]]
                n2 = np.where(((n2 * d2[g]).sum(1) > 0)[:, None], -n2, n2)
                c2 = np.clip(n2 @ SUN, 0, None)
                q2 = q[g] + d2[g] * far2[g, None] + n2 * 0.01
                w = np.nonzero(c2 > 0.01)[0]
                e = np.zeros(len(g), np.float32)
                if len(w):
                    e[w] = c2[w] * (tr.hit(q2[w], np.broadcast_to(SUN, (len(w), 3)).copy())[0] < 0)
                L2[g] = ALBEDO * (e[:, None] * SUNLIGHT)
            L[h] = ALBEDO * (lit[:, None] * SUNLIGHT + L2) * facing[:, None]
        throw[a:a + chunk] = L.reshape(k, rays, 3).mean(1)
    return see, throw, back


def bake(out, extra=None, rays=96, seed=3):
    """Returns (atlas for blocks.write, sheet W x H x 4 bytes, tracer)."""
    rng = np.random.default_rng(seed)
    T = []
    for name in ('Wall', 'Floor', 'Rubble', 'Drift'):
        if name in out.surf:
            a = out.arrays(name)
            T.append(a['P'][a['T']])
    if extra is not None:
        T.append(extra)
    tr = Tracer(np.concatenate(T))
    at, nx, ny, (W, H) = pack(out.charts)
    P, N, I = [], [], []
    for i, c in enumerate(out.charts):
        x = np.clip((np.arange(nx[i]) - 0.5) * TS, 0.03, max(c.w - 0.03, 0.03))
        y = np.clip((np.arange(ny[i]) - 0.5) * TS, 0.03, max(c.h - 0.03, 0.03))
        X, Y = np.meshgrid(x, y)
        P.append((c.o + X[..., None] * c.s + Y[..., None] * c.t + c.n * 0.025).reshape(-1, 3))
        N.append(np.broadcast_to(c.n, (X.size, 3)))
        gx, gy = np.meshgrid(np.arange(nx[i]) + at[i][0], np.arange(ny[i]) + at[i][1])
        I.append((gy * W + gx).reshape(-1))
    P, N, I = np.concatenate(P), np.concatenate(N), np.concatenate(I)
    see, throw, back = gather(tr, P, N, rays, rng)
    bad = back > 0.35
    # places inside a wall or a heap take their neighbours' light, chart by chart
    sheet = np.zeros((H * W, 4), np.float32)
    good = np.zeros(H * W, np.float32)
    sheet[I] = np.concatenate([throw, see[:, None]], 1)
    good[I] = ~bad
    sheet, good = sheet.reshape(H, W, 4), good.reshape(H, W)
    for i, c in enumerate(out.charts):
        s = np.s_[at[i][1]:at[i][1] + ny[i], at[i][0]:at[i][0] + nx[i]]
        v, g = sheet[s].copy(), good[s].copy()
        if g.sum() == 0:
            continue
        for _ in range(12):
            if g.min() > 0:
                break
            gs = cv2.blur(g, (3, 3), borderType=cv2.BORDER_REPLICATE)
            vs = cv2.blur(v * g[..., None], (3, 3), borderType=cv2.BORDER_REPLICATE)
            fill = (g == 0) & (gs > 0)
            v[fill] = vs[fill] / gs[fill][:, None]
            g[fill] = 1
        # the grain of so few rays smoothed out, along the surface only
        v = cv2.GaussianBlur(v, (5, 5), 0.9, borderType=cv2.BORDER_REPLICATE)
        sheet[s] = v
    enc = np.concatenate([np.sqrt(np.clip(sheet[..., :3] / 4.0, 0, 1)), np.clip(sheet[..., 3:], 0, 1)], 2)
    corner = (at + 1) * TS
    return (corner.astype(float), np.array([W * TS, H * TS])), np.clip(np.round(enc * 255), 0, 255).astype(np.uint8), tr


def lamps(tr, props, seed=5, rays=48):
    """The same for the things that stand about: one number each (the fourth of their tint)."""
    if not props:
        return
    rng = np.random.default_rng(seed)
    P = np.array([p[1] for p in props], float) + [0, 0.35, 0]
    hang = np.array([p[0] in ('bulb_wire', 'ceiling_fan', 'curtain') for p in props])
    P[hang, 1] -= 0.75
    N = np.broadcast_to([0.0, 1.0, 0.0], P.shape).copy()
    see, throw, back = gather(tr, P, N, rays, rng)
    side = np.zeros((len(P), 4))
    for k, n in enumerate(([1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1])):
        a, b, c = gather(tr, P, np.broadcast_to(np.array(n, float), P.shape).copy(), rays // 3, rng)
        side[:, k] = np.sqrt(a) * 0.94 + b.mean(1) / sky().mean()
    v = 0.5 * (np.sqrt(see) * 0.94 + throw.mean(1) / sky().mean()) + 0.5 * side.mean(1)
    for p, x, k in zip(props, v, back):
        t = p[4]
        while len(t) < 4:
            t.append(1.0)
        t[3] = round(float(np.clip(x if k < 0.6 else 0.25, 0.08, 1.0)), 2)
