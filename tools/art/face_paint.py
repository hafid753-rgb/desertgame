#!/usr/bin/env python3
"""The boy's painted face, from the owner's own painting.

    python3 tools/art/face_paint.py

Source: game/art/boy/source/face_painting_owner.png (the owner's painting,
cropped; the earlier line sketch sits beside it). This prepares the texture
that tools/blender/boy_face.py projects onto the head (camera projection
painting: the drawing is laid onto the 3D face from the front, so the face
looks like the drawing, brushwork included):

  1. the head in the drawing is tilted 13.3 deg (eye line down to the
     viewer's right); it is levelled about the eyes' midpoint
  1b. the painting is a slight three-quarter view (nose, mouth and chin
     drift right of the eyes' midline, the forehead left): a horizontal
     shear of 0.13 about the eye line puts them on the midline for a frontal
     head; the eyes are untouched
  2. a square around the face is cut out (1024 px)
  3. patches of bare white canvas (the painting is in progress) are filled
     from the surrounding skin (a wide normalized blur of the non-white
     pixels, so the dark strokes average away); the orange ground's cast is
     reduced (saturation x 0.55, luma kept) so the face holds up under the
     game's warm light, and the body's skin is matched to the result
  4. alpha: a feathered oval over the face; outside it the model's own skin
     colour shows, so the projection blends into the neck and ears
  5. the landmarks (eye centres, nose tip, mouth corners, chin, cheek edges,
     the forehead mark) are written in texture space (u, v in 0..1) for the
     3D fit, with the skin colour sampled from the cheeks

Writes game/art/boy/face_paint.png and game/art/boy/face_paint.json.
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "game/art/boy/source/face_painting_owner.png")
OUT_PNG = os.path.join(ROOT, "game/art/boy/face_paint.png")
OUT_JSON = os.path.join(ROOT, "game/art/boy/face_paint.json")
SIZE = 1024
SATURATION_KEEP = 0.55
SHEAR = 0.13
FLATTEN = 0.75
FEATURES_ONLY = True
## owner: "keep just the eyes for now" (the litham is up): eyes and brows only
EYES_ONLY = True

# landmarks in the source crop (px), read off the painting
L = {
    "eye_r_out": (225, 365), "eye_r_in": (420, 405),      # his right eye (viewer's left), open
    "eye_l_in": (640, 465), "eye_l_out": (790, 490),      # his left eye, squinting, the scar through it
    "nose": (500, 665),
    "mouth_r": (318, 800), "mouth_l": (598, 792),
    "chin": (455, 1055),
    "cheek_r": (165, 560), "cheek_l": (860, 640),
    "mark": (555, 60),                                      # the cracked mark high on the forehead
}


def mid(a, b):
    return ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5)


def main():
    im = Image.open(SRC).convert("RGB")
    er = mid(L["eye_r_out"], L["eye_r_in"])
    el = mid(L["eye_l_in"], L["eye_l_out"])
    em = mid(er, el)
    tilt = math.degrees(math.atan2(el[1] - er[1], el[0] - er[0]))
    # 1. level the eyes: rotate counter-clockwise (on screen) about their midpoint
    rot = im.rotate(tilt, resample=Image.BICUBIC, center=em, fillcolor=(190, 120, 70))
    c, s = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def rp(p):
        dx, dy = p[0] - em[0], p[1] - em[1]
        return (em[0] + dx * c + dy * s, em[1] - dx * s + dy * c)

    R = {k: rp(v) for k, v in L.items()}
    R["eye_r"] = rp(er)
    R["eye_l"] = rp(el)
    # 1b. the painting is a slight three-quarter view: below the eye line the
    # features drift right (nose, mouth, chin) and above it the forehead
    # drifts left, a consistent skew of ~SHEAR px per px. A frontal model
    # needs them on the midline: shear about the eye line (eyes untouched).
    ey = em[1]
    inv = (1.0, SHEAR, -SHEAR * ey, 0.0, 1.0, 0.0)     # PIL maps output -> input
    rot = rot.transform(rot.size, Image.AFFINE, inv, resample=Image.BICUBIC, fillcolor=(190, 120, 70))
    R = {n: (p[0] - SHEAR * (p[1] - ey), p[1]) for n, p in R.items()}
    # 2. the square around the face: from above the mark to below the chin
    top = R["mark"][1] - 60
    bot = R["chin"][1] + 80
    side = bot - top
    cx = em[0]
    box = (int(cx - side / 2), int(top), int(cx + side / 2), int(top + side))
    sq = rot.crop(box).resize((SIZE, SIZE), Image.LANCZOS)
    k = SIZE / side
    T = {n: ((p[0] - box[0]) * k, (p[1] - box[1]) * k) for n, p in R.items()}
    a = np.asarray(sq).astype(np.float32) / 255.0
    # 3. bare canvas: near-white and unsaturated, grown by a few pixels
    mx, mn = a.max(axis=2), a.min(axis=2)
    white = (mn > 0.60) & ((mx - mn) < 0.24)
    # the eyes' whites and the teeth are paint, not canvas: protect them
    yy0, xx0 = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    for n, r in (("eye_r", 95.0), ("eye_l", 95.0)):
        white &= np.hypot(xx0 - T[n][0], (yy0 - T[n][1]) * 1.8) > r * k
    mcx = (T["mouth_r"][0] + T["mouth_l"][0]) * 0.5
    mcy = (T["mouth_r"][1] + T["mouth_l"][1]) * 0.5
    white &= np.hypot((xx0 - mcx) / 1.6, (yy0 - mcy) * 1.4) > 90.0 * k
    wimg = Image.fromarray((white * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(15))
    white = np.asarray(wimg) > 0
    # owner: the forehead mark is a mistake: fill it like bare canvas
    white |= np.hypot(xx0 - T["mark"][0], yy0 - T["mark"][1]) < 85.0 * k
    # owner: no long hair. The thin dark strokes across the face are the
    # sketched hair (the line through the left eye included): find dark,
    # thin ridges (darker than their 15 px surround, gone under a 7 px
    # closing) away from the features, and fill them too
    lum = (a * np.array([0.299, 0.587, 0.114])).sum(axis=2)
    limg = Image.fromarray((lum * 255).astype(np.uint8))
    closed = np.asarray(limg.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9))).astype(np.float32) / 255.0
    ridge = (closed - lum) > 0.075
    feat = np.zeros_like(ridge)
    for n, rx, ry in (("eye_r", 120, 60), ("eye_l", 120, 60)):
        # the eye and its brow above
        feat |= (((xx0 - T[n][0]) / (rx * k)) ** 2 + ((yy0 - T[n][1] + 25 * k) / (ry * 1.9 * k)) ** 2) < 1.0
    feat |= (((xx0 - T["nose"][0]) / (70 * k)) ** 2 + ((yy0 - T["nose"][1] + 10 * k) / (60 * k)) ** 2) < 1.0
    feat |= (((xx0 - mcx) / (190 * k)) ** 2 + ((yy0 - mcy) / (85 * k)) ** 2) < 1.0
    # light strokes too (the pale line from the brow down through the left
    # eye): brighter than an opening of their surround; only the eyes' own
    # outlines and the teeth are kept
    opened = np.asarray(limg.filter(ImageFilter.MinFilter(9)).filter(ImageFilter.MaxFilter(9))).astype(np.float32) / 255.0
    light = (lum - opened) > 0.06
    keep = np.zeros_like(light)
    for n in ("eye_r", "eye_l"):
        keep |= (((xx0 - T[n][0]) / (100 * k)) ** 2 + ((yy0 - T[n][1]) / (34 * k)) ** 2) < 1.0
    keep |= (((xx0 - mcx) / (150 * k)) ** 2 + ((yy0 - mcy) / (45 * k)) ** 2) < 1.0
    strokes = (ridge & ~feat) | (light & ~keep)
    simg = Image.fromarray((strokes * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))
    white |= np.asarray(simg) > 0
    # fill from the local skin: a wide normalized blur of the non-white
    # pixels (thin dark strokes average away), plus a little of the
    # painting's grain so the patch is not flat
    known = (~white).astype(np.float32)
    num = Image.fromarray((a * known[..., None] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(28))
    den = Image.fromarray((known * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(28))
    local = np.asarray(num).astype(np.float32) / np.maximum(np.asarray(den).astype(np.float32)[..., None], 1.0)
    grain = a - np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3))).astype(np.float32) / 255.0
    fill = a.copy()
    soft = np.asarray(Image.fromarray((white * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6))).astype(np.float32) / 255.0
    patch = np.clip(local + grain * 0.0, 0.0, 1.0)
    fill = fill * (1.0 - soft[..., None]) + patch * soft[..., None]
    # colour: the painting sits on an orange ground; keep its hue and
    # brushwork but take out SATURATION_KEEP of the cast (luma-preserving),
    # so it holds up under the game's warm desert light
    luma = (fill * np.array([0.299, 0.587, 0.114])).sum(axis=2, keepdims=True)
    fill = luma + (fill - luma) * SATURATION_KEEP
    # the painting's own light (one cheek lit, one in shadow) fights the 3D
    # lighting and makes a mask: divide out FLATTEN of the large-scale
    # brightness (a 45 px blur), keeping the features (small-scale detail)
    luma = (fill * np.array([0.299, 0.587, 0.114])).sum(axis=2)
    low = np.asarray(Image.fromarray((np.clip(luma, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(45))).astype(np.float32) / 255.0
    ref = float(np.median(low[int(T["eye_r"][1]):int(T["chin"][1]), int(T["cheek_r"][0]):int(T["cheek_l"][0])]))
    gain = (ref / np.maximum(low, 0.05)) ** FLATTEN
    fill = np.clip(fill * gain[..., None], 0.0, 1.0)
    # 4. alpha: feathered oval over the face (between the cheek edges, from
    # the forehead mark to just under the chin)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    ecx = (T["cheek_r"][0] + T["cheek_l"][0]) * 0.5
    ecy = (T["mark"][1] + T["chin"][1]) * 0.5 + 10.0 * k
    ax = (T["cheek_l"][0] - T["cheek_r"][0]) * 0.5 * 0.98
    ay = (T["chin"][1] - T["mark"][1]) * 0.5 + 18.0 * k
    rr = np.sqrt(((xx - ecx) / ax) ** 2 + ((yy - ecy) / ay) ** 2)
    alpha = 1.0 - np.clip((rr - 0.84) / 0.16, 0.0, 1.0)
    alpha = alpha * alpha * (3 - 2 * alpha)
    if FEATURES_ONLY:
        # only the features carry the painting (eyes with their brows, nose,
        # mouth); between them the model's own skin and cel light show, so
        # the head models in 3D instead of wearing the painting's blotches
        # and jaw shadow like a mask
        def blob(cx, cy, rx, ry):
            d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
            t = np.clip((1.0 - d) / 0.45, 0.0, 1.0)
            return t * t * (3 - 2 * t)
        fm = np.zeros_like(alpha)
        for n in ("eye_r", "eye_l"):
            fm = np.maximum(fm, blob(T[n][0], T[n][1] - 45 * k, 150 * k, 125 * k))
        if not EYES_ONLY:
            fm = np.maximum(fm, blob(T["nose"][0], T["nose"][1] - 40 * k, 95 * k, 125 * k) * 0.85)
            mx_ = (T["mouth_r"][0] + T["mouth_l"][0]) * 0.5
            my_ = (T["mouth_r"][1] + T["mouth_l"][1]) * 0.5
            fm = np.maximum(fm, blob(mx_, my_, 200 * k, 95 * k))
        alpha = alpha * fm
    out = np.dstack([np.clip(fill, 0, 1), alpha])
    Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(OUT_PNG, optimize=True)
    # 5. skin colour: median of the cheeks (no white, no dark strokes)
    pats = []
    for n in ("cheek_r", "cheek_l"):
        x0, y0 = T[n]
        x0 += 70 if n == "cheek_r" else -70
        p = fill[int(y0) - 30:int(y0) + 30, int(x0) - 30:int(x0) + 30].reshape(-1, 3)
        lum = p.mean(axis=1)
        pats.append(p[(lum > 0.25) & (lum < 0.8)])
    skin = np.median(np.concatenate(pats), axis=0)
    meta = {
        "source": "game/art/boy/source/face_painting_owner.png",
        "tilt_deg": tilt,
        "size": SIZE,
        "landmarks_uv": {n: [p[0] / SIZE, p[1] / SIZE] for n, p in T.items()},
        "oval_uv": {"cx": ecx / SIZE, "cy": ecy / SIZE, "ax": ax / SIZE, "ay": ay / SIZE},
        "skin_srgb": [float(v) for v in skin],
        "white_filled_px": int(white.sum()),
    }
    with open(OUT_JSON, "w") as f:
        json.dump(meta, f, indent=1)
    print("tilt %.1f deg, white filled %d px, skin %s" % (tilt, white.sum(), np.round(skin * 255)))
    for n in ("eye_r", "eye_l", "nose", "mouth_r", "mouth_l", "chin", "cheek_r", "cheek_l", "mark"):
        print("  %-8s u %.3f v %.3f" % (n, *meta["landmarks_uv"][n]))


if __name__ == "__main__":
    main()
