"""His eyes, matched light by light to the owner's reference clip. Every colour is a
display value read off the clip (1170x1062 frames, medians in iris radii);
near = the eye on the left of the picture (his right), far = the other one.
Nothing in the eye is lit by the scene: it carries these colours itself, so
what comes out of the grade is what the clip shows, without noise."""
import numpy as np
import light, tone
from kidgeo import ss, unit
LIMB = .575; RHO = np.array([.07, .18, .42, .62, .82, 1.0])                                   # stops across the iris, 0 = edge of the pupil, 1 = limbus
#  p: pupil / iris; pup: pupil; iris: six stops; scl: white of the eye left and right of the iris; wedge: (angle, offset, softness, strength) of the shadow the brow and nose throw
#  over it; gl: pinpoints (x, y, radius, strength) in iris radii as seen by the lens, glm: the same in the macro
L = {
 "flash":    dict(near=dict(pup=(60, 44, 50), iris=((66, 60, 68), (72, 64, 72), (76, 70, 78), (77, 73, 81), (80, 77, 87), (96, 93, 103)), scl=((117, 114, 118), (120, 112, 119)), gl=((.04, .06, .090, 1.), (.36, .08, .060, .75), (-.80, -.04, .034, .35))),
                  far=dict(scl=((112, 102, 107), (121, 120, 126)), gl=((-.06, .13, .090, 1.), (.24, .14, .085, .95))), glm=((-.06, .12, .080, 1.), (.24, .13, .066, .8)), p=.55, wedge=(90, .55, .30, .35), hot=(255, 240, 240)),
 "pearl":    dict(near=dict(pup=(52, 48, 51), iris=((62, 60, 70), (73, 74, 88), (76, 77, 92), (77, 78, 93), (78, 79, 94), (92, 92, 104)), scl=((124, 123, 129), (116, 112, 118)), gl=((-.41, .53, .075, .6), (.25, .15, .085, .78), (-1.04, .01, .100, 1.), (.80, -.24, .075, .8))),
                  far=dict(scl=((114, 109, 111), (118, 121, 130)), gl=((.23, .08, .095, 1.), (.94, -.32, .050, .6), (-1.08, .0, .050, .4))), glm=((.165, .25, .078, 1.),), p=.46, wedge=(80, .45, .30, .35), hot=(255, 250, 245)),
 "cool":     dict(near=dict(pup=(43, 41, 42), iris=((58, 64, 81), (73, 82, 107), (74, 86, 111), (73, 84, 106), (73, 79, 98), (84, 87, 100)), scl=((116, 118, 117), (105, 102, 101)), gl=((.28, .14, .038, .62), (-.90, .05, .032, .45), (.92, -.18, .030, .45))),
                  far=dict(scl=((101, 94, 93), (112, 113, 118)), gl=((.22, .12, .038, .62), (.90, -.25, .030, .45), (-.90, .05, .030, .3))), glm=((.14, .20, .042, .9), (.52, -.12, .018, .4)), p=.45, wedge=(70, .45, .30, .35), hot=(240, 243, 250)),
 "ice":      dict(near=dict(pup=(41, 39, 43), iris=((52, 70, 98), (74, 100, 134), (82, 114, 157), (80, 110, 157), (78, 102, 146), (80, 94, 124)), scl=((94, 96, 104), (84, 80, 88)), gl=((-.21, .55, .075, .7), (.39, .16, .065, .7), (-.70, .04, .065, .85), (1.03, -.10, .090, 1.)), wedge=(67, .26, .16, .72)),
                  far=dict(scl=((96, 90, 96), (90, 90, 102)), gl=((-.20, .50, .070, .65), (.29, .30, .065, .65), (1.0, -.15, .085, 1.)), wedge=(60, .30, .30, .45)), glm=((.51, -.17, .055, 1.),), p=.49, hot=(240, 248, 255)),
 "violet":   dict(near=dict(pup=(58, 46, 57), iris=((66, 54, 66), (85, 70, 84), (90, 75, 91), (94, 78, 94), (98, 80, 98), (110, 92, 112)), scl=((115, 101, 110), (101, 84, 87)), gl=((-.22, .30, .112, 1.),)),
                  far=dict(pup=(51, 43, 53), iris=((54, 45, 55), (76, 65, 76), (87, 74, 85), (88, 75, 85), (90, 77, 87), (98, 85, 95)), scl=((104, 85, 97), (89, 79, 82)), gl=((-.24, .10, .100, 1.), (.75, -.05, .040, .35))), p=.47, wedge=(85, .45, .30, .35), hot=(255, 240, 246)),
 "rose":     dict(near=dict(pup=(48, 32, 28), iris=((70, 47, 42), (100, 71, 65), (95, 65, 59), (88, 58, 52), (85, 55, 50), (84, 54, 51)), scl=((98, 77, 69), (60, 39, 37)), gl=((-.55, .42, .032, .38),)),
                  far=dict(pup=(37, 27, 26), iris=((38, 27, 26), (46, 32, 30), (60, 41, 38), (70, 49, 43), (77, 53, 46), (82, 56, 49)), scl=((65, 46, 45), (48, 33, 33)), gl=()), p=.46, wedge=(92, .10, .35, .52), hot=(235, 215, 195)),
 "gold":     dict(near=dict(pup=(48, 33, 24), iris=((64, 43, 28), (90, 62, 40), (85, 57, 36), (82, 53, 35), (82, 53, 35), (84, 55, 36)), scl=((106, 83, 58), (58, 39, 30)), gl=((-1.05, .30, .112, 1.),)),
                  far=dict(pup=(33, 26, 24), iris=((35, 26, 24), (38, 28, 25), (40, 29, 26), (43, 31, 27), (46, 32, 28), (48, 33, 29)), scl=((44, 31, 27), (37, 28, 26)), gl=((.10, .15, .038, .4),)), p=.44, wedge=(75, .08, .35, .52), hot=(255, 246, 215)),
 "ember":    dict(near=dict(pup=(36, 27, 28), iris=((38, 27, 28), (41, 28, 28), (44, 30, 28), (48, 31, 28), (52, 33, 29), (58, 35, 29)), scl=((74, 43, 32), (41, 28, 28)), gl=((-1.02, .12, .088, .9),)),
                  far=dict(pup=(29, 25, 29), iris=((30, 25, 30),) * 6, scl=((31, 26, 31), (30, 26, 33)), gl=()), p=.52, wedge=(85, .0, .50, .30), hot=(255, 216, 165)),
 "midnight": dict(near=dict(pup=(31, 31, 37), iris=((32, 32, 40), (35, 35, 50), (40, 41, 63), (47, 48, 76), (54, 55, 86), (60, 63, 95)), scl=((67, 71, 105), (34, 33, 40)), gl=((-.88, .14, .040, .5),), wedge=(5, -.50, .28, .80)),
                  far=dict(pup=(27, 26, 32), iris=((28, 27, 34),) * 5 + ((30, 30, 40),), scl=((29, 28, 35), (28, 28, 36)), gl=()), p=.52, wedge=(90, .3, .3, .3), hot=(170, 190, 255)),
 "dim":      dict(near=dict(pup=(48, 31, 37), iris=((60, 42, 49), (90, 66, 75), (95, 68, 77), (92, 64, 73), (90, 61, 70), (90, 61, 69)), scl=((89, 67, 72), (63, 42, 47)), gl=((-.55, .42, .032, .38),)),
                  far=dict(pup=(41, 30, 33), iris=((42, 30, 34), (50, 35, 39), (68, 49, 54), (78, 55, 60), (81, 56, 62), (82, 56, 62)), scl=((67, 48, 50), (49, 35, 37)), gl=()), p=.49, wedge=(92, .12, .35, .50), hot=(230, 205, 215)),
 # between two lights: ours. The whites go dark, the retina keeps a red ember
 "dark":     dict(near=dict(pup=(34, 21, 25), iris=((38, 22, 27), (32, 22, 27), (28, 24, 30), (28, 26, 33), (28, 27, 36), (31, 31, 41)), scl=((33, 33, 43), (29, 29, 38)), gl=((.26, .17, .028, .30),)), far=dict(scl=((29, 29, 38), (31, 31, 41)), gl=((.22, .17, .028, .28),)), p=.62, wedge=(90, .45, .35, .35), hot=(190, 205, 255)),
}
RED = ((0., (136, 50, 57)), (.10, (133, 50, 57)), (.20, (124, 50, 57)), (.30, (110, 50, 57)), (.40, (92, 49, 56)), (.50, (76, 47, 54)), (.58, (64, 45, 51)))      # the retina's red under a light on the lens axis, against the distance from the middle in iris radii: a soft bell, no edge
EMB = ((0., (110, 32, 39)), (.10, (106, 31, 38)), (.20, (94, 29, 35)), (.30, (78, 27, 32)), (.40, (61, 25, 30)), (.50, (46, 23, 27)), (.62, (35, 21, 25)))       # what is left of it in the dark
import json, os
_cal = __file__.rsplit("/", 2)[0] + "/cache/eye/cal.json"; CAL = json.load(open(_cal)) if os.path.exists(_cal) else {}; MACRO = 0.                                              # eyecal.py: what lids, lens glow and lamps make of each colour, measured per light
def cal(s, eye, k):
    """correction for state s; its own in the macro (key s + "_m")"""
    one = np.ones(3); a = np.array(CAL.get(s, {}).get(eye, {}).get(k, one)); b = np.array(CAL.get(s + "_m", CAL.get(s, {})).get(eye, {}).get(k, one)); return a * (1 - MACRO) + b * MACRO


