"""The sheet of doors, gates, windows, grilles, shutters, pierced blocks and tiles
of the town's houses: every one drawn here as a relief, weathered, and put on
one pair of pictures that all houses share.

python3 tools/town/fronts.py [contact sheet .png]
writes game/shooter/town/fronts/: fronts_col.webp (paint, alpha: what is there),
fronts_nor.webp (slope x, slope y, roughness, alpha: how much of the house's own
paint it takes) and fronts.json (name -> place on the sheet, size in metres);
roughcast.webp, the coat of the terracotta houses (slope x, slope y, height).

What stands where on real houses: tools/town/study.py. In the shader a texel is
colour * mix(1, paint * 1.25, takes): 0.8 grey under paint is the paint itself.
Heights are metres towards who looks at it; x to the right, y up."""
import json
import math
import multiprocessing
import os
import sys

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(here, '../../game/shooter/town/fronts'))
DENS, SS = 288, 2                                  # texels a metre; drawn so many times finer
PX = 1.0 / (DENS * SS)
WIDE, HIGH, PAD = 4096, 2048, 12
cv2.setNumThreads(1)


def lin(h):
    c = np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


RUST, DUST, STEEL, BRASS, GLASS = lin('6b3a1e'), lin('b59a78'), lin('8d8a84'), lin('b08d45'), lin('27302f')


# --- shapes: how far a place lies outside of them, metres ---------------------------------------------

def rect(x, y, x0, y0, x1, y1, r=0.0):
    a, b = np.abs(x - (x0 + x1) / 2) - (x1 - x0) / 2 + r, np.abs(y - (y0 + y1) / 2) - (y1 - y0) / 2 + r
    return np.hypot(np.maximum(a, 0), np.maximum(b, 0)) + np.minimum(np.maximum(a, b), 0) - r


def disc(x, y, cx, cy, r):
    return np.hypot(x - cx, y - cy) - r


