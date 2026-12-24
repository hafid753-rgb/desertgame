"""The houses' textiles, drawn here: a two-tone damask for the salon's
mattresses and cushions (tinted by the piece), and two carpets.
Usage: python3 cloth.py  (writes tex/m_damask_*.jpg and tex/m_rug_*.jpg)"""
import math
import os

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(here, '../../game/art/third_party/polyhaven/tex/')
rng = np.random.default_rng(11)
S = 4                                                     # drawn large, brought down once


def star(im, c, r, col, k=8, inner=0.62, turn=0.0, fill=True, th=1):
    a = np.arange(2 * k) * math.pi / k + turn
    d = np.where(np.arange(2 * k) % 2 == 0, r, r * inner)
    p = np.round((np.stack([c[0] + np.cos(a) * d, c[1] + np.sin(a) * d], 1)) * 16).astype(np.int32)
    if fill:
        cv2.fillPoly(im, [p], col, cv2.LINE_AA, 4)
    else:
        cv2.polylines(im, [p], True, col, th, cv2.LINE_AA, 4)


def leaf(im, c, a, L, w, col):
    t = np.linspace(0, 1, 13)
    y = np.sin(t * math.pi) ** 0.8 * w
    p = np.concatenate([np.stack([t * L, y], 1), np.stack([t[::-1] * L, -y[::-1]], 1)])
    R = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
    cv2.fillPoly(im, [np.round((p @ R.T + c) * 16).astype(np.int32)], col, cv2.LINE_AA, 4)


def damask():
    n = 512 * S
    im = np.full((n, n), 118, np.uint8)
    for cx, cy in [(0, 0), (n, 0), (0, n), (n, n), (n / 2, n / 2)]:
        for k in range(8):
            leaf(im, (cx, cy), k * math.pi / 4 + math.pi / 8, n * 0.235, n * 0.040, 222)
            leaf(im, (cx + math.cos(k * math.pi / 4) * n * 0.10, cy + math.sin(k * math.pi / 4) * n * 0.10), k * math.pi / 4, n * 0.115, n * 0.030, 205)
        star(im, (cx, cy), n * 0.105, 236)
        star(im, (cx, cy), n * 0.070, 118)
        star(im, (cx, cy), n * 0.040, 236, 6)
    for cx, cy in [(n / 2, 0), (0, n / 2), (n, n / 2), (n / 2, n)]:
        star(im, (cx, cy), n * 0.085, 215, 4, 0.45)
        star(im, (cx, cy), n * 0.045, 118, 4, 0.45, math.pi / 4)
        for k in range(4):
            leaf(im, (cx, cy), k * math.pi / 2 + math.pi / 4, n * 0.15, n * 0.018, 200)
    im = cv2.resize(im, (512, 512), interpolation=cv2.INTER_AREA).astype(np.float32)
    yy, xx = np.mgrid[0:512, 0:512]
    rib = 1.0 + 0.07 * np.sin(yy * math.pi) * 0 + 0.05 * (((xx + yy) % 4) < 2) + rng.normal(0, 0.035, (512, 512))
    lit = im * rib
    col = np.dstack([lit * 0.93, lit * 0.97, lit])
    h = cv2.GaussianBlur(im, (0, 0), 1.2)
    save('m_damask', col, h, 2.0)


def rug():
    """Two carpets on one sheet: red above, blue-black below."""
    W, H = 1024, 1024
    out = np.zeros((H, W, 3), np.float32)
    for j, (ground, edge, a, b, c) in enumerate([((38, 24, 118), (52, 30, 28), (150, 196, 214), (70, 118, 176), (30, 36, 40)), ((64, 42, 30), (34, 28, 112), (164, 198, 206), (48, 44, 150), (120, 150, 160))]):
        w, h = W * S // 2, H // 2 * S // 2
        im = np.zeros((h, w, 3), np.uint8)
        im[:] = ground
        u = h / 100.0
        for k, (m, col) in enumerate([(0, edge), (2.2, a), (3.2, edge), (13.5, b), (14.5, c), (15.5, a), (16.3, ground)]):
            cv2.rectangle(im, (int(m * u), int(m * u)), (int(w - m * u), int(h - m * u)), col, -1)
        # the border's row of diamonds
        n = 26
        for i in range(n):
            x = (3.2 + 10.3 / 2) * u + (w - 2 * (3.2 + 10.3 / 2) * u) * i / (n - 1)
            for y in ((3.2 + 5.15) * u, h - (3.2 + 5.15) * u):
                star(im, (x, y), 4.0 * u, a if i % 2 else b, 2, 0.52, 0)
                star(im, (x, y), 1.9 * u, c, 2, 0.52, 0)
        n = 13
        for i in range(1, n - 1):
            y = (3.2 + 5.15) * u + (h - 2 * (3.2 + 5.15) * u) * i / (n - 1)
            for x in ((3.2 + 5.15) * u, w - (3.2 + 5.15) * u):
                star(im, (x, y), 4.0 * u, a if i % 2 else b, 2, 0.52, 0)
                star(im, (x, y), 1.9 * u, c, 2, 0.52, 0)
        # three medallions in the field, small stars between
        for i in range(3):
            cx, cy = w * (0.5 + (i - 1) * 0.235), h * 0.5
            for r, col, k in [(27, edge, 4), (24, a, 4), (22.4, b, 4), (17, ground, 8), (14.5, a, 8), (12, edge, 8), (6.5, b, 4), (3, a, 4)]:
                star(im, (cx, cy), r * u, col, k, 0.72 if k == 4 else 0.80, 0 if k == 4 else math.pi / 8)
        for x in np.linspace(0.13, 0.87, 15):
            for y in (0.24, 0.76):
                star(im, (w * x, h * y), 2.6 * u, a if int(x * 100) % 2 else b, 4, 0.4)
        out[j * 512:(j + 1) * 512] = cv2.resize(im, (W, 512), interpolation=cv2.INTER_AREA)
    yy, xx = np.mgrid[0:H, 0:W]
    knots = 1.0 + 0.10 * ((yy % 4) < 2) - 0.05 * ((xx % 5) < 1) + rng.normal(0, 0.05, (H, W))
    worn = cv2.resize(rng.random((9, 9), np.float32), (W, H), interpolation=cv2.INTER_CUBIC)
    grey = out.mean(2, keepdims=True)
    out = out + (grey * 1.05 + np.array([26, 34, 40]) - out) * (np.clip(worn - 0.45, 0, 0.5)[..., None] * 0.9)
    out *= knots[..., None] * 1.15
    save('m_rug', out, (((yy % 4) < 2) * 60 + 100 + rng.normal(0, 14, (H, W))).astype(np.float32), 0.8)


def save(name, col, h, deep):
    cv2.imwrite(TEX + name + '_diff.jpg', np.clip(col, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 88])
    gx, gy = cv2.Sobel(h.astype(np.float32), cv2.CV_32F, 1, 0) / 255 * deep, cv2.Sobel(h.astype(np.float32), cv2.CV_32F, 0, 1) / 255 * deep
    n = np.dstack([-gx, gy, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    cv2.imwrite(TEX + name + '_nor.jpg', np.clip((n[:, :, ::-1] * 0.5 + 0.5) * 255, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 90])


damask()
rug()