for _s in L.values():
    for _e in ("near", "far"):
        _q = dict(_s["near"]); _q.update(_s[_e]); _q.setdefault("wedge", _s.get("wedge", (90, .5, .3, .3))); _s[_e] = _q


def weights(t):
    """how much each light rules at time t; what is missing to one is dark"""
    w = {}
    for e in light.EV:
        if "s" in e and e["t"] - .06 < t < e["t"] + e["d"] + .6:
            p = min(1., max(0., float(light.power(e, t))))
            if p > 1e-3: w[e["s"]] = w.get(e["s"], 0) + p
    s = sum(w.values()); q = min(1., s / .88); w = {k: v / max(s, 1e-9) * q for k, v in w.items()}; w["dark"] = 1 - q; return w


_dyn = None
def dynamics(t):
    """pupil (iris radii) and ember (0..1): both lag the light, the way an eye does"""
    global _dyn
    if _dyn is None:
        h = 1 / 96.; T = np.arange(-1.5, 14, h); P = np.array([sum(w * L[k]["p"] for k, w in weights(q).items()) for q in T]); D = np.array([weights(q)["dark"] for q in T]); n = int(.13 / h); p, g, o = .62, 1., []
        for i in range(len(T)): a = P[max(i - n, 0)]; p += (a - p) * h / (.11 if a < p else .30); g += (D[i] - g) * h / (.30 if D[i] > g else .025); o.append((p, g))
        _dyn = T, np.array(o)
    return tuple(float(np.interp(t, _dyn[0], _dyn[1][:, j])) for j in (0, 1))


