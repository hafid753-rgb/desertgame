"""Both camera moves (24 fps film time in seconds). No shake: only smooth curves."""
import numpy as np
from scipy.interpolate import PchipInterpolator as PCH, CubicSpline as CS, make_interp_spline
C = __file__.rsplit("/", 2)[0] + "/cache/"; SENSOR = 36.


def look(c, t, roll=0.):
    c, t = np.asarray(c, float), np.asarray(t, float); f = t - c; f /= np.linalg.norm(f); r = np.cross(f, [0, 0, 1.]); r /= np.linalg.norm(r); u = np.cross(r, f); return np.stack([r, u, -f], 1)


# ---- behind him: low by the hilt, then one slow crane up and away
_t = np.array([11.0, 12.3, 14.6, 17.0, 19.2, 21.4, 23.4, 25.0, 26.2])
_c = np.array([[-.800, 1.34, .325], [-.790, 1.40, .330], [-.770, 1.62, .355], [-.750, 2.16, .425], [-.730, 3.05, .540], [-.690, 4.10, .660], [-.650, 5.00, .745], [-.620, 5.60, .795], [-.610, 5.95, .820]])
_a = np.array([[-.175, -.40, .420], [-.175, -.40, .425], [-.170, -.40, .480], [-.130, -.40, .640], [-.090, -.40, .830], [-.060, -.40, 1.060], [-.060, -.40, 1.270], [-.070, -.40, 1.410], [-.075, -.40, 1.47]])
_bc, _ba = CS(_t, _c, axis=0), CS(_t, _a, axis=0)


def back(t):
    c, a = _bc(t), _ba(t); s = np.clip((t - 12.3) / 3, 0, 1); return dict(c=c, R=look(c, a), lens=22.5, focus=float(np.linalg.norm(np.array([-.08, -.26, .55]) - c)), fstop=2.0)


# ---- the face: a three-quarter macro of his right eye and cheek, an arc to the
#      front while the lights strobe, then one long pull-back to the whole boy on the crest
from scipy.ndimage import gaussian_filter1d
_eye = None
def _anchors():
    global _eye
    if _eye is None: _eye = np.load(C + "eyes_path.npz")
    return _eye


_g = np.arange(-1, 14, 1 / 48.)
def _track(t, v, sig, log=False):
    v = np.array(v, float); q = gaussian_filter1d(PCH(t, np.log(v) if log else v, axis=0)(np.clip(_g, t[0], t[-1])), sig, axis=0, mode="nearest"); return lambda x: np.exp(np.interp(x, _g, q)) if log else np.interp(x, _g, q)


_K = [-1, 0, 1.6, 3.1, 4.4, 5.8, 7.6, 9.5, 10.3, 11.1, 11.8, 12.5, 14]
_D = _track(_K, [.262, .264, .272, .290, .365, .425, .480, .600, 1.05, 3.5, 8.0, 11.2, 12.0], 14, True)                             # metres from what it looks at
_AZ = _track(_K, [34, 33.5, 32.5, 29, 15, 4.5, 1., 0., 1., 3.5, 5.5, 7., 7.], 16); _EL = _track(_K, [2.2, 2.2, 1.8, 1.2, .7, .3, 0., 0., -.8, -3.0, -4.8, -5.6, -5.8], 14)      # round to his right, up
_W = _track(_K, [0, 0, 0, .10, .62, 1, 1, 1, 1, 1, 1, 1, 1], 16); _W2 = _track(_K, [0, 0, 0, 0, 0, 0, 0, 0, .10, .62, .94, 1, 1], 14); _F = _track(_K, [12, 12, 12, 11, 8.5, 7.1, 6.3, 5.6, 4.0, 5.0, 11., 15., 16.], 12)


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def face(t):
    z = _anchors(); i = np.interp(t, z["t"], np.arange(len(z["t"]))); g = lambda k: np.array([np.interp(i, np.arange(len(z["t"])), z[k][:, j]) for j in range(3)])
    eL, eR = g("eyeL"), g("eyeR"); mid = (eL + eR) / 2; d, w, w2 = float(_D(t)), float(_W(t)), float(_W2(t)); macro = eR + [.0185, -.004, -.0125]; full = mid + [0, 0, -.0165]; tgt = macro * (1 - w) + full * w; half = d * 36 / 2.384 / 60 / 2; tgt = tgt * (1 - w2) + np.array([-.16, -.20, .555 + .235 * half]) * w2
    az, el = np.radians(-float(_AZ(t))), np.radians(float(_EL(t))); v = np.array([np.sin(az) * np.cos(el), -np.cos(az) * np.cos(el), np.sin(el)]); c = tgt + v * d; foc = (eR + [.0, .003, -.003]) * (1 - w) + (mid + [0, .002, 0]) * w; foc = foc * (1 - w2) + np.array([0, -.25, .45]) * w2; R = look(c, tgt); return dict(c=c, R=R, lens=60., focus=float((foc - c) @ -R[:, 2]), fstop=float(_F(t)))