def square(x, y, cx, cy, r, turn=0.0):
    c, s = math.cos(turn), math.sin(turn)
    u, v = (x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c
    return np.maximum(np.abs(u), np.abs(v)) - r


def star(x, y, cx, cy, r, turn=0.0):
    """The eight-pointed star: two squares."""
    return np.minimum(square(x, y, cx, cy, r, turn), square(x, y, cx, cy, r, turn + math.pi / 4))


def arch(x, y, x0, x1, y0, spring, rise=None):
    """Upright sides to `spring`, a round head on them (rise: flatter or higher than a half circle)."""
    c, w = (x0 + x1) / 2, (x1 - x0) / 2
    k = w / (rise or w)
    head = (np.hypot(x - c, (y - spring) * k) - w) / max(k, 1.0)
    return np.where(y > spring, head, np.maximum(np.abs(x - c) - w, y0 - y))


def scroll(a, b, kind='S', curl=2.0, side=1, n=90):
    """A wrought scroll from a to b: S or C, its ends rolled in."""
    s = np.linspace(-1, 1, n)
    k = np.abs(s) ** 2.2 * (np.sign(s) if kind == 'S' else 1.0) * curl * 4.2 + (0.0 if kind == 'S' else 0.55)
    t = np.cumsum(k) * (2.0 / n) * side
    p = np.stack([np.cumsum(np.cos(t)), np.cumsum(np.sin(t))], 1)
    # between the outermost points along its length, not the ends (they are rolled in)
    m = p[n // 2]
    d = p[int(n * 0.68)] - p[int(n * 0.32)]
    r = math.atan2(d[1], d[0])
    c, q = math.cos(-r), math.sin(-r)
    p = (p - m) @ np.array([[c, q], [-q, c]])
    lo, hi = p[:, 0].min(), p[:, 0].max()
    a, b = np.array(a, float), np.array(b, float)
    L = np.linalg.norm(b - a)
    p = (p - [(lo + hi) / 2, 0]) * (L / (hi - lo))
    e = (b - a) / L
    return (a + b) / 2 + p[:, :1] * e + p[:, 1:] * np.array([-e[1], e[0]])


def ring(cx, cy, r, n=40):
    t = np.linspace(0, 2 * math.pi, n + 1)
    return np.stack([cx + r * np.cos(t), cy + r * np.sin(t)], 1)


# --- chance -------------------------------------------------------------------------------------------

def noise(shape, sx, sy, seed, octaves=3):
    """Soft spots, sx by sy metres, about 0..1 with 0.5 in the middle."""
    r, out, amp = np.random.default_rng(seed), np.zeros(shape, np.float32), 0.0
    for o in range(octaves):
        k = 2.0 ** o
        n, m = max(2, int(shape[0] * PX / sy * k) + 3), max(2, int(shape[1] * PX / sx * k) + 3)
        q = cv2.resize(r.random((n, m)).astype(np.float32), (shape[1], shape[0]), interpolation=cv2.INTER_CUBIC)
        out += q * 0.55 ** o
        amp += 0.55 ** o
    return np.clip((out / amp - 0.5) * (1.6 + 0.25 * octaves) + 0.5, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, m):
    s = m / PX
    if s > 6:                                                 # (a wide one on a smaller picture)
        k = int(s // 3)
        q = cv2.resize(a, (max(4, a.shape[1] // k), max(4, a.shape[0] // k)), interpolation=cv2.INTER_AREA)
        return cv2.resize(cv2.GaussianBlur(q, (0, 0), s / k, borderType=cv2.BORDER_REPLICATE), (a.shape[1], a.shape[0]), interpolation=cv2.INTER_LINEAR)
    return cv2.GaussianBlur(a, (0, 0), s, borderType=cv2.BORDER_REPLICATE)


class Piece:
    """One thing on the sheet."""

    def __init__(self, w, h, seed, base=None, tint=1.0, rough=0.55, cover=1.0):
        n, m = round(h * DENS) * SS, round(w * DENS) * SS
        self.w, self.h, self.seed = w, h, seed
        self.X, self.Y = np.meshgrid((np.arange(m, dtype=np.float32) + 0.5) * PX, h - (np.arange(n, dtype=np.float32) + 0.5) * PX)
        self.Z = np.zeros((n, m), np.float32)
        self.K = np.empty((n, m, 3), np.float32)
        self.K[:] = 0.8 if base is None else base
        self.T = np.full((n, m), tint, np.float32)
        self.R = np.full((n, m), rough, np.float32)
        self.A = np.full((n, m), cover, np.float32)

    # --- laying things on it ---------------------------------------------------------------------------
    def _put(self, c, z, col, tint, rough, at=None, cover=True):
        at = at or (slice(None), slice(None))
        self.Z[at] += (z - self.Z[at]) * c
        if col is not None:
            col = np.asarray(col, np.float32)
            self.K[at] += (col - self.K[at]) * c[..., None]
        if tint is not None:
            self.T[at] += (tint - self.T[at]) * c
        if rough is not None:
            self.R[at] += (rough - self.R[at]) * c
        if cover:
            self.A[at] = np.maximum(self.A[at], c)

    def lay(self, d, z, bevel=0.003, shade=0.8, tint=1.0, rough=0.55, col=None):
        """A flat piece whose face is z high, its edges rounded."""
        c = np.clip(0.5 - d / PX, 0, 1).astype(np.float32)
        k = np.clip(-d / bevel, 0, 1)
        self._put(c, z - bevel * (1 - np.sqrt(np.maximum(1 - (1 - k) ** 2, 0))), np.full(3, shade) if col is None else col, tint, rough)

    def press(self, d, deep, soft=0.008):
        """The sheet pushed in (or out, deep < 0) within a shape."""
        self.Z -= (deep * step(0, soft, -d)).astype(np.float32)

    def groove(self, d, deep=0.002, wide=0.003):
        self.Z -= (deep * np.clip(1 - np.abs(d) / wide, 0, 1)).astype(np.float32)

    def hole(self, d, col=(0.012, 0.011, 0.010), deep=0.03):
        c = np.clip(0.5 - d / PX, 0, 1).astype(np.float32)
        self._put(c, -deep, col, 0.0, 0.9)

    def cut(self, d):
        """Nothing there."""
        self.A *= np.clip(0.5 + d / PX, 0, 1).astype(np.float32)

    def rod(self, pts, r, z=0.0, shade=0.8, tint=1.0, rough=0.5, col=None, flat=False):
        """A bar along a line, round or flat."""
        pts = np.asarray(pts, float)
        for a in range(0, len(pts) - 1, 6):
            q = pts[a:a + 7]
            x0, x1 = q[:, 0].min() - r - 2 * PX, q[:, 0].max() + r + 2 * PX
            y0, y1 = q[:, 1].min() - r - 2 * PX, q[:, 1].max() + r + 2 * PX
            i0, i1 = max(0, int((self.h - y1) / PX)), min(self.Z.shape[0], int((self.h - y0) / PX) + 1)
            j0, j1 = max(0, int(x0 / PX)), min(self.Z.shape[1], int(x1 / PX) + 1)
            if i1 <= i0 or j1 <= j0:
                continue
            at = (slice(i0, i1), slice(j0, j1))
            X, Y = self.X[at], self.Y[at]
            d = np.full(X.shape, 9.0, np.float32)
            for p, e in zip(q, q[1:]):
                v = e - p
                L = max(float(v @ v), 1e-12)
                t = np.clip(((X - p[0]) * v[0] + (Y - p[1]) * v[1]) / L, 0, 1)
                d = np.minimum(d, np.hypot(X - p[0] - t * v[0], Y - p[1] - t * v[1]))
            c = np.clip(0.5 - (d - r) / PX, 0, 1).astype(np.float32)
            h = z + (np.clip((r - d) / (r * 0.3), 0, 1) * r * 0.45 if flat else np.sqrt(np.maximum(r * r - d * d, 0)))
            c = np.where(h > self.Z[at], c, 0.0).astype(np.float32)
            self._put(c, h, np.full(3, shade) if col is None else col, tint, rough, at)

    def bar(self, x0, y0, x1, y1, r, **k):
        self.rod([[x0, y0], [x1, y1]], r, **k)

    def ball(self, cx, cy, r, z=0.0, **k):
        a = (slice(max(0, int((self.h - cy - r) / PX) - 2), int((self.h - cy + r) / PX) + 3), slice(max(0, int((cx - r) / PX) - 2), int((cx + r) / PX) + 3))
        d = np.hypot(self.X[a] - cx, self.Y[a] - cy)
        c = np.clip(0.5 - (d - r) / PX, 0, 1).astype(np.float32)
        col = k.get('col')
        self._put(c, z + np.sqrt(np.maximum(r * r - d * d, 0)) * k.get('flat', 1.0), np.full(3, k.get('shade', 0.8)) if col is None else col, k.get('tint', 1.0), k.get('rough', 0.5), a)

    # --- metal things on doors ---------------------------------------------------------------------------
    def handle(self, x, y, way=1, col=STEEL):
        self.lay(rect(self.X, self.Y, x - 0.018, y - 0.09, x + 0.018, y + 0.07, 0.008), 0.020, 0.003, col=col, tint=0.0, rough=0.35)
        self.bar(x, y + 0.02, x + way * 0.10, y + 0.015, 0.009, z=0.030, col=col, tint=0.0, rough=0.3)
        self.hole(np.minimum(disc(self.X, self.Y, x, y - 0.045, 0.005), rect(self.X, self.Y, x - 0.0022, y - 0.062, x + 0.0022, y - 0.045)), deep=-0.012)

    def hinges(self, x, ys, shade=0.62):
        for y in ys:
            self.bar(x, y - 0.06, x, y + 0.06, 0.010, z=0.008, shade=shade)

    def hasp(self, x, y):
        self.lay(rect(self.X, self.Y, x - 0.06, y - 0.016, x + 0.035, y + 0.016, 0.004), 0.016, 0.002, col=STEEL * 0.7, tint=0.0, rough=0.5)
        self.lay(rect(self.X, self.Y, x - 0.022, y - 0.075, x + 0.022, y - 0.022, 0.006), 0.034, 0.005, col=BRASS * 0.8, tint=0.0, rough=0.35)
        self.rod(scroll([x - 0.014, y - 0.02], [x + 0.014, y - 0.02], 'C', 0.0)[:, :] + [0, 0.018], 0.004, z=0.024, col=STEEL, tint=0.0)

    def rivets(self, pts, r=0.006, **k):
        for x, y in pts:
            self.ball(x, y, r, float(self.Z[min(self.Z.shape[0] - 1, int((self.h - y) / PX)), min(self.Z.shape[1] - 1, int(x / PX))]), **k)

    def frame(self, w=0.045, z=0.010, shade=0.74, x0=0.0, x1=None, y0=0.0, y1=None):
        x1, y1 = self.w if x1 is None else x1, self.h if y1 is None else y1
        d = np.maximum(rect(self.X, self.Y, x0, y0, x1, y1), -rect(self.X, self.Y, x0 + w, y0 + w, x1 - w, y1 - w))
        self.lay(d, z, 0.003, shade=shade)

    def wood(self, a, b, along='y', seed=0, fine=0.010):
        """Paints the whole piece as wood between two browns."""
        n = noise(self.Z.shape, *((fine, 0.55) if along == 'y' else (0.55, fine)), self.seed + 50 + seed, 4)
        w = noise(self.Z.shape, 0.12, 0.9, self.seed + 51 + seed, 2)
        k = np.clip(n * 0.75 + w * 0.35 - 0.05, 0, 1)[..., None]
        self.K[:] = a + (b - a) * k
        self.Z += ((n - 0.5) * 0.0007).astype(np.float32)

    # --- what the years did to it ------------------------------------------------------------------------
    def finish(self, rust=0.35, dust=0.5, chips=0.4, fade=0.06, hold=None):
        Z, s, n_ = self.Z, self.seed, self.Z.shape
        # light does not get into the corners
        ao = np.ones(n_, np.float32)
        for m, k in ((0.004, 0.34), (0.012, 0.34), (0.035, 0.28)):
            ao *= 1 - k * np.clip((blur(Z, m) - Z) / (m * 0.8), 0, 1)
        edge = np.clip((Z - blur(Z, 0.004)) / 0.0016, 0, 1)
        deep = np.clip((blur(Z, 0.010) - Z) / 0.004, 0, 1)
        a, b, c = noise(n_, 0.55, 0.55, s, 4), noise(n_, 0.05, 0.05, s + 1, 4), noise(n_, 0.020, 0.020, s + 2, 3)
        K, T = self.K, self.T
        K *= (1 + fade * 2 * (a - 0.5) + 0.05 * (b - 0.5))[..., None]
        metal = self.T if hold is None else hold              # rust eats the painted sheet only
        # chips along the edges, down to the primer; a few where a hand or a car has been
        q = step(0.80, 0.90, b * 0.30 + c * 0.36 + (a - 0.5) * 0.30 + edge * 0.34 * min(1.0, 0.4 + chips)) * metal * min(1.0, chips * 1.8)
        K += (lin('75665a') - K) * (q * 0.70)[..., None]
        T -= T * q * 0.85
        # rust from below, in the joints, and what the rain draws out of it
        low, f = np.exp(-self.Y / 0.20), noise(n_, 0.009, 0.009, s + 4, 3)
        g = a * 0.30 + b * 0.26 + c * 0.22 + f * 0.16 + low * 0.24 + deep * 0.12 + edge * 0.05 + rust * 0.17
        r = step(0.735, 0.80, g) * metal * min(1.0, rust * 4)
        if rust > 0:
            k = int(0.22 / PX)
            run = cv2.filter2D(r, -1, np.ones((k, 5), np.float32) / (k * 5), anchor=(2, k - 1), borderType=cv2.BORDER_CONSTANT)
            run = np.clip(run * 1.6, 0, 1) * step(0.35, 0.75, noise(n_, 0.022, 0.9, s + 3, 3))
            halo = step(0.70, 0.76, g) * metal * min(1.0, rust * 4)       # the paint round it is stained and lifts
            m = np.clip(np.maximum(r, 0.30 * halo) + 0.42 * run * (1 - r), 0, 1)
            core = step(0.80, 0.90, g)[..., None]
            col = (RUST * 1.25 * (1 - core) + RUST * 0.55 * core) * (0.60 + 0.9 * f[..., None])
            K += (col - K) * m[..., None]
            T -= T * m
            self.R += (0.92 - self.R) * m
            Z += (r * ((f - 0.35) * 0.0012 - 0.0004)).astype(np.float32)
        # dirt stays where a hand's breadth lies lower than what is round it: this draws the panels from across the street
        K *= (1 - 0.36 * np.clip((blur(Z, 0.020) - Z) / 0.0032, 0, 1) * (0.6 + 0.6 * b))[..., None]
        # dust: below, on every ledge, where the rain ran down; hardly any on the paint itself (the photographs: it stays even)
        gy = np.gradient(blur(Z, 0.0015), PX, axis=0) * -1.0     # rising with y: looks down
        ledge = np.clip(-gy * 1.4, 0, 1)
        wet = step(0.50, 0.85, noise(n_, 0.030, 1.1, s + 6, 2)) * (0.4 + 0.6 * b)
        m = np.clip(0.05 + 0.05 * a + 0.13 * wet + 0.55 * np.exp(-self.Y / 0.14) * (0.4 + 0.9 * b) + 0.45 * ledge, 0, 0.92) * dust
        K += (DUST * (0.85 + 0.3 * c[..., None]) - K) * m[..., None]
        T -= T * m
        self.R += (0.95 - self.R) * m
        K *= (0.30 + 0.70 * ao)[..., None]
        return self

    def texels(self):
        """Slope, roughness, paint and cover at the sheet's own size."""
        q = blur(self.Z, 0.0009)
        sx, sy = -np.gradient(q, PX, axis=1), np.gradient(q, PX, axis=0)
        n = 1 / np.sqrt(sx * sx + sy * sy + 1)
        small = lambda a: cv2.resize(a.astype(np.float32), (a.shape[1] // SS, a.shape[0] // SS), interpolation=cv2.INTER_AREA)
        A = small(self.A)
        w = np.maximum(self.A, 1e-4)
        K = small(self.K * w[..., None]) / np.maximum(small(w), 1e-4)[..., None]
        return dict(K=np.clip(K, 0, 1), T=np.clip(small(self.T * w) / np.maximum(small(w), 1e-4), 0, 1), N=np.dstack([small(sx * n), small(sy * n)]), R=np.clip(small(self.R), 0.05, 1), A=np.clip(A, 0, 1))


# --- doors of houses, 1.16 x 2.20 -----------------------------------------------------------------------
W, H = 1.16, 2.20


def door_steel(seed):
    """Pressed sheet, a barred light in its upper part: the common one."""
    p = Piece(W, H, seed)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.016, 0.66)
    p.groove(rect(X, Y, 0.055, 0.02, W - 0.055, H - 0.055), 0.006, 0.004)
    for y0, y1 in ((0.14, 0.62), (0.72, 1.28)):
        for x0, x1 in ((0.13, 0.55), (0.61, 1.03)):
            p.press(rect(X, Y, x0, y0, x1, y1, 0.02), -0.007, 0.012)
            p.press(rect(X, Y, x0 + 0.05, y0 + 0.05, x1 - 0.05, y1 - 0.05, 0.02), 0.007, 0.012)
    d = rect(X, Y, 0.17, 1.42, W - 0.17, 2.03, 0.01)
    p.lay(np.maximum(d - 0.035, -d), 0.012, shade=0.72)
    p.lay(d, -0.02, 0.001, col=lin('6f7b78') * (0.6 + 0.5 * noise(p.Z.shape, 0.09, 0.09, seed + 9)[..., None]), tint=0.0, rough=0.35)
    for i in range(7):
        x = 0.17 + (W - 0.34) * (i + 0.5) / 7
        p.bar(x, 1.42, x, 2.03, 0.007, z=0.0, shade=0.70)
    for y in (1.62, 1.83):
        p.bar(0.17, y, W - 0.17, y, 0.009, z=0.0, shade=0.70, flat=True)
    p.hinges(0.055, (0.3, 1.1, 1.9))
    p.handle(1.02, 1.05, -1)
    return p.finish(0.30, 0.5, 0.25)


def door_iron(seed):
    """Two leaves of wrought iron before frosted glass."""
    p = Piece(W, H, seed)
    X, Y = p.X, p.Y
    p.frame(0.045, 0.018, 0.7)
    amber = lin('8a6a35') * (0.55 + 0.75 * noise(p.Z.shape, 0.5, 0.5, seed + 9)[..., None]) * (0.85 + 0.3 * noise(p.Z.shape, 0.012, 0.012, seed + 8)[..., None])
    for side in (0, 1):
        x0, x1 = (0.05, 0.575) if side == 0 else (0.585, 1.11)
        c = (x0 + x1) / 2
        d = rect(X, Y, x0, 0.05, x1, 2.15)
        p.lay(np.maximum(d, -rect(X, Y, x0 + 0.05, 0.66, x1 - 0.05, 2.10)), 0.012, 0.003, shade=0.78)
        p.press(rect(X, Y, x0 + 0.07, 0.12, x1 - 0.07, 0.56, 0.01), -0.006, 0.010)
        p.press(rect(X, Y, x0 + 0.12, 0.17, x1 - 0.12, 0.51, 0.01), 0.008, 0.014)
        g = rect(X, Y, x0 + 0.05, 0.66, x1 - 0.05, 2.10)
        p.lay(g, -0.022, 0.001, col=amber, tint=0.0, rough=0.42)
        for f in (0.25, 0.5, 0.75):
            x = x0 + 0.05 + (x1 - x0 - 0.10) * f
            p.bar(x, 0.66, x, 2.10, 0.0065, z=-0.004)
        for y in (0.98, 1.80):
            p.bar(x0 + 0.05, y, x1 - 0.05, y, 0.009, z=-0.002, flat=True)
        for sg in (-1, 1):
            p.rod(scroll([c + sg * 0.015, 1.02], [c + sg * 0.17, 1.37], 'S', 2.3, sg), 0.006, z=0.002)
            p.rod(scroll([c + sg * 0.17, 1.41], [c + sg * 0.015, 1.76], 'S', 2.3, -sg), 0.006, z=0.002)
            p.rod(scroll([c + sg * 0.03, 0.72], [c + sg * 0.19, 0.93], 'C', 1.6, sg), 0.0055, z=0.002)
        p.rod(ring(c, 1.95, 0.085), 0.007, z=0.002)
        p.rod(ring(c, 1.95, 0.045), 0.005, z=0.002)
        for x, y, r in ((c, 1.39, 0.026), (c, 1.95, 0.018), (c, 0.82, 0.018)):
            p.ball(x, y, r, 0.0, col=BRASS, tint=0.0, rough=0.35, flat=0.7)
    p.bar(0.58, 0.05, 0.58, 2.15, 0.012, z=0.010, shade=0.75)
    p.handle(0.66, 1.08, 1, BRASS)
    return p.finish(0.08, 0.40, 0.08)


def door_carved(seed):
    """Two wooden leaves, stars carved in them, brass nails."""
    p = Piece(W, H, seed, tint=0.30, rough=0.6)
    p.wood(lin('4a2f1b') * 1.25, lin('8a5c35') * 1.25)
    X, Y = p.X, p.Y
    p.Z += (0.014 * (np.clip(0.5 - np.maximum(-rect(X, Y, 0.06, 0.0, W - 0.06, H - 0.06), rect(X, Y, 0, 0, W, H)) / PX, 0, 1))).astype(np.float32)
    for x0, x1 in ((0.065, 0.577), (0.583, 1.095)):
        c = (x0 + x1) / 2
        p.groove(rect(X, Y, x0, 0.01, x1, H - 0.065), 0.006, 0.004)
        for y0, y1 in ((0.12, 0.60), (0.70, 1.20), (1.30, 2.04)):
            d = rect(X, Y, x0 + 0.075, y0, x1 - 0.075, y1)
            p.press(d, 0.016, 0.010)
            r = (x1 - x0 - 0.15) / 2
            rows = max(1, round((y1 - y0) / (2 * r)))
            for i in range(rows):
                y = y0 + (y1 - y0) * (i + 0.5) / rows
                s = star(X, Y, c, y, r * 0.60)
                inside = np.where(d < -0.004, 1.0, 0.0)
                p.Z += (0.013 * step(0, 0.006, -s) * inside).astype(np.float32)
                p.Z -= (0.012 * step(0, 0.006, -star(X, Y, c, y, r * 0.42)) * inside).astype(np.float32)
                p.Z += (0.012 * step(0, 0.014, -disc(X, Y, c, y, r * 0.26)) * inside).astype(np.float32)
                for q in range(4):
                    t = math.pi / 4 + q * math.pi / 2
                    e = square(X, Y, c + r * 1.0 * math.cos(t) * 1.05, y + r * 1.0 * math.sin(t) * 1.05, r * 0.26, math.pi / 4)
                    p.Z += (0.011 * step(0, 0.006, -e) * inside).astype(np.float32)
        for y in (0.06, 0.65, 1.25, 2.09):
            p.rivets([(x0 + 0.04 + (x1 - x0 - 0.08) * i / 4, y) for i in range(5)], 0.011, col=BRASS * 0.8, tint=0.0, rough=0.4)
    p.rod(ring(0.50, 1.24, 0.045), 0.007, z=0.012, col=BRASS, tint=0.0, rough=0.35)
    p.rod(ring(0.66, 1.24, 0.045), 0.007, z=0.012, col=BRASS, tint=0.0, rough=0.35)
    return p.finish(0.0, 0.45, 0.0, 0.16)


def door_wood(seed):
    """One wooden leaf with raised panels."""
    p = Piece(W, H, seed, tint=0.35, rough=0.5)
    p.wood(lin('5a3820') * 1.25, lin('96683f') * 1.25)
    X, Y = p.X, p.Y
    f = np.maximum(-rect(X, Y, 0.07, 0.0, W - 0.07, H - 0.07), rect(X, Y, 0, 0, W, H))
    p.Z += (0.016 * step(0, 0.004, -f)).astype(np.float32)
    p.groove(rect(X, Y, 0.075, 0.0, W - 0.075, H - 0.075), 0.006, 0.004)
    for y0, y1 in ((0.16, 0.86), (1.00, 1.56), (1.68, 2.04)):
        for x0, x1 in ((0.17, 0.545), (0.615, 0.99)):
            d = rect(X, Y, x0, y0, x1, y1)
            p.press(d, 0.011, 0.012)
            p.press(rect(X, Y, x0 + 0.045, y0 + 0.045, x1 - 0.045, y1 - 0.045), -0.010, 0.022)
    p.handle(1.01, 1.02, -1, BRASS)
    return p.finish(0.0, 0.45, 0.0, 0.14)


def door_sheet(seed):
    """Plain sheet on an angle frame, padlocked: yards, shops, stores."""
    p = Piece(W, H, seed)
    X, Y = p.X, p.Y
    p.Z += ((noise(p.Z.shape, 0.35, 0.35, seed + 7, 2) - 0.5) * 0.010).astype(np.float32)
    p.frame(0.042, 0.014, 0.72)
    p.lay(rect(X, Y, 0.04, 1.02, W - 0.04, 1.06), 0.011, 0.002, shade=0.76)
    p.lay(rect(X, Y, W / 2 - 0.018, 0.04, W / 2 + 0.018, H - 0.04), 0.011, 0.002, shade=0.76)
    for y in np.arange(0.12, H - 0.05, 0.16):
        p.rivets([(0.022, y), (W - 0.022, y)], 0.006, shade=0.7)
    p.hinges(0.02, (0.32, 1.1, 1.88))
    p.hasp(0.98, 1.16)
    return p.finish(0.75, 0.6, 0.8, 0.16)


def door_glass(seed):
    """An aluminium frame, dark glass."""
    p = Piece(W, H, seed, rough=0.4)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.020, 0.78)
    p.frame(0.07, 0.014, 0.85, 0.055, W - 0.055, 0.02, H - 0.055)
    p.lay(rect(X, Y, 0.10, 0.80, W - 0.10, 0.90), 0.014, 0.002, shade=0.85)
    for y0, y1 in ((0.095, 0.80), (0.90, H - 0.125)):
        d = rect(X, Y, 0.125, y0, W - 0.125, y1)
        c = GLASS * (0.55 + 0.9 * noise(p.Z.shape, 0.7, 0.7, seed + 9)[..., None])
        p.lay(d, -0.008, 0.001, col=c, tint=0.0, rough=0.12)
        p.Z -= (0.010 * np.clip(1 - np.abs(d) / 0.006, 0, 1)).astype(np.float32)
    p.lay(rect(X, Y, 0.92, 0.92, 0.955, 1.32, 0.015), 0.045, 0.012, col=STEEL, tint=0.0, rough=0.3)
    return p.finish(0.0, 0.40, 0.15, 0.06)


def louvres(p, x0, y0, x1, y1, pitch=0.045):
    """Slanting boards within a frame."""
    d = rect(p.X, p.Y, x0, y0, x1, y1)
    t = (p.Y - y0) / pitch % 1.0
    z = -0.016 + 0.016 * (1 - t) - 0.022 * step(0.90, 1.0, t)
    c = np.clip(0.5 - d / PX, 0, 1).astype(np.float32)
    p.Z += ((z - p.Z) * c).astype(np.float32)


def door_louvre(seed):
    p = Piece(W, H, seed, rough=0.6)
    X, Y = p.X, p.Y
    p.Z += ((noise(p.Z.shape, 0.010, 0.5, seed + 7, 3) - 0.5) * 0.0008).astype(np.float32)
    p.Z += (0.012 * step(0, 0.003, -np.maximum(-rect(X, Y, 0.05, 0, W - 0.05, H - 0.05), rect(X, Y, 0, 0, W, H)))).astype(np.float32)
    for x0, x1 in ((0.055, 0.577), (0.583, 1.105)):
        p.groove(rect(X, Y, x0, 0.01, x1, H - 0.055), 0.006, 0.003)
        for y0, y1 in ((0.12, 0.98), (1.09, 2.05)):
            louvres(p, x0 + 0.07, y0, x1 - 0.07, y1)
    p.hinges(0.055, (0.3, 1.1, 1.9))
    p.hinges(W - 0.055, (0.3, 1.1, 1.9))
    p.hasp(0.60, 1.06)
    return p.finish(0.10, 0.55, 0.7, 0.16)


def door_pierced(seed):
    """Sheet with stars cut in its upper part, ribs below."""
    p = Piece(W, H, seed)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.016, 0.68)
    for i in range(7):
        x = 0.16 + (W - 0.32) * i / 6
        p.press(rect(X, Y, x - 0.028, 0.14, x + 0.028, 1.18, 0.02), -0.008, 0.014)
    f = rect(X, Y, 0.12, 1.34, W - 0.12, 2.06)
    p.lay(np.maximum(f - 0.03, -f), 0.012, shade=0.74)
    n, m = 4, 3
    a = (W - 0.24) / n
    for i in range(n):
        for j in range(m):
            cx, cy = 0.12 + a * (i + 0.5), 1.34 + 0.72 * (j + 0.5) / m
            p.hole(np.maximum(star(X, Y, cx, cy, a * 0.31), -star(X, Y, cx, cy, a * 0.19)))
    for i in range(n + 1):
        for j in range(m + 1):
            cx, cy = 0.12 + a * i, 1.34 + 0.72 * j / m
            p.hole(np.maximum(square(X, Y, cx, cy, a * 0.13, math.pi / 4), f + 0.004))
    p.hinges(0.055, (0.3, 1.1, 1.9))
    p.handle(1.02, 1.25, -1)
    return p.finish(0.45, 0.5, 0.5)


# --- gates: one leaf, 1.56 x 2.25; the other is its mirror (hinges left) ----------------------------------
GW, GH = 1.56, 2.25


def gate_panels(seed):
    """Narrow pressed panels in two rows (the press council's gate, photo 24)."""
    p = Piece(GW, GH, seed)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.014, 0.72)
    for y0, y1 in ((0.13, 1.02), (1.15, 2.12)):
        for i in range(4):
            x0 = 0.11 + i * 0.342
            d = rect(X, Y, x0, y0, x0 + 0.29, y1, 0.012)
            p.press(d, -0.009, 0.014)
            p.press(d + 0.05, 0.010, 0.014)
    p.lay(rect(X, Y, 0.04, 1.06, GW - 0.02, 1.11), 0.012, 0.002, shade=0.76)
    p.hinges(0.02, (0.3, 1.15, 1.95))
    p.lay(rect(X, Y, GW - 0.12, 1.00, GW - 0.04, 1.24, 0.004), 0.014, 0.002, shade=0.7)
    p.handle(GW - 0.08, 1.12, -1)
    return p.finish(0.22, 0.5, 0.25)


def gate_diamond(seed):
    """Sheet with flat bars: a cross, a diamond in a paler paint."""
    p = Piece(GW, GH, seed)
    X, Y = p.X, p.Y
    p.Z += ((noise(p.Z.shape, 0.4, 0.4, seed + 7, 2) - 0.5) * 0.012).astype(np.float32)
    p.frame(0.05, 0.014, 0.70)
    p.lay(rect(X, Y, 0.04, 1.08, GW - 0.04, 1.13), 0.012, 0.002, shade=0.74)
    for y0, y1 in ((0.05, 1.08), (1.13, 2.20)):
        cx, cy, a, b = GW / 2, (y0 + y1) / 2, 0.52, (y1 - y0) / 2 - 0.09
        q = np.array([[cx - a, cy], [cx, cy + b], [cx + a, cy], [cx, cy - b], [cx - a, cy]])
        p.rod(q, 0.017, z=0.0, shade=1.0, tint=0.75, flat=True)
        p.rod(q * 0.55 + np.array([cx, cy]) * 0.45, 0.014, z=0.0, shade=1.0, tint=0.75, flat=True)
        p.lay(square(X, Y, cx, cy, 0.05, math.pi / 4), 0.012, 0.003, shade=1.0, tint=0.75)
    p.hinges(0.02, (0.3, 1.15, 1.95))
    p.hasp(GW - 0.08, 1.24)
    return p.finish(0.6, 0.55, 0.7, 0.14)


def gate_scroll(seed):
    """Wrought scrolls and gilt before sheet (the court's gate, photo 28)."""
    p = Piece(GW, GH, seed)
    X, Y = p.X, p.Y
    p.K[:] = 0.62
    p.frame(0.05, 0.022, 0.84)
    p.lay(rect(X, Y, 0.04, 0.80, GW - 0.02, 0.85), 0.020, 0.003, shade=0.84)
    p.lay(rect(X, Y, 0.04, 1.92, GW - 0.02, 1.96), 0.020, 0.003, shade=0.84)
    for i in range(3):
        x0 = 0.12 + i * 0.455
        p.press(rect(X, Y, x0, 0.13, x0 + 0.41, 0.72, 0.01), -0.010, 0.014)
        p.press(rect(X, Y, x0 + 0.06, 0.19, x0 + 0.35, 0.66, 0.01), 0.010, 0.014)
        p.rod(scroll([x0 + 0.205, 0.24], [x0 + 0.205, 0.61], 'S', 2.0), 0.008, z=0.004, shade=0.86)
    n = 9
    for i in range(1, n):
        x = 0.05 + (GW - 0.09) * i / n
        p.bar(x, 0.85, x, 1.92, 0.009, z=0.006, shade=0.84)
        p.ball(x, 2.06, 0.020, 0.010, col=BRASS, tint=0.0, rough=0.35)
        p.bar(x, 1.96, x, 2.05, 0.008, z=0.006, shade=0.84)
    for i in range(0, n - 1, 2):
        c = 0.05 + (GW - 0.09) * (i + 1) / n
        a = (GW - 0.09) / n
        for sg in (-1, 1):
            p.rod(scroll([c + sg * 0.02, 0.92], [c + sg * (a - 0.015), 1.36], 'S', 2.5, sg), 0.0075, z=0.012, shade=0.86)
            p.rod(scroll([c + sg * (a - 0.015), 1.40], [c + sg * 0.02, 1.86], 'S', 2.5, -sg), 0.0075, z=0.012, shade=0.86)
        p.ball(c, 1.38, 0.032, 0.008, col=BRASS, tint=0.0, rough=0.35, flat=0.6)
    p.hinges(0.02, (0.3, 1.15, 1.95))
    p.handle(GW - 0.06, 1.12, -1, BRASS)
    return p.finish(0.10, 0.40, 0.08)


def gate_ribs(seed):
    """Trapezoid sheet in a frame, rusting from below."""
    p = Piece(GW, GH, seed)
    X, Y = p.X, p.Y
    t = (X / 0.13) % 1.0
    p.Z += (0.022 * (step(0.10, 0.24, t) - step(0.52, 0.66, t))).astype(np.float32)
    p.frame(0.045, 0.030, 0.72)
    p.lay(rect(X, Y, 0.04, 1.08, GW - 0.03, 1.13), 0.030, 0.003, shade=0.74)
    for y in (0.35, 0.72, 1.45, 1.82):
        p.rivets([(0.13 * (i + 0.80), y) for i in range(1, 11)], 0.007, col=STEEL * 0.8, tint=0.0)
    p.hinges(0.02, (0.3, 1.15, 1.95))
    p.hasp(GW - 0.07, 1.24)
    return p.finish(0.8, 0.6, 0.6, 0.14)


def gate_boards(seed):
    """Lying box sections, the new villas' gate."""
    p = Piece(GW, GH, seed, rough=0.45)
    X, Y = p.X, p.Y
    t = (Y - 0.06) / 0.1062
    f = (t % 1.0) * 0.1062
    gap = np.minimum(f, 0.1062 - f)
    p.Z += (0.012 * step(0.004, 0.009, gap)).astype(np.float32)
    dark = 1 - step(0.002, 0.006, gap)
    p.K *= (1 - 0.72 * dark)[..., None].astype(np.float32)
    for x in (0.0, GW * 0.5, GW):
        p.lay(np.abs(X - x) - 0.045, 0.026, 0.004, shade=0.78)
    p.lay(np.minimum(np.abs(Y - 0.03) - 0.03, np.abs(Y - GH + 0.03) - 0.03), 0.026, 0.004, shade=0.78)
    p.lay(rect(X, Y, GW - 0.075, 0.95, GW - 0.045, 1.35, 0.012), 0.060, 0.012, col=STEEL, tint=0.0, rough=0.3)
    return p.finish(0.05, 0.42, 0.05, 0.08)


def gate_stars(seed):
    """A sheet cut into stars before a paler one, plain panels below."""
    p = Piece(GW, GH, seed)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.016, 0.72)
    p.lay(rect(X, Y, 0.04, 0.92, GW - 0.02, 0.98), 0.014, 0.002, shade=0.74)
    for i in range(2):
        x0 = 0.12 + i * 0.69
        p.press(rect(X, Y, x0, 0.13, x0 + 0.63, 0.84, 0.012), -0.010, 0.014)
        p.press(rect(X, Y, x0 + 0.07, 0.20, x0 + 0.56, 0.77, 0.012), 0.010, 0.014)
    pale = lin('cbb98f')
    a, f = 0.292, rect(X, Y, 0.05, 0.98, GW - 0.05, GH - 0.05)
    U, V = (X - 0.05) / a, (Y - 0.98) / 0.305
    u, v = (U % 1.0 - 0.5) * a, (V % 1.0 - 0.5) * a
    s = np.maximum(np.minimum(np.maximum(np.abs(u), np.abs(v)), np.maximum(np.abs(u + v), np.abs(u - v)) / math.sqrt(2)) - a * 0.30, -(np.maximum(np.minimum(np.maximum(np.abs(u), np.abs(v)), np.maximum(np.abs(u + v), np.abs(u - v)) / math.sqrt(2)) - a * 0.17, -np.hypot(u, v) + a * 0.07)))
    k = np.maximum(np.abs(np.abs(u) - a / 2) + np.abs(np.abs(v) - a / 2) - a * 0.17, 0.0 - a)
    p.hole(np.maximum(np.minimum(s, k), f + 0.012), pale, 0.012)
    p.hinges(0.02, (0.3, 1.15, 1.95))
    p.handle(GW - 0.06, 1.08, -1, BRASS)
    return p.finish(0.12, 0.42, 0.12)


# --- windows: frame and panes; alpha tells how much of the room behind is hidden ------------------------------
def pane(p, d, seed, veil=0.10):
    """Glass: dust on it, in its corners and where rain has run through it."""
    n = noise(p.Z.shape, 0.30, 0.30, seed + 31, 4)
    run = noise(p.Z.shape, 0.025, 0.60, seed + 37, 3)
    e = np.clip(1 + d / 0.10, 0, 1)                            # (nearer to the edge than 10 cm)
    m = veil * (0.35 + 0.5 * n + 0.45 * run) + 0.10 * np.exp(-(p.Y) / 0.18) + 0.16 * e ** 2 * (0.4 + n)
    c = np.clip(0.5 - d / PX, 0, 1).astype(np.float32)
    p._put(c, -0.012, DUST * 0.62 + 0.05, 0.0, 0.14)
    p.A += ((np.clip(m, 0.03, 0.8) - p.A) * c).astype(np.float32)


def window_slide(seed, w=1.55, h=1.40):
    """Two sliding leaves of aluminium."""
    p = Piece(w, h, seed, rough=0.42)
    X, Y = p.X, p.Y
    p.frame(0.040, 0.026, 0.86)
    for k, (x0, x1, z) in enumerate(((0.035, w / 2 + 0.03, 0.018), (w / 2 - 0.03, w - 0.035, 0.006))):
        d = rect(X, Y, x0, 0.035, x1, h - 0.035)
        if k:
            d = np.maximum(d, -(rect(X, Y, 0.035, 0.035, w / 2 + 0.03, h - 0.035)))
        g = rect(X, Y, x0 + 0.045, 0.085, x1 - 0.045, h - 0.085)
        p.lay(np.maximum(d, -g), z, 0.003, shade=0.82)
        pane(p, np.maximum(g, d), seed + k)
    p.lay(rect(X, Y, w / 2 - 0.004, h * 0.45, w / 2 + 0.014, h * 0.56, 0.004), 0.028, 0.004, col=lin('2c2c2c'), tint=0.0)
    return p.finish(0.0, 0.42, 0.1, 0.06, np.zeros(p.Z.shape, np.float32))


def window_wood(seed, w=1.55, h=1.40):
    """Two wooden leaves of three panes."""
    p = Piece(w, h, seed, rough=0.6)
    X, Y = p.X, p.Y
    p.frame(0.05, 0.022, 0.78)
    for x0, x1 in ((0.05, w / 2 - 0.003), (w / 2 + 0.003, w - 0.05)):
        d = rect(X, Y, x0, 0.05, x1, h - 0.05)
        p.lay(d, 0.014, 0.003, shade=0.84)
        for i in range(3):
            a = 0.115 + (h - 0.23 + 0.035) * i / 3
            g = rect(X, Y, x0 + 0.065, a, x1 - 0.065, a + (h - 0.23 - 0.07) / 3)
            pane(p, g, seed + i)
    p.bar(w / 2, 0.05, w / 2, h - 0.05, 0.012, z=0.010, shade=0.8)
    return p.finish(0.0, 0.5, 0.55, 0.12)


def window_small(seed, w=0.55, h=0.55):
    """The washroom's: slats of glass."""
    p = Piece(w, h, seed, rough=0.42)
    p.frame(0.035, 0.022, 0.84)
    d = rect(p.X, p.Y, 0.035, 0.035, w - 0.035, h - 0.035)
    pane(p, d, seed, 0.5)
    t = (p.Y - 0.035) / 0.08 % 1.0
    c = np.clip(0.5 - d / PX, 0, 1)
    p.Z += (0.014 * (1 - t) * c).astype(np.float32)
    p.A += ((np.clip(p.A + 0.45 * step(0.86, 1.0, t), 0, 1) - p.A) * c).astype(np.float32)
    return p.finish(0.0, 0.5, 0.1, 0.06, np.zeros(p.Z.shape, np.float32))


def window_tall(seed, w=0.80, h=1.35):
    """The stair's: one leaf, a light over it."""
    p = Piece(w, h, seed, rough=0.42)
    X, Y = p.X, p.Y
    p.frame(0.040, 0.026, 0.86)
    p.lay(rect(X, Y, 0.03, 0.98, w - 0.03, 1.03), 0.020, 0.003, shade=0.84)
    pane(p, rect(X, Y, 0.04, 1.03, w - 0.04, h - 0.04), seed)
    d, g = rect(X, Y, 0.045, 0.045, w - 0.045, 0.975), rect(X, Y, 0.095, 0.095, w - 0.095, 0.925)
    p.lay(np.maximum(d, -g), 0.014, 0.003, shade=0.82)
    pane(p, g, seed + 1)
    return p.finish(0.0, 0.42, 0.1, 0.06, np.zeros(p.Z.shape, np.float32))


# --- grilles before windows --------------------------------------------------------------------------------
def grille(w, h, seed):
    p = Piece(w, h, seed, cover=0.0)
    return p


def edge_bars(p, w, h, ys=(), r=0.011):
    for y in (0.03, h - 0.03) + tuple(ys):
        p.bar(0.0, y, w, y, r, z=0.0, flat=True)


def grille_bars(seed, w=1.55, h=1.40):
    p = grille(w, h, seed)
    n = max(3, round(w / 0.125))
    for i in range(n):
        x = w * (i + 0.5) / n
        p.bar(x, 0, x, h, 0.0075, z=0.004)
    edge_bars(p, w, h, (h / 2,) if h > 0.8 else ())
    return p.finish(0.35, 0.35, 0.4, 0.05)


def grille_rings(seed, w=1.55, h=1.40):
    """Rings between two rails, above and below."""
    p = grille(w, h, seed)
    n = max(4, round(w / 0.14))
    a = w / n
    edge_bars(p, w, h, (0.03 + a, h - 0.03 - a))
    for i in range(n):
        x = a * (i + 0.5)
        if i:
            p.bar(a * i, 0.03 + a, a * i, h - 0.03 - a, 0.0075, z=0.004)
        for y in (0.03 + a / 2, h - 0.03 - a / 2):
            p.rod(ring(x, y, a / 2 - 0.006), 0.006, z=0.002)
    return p.finish(0.3, 0.35, 0.35, 0.05)


def grille_diamonds(seed, w=1.55, h=1.40):
    p = grille(w, h, seed)
    n, m = max(2, round(w / 0.26)), max(2, round(h / 0.35))
    a, b = w / n, h / m
    for i in range(-m, n + 1):
        p.bar(a * i, 0, a * (i + m), b * m, 0.0068, z=0.003)
        p.bar(a * (i + m), 0, a * i, b * m, 0.0068, z=0.008)
    for i in range(n + 1):
        for j in range(m + 1):
            p.lay(square(p.X, p.Y, a * i, b * j, 0.022, math.pi / 4), 0.018, 0.005)
            p.lay(square(p.X, p.Y, a * (i + 0.5), b * (j + 0.5), 0.022, math.pi / 4), 0.018, 0.005)
    edge_bars(p, w, h)
    return p.finish(0.3, 0.35, 0.35, 0.05)


def grille_sun(seed, w=1.55, h=1.40):
    """Rays from the middle of the sill, two bows."""
    p = grille(w, h, seed)
    c, n = w / 2, 13
    for i in range(1, n):
        t = math.pi * i / n
        p.bar(c + 0.16 * math.cos(t), 0.03 + 0.16 * math.sin(t), c + 2.4 * math.cos(t), 0.03 + 2.4 * math.sin(t), 0.0072, z=0.003)
    for r in (0.16, 0.62):
        q = ring(c, 0.03, r, 80)
        p.rod(q[q[:, 1] >= 0.02], 0.009, z=0.004)
    edge_bars(p, w, h)
    for x in (0.02, w - 0.02):
        p.bar(x, 0, x, h, 0.011, z=0.0, flat=True)
    return p.finish(0.3, 0.35, 0.35, 0.05)


def grille_scrolls(seed, w=1.55, h=1.40):
    p = grille(w, h, seed)
    n = max(2, round(w / 0.31))
    a = w / n
    edge_bars(p, w, h, (0.30, h - 0.30))
    for i in range(n * 2 + 1):
        x = a * i / 2
        p.bar(np.clip(x, 0.01, w - 0.01), 0.0, np.clip(x, 0.01, w - 0.01), h, 0.0072, z=0.002)
    for i in range(n):
        c = a * (i + 0.5)
        for sg in (-1, 1):
            p.rod(scroll([c + sg * 0.018, 0.35], [c + sg * (a / 2 - 0.016), h / 2 - 0.02], 'S', 2.2, sg), 0.0062, z=0.006)
            p.rod(scroll([c + sg * (a / 2 - 0.016), h / 2 + 0.02], [c + sg * 0.018, h - 0.35], 'S', 2.2, -sg), 0.0062, z=0.006)
        p.ball(c, h / 2, 0.022, 0.0, col=BRASS, tint=0.3, rough=0.4)
        for y0, y1 in ((0.05, 0.28), (h - 0.28, h - 0.05)):
            p.rod(ring(c - a / 4, (y0 + y1) / 2, 0.055), 0.0055, z=0.004)
            p.rod(ring(c + a / 4, (y0 + y1) / 2, 0.055), 0.0055, z=0.004)
    return p.finish(0.2, 0.35, 0.3, 0.05)


# --- shutters, one leaf 0.60 x 1.40 -----------------------------------------------------------------------------
def shutter_louvre(seed, w=0.60, h=1.40):
    """Louvres in two fields (photo 23)."""
    p = Piece(w, h, seed, rough=0.65)
    p.Z += ((noise(p.Z.shape, 0.010, 0.4, seed + 7, 3) - 0.5) * 0.0008).astype(np.float32)
    for y0, y1 in ((0.075, h * 0.48), (h * 0.53, h - 0.075)):
        louvres(p, 0.065, y0, w - 0.065, y1, 0.040)
    p.hinges(0.012, (0.18, h - 0.18))
    return p.finish(0.05, 0.55, 0.85, 0.2)


def shutter_board(seed, w=0.60, h=1.40):
    """Four upright boards, two ledges."""
    p = Piece(w, h, seed, rough=0.7)
    p.wood(np.full(3, 0.62), np.full(3, 0.88), seed=1)
    for i in range(1, 4):
        p.groove(p.X - w * i / 4, 0.006, 0.004)
    for y in (0.22, h - 0.22):
        p.lay(rect(p.X, p.Y, 0.03, y - 0.045, w - 0.03, y + 0.045), 0.020, 0.003, shade=0.78)
        p.rivets([(w * (i + 0.5) / 4, y) for i in range(4)], 0.005, col=RUST, tint=0.0)
    p.rod([[0.05, 0.28], [w - 0.05, h - 0.28]], 0.035, z=0.0, shade=0.78, flat=True)
    return p.finish(0.05, 0.55, 0.9, 0.2)


def roller(seed, w=1.25, h=2.50):
    """A shop's rolling shutter; the other half is its mirror."""
    p = Piece(w, h, seed)
    t = (p.Y / 0.0835) % 1.0
    p.Z += (0.012 * np.maximum(np.sin(np.pi * np.clip(t / 0.82, 0, 1)), 0) ** 0.8).astype(np.float32)
    p.Z += ((noise(p.Z.shape, 0.5, 0.35, seed + 7, 2) - 0.5) * 0.014).astype(np.float32)
    p.K *= (1 - 0.45 * step(0.84, 0.94, t) * (1 - step(0.96, 1.0, t)))[..., None].astype(np.float32)
    p.lay(p.Y - 0.075, 0.020, 0.004, shade=0.70)
    p.lay(p.X - 0.035, 0.022, 0.004, shade=0.70)                 # the rail it runs in
    p.lay(rect(p.X, p.Y, w - 0.22, 0.12, w - 0.02, 0.145, 0.008), 0.040, 0.008, col=STEEL * 0.8, tint=0.0)
    p.hasp(0.16, 0.10)
    return p.finish(0.55, 0.55, 0.45, 0.14)


# --- pierced blocks, three of 0.40 x 0.40; holes let one through ------------------------------------------------------
def claustra(seed, shape):
    p = Piece(1.20, 0.40, seed, rough=0.9)
    a = 0.40
    d = np.full(p.Z.shape, 9.0, np.float32)
    for i in range(3):
        d = np.minimum(d, shape(p.X - a * (i + 0.5), p.Y - a / 2, a / 2))
    # the holes' own sides show: lit from above, dark at their upper edge
    side = blur((d < 0.014).astype(np.float32), 0.003)
    p.Z += (0.012 * step(-0.002, 0.012, d)).astype(np.float32)
    p.K *= (1 - 0.45 * side * step(0.018, 0.0, d))[..., None]
    for i in range(4):
        p.groove(p.X - a * i, 0.004, 0.005)
    p.cut(d)
    return p.finish(0.0, 0.5, 0.0, 0.10, np.zeros(p.Z.shape, np.float32))


def vent_diamonds(seed):
    """A star of four petals in a diamond (the pale green vents of photo 'Maison')."""
    def f(x, y, r):
        q = np.full(x.shape, 9.0, np.float32)
        for sx in (-1, 1):
            for sy in (-1, 1):
                u, v = x - sx * r / 2, y - sy * r / 2
                k = r / 2
                s = np.abs(u) + np.abs(v)
                ring_ = np.maximum(s - k * 0.80, k * 0.50 - s) / math.sqrt(2)
                gap = np.minimum(np.abs(u), np.abs(v))
                petals = np.maximum(ring_, 0.010 - gap)
                core = (s - k * 0.24) / math.sqrt(2)
                corner = (k * 1.16 - s) / math.sqrt(2)
                corner = np.maximum(corner, np.maximum(np.abs(u), np.abs(v)) - k * 0.86)
                q = np.minimum(q, np.minimum(np.minimum(petals, core), corner))
        return q
    return claustra(seed, f)


def vent_rings(seed):
    def f(x, y, r):
        q = np.full(x.shape, 9.0, np.float32)
        for sx in (-1, 1):
            for sy in (-1, 1):
                q = np.minimum(q, np.hypot(x - sx * r / 2, y - sy * r / 2) - r * 0.39)
        return np.minimum(q, np.hypot(x, y) - r * 0.12)
    return claustra(seed, f)


def vent_petals(seed):
    """Overlapping circles: four leaves round a small star."""
    def f(x, y, r):
        q = np.full(x.shape, 9.0, np.float32)
        k = r / 2                                              # four to a block
        for sx in (-1, 1):
            for sy in (-1, 1):
                u, v = x - sx * k, y - sy * k
                for cx, cy in ((1, 0), (0, 1)):                  # a leaf: where two circles overlap
                    a = np.maximum(np.hypot(u - cx * k, v - cy * k), np.hypot(u + cy * k, v - cx * k))
                    b = np.maximum(np.hypot(u + cx * k, v + cy * k), np.hypot(u - cy * k, v + cx * k))
                    q = np.minimum(q, np.minimum(np.maximum(a, 0), np.maximum(b, 0)) - k * 0.90)
        return q
    return claustra(seed, f)


def vent_slots(seed):
    def f(x, y, r):
        q = np.full(x.shape, 9.0, np.float32)
        for i in (-1, 0, 1):
            q = np.minimum(q, arch(x, y, i * r * 0.62 - r * 0.20, i * r * 0.62 + r * 0.20, -r * 0.82, r * 0.60))
        return q
    return claustra(seed, f)


def vent_stars(seed):
    def f(x, y, r):
        s = np.maximum(star(x, y, 0, 0, r * 0.62), -star(x, y, 0, 0, r * 0.36))
        s = np.maximum(s, np.where(np.minimum(np.abs(np.abs(x) - np.abs(y)) * 0.7, 9) < 0.008, 0.01, -1))
        c = np.maximum(np.abs(np.abs(x) - r), np.abs(np.abs(y) - r)) * 0 + (np.abs(np.abs(x) - r * 0.93) + np.abs(np.abs(y) - r * 0.93)) - r * 0.34
        c = np.maximum(c, np.maximum(np.abs(x), np.abs(y)) - r * 0.93)
        return np.minimum(np.minimum(s, star(x, y, 0, 0, r * 0.20)), c)
    return claustra(seed, f)


# --- what clothes a wall's foot or a gate's posts; it repeats ----------------------------------------------------------
def tiles_checker(seed, w=1.20, h=0.60):
    """Grey and white, 15 cm (photo 24)."""
    p = Piece(w, h, seed, tint=0.0, rough=0.25)
    a = 0.15
    i, j = np.floor(p.X / a), np.floor(p.Y / a)
    dark = ((i + j) % 2)[..., None]
    k = 0.85 + 0.3 * np.random.default_rng(seed).random((8, 16))[(j % 8).astype(int), (i % 16).astype(int)][..., None]
    p.K[:] = (lin('b9b6ae') + (lin('4b5160') - lin('b9b6ae')) * dark) * k
    f = np.minimum(np.minimum(p.X % a, a - p.X % a), np.minimum(p.Y % a, a - p.Y % a))
    p.Z -= (0.0025 * (1 - step(0.0015, 0.004, f))).astype(np.float32)
    p.K *= (0.6 + 0.4 * step(0.001, 0.003, f))[..., None]
    return p.finish(0.0, 0.5, 0.0, 0.04)


def tiles_stone(seed, w=1.20, h=0.60):
    """Slabs of beige stone, split faces."""
    p = Piece(w, h, seed, tint=0.0, rough=0.85)
    r, y = np.random.default_rng(seed), 0.0
    while y < h - 0.01:
        b = min(h - y, float(r.choice([0.10, 0.15, 0.20])))
        if h - y - b < 0.08:
            b = h - y
        x = 0.0
        while x < w - 0.01:
            a = float(r.uniform(0.18, 0.42))
            if w - x - a < 0.16:
                a = w - x
            d = rect(p.X, p.Y, x + 0.002, y + 0.002, x + a - 0.002, y + b - 0.002, 0.003)
            c = np.clip(0.5 - d / PX, 0, 1)
            z = 0.006 + r.uniform(0, 0.008)
            p.Z += ((z - 0.006 * (1 - np.clip(-d / 0.008, 0, 1)) - p.Z) * c).astype(np.float32)
            q = [lin('a08a6c'), lin('b59f80'), lin('8c7a62'), lin('c0ab8c')][int(r.integers(4))] * r.uniform(0.85, 1.1)
            p.K += (q - p.K) * c[..., None].astype(np.float32)
            x += a
        y += b
    p.Z += ((noise(p.Z.shape, 0.03, 0.02, seed + 5, 4) - 0.5) * 0.007).astype(np.float32)
    return p.finish(0.0, 0.4, 0.0, 0.10)


def tiles_brick(seed, w=1.20, h=0.60):
    """Painted brown bricks with pale joints (the court's gate, photo 28)."""
    p = Piece(w, h, seed, tint=0.0, rough=0.85)
    a, b = 0.20, 0.10
    j = np.floor(p.Y / b)
    x = (p.X + a / 2 * (j % 2)) % w
    i = np.floor(x / a)
    f = np.minimum(np.minimum(x % a, a - x % a), np.minimum(p.Y % b, b - p.Y % b))
    k = 0.75 + 0.5 * np.random.default_rng(seed).random((6, 8))[(j % 6).astype(int), (i % 8).astype(int)][..., None]
    m = step(0.006, 0.011, f)
    p.K[:] = lin('b8ab92') + (lin('5d3b28') * k - lin('b8ab92')) * m[..., None]
    p.Z += (0.008 * m).astype(np.float32)
    p.Z += ((noise(p.Z.shape, 0.02, 0.02, seed + 5, 3) - 0.5) * 0.003).astype(np.float32)
    return p.finish(0.0, 0.45, 0.0, 0.08)


def tiles_star(seed, w=1.20, h=0.60):
    """Glazed stars, green, white and blue."""
    p = Piece(w, h, seed, tint=0.0, rough=0.2)
    a = 0.20
    u, v = (p.X % a) - a / 2, (p.Y % a) - a / 2
    s = np.minimum(np.maximum(np.abs(u), np.abs(v)), np.maximum(np.abs(u + v), np.abs(u - v)) / math.sqrt(2))
    p.K[:] = lin('c9c4b4')
    for r, c in ((0.36, '2f6a56'), (0.27, 'c9c4b4'), (0.20, '2f5277'), (0.10, 'b58a3a')):
        k = np.clip(0.5 - (s - a * r) / PX, 0, 1)
        p.K += (lin(c) - p.K) * k[..., None].astype(np.float32)
        p.Z -= (0.0015 * np.clip(1 - np.abs(s - a * r) / 0.002, 0, 1)).astype(np.float32)
    f = np.minimum(np.minimum(p.X % a, a - p.X % a), np.minimum(p.Y % a, a - p.Y % a))
    p.Z -= (0.002 * (1 - step(0.001, 0.003, f))).astype(np.float32)
    return p.finish(0.0, 0.45, 0.0, 0.04)


# --- what stands on gates and walls, and small things ------------------------------------------------------------------
def spears(seed, w=1.56, h=0.24):
    p = Piece(w, h, seed, cover=0.0)
    n = 12
    p.bar(0, 0.05, w, 0.05, 0.010, z=0.0, flat=True)
    for i in range(n):
        x = w * (i + 0.5) / n
        p.bar(x, 0, x, 0.17, 0.0075, z=0.003)
        q = np.maximum(np.abs(p.X - x) - 0.021 * np.clip((h - 0.004 - p.Y) / 0.075, 0, 1) * step(0.150, 0.170, p.Y), np.maximum(0.150 - p.Y, p.Y - (h - 0.004)))
        p.lay(q, 0.012, 0.006, col=BRASS, tint=0.0, rough=0.4)
    return p.finish(0.25, 0.3, 0.3, 0.05)


def rail(seed, w=1.20, h=0.85):
    """A balcony's iron rail."""
    p = Piece(w, h, seed, cover=0.0)
    p.bar(0, h - 0.02, w, h - 0.02, 0.018, z=0.0, shade=0.84)
    for y in (0.04, h - 0.16):
        p.bar(0, y, w, y, 0.010, z=0.0, flat=True)
    n = 8
    for i in range(n):
        x = w * (i + 0.5) / n
        p.bar(x, 0.04, x, h - 0.02, 0.0072, z=0.003)
        p.rod(ring(w * i / n, h - 0.09, 0.052), 0.0055, z=0.002)
    for i in range(0, n, 2):
        x = w * (i + 1) / n
        for sg in (-1, 1):
            p.rod(scroll([x + sg * 0.012, 0.14], [x + sg * 0.062, h - 0.24], 'S', 2.2, sg), 0.006, z=0.006)
    return p.finish(0.3, 0.35, 0.4, 0.05)


def meter(seed, w=0.30, h=0.50):
    """The electricity company's box, a stencilled number under it."""
    p = Piece(w, h, seed, cover=0.0)
    p.lay(rect(p.X, p.Y, 0.03, 0.14, 0.27, 0.48, 0.012), 0.05, 0.010, col=lin('8f8d84'), tint=0.0, rough=0.6)
    p.lay(rect(p.X, p.Y, 0.08, 0.30, 0.22, 0.42, 0.01), 0.046, 0.002, col=GLASS, tint=0.0, rough=0.15)
    p.lay(rect(p.X, p.Y, 0.10, 0.34, 0.20, 0.38), 0.047, 0.001, col=lin('b9b6a6'), tint=0.0, rough=0.4)
    p.bar(0.15, 0.0, 0.15, 0.14, 0.012, z=0.0, col=lin('4c4a46'), tint=0.0)
    return p.finish(0.0, 0.6, 0.2, 0.06)


THINGS = dict(
    door_steel=(door_steel, 11), door_iron=(door_iron, 12), door_carved=(door_carved, 13), door_wood=(door_wood, 14),
    door_sheet=(door_sheet, 15), door_glass=(door_glass, 16), door_louvre=(door_louvre, 17), door_pierced=(door_pierced, 18),
    gate_panels=(gate_panels, 21), gate_diamond=(gate_diamond, 22), gate_scroll=(gate_scroll, 23), gate_ribs=(gate_ribs, 24),
    gate_boards=(gate_boards, 25), gate_stars=(gate_stars, 26),
    window_slide=(window_slide, 31), window_wood=(window_wood, 32), window_small=(window_small, 33), window_tall=(window_tall, 34),
    grille_bars=(grille_bars, 41), grille_rings=(grille_rings, 42), grille_diamonds=(grille_diamonds, 43), grille_sun=(grille_sun, 44), grille_scrolls=(grille_scrolls, 45),
    grille_small=(lambda s: grille_bars(s, 0.55, 0.55), 46), grille_tall=(lambda s: grille_rings(s, 0.80, 1.35), 47),
    shutter_louvre=(shutter_louvre, 51), shutter_board=(shutter_board, 52), roller=(roller, 53),
    vent_diamonds=(vent_diamonds, 61), vent_rings=(vent_rings, 62), vent_petals=(vent_petals, 63), vent_slots=(vent_slots, 64), vent_stars=(vent_stars, 65),
    tiles_checker=(tiles_checker, 71), tiles_stone=(tiles_stone, 72), tiles_brick=(tiles_brick, 73), tiles_star=(tiles_star, 74),
    spears=(spears, 81), rail=(rail, 82), meter=(meter, 83))


RUNS = ('vent', 'tiles', 'rail', 'spears')                    # laid one after the other in a row


def draw(name):
    f, seed = THINGS[name]
    p = f(seed)
    return name, p.w, p.h, p.texels()


def pack(sizes):
    """A place for each: the free corner that leaves the least beside it."""
    free, at = [(0, 0, WIDE, HIGH)], {}
    for n, (w, h) in sorted(sizes.items(), key=lambda q: (-max(q[1]), -min(q[1]), q[0])):
        w, h = w + 2 * PAD, h + 2 * PAD
        fits = [(min(c - w, d - h), max(c - w, d - h), a, b) for a, b, c, d in free if w <= c and h <= d]
        assert fits, 'the sheet is too small for ' + n
        _, _, x, y = min(fits)
        at[n] = (x + PAD, y + PAD)
        new = []
        for a, b, c, d in free:
            if x >= a + c or x + w <= a or y >= b + d or y + h <= b:
                new.append((a, b, c, d))
                continue
            new += [q for q in ((a, b, x - a, d), (x + w, b, a + c - x - w, d), (a, b, c, y - b), (a, y + h, c, b + d - y - h)) if q[2] > 0 and q[3] > 0]
        free = [q for i, q in enumerate(new) if not any(i != j and r[0] <= q[0] and r[1] <= q[1] and r[0] + r[2] >= q[0] + q[2] and r[1] + r[3] >= q[1] + q[3] and (r != q or j < i) for j, r in enumerate(new))]
    return at, max(at[n][1] + sizes[n][1] + PAD for n in at)


def roughcast(path, n=512, size=1.2):
    """Plaster thrown on with the broom: lumps of one to three centimetres, dark between them. A tile of 1.2 m, its slopes and its height."""
    rng = np.random.default_rng(5)
    k = n * 2
    m = k / size
    Z = np.zeros((k, k), np.float32)
    y, x = np.mgrid[0:k, 0:k].astype(np.float32)
    for r0, r1, many in ((0.006, 0.010, 5200), (0.009, 0.017, 2600)):
        for cx, cy, r, sq, turn, h in zip(rng.uniform(0, k, many), rng.uniform(0, k, many), rng.uniform(r0, r1, many) * m, rng.uniform(0.6, 1.0, many), rng.uniform(0, math.pi, many), rng.uniform(0.5, 1.0, many)):
            q = int(r) + 2
            u, v = np.meshgrid(np.arange(-q, q + 1), np.arange(-q, q + 1))
            a, b = u * math.cos(turn) + v * math.sin(turn), (v * math.cos(turn) - u * math.sin(turn)) / sq
            d = np.sqrt(np.clip(1 - (a * a + b * b) / (r * r), 0, 1)) * r / m * h * 0.55
            iy, ix = (int(cy) + v) % k, (int(cx) + u) % k
            Z[iy, ix] = np.maximum(Z[iy, ix], d)
    Z = np.roll(cv2.GaussianBlur(np.tile(Z, (3, 3)), (0, 0), 0.0012 * m)[k:2 * k, k:2 * k], 0)
    gx, gy = (np.roll(Z, -1, 1) - np.roll(Z, 1, 1)) * m / 2, (np.roll(Z, 1, 0) - np.roll(Z, -1, 0)) * m / 2      # (y up)
    low = cv2.GaussianBlur(np.tile(Z, (3, 3)), (0, 0), 0.012 * m)[k:2 * k, k:2 * k]
    h = np.clip(0.62 + (Z - low) / 0.0045, 0, 1)
    out = np.dstack([-gx * 0.40 + 0.5, -gy * 0.40 + 0.5, h])
    out = cv2.resize(np.clip(out, 0, 1), (n, n), interpolation=cv2.INTER_AREA)
    cv2.imwrite(path, np.round(out[..., ::-1] * 255).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 92])


def srgb(a):
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 1e-9) ** (1 / 2.4) - 0.055)