def red(t):
    """how far the red has filled the pupils: (level, how full -1.4..1.4, side it stands on, rad). It comes in from the right in two frames and drains out to the left, as the light crosses the lens"""
    for e in light.EV:
        if e.get("s") == "flash":
            x = t - e["t"]; d = e["d"]
            if -.03 < x < d + .08: up = float(ss(-.02, .075, x)); dn = float(ss(d - .035, d + .045, x)); return (1., -1.4 + 2.8 * up, 0.) if dn < .01 else (1., 1.4 - 2.8 * dn, np.pi)
    return 0., -1.4, 0.


def ramp(stops, x):
    r = np.array([a for a, _ in stops]); c = np.array([tone.inv(b) for _, b in stops]); return np.stack([np.interp(x, r, c[:, j]) for j in range(3)], -1)


NIGHT = .40                                                                                      # his eyes dim with the light on him (light.NIGHT); the red in them does not follow all the way
def dim(s): return 1. if s == "dark" else NIGHT


def wedge(w, x, y): a, o, s_, k = w; a = np.radians(a); return 1 - k * ss(o - s_, o + s_, x * np.cos(a) + y * np.sin(a))


def iris(w, eye, x, y, p):
    """light that should leave the iris at (x, y) iris radii"""
    q = (np.hypot(x, y) - p) / (1 - p); o = 0.
    for s, k in w.items():
        if k > 0: a = L[s][eye]; o = o + k * ramp([(0., np.array(a["pup"]) * .9)] + list(zip(RHO, a["iris"])), q) * cal(s, eye, "iris") * dim(s)
    return o


