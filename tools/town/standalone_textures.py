"""The pictures of the standalone Sheraton (standalone.py): what the game's
shaders work out while it runs, painted once. Each function gives
{'look': {'diff': (name, file bytes), 'nor': ..., 'orm': ...}, 'gain': what the
picture has to be multiplied with, 'tile': metres it covers, ...}. The pictures
repeat without a seam; their first row is the wall's upper end."""
import functools
import os

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
ART = os.path.normpath(os.path.join(here, '../../game/art/third_party'))
GROUND, TEX = os.path.join(ART, 'polyhaven/ground/'), os.path.join(ART, 'polyhaven/tex/')
DUST = np.array([0.448, 0.264, 0.126])                         # the street's dust, linear
SAND = np.array([0.45, 0.30, 0.16])                            # the town's sand, seen from afar
UNDER = np.array([0.42, 0.35, 0.27])                           # a white ceiling out of doors: what the dust has left of it


def lin(x):
    x = np.asarray(x, np.float32)
    return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)


def srgb(x):
    x = np.clip(np.asarray(x, np.float32), 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


@functools.lru_cache(None)
def picture(path):
    im = cv2.imread(path, cv2.IMREAD_UNCHANGED)
    return im[:, :, ::-1].copy() if im.shape[2] == 3 else im[:, :, [2, 1, 0, 3]].copy()


def colour(name, k, n):
    """A ground photograph k x k times on n x n pixels, linear."""
    return _times(lin(cv2.resize(picture(GROUND + name + '.jpg'), (-(-n // k),) * 2, interpolation=cv2.INTER_AREA) / 255.0), k, n)


def relief(name, k, n):
    """The same of a _nh picture: slope x, y (-1..1) and height."""
    im = _times(cv2.resize(picture(GROUND + name + '.jpg'), (-(-n // k),) * 2, interpolation=cv2.INTER_AREA) / 255.0, k, n)
    return im[..., :2] * 2 - 1, im[..., 2]


def _times(im, k, n):
    im = np.tile(im.astype(np.float32), (k, k, 1))
    return im if len(im) == n else cv2.resize(im, (n, n), interpolation=cv2.INTER_AREA)


def cloud(n, cells, seed, octaves=5):
    """Soft noise that repeats: 0..1, mean 0.5. `cells`: how many lumps across (one number or two)."""
    r = np.random.default_rng(seed)
    cy, cx = (cells, cells) if np.isscalar(cells) else cells
    s, a = np.zeros((n, n), np.float32), 1.0
    for _ in range(octaves):
        if max(cx, cy) > n / 2:
            break
        g = r.random((int(cy), int(cx)), np.float32)
        g = np.pad(g, 2, mode='wrap')
        q = cv2.resize(g, (int(n * (cx + 4) / cx), int(n * (cy + 4) / cy)), interpolation=cv2.INTER_CUBIC)
        y, x = int(round(2 * n / cy)), int(round(2 * n / cx))
        s += a * (q[y:y + n, x:x + n] - 0.5)
        a *= 0.5
        cx, cy = cx * 2, cy * 2
    return np.clip(0.5 + s / s.std() * 0.15, 0, 1)


def step(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    if np.ndim(k) == 2 and (np.ndim(a) == 3 or np.ndim(b) == 3):
        k = k[..., None]
    return a * (1 - k) + b * k


def pack(name, col, slope=None, strength=0.8, q=88, half=True):
    """Linear colour and slopes to JPEG files; gain: so that the picture uses its whole range."""
    gain = float(np.percentile(col.max(2), 99.7))
    diff = np.round(srgb(col / gain) * 255).astype(np.uint8)
    out = dict(diff=(name, jpg(diff, q)))
    if slope is not None:
        s = cv2.resize(slope, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA) if half else slope
        out['nor'] = (name + ' relief', jpg(normal(s * strength), 90))
    return out, gain


def normal(s):
    z = np.sqrt(np.clip(1 - (s ** 2).sum(2), 0.05, 1))
    v = np.concatenate([s, z[..., None]], 2)
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    return np.round((v * 0.5 + 0.5) * 255).astype(np.uint8)


def jpg(rgb, q=88):
    return cv2.imencode('.jpg', rgb[:, :, ::-1], [cv2.IMWRITE_JPEG_QUALITY, q])[1].tobytes()


def png(im):
    return cv2.imencode('.png', im[:, :, [2, 1, 0, 3]] if im.ndim == 3 and im.shape[2] == 4 else im, [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tobytes()


# -- walls, floors, roofs ---------------------------------------------------------------------------------
@functools.lru_cache(None)
def plaster(name, paint):
    """ruin_wall.gdshader for a large, looked-after building (mark 24), told as a share of its paint."""
    n, tile = 2048 if name.startswith('Ochre') else 1024, 10.4
    paint = np.array(paint, np.float32)
    v = colour('plaster_diff', 4, n).mean(2) / 0.27
    lo_, mi_, hi_ = cloud(n, 4, 1), cloud(n, 17, 2), cloud(n, 95, 3, 4)
    lo, mi, hi = 0.5 + (lo_ - 0.5) * 0.25, 0.5 + (mi_ - 0.5) * 0.12, 0.5 + (hi_ - 0.5) * 0.20
    col = paint * (mix(1.0, v, 0.55) * (0.90 + 0.22 * lo))[..., None]
    run = step(0.52, 0.80, cloud(n, (2, 40), 4) * 0.6 + cloud(n, (3, 140), 5) * 0.4)
    col = col * (1 - 0.10 * run[..., None] * np.array([0.52, 0.56, 0.62], np.float32))
    worn = 0.75 + 0.25 * step(0.28, 0.72, lo * 0.55 + mi * 0.45)
    col = col * mix(np.array([0.60, 0.55, 0.48], np.float32), np.array([0.86, 0.84, 0.80], np.float32), worn[..., None]) * 1.10
    d = 0.4 * (0.10 + 0.26 * step(0.35, 0.75, lo_ * 0.7 + hi * 0.3))
    col = mix(col, np.array([0.56, 0.43, 0.29], np.float32) * (0.85 + 0.3 * v)[..., None], d + 0.05)
    s, _ = relief('plaster_nh', 4, n)
    look, gain = pack(name, col / paint, s, 0.9, 86)
    return dict(look=look, gain=gain, tile=tile)


@functools.lru_cache(None)
def streaks():
    """trim.gdshader on pale mouldings: the rain's dirt runs down them (a share of the paint)."""
    n, tile = 1024, 8.0
    run = cloud(n, (2, 48), 6) * 0.62 + cloud(n, (4, 220), 7, 4) * 0.38
    run = 0.5 + (run - run.mean()) / run.std() * 0.125
    col = (0.86 + 0.20 * cloud(n, 9, 8) + 0.10 * (cloud(n, 136, 9, 3) - 0.5))[..., None] * (1 - step(0.50, 0.82, run)[..., None] * np.array([0.22, 0.27, 0.34], np.float32))
    look, gain = pack('Streaks of dirt', col, None, q=86)
    return dict(look=look, gain=gain, tile=tile)


@functools.lru_cache(None)
def water():
    """basin.gdshader: still water, green and brown, scum on it."""
    n, tile = 1024, 21.0
    a, b = cloud(n, 23, 88), cloud(n, 149, 89, 4)
    scum = step(0.56, 0.72, a * 0.7 + b * 0.3)
    col = mix(mix(np.array([0.045, 0.062, 0.030], np.float32), np.array([0.028, 0.052, 0.040], np.float32), a[..., None]), np.array([0.23, 0.21, 0.10], np.float32) * (0.6 + 0.8 * b)[..., None], scum * 0.75)
    look, gain = pack('Pool water', col, None, q=88)
    o = np.zeros((n, n, 3), np.uint8)
    o[..., 0], o[..., 1] = 255, np.round((0.045 + 0.705 * scum) * 255)
    look['orm'] = ('Pool water, how smooth', jpg(cv2.resize(o, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA), 84))
    return dict(look=look, gain=gain, tile=tile)


def _sand(n, k, seed):
    """The sand's own picture (aerial_beach_01), as the game tints it."""
    im = cv2.resize(picture(os.path.join(ART, 'pbr/aerial_beach_01_diff_2k.jpg')), (n // k, n // k), interpolation=cv2.INTER_AREA)
    s = np.tile(lin(im / 255.0), (k, k, 1))
    return mix(s.mean(2, keepdims=True), s, 0.45) * np.array([1.0, 0.875, 0.70], np.float32) * ((0.94 + 0.30 * cloud(n, 3, seed)) * 1.16)[..., None]


@functools.lru_cache(None)
def roof():
    """ruin_floor.gdshader, the roof's cement under dust and sand."""
    n, tile, sandy = 1024, 10.8, 0.35
    c = colour('cast_diff', 4, n)
    lo, mi, hi = cloud(n, 5, 11), cloud(n, 22, 12), cloud(n, 118, 13, 3)
    col = mix(c.mean(2, keepdims=True), c, 0.45) * 1.75 * (0.8 + 0.4 * mi)[..., None] * np.array([0.95, 0.874, 0.76], np.float32)
    return _dusty('Roof', col, *relief('cast_nh', 4, n), 0.4, sandy, lo, mi, hi, n, 2, tile)


@functools.lru_cache(None)
def tiles_floor():
    n, tile, sandy = 2048, 9.6, 0.30
    c, (s, h) = colour('tile_a_diff', 4, n), relief('tile_a_nh', 4, n)
    cem, (s2, _) = colour('cast_diff', 4, n), relief('cast_nh', 4, n)
    lo, mi, hi = cloud(n, 4, 21), cloud(n, 20, 22), cloud(n, 105, 23, 4)
    cell = np.random.default_rng(24).random((24, 24)) < 0.05                          # tiles that have come off
    gone = np.kron(cell, np.ones((n // 24 + 1,) * 2))[:n, :n].astype(np.float32)
    col = mix(c * (0.70 + 0.35 * mi)[..., None], mix(cem.mean(2, keepdims=True), cem, 0.45) * 1.5 * (0.8 + 0.4 * mi)[..., None], gone)
    return _dusty('Beige tiles', col, mix(s, s2, gone), h, mix(h, 0.15, gone), sandy, lo, mi, hi, n, 2, tile)


def _dusty(name, col, s, h, low, sandy, lo, mi, hi, n, k, tile):
    deep = sandy * 0.95 + (lo - 0.5) * 0.9 + (mi - 0.5) * 0.45 + (hi - 0.5) * 0.12 - 0.10
    cover = step(low * 0.55, low * 0.55 + 0.22, deep)
    sand = _sand(n, k, 31)
    film = np.clip(0.20 + 0.5 * step(-0.2, 0.4, deep), 0, 0.7)
    col = mix(mix(col, sand * 0.85, film * 0.6), sand, cover)
    look, gain = pack(name, col, s * (1 - cover)[..., None], 0.8, 86)
    return dict(look=look, gain=gain, tile=tile)


@functools.lru_cache(None)
def lattice():
    """lattice.gdshader: slanting bars 15 cm apart, one can look through."""
    n, tile = 512, 0.60
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x, y = (x + 0.5) / n * tile, -(y + 0.5) / n * tile
    bar = 0.29
    a = np.abs((x + y) / 0.15 % 1.0 - 0.5) * 2 - (1 - bar)
    b = np.abs((x - y) / 0.15 % 1.0 - 0.5) * 2 - (1 - bar)
    e = np.clip(np.where(a >= 0, a, b) / bar, 0, 1)
    c = np.where(a >= 0, 1.0, 0.80) * (0.78 + 0.30 * step(0.0, 0.45, e)) * (0.88 + 0.24 * cloud(n, 3, 41, 3))
    px = tile / n / 0.15 * 2
    alpha = np.clip(np.maximum(a, b) / px + 0.5, 0, 1)
    gain = float(c.max())
    im = np.concatenate([np.repeat(srgb(c / gain)[..., None], 3, 2), alpha[..., None]], 2)
    return dict(look=dict(diff=('Lattice', png(np.round(im * 255).astype(np.uint8)))), gain=gain, tile=tile)


@functools.lru_cache(None)
def clay():
    """tiles.gdshader: round clay tiles in rows, 24 x 36 cm."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    px, py = (x + 0.5) / n * 8, (n - y - 0.5) / n * 8
    fx, fy = px % 1, py % 1
    k = np.random.default_rng(51).random((8, 8))[py.astype(int) % 8, px.astype(int) % 8].astype(np.float32)
    q = fx * 2 - 1
    r = 1 - q * q
    big = cloud(n, 2, 52)
    c = (0.20 + 0.80 * (0.72 + 0.50 * k)) * (0.88 + 0.22 * big) * (0.42 + 0.58 * step(0, 0.5, r)) * (0.55 + 0.45 * step(0, 0.16, fy))
    col = np.repeat(c[..., None], 3, 2) + np.array([0.10, 0.45, 0.75], np.float32) * (0.10 * step(0.45, 0.85, big))[..., None]
    s = np.stack([0.80 * q, np.full_like(q, -0.2)], 2)
    look, gain = pack('Clay tiles', col, s, 1.0, 88)
    return dict(look=look, gain=gain, tile=(1.92, 2.88))


# -- windows ------------------------------------------------------------------------------------------------
def windows(surfaces, scale=52, width=2048):
    """vitre.gdshader for every pane of the house, seen from straight before it."""
    seen = {}
    for a in surfaces:
        for m, c in zip(a['M'].tolist(), a['C'].tolist()):
            seen.setdefault((*m, *[int(round(v * 100)) for v in c]), c)
    todo = []
    for k, c in seen.items():
        w, h = max(k[2] / 255 * 16, 0.1), max(k[3] / 255 * 16, 0.1)
        f = min(1.0, 420 / (max(w, h) * scale))                                        # (the halls' tall panes need no finer picture)
        todo.append((k, c, w, h, max(int(w * scale * f), 8), max(int(h * scale * f), 8)))
    todo.sort(key=lambda t: -t[5])
    x = y = row = 0
    place = {}
    for k, c, w, h, nx, ny in todo:
        if x + nx + 4 > width:
            x, y, row = 0, y + row, 0
        place[k] = (x + 2, y + 2)
        x += nx + 4
        row = max(row, ny + 4)
    H = 1 << int(np.ceil(np.log2(y + row)))
    im, orm = np.zeros((H, width, 3), np.float32), np.zeros((H, width, 3), np.float32)
    at = {}
    noise = cloud(512, 10, 61)
    for k, c, w, h, nx, ny in todo:
        px, py = place[k]
        col, rough = _pane(k, c, w, h, nx, ny, noise)
        im[py - 2:py + ny + 2, px - 2:px + nx + 2] = np.pad(col, ((2, 2), (2, 2), (0, 0)), mode='edge')
        orm[py - 2:py + ny + 2, px - 2:px + nx + 2, 1] = np.pad(rough, 2, mode='edge')
        at[k] = (px / width, py / H, nx / width, ny / H, w, h)
    d = np.round(srgb(im) * 255).astype(np.uint8)
    o = np.round(np.clip(orm, 0, 1) * 255).astype(np.uint8)
    o[..., 0] = 255
    return dict(at=at, look=dict(diff=('Windows', jpg(d, 88)), orm=('Windows, how smooth', jpg(cv2.resize(o, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA), 84))), size=(width, H), many=len(todo))


def _hash(x, y):
    return (np.sin(x * 127.1 + y * 311.7) * 43758.5453) % 1.0


def _pane(k, c, w, h, nx, ny, noise):
    code, id_ = k[0], k[1] / 255.0
    X, Y = np.meshgrid((np.arange(nx) + 0.5) / nx * w, (ny - np.arange(ny) - 0.5) / ny * h)
    mx, my = max(code // 16, 1), max(code % 16, 1)
    ox, oy = w / mx, h / my
    cx, cy = np.clip(np.floor(X / ox), 0, mx - 1), np.clip(np.floor(Y / oy), 0, my - 1)
    fx, fy = X - cx * ox, Y - cy * oy
    e = np.minimum(np.minimum(fx, ox - fx), np.minimum(fy, oy - fy))
    bar = 1 - step(0.045, 0.045 + w / nx, e)
    who = _hash(cx + np.floor(id_ * 251), cy + np.floor(id_ * 251))
    u, v = (fx - ox * (0.35 + 0.3 * who)) / ox, (fy - oy * (0.35 + 0.3 * (who * 13 % 1))) / oy
    ang = np.arctan2(v, u)
    jag = 0.30 + 0.16 * np.abs((ang * (1.6 + who) + who * 7) % 1 - 0.5) + 0.20 * np.abs((ang * 0.95 + who * 3) % 1 - 0.5)
    gone = (who <= c[3]) * (np.hypot(u, v) <= jag * (1.1 + 0.9 * (who * 5 % 1)))
    hall = float(h >= 4.0)
    d = np.stack([(X - w / 2) / 12, (Y - h / 2) / 12, np.ones_like(X)], 2)
    d /= np.linalg.norm(d, axis=2, keepdims=True)
    lo = np.array([-1.3 - 2 * hall, -0.25, 0.0])
    hi = np.array([w + 1.3 + 2 * hall, max(h + 0.6, 5.6) if hall else 2.72, 13.0 if hall else 5.2])
    if h < 2.0:
        lo[1], hi[1] = -1.1, 1.7
    p = np.stack([X, Y, np.zeros_like(X)], 2)
    reach = (np.where(d >= 0, hi, lo) - p) / (d + 1e-5)
    t = reach.min(2)
    q = p + d * t[..., None]
    wall = np.array([0.44, 0.41, 0.36] if (id_ * 7) % 1 >= 0.5 else [0.50, 0.45, 0.37])
    col = np.where((t == reach[..., 1])[..., None], np.where(d[..., 1:2] > 0, [[0.52, 0.50, 0.46]], [[0.30, 0.21, 0.16]]), wall * 0.8)
    back = np.broadcast_to(wall, col.shape).copy()
    door = (np.abs(q[..., 0] - w * (0.15 + 0.7 * ((id_ * 17) % 1))) <= 0.48) & (q[..., 1] <= 1.95)
    back[door] = [0.075, 0.055, 0.04]
    if not hall and (id_ * 23) % 1 >= 0.45:
        back[~door & (q[..., 1] <= 1.0)] = [0.20, 0.15, 0.11]
    col = np.where((t == reach[..., 2])[..., None], back, col)
    col = col * ((0.26 if hall else 0.23) * np.exp(-q[..., 2] * (0.16 if hall else 0.36)))[..., None]
    if not hall and (id_ * 11.3) % 1 >= 0.20:
        edge = np.abs(X / w - 0.5) * 2 + 0.02 * np.sin(Y * 3 + id_ * 40)
        cloth = edge >= 0.12 + 0.80 * ((id_ * 3.7) % 1)
        fold = 0.72 + 0.28 * np.sin(X * 52 + 2 * np.sin(Y * 0.7 + id_ * 9))
        col = np.where(cloth[..., None], np.array(c[:3]) ** 2 * 0.75 * fold[..., None], col)
    n = noise[((Y * 0.13 + id_) * 512).astype(int) % 512, ((X * 0.35 + id_) * 512).astype(int) % 512]
    dirt = 0.30 + 0.5 * step(0.35, 0.75, n) + 0.35 * step(0.5, 0.0, fy / oy)
    pane = mix(col * 0.80, np.array([0.139, 0.118, 0.088]), 0.02 + 0.11 * dirt)
    col = np.where(gone[..., None], col, pane)
    col = mix(col, np.array([0.070, 0.048, 0.033]), bar)
    return col.astype(np.float32), mix(np.where(gone, 1.0, 0.06 + 0.16 * dirt), 0.5, bar).astype(np.float32)


# -- the land -------------------------------------------------------------------------------------------------
@functools.lru_cache(None)
def ground(kind):
    """grounds.gdshader, kind by kind, without the sand (that is a sheet of its own: sand_sheet)."""
    L = lambda c: c @ np.array([0.30, 0.59, 0.11], np.float32)
    one, deep = np.ones(3, np.float32), None
    if kind == 0:
        n, tile = 2048, 6.1
        t, (s, h) = colour('flags_diff', 2, n), relief('flags_nh', 2, n)
        stone = np.kron(np.random.default_rng(70).random((16, 12)), np.ones((n // 16, n // 12 + 1)))[:n, :n].astype(np.float32)
        col = (mix(1.0, L(t) / 0.27, 0.85) * (0.78 + 0.34 * cloud(n, 14, 71)))[..., None] * mix(np.array([1.10, 0.98, 0.86], np.float32), np.array([0.88, 0.97, 1.04], np.float32), 0.25 + 0.5 * cv2.GaussianBlur(stone, (0, 0), 5)[..., None])
        k, rough, deep = 0.75, 0.92, 1 - h
    elif kind == 1:
        n, tile = 1024, 6.8
        t, (s, h) = colour('slabs_diff', 2, n), relief('slabs_nh', 2, n)
        col = (mix(1.0, L(t) / 0.118, 0.70) * (0.84 + 0.30 * cloud(n, 16, 72)))[..., None] * one
        k, rough, deep = 0.8, 0.92, 1 - h
    elif kind in (2, 7):
        n, tile = 1024, 7.2
        t, (s, h) = colour('asphalt_diff', 2, n), relief('asphalt_nh', 2, n)
        lo, mi, hi = cloud(n, 3, 73), cloud(n, 17, 74), cloud(n, 79, 75, 3)
        col = mix(t * np.array([0.92, 0.90, 0.90], np.float32), np.array([0.24, 0.20, 0.155], np.float32), 0.04 + 0.12 * step(0.35, 0.7, lo)) * (0.74 + 0.3 * mi)[..., None]
        k, rough = 0.8, 0.86
        if kind == 7:                                                                   # worn paint, told as a share of the paint
            worn = step(0.40, 0.56, hi * 0.5 + mi * 0.35 + (1 - h) * 0.30)
            col = mix(one * 1.0, np.clip(col / 0.55, 0, 1), worn * 0.85)
    elif kind == 3:
        n, tile = 1024, 7.8
        t, (s, h) = colour('turf_diff', 3, n), relief('turf_nh', 3, n)
        green = step(0.34, 0.60, cloud(n, 4, 76) * 0.65 + cloud(n, 18, 77) * 0.35)
        col = mix(t * np.array([0.80, 0.70, 0.50], np.float32), L(t)[..., None] * np.array([0.36, 0.47, 0.13], np.float32), 0.18 + green * 0.72) * (0.72 + 0.42 * cloud(n, 86, 78, 3))[..., None]
        k, rough = 1.0, 0.92
    elif kind == 4:
        n, tile = 1024, 4.6
        t, (s, h) = colour('mud_diff', 2, n), relief('mud_nh', 2, n)
        col = mix(L(t)[..., None], t, 0.6) * (0.75 + 0.5 * cloud(n, 50, 79, 4))[..., None]
        k, rough = 0.9, 0.92
    elif kind == 5:
        n, tile = 512, 4.0
        x = np.broadcast_to((np.arange(n) + 0.5) / n * tile, (n, n))
        j = 1 - step(0.006, 0.016, np.abs(x % 1 - 0.5))
        mi, hi = cloud(n, 9, 80), cloud(n, 44, 81, 3)
        col = ((0.80 + 0.26 * mi + 0.16 * hi) * (1 - 0.45 * j))[..., None] * one
        s, k, rough = np.stack([hi - 0.5, mi - 0.5], 2), 0.25, 0.92
    elif kind == 6:
        n, tile = 512, 0.8
        g = (np.arange(n) + 0.5) / n * 32
        f = np.abs(g % 1 - 0.5)
        r = np.kron(np.random.default_rng(82).random((32, 32)), np.ones((16, 16))).astype(np.float32)
        grout = step(0.42, 0.47, np.maximum(f[None], f[:, None]))
        col = (mix(0.78 + 0.46 * r, 1.35, grout) * (0.84 + 0.3 * cloud(n, 3, 83)))[..., None] * one
        s, k, rough = None, 0.0, 0.35
    elif kind == 10:
        n, tile = 512, 3.6
        g = (np.arange(n) + 0.5) / n * 6
        f = np.abs(g % 1 - 0.5)
        j = step(0.478, 0.494, np.maximum(f[None], f[:, None]))
        r = cv2.resize(np.random.default_rng(84).random((6, 6)).astype(np.float32), (n, n), interpolation=cv2.INTER_NEAREST)
        col = ((0.90 + 0.15 * r) * (0.84 + 0.24 * cloud(n, 8, 85)) * (1 - 0.42 * j))[..., None] * one
        s, k, rough = None, 0.0, 0.55
    elif kind == 9:
        n, tile = 1024, 7.5
        col = _town_sand(n, 1)
        s, k, rough = _ripples(n, 3), 0.6, 0.97
        look, gain = pack('Sand', col, s, k)
        return dict(look=look, gain=gain, tile=tile, rough=rough, painted=False, mean=col.reshape(-1, 3).mean(0))
    else:
        n, tile = 512, 4.0
        mi, hi = cloud(n, 9, 86), cloud(n, 44, 87, 3)
        col = (0.76 + 0.24 * mi + 0.22 * hi)[..., None] * one
        s, k, rough = np.stack([hi - 0.5, mi - 0.5], 2), 0.2, 0.92
    name = ['Stamped stone', 'Slabs', 'Asphalt', 'Dry lawn', 'Earth', 'Kerb stone', 'Mosaic', 'Worn paint', 'Cement', 'Sand', 'Terrace tiles'][kind]
    if deep is not None:                                                                # sand in the joints
        tint = np.array({0: (0.40, 0.28, 0.18), 1: (0.39, 0.29, 0.20)}[kind], np.float32)
        col = mix(col, SAND.astype(np.float32) / tint, np.clip(deep * 0.20, 0, 1))
    look, gain = pack(name, col, s, k)
    return dict(look=look, gain=gain, tile=tile, rough=rough, painted=kind != 2, mean=col.reshape(-1, 3).mean(0))


def _town_sand(n, k):
    im = cv2.resize(picture(os.path.join(ART, 'pbr/aerial_beach_01_diff_2k.jpg')), (n // k, n // k), interpolation=cv2.INTER_AREA)
    s = np.tile(lin(im / 255.0), (k, k, 1))
    return mix(s.mean(2, keepdims=True), s, 0.45) * np.array([1.0, 0.738, 0.448], np.float32) * ((0.94 + 0.30 * cloud(n, 3, 91)) * 1.16)[..., None]


def _ripples(n, k):
    im = cv2.resize(picture(os.path.join(ART, 'pbr/aerial_beach_01_nor_gl_2k.png')), (n // k + 1, n // k + 1), interpolation=cv2.INTER_AREA)
    return np.tile(im[..., :2] / 255.0 * 2 - 1, (k, k, 1)).astype(np.float32)[:n, :n]


STEEP = 0.97


@functools.lru_cache(None)
def sand():
    """The town's sand; its alpha is the noise that says where the wind lets it lie (standalone.py, sand)."""
    n, tile = 1024, 22.5
    lie = cloud(n, 10, 95) * 0.48 + cloud(n, 52, 96) * 0.32 + cloud(n, 246, 97, 3) * 0.20
    g = _times(_town_sand(-(-n // 3), 1), 3, n) * (0.92 + 0.16 * cloud(n, 7, 98))[..., None]
    gain = float(np.percentile(g, 99.7))
    im = np.concatenate([np.round(srgb(g / gain) * 42) / 42, np.exp(STEEP * (lie - 1))[..., None]], 2)
    s = _ripples(n, 9)
    return dict(look=dict(diff=('Drifted sand', png(np.round(im * 255).astype(np.uint8))), nor=('Drifted sand relief', jpg(normal(s * 0.6), 88))), gain=gain, tile=tile)


# -- plants and furniture ---------------------------------------------------------------------------------------
LEAF = {'leaf_pale': ('Leaves', 'leaf_pale_diff.png', 0.40, 0.4, 0.20), 'fan_palm': ('Fan palm fronds', 'fan_palm_diff.png', 0.42, 0.5, 0.20), 'bougain': ('Bougainvillea', 'bougain_diff.png', 0.42, 0.55, 0.10),
        'reed': ('Grass blades', None, None, 0.5, 0.08), 'palm_leaf': ('Broad leaves', None, None, 0.55, 0.20)}          # name, picture, cut, light through them, dust (zeina_props.gd)
MADE = {'concrete': ('Concrete', 'g:cast', (1, 1, 1), 0.92, 0, 0.5), 'broken': ('Broken blocks', 'g:shells', (0.86, 0.86, 0.86), 0.96, 0, 0.35), 'trim': ('Broken plaster', 'g:plaster', (1.5, 1.48, 1.42), 0.9, 0, 0.35),
        'planks': ('Weathered teak', 'm_planks', (1.5, 1.38, 1.2), 0.88, 0, 0.4), 'h_linen': ('Linen', 'h_linen', (1, 1, 1), 0.96, 0, 0.34), 'canvas': ('Canvas', 'm_canvas', (1, 1, 1), 0.96, 0, 0.3), 'rust': ('Rusty iron', 'm_rust', (1, 1, 1), 0.85, 0.2, 0.3),
        'palm_trunk': ('Palm trunk', 'palm_trunk', (0.80, 0.68, 0.55), 0.95, 0, 0.25), 'plain': ('Painted metal', None, (1, 1, 1), 0.7, 0, 0.12), 'gloss': ('Glossy panel', None, (1, 1, 1), 0.14, 0, 0.22),
        'lampglass': ('Lamp glass, unlit', None, (0.80, 0.80, 0.74), 0.25, 0, 0.2), 'h_rope': ('Rope weave', None, (1, 1, 1), 0.95, 0, 0.25)}


@functools.lru_cache(None)
def thing(name):
    if name in LEAF:
        n, f, c, through, dust = LEAF[name]
        if f is None:
            return dict(name=n, leaf=True, through=through, dust=dust, mean=np.ones(3))
        im = picture(TEX + f)
        a = im[..., 3:].astype(np.float32) / 255
        return dict(name=n, leaf=True, cut=c, through=through, dust=dust, mean=(lin(im[..., :3] / 255.0) * a).sum((0, 1)) / a.sum(), look=dict(diff=(n, png(_bleed(im)))))
    if name == 'heap':
        n = 1024
        a = colour('rubble_diff', 1, n)
        s, h = relief('rubble_nh', 1, n)
        g = a @ np.array([0.30, 0.45, 0.25], np.float32)
        mi = cloud(n, 5, 101)
        col = mix(g[..., None], a, 0.30) * np.array([1.32, 1.20, 1.03], np.float32) * (0.75 + 0.5 * mi)[..., None]
        look, gain = pack('Rubble', col, s, 1.0)
        return dict(name='Rubble', look=look, gain=gain)
    n, f, base, rough, metal, dust = MADE[name]
    base = lin(np.array(base, np.float32))
    if f is None:
        return dict(name=n, gain=float(base.max()), mean=np.maximum(base, 0.05), rough=rough, metal=metal, dust=dust)
    if f.startswith('g:'):
        size = 512
        c = colour(f[2:] + '_diff', 1, size)
        s, _ = relief(f[2:] + '_nh', 1, size)
    else:
        c = lin(picture(TEX + f + '_diff.jpg') / 255.0)
        s = (picture(TEX + f + '_nor.jpg')[..., :2] / 255.0 * 2 - 1).astype(np.float32)
    look, gain = pack(n, c * base, s, 0.9)
    return dict(name=n, look=look, gain=gain, mean=np.maximum((c * base).reshape(-1, 3).mean(0), 0.05), rough=rough, metal=metal, dust=dust)


def _bleed(im):
    """The leaves' colour runs on into the empty parts, or their edges show a dark line."""
    a = im[..., 3].astype(np.float32) / 255
    c = im[..., :3].astype(np.float32)
    for r in (2, 4, 8, 16, 32):
        w = cv2.blur(a, (r * 2 + 1,) * 2)
        b = cv2.blur(c * a[..., None], (r * 2 + 1,) * 2) / np.maximum(w, 1e-4)[..., None]
        fill = (a < 0.05) & (w > 1e-3)
        c[fill] = b[fill]
        a = np.where(fill, 0.06, a)
    return np.concatenate([np.clip(np.round(c), 0, 255).astype(np.uint8), im[..., 3:]], 2)