def main():
    with multiprocessing.get_context('fork').Pool(4) as pool:
        got = {n: (w, h, t) for n, w, h, t in pool.imap_unordered(draw, sorted(THINGS), 1)}
    sizes = {n: (t['A'].shape[1], t['A'].shape[0]) for n, (_, _, t) in got.items()}
    at, high = pack(sizes)
    print('%d things, %d of %d rows used' % (len(got), high, HIGH))
    assert high <= HIGH
    col, nor = np.zeros((HIGH, WIDE, 4), np.float32), np.zeros((HIGH, WIDE, 4), np.float32)
    nor[..., :2], nor[..., 2] = 0.5, 0.6
    where = {}
    for n, (w, h, t) in sorted(got.items()):
        x, y = at[n]
        a, b = sizes[n]
        # what lies round a thing is its own edge, so that it does not run into its neighbour from afar
        e = lambda q: cv2.copyMakeBorder(q, PAD, PAD, PAD, PAD, cv2.BORDER_REPLICATE)
        runs = n.split('_')[0] in RUNS
        if runs:                                               # (what is laid in rows: the next one begins there)
            e = lambda q: cv2.copyMakeBorder(cv2.copyMakeBorder(q, 0, 0, PAD, PAD, cv2.BORDER_WRAP), PAD, PAD, 0, 0, cv2.BORDER_REPLICATE)
        thin = n.split('_')[0] in ('grille', 'spears', 'rail', 'meter')
        A = cv2.copyMakeBorder(t['A'], PAD, PAD, PAD, PAD, cv2.BORDER_CONSTANT, value=0) if thin and not runs else (np.pad(np.pad(t['A'], ((0, 0), (PAD, PAD)), 'wrap'), ((PAD, PAD), (0, 0))) if thin else e(t['A']))
        K = t['K']
        if thin:                                               # the bars' colour behind the holes too
            k = cv2.GaussianBlur(np.dstack([K * t['A'][..., None], t['A']]), (0, 0), 9)
            m = np.clip(t['A'], 0, 1)[..., None]
            K = K * m + (k[..., :3] / np.maximum(k[..., 3:], 1e-3)) * (1 - m)
        s = (slice(y - PAD, y + b + PAD), slice(x - PAD, x + a + PAD))
        col[s] = np.dstack([srgb(np.clip(e(K), 0, 1)), A])
        nor[s] = np.dstack([e(t['N']) * 0.5 + 0.5, e(t['R']), e(t['T'])])
        where[n] = [round(x / WIDE, 6), round(y / HIGH, 6), round((x + a) / WIDE, 6), round((y + b) / HIGH, 6), round(w, 3), round(h, 3)]
    os.makedirs(OUT, exist_ok=True)
    u8 = lambda a: np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)
    cv2.imwrite(OUT + '/fronts_col.webp', u8(col[..., [2, 1, 0, 3]]), [cv2.IMWRITE_WEBP_QUALITY, 92])
    cv2.imwrite(OUT + '/fronts_nor.webp', u8(nor[..., [2, 1, 0, 3]]), [cv2.IMWRITE_WEBP_QUALITY, 94])
    # in the order of THINGS: a thing's number there is what the houses' files name it by
    open(OUT + '/fronts.json', 'w').write('[\n' + ',\n'.join(json.dumps([n, *where[n], int(n.split('_')[0] in RUNS)]) for n in THINGS) + '\n]\n')
    roughcast(OUT + '/roughcast.webp')
    if len(sys.argv) > 1:
        contact(sys.argv[1], col, nor)