def white(w, eye, x, y):
    """the white: the clip's colours either side of the iris, warmer and darker into the corners"""
    r = np.hypot(x, y); u = np.clip((x + 1.35) / 2.7, 0, 1)[:, None]; e = ss(.98, 1.26, r)[:, None]; o = 0.; c_ = ss(1.30, 2.3, np.abs(x))[:, None] * np.array([.12, .36, .42])
    for s, k in w.items():
        if k > 0: a = L[s][eye]; o = o + k * dim(s) * (tone.inv(a["iris"][-1]) * cal(s, eye, "iris") * (1 - e) + (tone.inv(a["scl"][0]) * (1 - u) + tone.inv(a["scl"][1]) * u) * cal(s, eye, "scl") * e)
    o = o * .72 + o.mean(1, keepdims=True) * np.array([1.03, 1., .97]) * .28; return o * (1 - c_)


def lidshade(d, k=.74, w=.165):
    """the shadow the upper lid and its lashes lay on the eye; d: cm below the lid's edge"""
    return 1 - k * np.exp(-(np.clip(d, 0, None) / w) ** 1.6)


def pupil(w, eye, x, y, p, t, ember):
    """x, y in iris radii"""
    r = np.hypot(x, y); base = sum(k * dim(s) * tone.inv(L[s][eye]["pup"]) * cal(s, eye, "pup") for s, k in w.items())[None]; lv, bias, side = red(t); f = lv * ss(-.45, .45, (x * np.cos(side) + y * np.sin(side)) / p + bias)[:, None]; rim = tone.inv(np.array(L["flash"][eye]["pup"])) * NIGHT * .9; hot = tone.inv(np.array([128, 36, 41])) * .90 - rim; R_ = rim + np.clip(hot, 0, None) * ((1 - ss(-.12 * p, 1.0 * p, r)) ** 1.25)[:, None]                # deep red in the middle, gone before the iris begins: the pupil has no rim of its own
    sh = 1 + .16 * np.sin(5.1 * x / p + 1.7 * t + 1.3 * np.sin(3.7 * y / p - 1.1 * t)) * np.sin(4.3 * y / p - 1.3 * t + .8) + .10 * np.sin(9.7 * x / p - 7.9 * y / p + 2.3 * t) + .07 * np.sin(1.9 * t + (0 if eye == "near" else 1.2)); low = tone.inv(np.array(L["dark"][eye]["pup"])) * .85; E = low + np.clip(ramp(EMB, r) - low, 0, None) * (1 - .85 * ss(.60 * p, 1.02 * p, r))[:, None]; E = E * sh[:, None]; c = base * (1 - ember) + E * ember; return c * (1 - f) + R_ * f


def glints(w, eye, macro):
    """[(x, y, radius, rgb)]: the same few lamps, handing over to one another as the lights change"""
    o = []
    for s, k in w.items():
        if k < .03: continue
        for g, m in ((L[s][eye]["gl"], 1 - macro), (L[s].get("glm", L[s][eye]["gl"]), macro)):
            for x, y, r, a in g:
                if m * k * a > .015: o.append((x, y, r * (.62 - .06 * macro), np.minimum(tone.inv(np.minimum(np.array(L[s]["hot"]), 250)), 1.9) * m * k * a ** 1.6 * (1. if s == "dark" else .62)))
    return sorted(o, key=lambda q: -q[3].max())[:8]
