"""The picture's grade, as Unreal bakes it: PostProcessCombineLUTs.usf (colour
correction by shadows, midtones and highlights, in ACEScg) and TonemapCommon.ush
(FilmToneMap, the ACES film curve with slope, toe, shoulder, black and white
clip), put into one table of 33 x 33 x 33 for Godot.

Godot looks its table up after its own tone curve, by the picture's sRGB values.
So Godot's curve is set to Reinhard with a white of WHITE, which can be undone
exactly: the table undoes it and then does what Unreal does.

    python3 tools/look/lut.py                      writes game/shooter/look/*.lut
    python3 tools/look/lut.py <in.exr> <out.jpg> [name]   tries a grade on a raw picture

A .lut is 33^3 x 4 half floats, red fastest, then green, then blue."""
import os, sys
import numpy as np

N = 33
WHITE = 16.0
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'game', 'shooter', 'look')

# --- the spaces (ACES.ush) ---------------------------------------------------------------------------------
AP1_AP0 = np.array([[0.6954522414, 0.1406786965, 0.1638690622], [0.0447945634, 0.8596711185, 0.0955343182], [-0.0055258826, 0.0040252103, 1.0015006723]])
AP0_AP1 = np.linalg.inv(AP1_AP0)
XYZ_AP1 = np.array([[1.6410233797, -0.3248032942, -0.2364246952], [-0.6636628587, 1.6153315917, 0.0167563477], [0.0117218943, -0.0082844420, 0.9883948585]])
AP1_Y = np.array([0.2722287168, 0.6740817658, 0.0536895174])
D65_D60 = np.array([[1.01303, 0.00610531, -0.014971], [0.00769823, 0.998165, -0.00503203], [-0.00284131, 0.00468516, 0.924507]])
SRGB_XYZ = np.array([[0.4123907993, 0.3575843394, 0.1804807884], [0.2126390059, 0.7151686788, 0.0721923154], [0.0193308187, 0.1191947798, 0.9505321522]])
SRGB_AP1 = XYZ_AP1 @ D65_D60 @ SRGB_XYZ
AP1_SRGB = np.linalg.inv(SRGB_AP1)


def m(a, c):
    return c @ a.T


def film(c, slope=0.88, toe=0.55, shoulder=0.26, black=0.0, white=0.04):
    """FilmToneMap: AP1 in, AP1 out; 0.18 stays 0.18."""
    a = m(AP1_AP0, c)
    # the glow module
    hi, lo = a.max(-1), a.min(-1)
    sat = (np.maximum(hi, 1e-10) - np.maximum(lo, 1e-10)) / np.maximum(hi, 1e-2)
    ch = np.sqrt(np.maximum(a[..., 2] * (a[..., 2] - a[..., 1]) + a[..., 1] * (a[..., 1] - a[..., 0]) + a[..., 0] * (a[..., 0] - a[..., 2]), 0))
    yc = (a.sum(-1) + 1.75 * ch) / 3.0
    t = np.maximum(1 - np.abs(0.5 * (sat - 0.4) / 0.2), 0)
    s = 0.5 * (1 + np.sign(sat - 0.4) * (1 - t * t))
    gain, mid = 0.05 * s, 0.08
    a = a * (1 + np.where(yc <= 2 / 3 * mid, gain, np.where(yc >= 2 * mid, 0, gain * (mid / np.maximum(yc, 1e-9) - 0.5))))[..., None]
    # the red modifier
    hue = np.degrees(np.arctan2(np.sqrt(3) * (a[..., 1] - a[..., 2]), 2 * a[..., 0] - a[..., 1] - a[..., 2]))
    k = np.clip(1 - np.abs(2 * hue / 135.0), 0, 1)
    k = (k * k * (3 - 2 * k)) ** 2
    a[..., 0] += k * sat * (0.03 - a[..., 0]) * (1 - 0.82)
    w = np.maximum(m(AP0_AP1, a), 0)
    y = (w @ AP1_Y)[..., None]
    w = y + (w - y) * 0.96
    ts, ss = 1 + black - toe, 1 + white - shoulder
    if toe > 0.8:
        tm = (1 - toe - 0.18) / slope + np.log10(0.18)
    else:
        bt = (0.18 + black) / ts - 1
        tm = np.log10(0.18) - 0.5 * np.log((1 + bt) / (1 - bt)) * (ts / slope)
    st = (1 - toe) / slope - tm
    sm = shoulder / slope - st
    l = np.log10(np.maximum(w, 1e-10))
    line = slope * (l + st)
    tc = -black + 2 * ts / (1 + np.exp(np.clip(-2 * slope / ts * (l - tm), -60, 60)))
    sc = 1 + white - 2 * ss / (1 + np.exp(np.clip(2 * slope / ss * (l - sm), -60, 60)))
    tc = np.where(l < tm, tc, line)
    sc = np.where(l > sm, sc, line)
    t = np.clip((l - tm) / (sm - tm), 0, 1)
    if sm < tm:
        t = 1 - t
    t = (3 - 2 * t) * t * t
    o = tc + (sc - tc) * t
    y = (o @ AP1_Y)[..., None]
    return np.maximum(y + (o - y) * 0.93, 0)