def contact(path, col, nor):
    """How they look in the sun, painted: for judging by eye."""
    paints = dict(door_steel='6b4a32', door_iron='26221e', door_sheet='3f7f86', door_glass='8b8d8b', door_louvre='8fa3a8', door_pierced='4d6b57', door_carved='7a5230', door_wood='8a5a32',
                  gate_panels='c9c6ba', gate_diamond='4d7391', gate_scroll='23211f', gate_ribs='5c7f6b', gate_boards='4a4441', gate_stars='5b3b2a', roller='7f93a0', shutter_louvre='4a7396', shutter_board='6d8f7c')
    J = json.load(open(OUT + '/fronts.json'))
    tint = np.ones((HIGH, WIDE, 3), np.float32) * lin('cfc8b8')
    for n, u0, v0, u1, v1, w, h, _ in J:
        c = paints.get(n, {'window': 'c9cbc8', 'grille': '6f8b88', 'vent': 'c6cfa6', 'rail': '3a3a38', 'spears': '262422'}.get(n.split('_')[0], 'd8cfc0'))
        tint[int(v0 * HIGH):int(v1 * HIGH) + 1, int(u0 * WIDE):int(u1 * WIDE) + 1] = lin(c)
    K = np.where(col[..., :3] <= 0.04045, col[..., :3] / 12.92, ((col[..., :3] + 0.055) / 1.055) ** 2.4)
    K = K * (1 + (tint * 1.25 - 1) * nor[..., 3:])
    n = np.dstack([nor[..., 0] * 2 - 1, nor[..., 1] * 2 - 1])
    z = np.sqrt(np.clip(1 - (n ** 2).sum(-1), 0.01, 1))
    L = np.array([-0.55, 0.60, 0.58])
    lit = np.clip(n[..., 0] * L[0] + n[..., 1] * L[1] + z * L[2], 0, 1)
    v = np.array([0.0, 0.0, 1.0])
    hv = (L + v) / np.linalg.norm(L + v)
    g = 2.0 / np.clip(nor[..., 2], 0.08, 1) ** 4
    spec = np.clip(n[..., 0] * hv[0] + n[..., 1] * hv[1] + z * hv[2], 0, 1) ** g * (g + 2) / 8 * 0.04
    img = K * (0.42 + 1.05 * lit[..., None] * np.array([1.0, 0.93, 0.82])) + spec[..., None] * lit[..., None]
    back = lin('30353a')
    img = img * col[..., 3:] + back * (1 - col[..., 3:])
    cv2.imwrite(path, np.round(srgb(np.clip(img, 0, 1))[..., ::-1] * 255).astype(np.uint8))


if __name__ == '__main__':
    main()
