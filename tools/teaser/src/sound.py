"""The sound of the film, made from nothing but noise, sines and plucked strings,
and timed by the same list of events that lights the picture (light.EV).
usage: sound.py out.wav"""
import sys, numpy as np
from scipy.signal import stft, istft, butter, sosfilt, fftconvolve
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import light as LT, fx, cams, starmap as SM
SR = 48000; T = 26.2; N = int(SR * T); tt = np.arange(N) / SR; CUT = LT.CUT; rng = np.random.default_rng(2026)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def db(x): return 10 ** (x / 20.)
def hz(n): return 440. * 2 ** ((n - 69) / 12.)                                                 # midi note
def band(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], "bandpass", fs=SR, output="sos"), x)
def low(x, f, o=2): return sosfilt(butter(o, f, "lowpass", fs=SR, output="sos"), x)
def high(x, f, o=2): return sosfilt(butter(o, f, "highpass", fs=SR, output="sos"), x)


class Mix:
    def __init__(s): s.dry, s.wet = np.zeros((2, N)), np.zeros((2, N))
    def add(s, x, t, g=0., pan=0., wet=.25):
        """mono or stereo x at time t (s), g in dB, pan -1 (left) .. 1 (right)"""
        x = np.asarray(x, float); i = int(round(t * SR))
        if x.ndim == 1: a = (pan + 1) * np.pi / 4; x = np.stack([x * np.cos(a), x * np.sin(a)]) * np.sqrt(2) * .8
        if i < 0: x = x[:, -i:]; i = 0
        n = min(x.shape[1], N - i)
        if n > 0: s.dry[:, i:i + n] += x[:, :n] * db(g) * (1 - wet * .5); s.wet[:, i:i + n] += x[:, :n] * db(g) * wet


M = Mix()


def air(G, seed):
    """stereo noise whose spectrum follows G(f (n,1), t (1,m))"""
    out = []
    for k in range(2): f, t, Z = stft(np.random.default_rng(seed + k).normal(size=N), SR, nperseg=2048, noverlap=1536); out.append(istft(Z * G(f[:, None], t[None]), SR, nperseg=2048, noverlap=1536)[1][:N])
    return np.array([np.pad(o, (0, N - len(o))) for o in out])


def wob(t, f, seed):
    """slow wander about 0, roughly -1..1"""
    r = np.random.default_rng(seed); return sum(np.sin(2 * np.pi * f * k * t + r.uniform(0, 6.28)) / k ** .7 for k in (1, 1.7, 2.9, 4.3)) / 2.2


# ------------------------------------------------------------------ the air
def gust(t): return np.array([fx.gust(q) for q in np.ravel(t)]).reshape(np.shape(t))


def wind():
    face = lambda t: .34 + .66 * ss(10.3, 12.4, t)
    def G(f, t):
        g = gust(t) * face(t) * (1 + .28 * wob(t, .23, 4)); f = np.maximum(f, 1.); b = np.exp(-(np.log(f / (150 * (1 + .35 * g))) / .85) ** 2) * .9 * g
        for c, w, a, s in ((430, .11, .55, 1), (690, .085, .34, 2), (1120, .10, .16, 3)): c_ = c * (1 + .16 * wob(t, .31, s) + .16 * (g - .8)); b = b + a * g ** 1.7 * np.exp(-(np.log(f / c_) / w) ** 2)
        return b
    M.add(air(G, 10), 0, -16.5, wet=.10)
    hiss = lambda f, t: np.exp(-(np.log(np.maximum(f, 1.) / 6200.) / .42) ** 2) * (gust(t) * face(t)) ** 2.2 * (.55 + .45 * wob(t, .9, 8)); M.add(air(hiss, 20), 0, -27.5, wet=.04)                       # sand running over sand
    M.add(air(lambda f, t: np.exp(-(np.log(np.maximum(f, 1.) / 90.) / .7) ** 2) * (.6 + .3 * wob(t, .17, 5)), 30), 0, -31, wet=0)


# ------------------------------------------------------------------ hits, glass, strings
def sub(f0=62., f1=36., d=.9, drop=.09, click=.25):
    n = int(SR * d); t = np.arange(n) / SR; f = f1 + (f0 - f1) * np.exp(-t / drop); x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (d * .30)) * ss(0, .004, t); x += click * low(rng.normal(size=n), 900) * np.exp(-t / .018) * 2.2; return np.tanh(x * 1.5) * ss(d, d * .8, t)


