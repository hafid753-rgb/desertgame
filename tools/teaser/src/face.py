"""Facial performance: blinks, gaze, the flinch when a light finds him, breath."""
import numpy as np
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
CALM = {"browDown": .40, "eyeSquint": .07, "eyeWide": .22, "eyeBlink": .0, "mouthPress": .05, "mouthFrown": .08, "mouthShrugLower": .06, "noseSneer": .03}
#         start, time to close, time shut, time to open
BLINKS = ((.50, .10, .05, .24), (2.32, .065, .02, .15), (4.06, .07, .02, .16), (6.80, .08, .03, .18), (8.10, .06, .035, .15), (9.93, .09, .06, .24), (13.9, .08, .02, .18), (16.2, .08, .02, .18))      # as in the clip: a blink hides each great change of light
HITS = ((1.30, .8), (4.28, .45), (5.22, .2), (7.10, .55), (8.86, .3), (10.70, .5))                                   # when a light finds him


def blink(t):
    b = 0.
    for t0, c, h, o in BLINKS: x = t - t0; b = max(b, float(ss(0, c, x) * (1 - ss(c + h, c + h + o, x) ** .8)))
    return b


_sac = None
def saccades(t):
    """tiny jumps of a fixating eye (rad)"""
    global _sac
    if _sac is None:
        r = np.random.default_rng(21); T, P, q = [0.], [(0., 0.)], 0.
        while q < 27: q += r.uniform(.35, 1.15); T.append(q); P.append(tuple(r.normal(0, 1, 2) * (.0085, .0055)))
        _sac = np.array(T), np.array(P)
    T, P = _sac; i = int(np.searchsorted(T, t, "right") - 1); u = float(ss(0, .035, t - T[i])); a = P[max(i - 1, 0)]; return a + (P[i] - a) * u


def look_at(t, eye):
    """yaw (+ his left), pitch (+ up) toward the lens; eye: lens in head space, cm, seen from between his eyes"""
    return np.array([np.arctan2(eye[0], eye[2]), np.arctan2(eye[1], np.hypot(eye[0], eye[2]))])


def acting(t, eye=None):
    """eye: the lens in head space (cm) relative to the point between his eyes, or None (nobody to look at)"""
    import light
    n = lambda k, p, a: a * (np.sin(t * k + p) + .6 * np.sin(t * k * 1.73 + 2.1 * p)) / 1.6; w = dict(CALM); hit = sum(a * float(ss(.03, .13, t - h)) * np.exp(-max(t - h - .13, 0) / .42) for h, a in HITS); br = np.sin(t * 2 * np.pi / 3.4)
    w["browDown"] += .11 * hit + n(.9, .3, .035); w["eyeSquint"] = max(w["eyeSquint"] + .15 * hit + n(1.1, 1.2, .02), 0); w["eyeBlink"] = max(CALM["eyeBlink"] + .075 * hit + n(.7, 2., .010), 0); w["eyeWide"] = CALM["eyeWide"] * (1 - .8 * hit); w["mouthPress"] += .05 * hit + max(n(.8, 4., .05), 0) + .10 * float(ss(5.6, 6.2, t) * (1 - ss(6.8, 7.6, t))); w["mouthFrown"] += n(.6, .7, .02); w["noseSneer"] = max(.03 + .025 * br + .04 * hit, 0); w["browInnerUp"] = max(n(.5, 5., .03), 0)
    b = blink(t); w["eyeBlink"] = w["eyeBlink"] + (1.02 - w["eyeBlink"]) * b; w["eyeWide"] *= 1 - b; w["eyeSquint"] += .10 * b; w["browDown"] += .06 * b; gaze = np.array([0., -.03])
    if eye is not None:
        g = look_at(t, eye); away = np.array([-.10, -.015]); k = float(ss(2.36, 2.41, t)); g = away * (1 - k) + g * k; k2 = float(ss(11.45, 11.52, t)); g = g * (1 - k2) + np.array([-.20, .05]) * k2; gaze = np.array([np.clip(g[0], -.42, .42), np.clip(g[1], -.22, .20)])                        # he stares past us, then finds the lens; at the end something in the sky takes him
    gaze = gaze + saccades(t) + np.array([0, -.05 * b]); return dict(w=w, gaze=(float(gaze[0]), float(gaze[1])), verge=float(np.clip(3.1 / max(np.linalg.norm(eye), 12.), 0, .11)) * .8 if eye is not None else 0.)