def correct(c, sat, con, gam, gain, off):
    y = (c @ AP1_Y)[..., None]
    c = np.maximum(y + (c - y) * sat, 0)
    c = np.power(np.maximum(c / 0.18, 0), con) * 0.18
    c = np.power(np.maximum(c, 0), 1.0 / np.asarray(gam))
    return c * np.asarray(gain) + np.asarray(off)


ONE = dict(sat=1.0, con=1.0, gam=(1, 1, 1), gain=(1, 1, 1), off=(0, 0, 0))


def grade(c, g):
    """ColorCorrectAll: shadows below `lo`, highlights from `hi0` to `hi1`."""
    a = dict(ONE, **g.get('all', {}))
    out = 0
    y = c @ AP1_Y
    ss = lambda e0, e1, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - e0) / (e1 - e0), 0, 1))
    ws = 1 - ss(0, g.get('lo', 0.09), y)
    wh = ss(g.get('hi0', 0.5), g.get('hi1', 1.0), y)
    for w, z in ((ws, 'shadows'), (wh, 'highlights'), (1 - ws - wh, 'midtones')):
        q = dict(ONE, **g.get(z, {}))
        out = out + correct(c, a['sat'] * q['sat'], a['con'] * q['con'], np.multiply(a['gam'], q['gam']), np.multiply(a['gain'], q['gain']), np.add(a['off'], q['off'])) * w[..., None]
    return np.maximum(out, 0)


def oetf(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(np.maximum(x, 1e-9), 1 / 2.4) - 0.055)


def eotf(x):
    return np.where(x <= 0.04045, x / 12.92, np.power((x + 0.055) / 1.055, 2.4))


def look(lin, g):
    """Linear sRGB light (0.18 grey) to the picture's sRGB values."""
    c = np.maximum(m(SRGB_AP1, np.asarray(lin, np.float64) * g.get('expose', 1.0)), 0)
    c = grade(c, g)
    c = film(c, **g.get('film', {}))
    return oetf(m(AP1_SRGB, c))


def shaper(x):
    return oetf(x * (1 + x / WHITE ** 2) / (1 + x))


def unshape(s):
    y = eotf(s)
    return WHITE ** 2 / 2 * (-(1 - y) + np.sqrt((1 - y) ** 2 + 4 * y / WHITE ** 2))


def table(g):
    v = (np.arange(N) + 0.5) / N
    b, gr, r = np.meshgrid(v, v, v, indexing='ij')
    return look(unshape(np.stack([r, gr, b], -1)), g)


GRADES = {}


def add(name, **g):
    GRADES[name] = g


exec(open(os.path.join(HERE, 'grades.py')).read())

if __name__ == '__main__':
    if len(sys.argv) > 2:
        import cv2
        sys.path.insert(0, '/tmp/looks')
        from ex import load
        im = load(sys.argv[1])
        o = look(im, GRADES[sys.argv[3] if len(sys.argv) > 3 else 'day'])
        cv2.imwrite(sys.argv[2], (o[..., ::-1] * 255 + 0.5).astype(np.uint8), [1, 93])
    else:
        os.makedirs(OUT, exist_ok=True)
        for k, g in GRADES.items():
            t = table(g)
            np.concatenate([t, np.ones(t.shape[:3] + (1,))], -1).astype(np.float16).tofile(os.path.join(OUT, k + '.lut'))
            print(k, t.shape, 'black', t[0, 0, 0].round(3), 'white', t[-1, -1, -1].round(3))