def glass(notes, d=1.8, bright=1., att=.03, seed=0):
    """bowed glass and small bells: a chord that opens with a light"""
    r = np.random.default_rng(seed); n = int(SR * d * 1.4); t = np.arange(n) / SR; out = np.zeros((2, n))
    for k, m in enumerate(notes):
        f = hz(m); a = (r.uniform(-.8, .8) + 1) * np.pi / 4; x = 0.
        for h, amp, dec in ((1., 1., 1.), (2.001, .42 * bright, .62), (2.76, .20 * bright, .34), (5.40, .085 * bright, .17)):
            for det in (-1.6, 1.3): x = x + amp * .5 * np.sin(2 * np.pi * f * h * 2 ** (det / 1200.) * t + r.uniform(0, 6.28)) * np.exp(-t / (d * .42 * dec))
        x = x * ss(0, att * (1 + .5 * k), t) * (1 + .06 * np.sin(2 * np.pi * (4.1 + k * .3) * t)); out += np.stack([x * np.cos(a), x * np.sin(a)]) / len(notes) ** .6
    return out


def swell(d=.35, lo=700., hi=5200.):
    """breath drawn in before a flash"""
    n = int(SR * d); t = np.arange(n) / n; return band(rng.normal(size=n), lo, hi) * t ** 3.2 * ss(1., .985, t)


def pluck(m, d=2.6, hard=.6, pos=.16, buzz=.25, seed=0, bend=0.):
    """gut string over a skin belly: harmonics that die the faster the higher they are, a comb from where it was plucked, the dry knock of the skin, a little rattle"""
    r = np.random.default_rng(seed); f0 = hz(m); n = int(SR * d); t = np.arange(n) / SR; x = np.zeros(n); fb = f0 * (1 + .012 * hard * np.exp(-t / .05)) * 2 ** (bend * (1 - ss(0, .09, t)) / 12.); ph = 2 * np.pi * np.cumsum(fb) / SR
    for h in range(1, 34):
        fh = f0 * h * np.sqrt(1 + .00016 * h * h)
        if fh > 11000: break
        a = abs(np.sin(np.pi * h * pos)) / h ** (1.75 - .62 * hard); x += a * np.sin(ph * h * np.sqrt(1 + .00016 * h * h) + r.uniform(0, .5)) * np.exp(-t * (1.15 + .0021 * fh * (1.15 - .4 * hard)))
    x *= ss(0, .0016, t); e = np.abs(x) / (np.abs(x).max() + 1e-9); x += buzz * .20 * high(rng.normal(size=n), 2400) * np.clip(e - .16, 0, None) ** 1.4 * np.exp(-t / .24)
    k = np.exp(-t / .032) * (np.sin(2 * np.pi * 168 * t) + .55 * np.sin(2 * np.pi * 297 * t + 1) + .3 * np.sin(2 * np.pi * 455 * t)); body = band(x, 180, 520) * .8; return (x + body + .20 * hard * k) * ss(d, d * .75, t)


def ring(f, d, seed=0, bright=1.):
    """steel"""
    r = np.random.default_rng(seed); n = int(SR * d); t = np.arange(n) / SR; x = 0.
    for h, a, q in ((1., 1., 1.), (1.506, .5, .8), (2.756, .62, .62), (3.93, .26, .5), (5.404, .34, .36), (8.933, .20, .22), (13.34, .10, .14)):
        if f * h < 15000:
            for det in (-2.2, 2.4): x = x + a * bright ** (h > 2) * .5 * np.sin(2 * np.pi * f * h * 2 ** (det / 1200) * t + r.uniform(0, 6.28)) * np.exp(-t / (d * .30 * q))
    return x * ss(0, .003, t)


def pad(notes, t0, t1, g, bright=700., att=.35, rel=.3, seed=0):
    """low strings: detuned saws behind a slow filter"""
    n = int((t1 - t0) * SR); t = np.arange(n) / SR; r = np.random.default_rng(seed); out = np.zeros((2, n)); e = ss(0, att * (t1 - t0), t) * ss(t1 - t0, (1 - rel) * (t1 - t0), t)
    for m in notes:
        for k in range(5): f = hz(m) * 2 ** (r.uniform(-9, 9) / 1200.); ph = (f * t + r.uniform() + .0016 * f / 60. * np.sin(2 * np.pi * r.uniform(4.2, 5.4) * t + r.uniform(0, 6))) % 1.; a = (r.uniform(-.9, .9) + 1) * np.pi / 4; x = 2 * ph - 1; out += np.stack([x * np.cos(a), x * np.sin(a)]) / 5
    out = np.stack([low(low(c, bright), bright * 1.6) for c in out]) / len(notes) ** .7; M.add(out * e, t0, g, wet=.35)


def scrape(d, f0, f1, seed, grain=90.):
    """something dragged through sand"""
    n = int(SR * d); t = np.arange(n) / n; r = np.random.default_rng(seed); x = r.normal(size=n); g = low(np.abs(r.normal(size=n)) ** 3, grain); g /= g.max(); y = band(x, f0, f1) * (.35 + 1.6 * g); return y * np.sin(np.pi * t) ** .7


def rustle(d, seed, f0=700., f1=4200., tear=22.):
    n = int(SR * d); t = np.arange(n) / n; r = np.random.default_rng(seed); g = low(r.normal(size=n), tear); g = np.clip(g / g.std() * .5 + .4, 0, 2); return band(r.normal(size=n), f0, f1) * g * np.sin(np.pi * t) ** .8


# ------------------------------------------------------------------ the lights on his face
D_ = 50                                                                                         # D3
CHORD = dict(flash=(74, 81, 86, 88), pearl=(62, 69, 74, 77), ice=(69, 74, 76, 81), midnight=(50, 57, 63), violet=(58, 65, 69, 74), rose=(55, 62, 65, 70), gold=(53, 60, 65, 69), ember=(50, 53, 56), dim=(50, 57), cool=(62, 69, 74, 77, 81))


def faceshot():
    seq = [e for e in LT.EV if "s" in e]
    for i, e in enumerate(seq):
        t, s = e["t"], e["s"]; fl = s == "flash"; quick = e["d"] < .4; M.add(glass(CHORD[s], 1.1 + 1.5 * min(e["d"], 1.4), 1.5 if fl else 1., .012 if fl else .05, i), t - .02, -20.5 - 2.5 * quick + 1.5 * fl, wet=.55)
        if s in ("flash", "pearl", "gold", "violet", "rose", "ice"): M.add(sub(74 if fl else 60, 36.7, 1.0 if not quick else .55, .07), t - .005, (-12.5 if fl else -16.) - 3.5 * quick, wet=.12)
        if fl or s == "cool": d = .42 if fl else 1.2; M.add(swell(d), t - d, -24 if fl else -29, rng.uniform(-.4, .4), .4)
        if fl: M.add(ring(2349., 1.6, i, 1.3), t, -33, .3, .6)
        for _ in range(int(9 * min(e["d"], 1.) * (s not in ("midnight", "ember", "dim")) + 1)): q = t + rng.uniform(0, e["d"]); M.add(ring(hz(rng.choice([86, 88, 91, 93, 96, 98, 100])), .5, int(q * 1000), .4), q, rng.uniform(-47, -39), rng.uniform(-.9, .9), .7)       # the stars under his skin
    for t in (.28, .28 + .86, 9.98):                                                             # his heart, when only his eyes are left
        for o, g in ((0, -15.5), (.24, -19.5)): M.add(sub(52, 40, .34, .03, .05), t + o, g, wet=.04)
    pad((26, 38), 0., CUT + .10, -14., 190., .72, .012, 1); pad((38, 45, 50), 4.1, CUT + .10, -20.5, 420., .75, .012, 2); pad((57, 62), 8.9, CUT + .08, -24.5, 900., .85, .015, 3)
    for k, (t, m) in enumerate(((3.40, 57), (3.72, 53), (6.52, 50), (9.90, 57), (10.22, 56), (10.62, 50))): M.add(pluck(m, 2.6, .42, seed=k), t, -19., -.12 + .06 * k, .4)
    d = 1.7; M.add(swell(d, 300, 6500), CUT - d, -21.5, 0, .3); M.add(sub(70, 27.5, 2.6, .16, .4), CUT, -7., wet=.25); M.add(sub(110, 41, 1.2, .05, .6), CUT, -13, wet=.4)


# ------------------------------------------------------------------ out there
def back():
    for i, e in enumerate(e for e in LT.EV if "s" not in e and not e.get("great")):               # each falling star tears the air from one side to the other
        d = e["d"] + .55; n = int(SR * d); t = np.arange(n) / SR; p = np.array([float(LT.power(e, e["t"] + q)) for q in t[::480]]); p = np.interp(t, t[::480], p); az = LT.path(e, LT.prog(e, e["t"] + t)); pan = np.clip(-az[:, 0] / .75, -1, 1); x = rng.normal(size=n); a, b = band(x, 260, 900), band(x, 1100, 3600); w = np.linspace(0, 1, n); y = (b * (1 - w) ** 1.5 * .75 + a * (.4 + .6 * w)) * (p ** .8 + .10 * np.exp(-t / .5)); an = (pan + 1) * np.pi / 4; M.add(np.stack([y * np.cos(an), y * np.sin(an)]), e["t"], -21.5 + 2.2 * (e["p"] - 3), wet=.35)
        M.add(sub(58, 32, 1.5, .12, .12), e["t"] + .04, -17.5 + 1.8 * (e["p"] - 3), float(pan[0]) * .5, .3); M.add(glass(((62, 69, 74), (58, 65, 70), (64, 69, 76), (57, 62, 65), (62, 66, 69, 74), (64, 71, 76))[i], 1.7, .8, .04, 40 + i), e["t"], -24.5, wet=.6)
    # hands and cloth
    M.add(rustle(1.0, 1), 13.5, -32, .25, .1); M.add(rustle(.35, 2, 300, 1500, 60), 14.42, -29, .35, .1); M.add(sub(150, 85, .12, .02, .8), 14.60, -27, .35, .05); M.add(rustle(.30, 3, 180, 700, 45), 14.62, -28, .35, .05)
    for t, d, g, s in ((14.95, 1.1, -31, 4), (16.1, 1.3, -29.5, 5), (17.3, .9, -31, 6), (20.4, .9, -31, 7), (22.1, 1.5, -33, 8), (23.3, 1.2, -33, 9)): M.add(rustle(d, s), t, g, -.1, .1)
    for t, g in ((15.35, -29), (16.55, -27), (17.35, -29), (21.06, -26)): M.add(scrape(.30, 500, 3800, int(t * 10)), t, g, .05, .08); M.add(sub(95, 60, .14, .02, .5), t + .05, g - 4, .05, .05)
    # the blade: two tugs, then the sand lets go
    M.add(scrape(.34, 380, 2600, 71), 18.50, -24, .3, .1); M.add(scrape(.38, 380, 2800, 72), 18.88, -22, .3, .1); M.add(scrape(.82, 600, 5200, 73, 160), 19.16, -18.5, .3, .15); M.add(ring(587.33, 5.0, 5, .9), 19.86, -23.5, .28, .6); M.add(ring(1174.66, 3.4, 6, 1.2), 19.88, -29.5, .34, .7)
    n = int(SR * .95); t = np.arange(n) / n; x = band(rng.normal(size=n), 260, 1500) * np.exp(-((t - .52) / .19) ** 2); M.add(x, 20.42, -21., .4, .2)
    # the tune: gut strings, few notes, a flattened second on the way down
    for k, (t, m, h, b) in enumerate(((13.06, 57, .55, 0), (13.42, 60, .45, 0), (13.78, 57, .5, 0), (14.32, 55, .45, -1), (14.96, 53, .6, 0), (15.30, 55, .4, 0), (15.64, 53, .4, 0), (15.98, 51, .5, 0), (16.32, 50, .65, 0), (16.76, 57, .6, 0), (17.10, 60, .5, 0), (17.44, 62, .6, -1), (17.95, 60, .45, 0), (18.36, 57, .55, 0), (19.88, 62, .9, 0), (19.89, 50, .8, 0), (20.22, 65, .6, 0), (20.56, 64, .55, 0), (20.90, 62, .6, 0), (21.26, 57, .7, 0), (21.60, 60, .5, 0), (21.94, 62, .55, 0))): M.add(pluck(m, 3.0, h, seed=100 + k, bend=b), t, -15.8 + 3 * (h - .55), .14 * np.sin(k * 1.7), .38)
    for t, m in ((13.06, 38), (14.96, 34), (16.76, 33), (18.36, 31), (21.26, 33)): M.add(pluck(m, 3.4, .35, .22, .1, int(t * 7)), t, -15.5, 0, .3)
    pad((38, 45), 14.9, 19.75, -23., 330., .55, .25, 11); pad((50, 57, 62), 16.6, 19.72, -25., 620., .7, .02, 12); pad((26, 38, 45), 19.86, 26.1, -18., 260., .12, .42, 13); pad((50, 53, 57), 20.2, 25.6, -24., 700., .55, .4, 14)
    great()


def great():
    e = next(e for e in LT.EV if e.get("great")); t0 = e["t"]; d = 3.7; n = int(SR * d); t = np.arange(n) / SR; p = np.array([float(LT.power(e, t0 + q)) for q in t[::480]]); p = np.interp(t, t[::480], p); az = LT.path(e, np.clip(t / e["d"], 0, 1)); pan = np.clip(-az[:, 0] / .7, -1, 1); an = (pan + 1) * np.pi / 4; st = np.stack([np.cos(an), np.sin(an)])
    x = rng.normal(size=n); roar = low(x, 120) * 5. + band(x, 110, 520) * 1.2; env = low(p + .22 * ss(0, .5, t) * ss(d, 1.2, t), 6.); M.add(np.tanh(roar * env * 1.1) * st, t0, -13.5, wet=.3)
    tear = band(rng.normal(size=n), 1500, 6500) * env ** 1.3; M.add(tear * st, t0, -25.5, wet=.3); c = np.zeros(n); r = np.random.default_rng(9)
    for q in np.sort(r.uniform(.05, 2.7, 520)):                                                  # it crackles as it breaks
        i = int(q * SR)
        if r.random() < p[i] * 1.1: m = int(SR * r.uniform(.002, .007)); c[i:i + m] += r.normal(size=len(c[i:i + m])) * np.exp(-np.arange(len(c[i:i + m])) / (m * .3)) * r.uniform(.2, 1.)
    M.add(high(c, 900) * st, t0, -21., wet=.35)
    for o, g, f in ((.62, -13., 48), (1.42, -6.5, 62), (2.05, -15., 46)): M.add(sub(f, 25. if o == 1.42 else 30., 2.6 if o == 1.42 else 1.5, .14, .35), t0 + o + .02, g, .1, .3)
    M.add(swell(1.35, 250, 5200), t0 + 1.42 - 1.35, -23, 0, .35); M.add(glass((62, 69, 74, 78, 81), 2.8, 1., .03, 77), t0 + 1.42, -18.5, wet=.6); M.add(ring(1174.66, 2.6, 8, 1.3), 24.33, -30., .4, .75); M.add(ring(1760., 2.2, 9, 1.1), 24.42, -34., .45, .8)      # the blade answers
    # his stars wake: one harp note each
    sc = {"dipper": (62, 65, 67, 69, 72, 74, 77), "umi": (74, 77, 79, 81, 84, 86, 89), "cass": (69, 72, 74, 77, 81)}; pn = {"dipper": -.6, "umi": 0., "cass": .6}
    for m, s in enumerate(("dipper", "umi", "cass")):
        for i, q in enumerate(sc[s]): M.add(pluck(q, 2.2, .30, .30, .04, 300 + 10 * m + i), 23.55 + .16 * m + .105 * i + .06, -24.5, pn[s] + .05 * i, .6)
    M.add(pluck(38, 3., .5, .2, .1, 400), 25.05, -14.5, 0, .4); M.add(pluck(50, 2.6, .45, .2, .1, 401), 25.06, -17., 0, .45)


def room():
    """a large dark space, 3.4 s, a little early scatter"""
    n = int(SR * 3.4); t = np.arange(n) / SR; out = []
    for k in range(2): r = np.random.default_rng(500 + k); x = r.normal(size=n); a, b, c = low(x, 500), band(x, 500, 2600), high(x, 2600); h = a * np.exp(-t / .62) + b * np.exp(-t / .48) * .8 + c * np.exp(-t / .20) * .45; h *= ss(.004, .045, t); h[[int(SR * q) for q in r.uniform(.011, .09, 9)]] += r.normal(size=9) * 2.; out.append(h / np.sqrt((h ** 2).sum()))
    return out


def master():
    ir = room(); w = np.stack([fftconvolve(high(M.wet[k], 110), ir[k])[:N] for k in range(2)]); x = M.dry + w * .95; x = np.stack([high(c, 24) for c in x]); x = x * ss(26.15, 25.15, tt) ** 1.2 * ss(0, .12, tt)
    pk = np.maximum(np.abs(x[0]), np.abs(x[1])); from scipy.ndimage import maximum_filter1d, gaussian_filter1d
    x = x / np.percentile(pk, 99.9) * .72; pk = np.maximum(np.abs(x[0]), np.abs(x[1])); g = np.minimum(1, .84 / np.maximum(maximum_filter1d(pk, int(.006 * SR)), 1e-6)); g = gaussian_filter1d(g, .0022 * SR); return np.clip(np.tanh(x * g * 1.06) / np.tanh(1.06) * .92, -.94, .94)


if __name__ == "__main__":
    from scipy.io import wavfile
    wind(); faceshot(); back(); y = master(); wavfile.write(sys.argv[1], SR, (y.T * 32767).astype(np.int16)); print("peak %.2f" % np.abs(y).max(), "rms by second", [int(round(20 * np.log10(np.sqrt((y[:, i * SR:(i + 1) * SR] ** 2).mean()) + 1e-9))) for i in range(26)])
