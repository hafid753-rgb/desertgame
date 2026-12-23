"""Lays sound under the self-played stretch: fight_mix.py OUT.heard out.wav SECONDS [from]
Wind, the singing blade and the steps in sand are the film's own (game/film/sound). What the game itself reports (game/NAME) and the ride on the sword are made
here from noise and a few bell tones; nothing in it was recorded by anybody else."""
import sys, os, subprocess as sp, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, sosfiltfilt
S = os.environ["FILM_WORK"]; D = os.environ.get("SOUND", S + "/gm/proj/game/film/sound/"); SR = 48000
sec = float(sys.argv[3]); t0 = float(sys.argv[4]) if len(sys.argv) > 4 else 0.; n = int((sec + t0) * SR); rng = np.random.default_rng(5)
ev = [(float(a), w, float(v), float(h)) for a, w, v, h in (l.split() for l in open(sys.argv[1]))]
bp = lambda x, a, b, o=2: sosfilt(butter(o, [a, b], "band", fs=SR, output="sos"), x, axis=0)
lp = lambda x, a, o=2: sosfilt(butter(o, a, "low", fs=SR, output="sos"), x, axis=0)
hp = lambda x, a, o=2: sosfilt(butter(o, a, "high", fs=SR, output="sos"), x, axis=0)
noise = lambda m: rng.standard_normal((m, 2)) * .5 + rng.standard_normal((m, 1)) * .5                 # partly the same in both ears
db = lambda v: 10 ** (v / 20)
def film(q, c={}):
    if q not in c: c[q] = np.frombuffer(sp.run(["ffmpeg", "-v", "error", "-i", D + q + ".ogg", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout, np.float32).reshape(-1, 2).astype(float)
    return c[q]
def T(s): return np.arange(int(s * SR)) / SR
def sweep(s, f0, f1, wide, shape):                                  # air cut by something: noise whose colour runs from f0 to f1
    t = T(s); m = len(t); x = noise(m); out = np.zeros((m, 2)); k = 14; w = np.hanning(2 * (m // k)); st = m // k
    for i in range(-1, k):
        a, b = max(i * st, 0), min((i + 2) * st, m); f = f0 * (f1 / f0) ** np.clip((i + 1) / k, 0, 1)
        if b - a > 64: out[a:b] += bp(x[a:b], f / wide, min(f * wide, 20000)) * w[a - i * st:b - i * st][:, None]
    return out * shape(t / s)[:, None]
def ring(s, parts, decay, bright=1.):                               # struck steel
    t = T(s); out = np.zeros((len(t), 2))
    for i, (f, a) in enumerate(parts):
        for c in (0, 1): out[:, c] += a * np.sin(2 * np.pi * f * (1 + (c - .5) * .0011) * t + rng.uniform(0, 6)) * np.exp(-t / (decay / (1 + i * .55 * bright)))
    return out
def made(q, k=0):
    if q == "swing": return sweep(.34, 420, 2100, 1.7, lambda u: np.sin(np.pi * u ** .72) ** 2.2) * 1.15
    if q == "hit":                                                 # wet ink, torn
        t = T(.55); body = np.sin(2 * np.pi * (118 * t - 95 * t ** 2 * .9)) * np.exp(-t / .085); tear = bp(noise(len(t)), 500, 3800) * (np.exp(-t / .06) + .35 * np.exp(-((t - .13) / .05) ** 2))[:, None]
        return np.tanh(body[:, None] * 1.5 + tear * .9) * .9
    if q == "parry":
        x = ring(2.4, [(1318, .5), (2093, .42), (2794, .34), (3951, .30), (5274, .22), (7040, .12)], 1.15); c = hp(noise(int(.03 * SR)), 2500) * np.exp(-T(.03) / .005)[:, None] * 1.5; x[:len(c)] += c; t = T(.5); b = np.sin(2 * np.pi * (150 * t - 110 * t ** 2)) * np.exp(-t / .09); x[:len(b)] += b[:, None] * .8
        return x * .62
    if q == "dodge": x = sweep(.62, 900, 260, 1.9, lambda u: np.sin(np.pi * u ** .6) ** 1.6) * .8; g = hp(noise(int(.5 * SR)), 1800) * (np.sin(np.pi * np.clip(T(.5) / .5, 0, 1)) ** 2 * .22)[:, None]; x[int(.1 * SR):int(.1 * SR) + len(g)] += g; return x
    if q == "land": t = T(.4); return np.sin(2 * np.pi * (78 * t - 60 * t ** 2))[:, None] * np.exp(-t / .07)[:, None] * .9 + bp(noise(len(t)), 700, 5000) * (np.exp(-t / .09) * .35)[:, None]
    if q == "hurt": t = T(.4); return np.sin(2 * np.pi * (95 * t - 80 * t ** 2))[:, None] * np.exp(-t / .08)[:, None] * 1.1 + bp(noise(len(t)), 300, 1500) * (np.exp(-t / .05) * .5)[:, None]
    if q == "banish":                                              # it comes apart: a long breath out, falling
        t = T(2.3); u = t / 2.3; x = sweep(2.3, 1500, 170, 2.0, lambda u: np.clip(u / .05, 0, 1) * (1 - u) ** 1.5) * .9; low = np.sin(2 * np.pi * np.cumsum(74 - 34 * u) / SR) * np.exp(-t / .7) * .8; fl = 1 + .55 * np.sin(2 * np.pi * np.cumsum(23 - 15 * u) / SR)
        return x * fl[:, None] + low[:, None]
    if q == "rise": return made("banish")[::-1] * .8               # it draws itself together out of the sand
    if q.startswith("tel"):                                        # it breathes in before it strikes
        s = .62 if q == "tel_swipe" else .92; t = T(s); u = t / s; x = sweep(s, 210, 760, 1.55, lambda u: u ** 1.6 * np.clip((1 - u) / .06, 0, 1)) * .85; g = np.sin(2 * np.pi * np.cumsum(58 + 34 * u) / SR) * u ** 1.5 * np.clip((1 - u) / .06, 0, 1); return x + g[:, None] * .5
    if q == "perfect": return ring(1.6, [(1760, .35), (2637, .22), (3520, .12)], .8) * .35
    return None
LEVEL = {"swing": -13, "hit": -7, "parry": -9, "dodge": -15, "land": -14, "hurt": -9, "banish": -10, "rise": -13, "tel_swipe": -15, "tel_lunge": -14, "perfect": -20}
out = np.zeros((n + 3 * SR, 2)); wet = np.zeros_like(out); t = np.arange(n) / SR
def put(x, a, g, w=.0):
    i = int(a * SR); m = min(len(x), len(out) - i)
    if m > 0: out[i:i + m] += x[:m] * g; wet[i:i + m] += x[:m] * g * w
def pitched(x, h):
    if abs(h - 1) < .01: return x
    m = int(len(x) / h); return np.stack([np.interp(np.arange(m) * h, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
for q in ("wind", "sing"):
    e = [(a, v) for a, w, v, _ in ev if w == q]
    if e: x = film(q); x = np.tile(x, (n // len(x) + 1, 1))[:n]; out[:n] += x * np.interp(t, [a for a, _ in e], [db(v) for _, v in e])[:, None]
e = [(a, v, h) for a, w, v, h in ev if w == "ride"]
if e:                                                               # the blade through the sand: a hiss that opens with speed, and a low running-on under it
    a0, a1 = e[0][0], e[-1][0]; i0, i1 = int(a0 * SR), min(int((a1 + .5) * SR), n); m = i1 - i0; tt = np.arange(m) / SR + a0; v = np.interp(tt, [q[0] for q in e], [q[2] for q in e]); lev = np.clip((tt - a0) / .25, 0, 1) * np.clip((a1 + .45 - tt) / .5, 0, 1)
    x = noise(m); g = lp(rng.standard_normal((m, 1)), 16); g = 1 + .5 * g / g.std() * .6; soft, sharp, low = bp(x, 500, 2600), bp(x, 2600, 9500), bp(x, 45, 190)
    out[i0:i1] += (soft * (.55 * v ** 1.2)[:, None] + sharp * (.62 * np.clip(v - .25, 0, 2) ** 1.6)[:, None] + low * (.9 * v)[:, None]) * np.clip(g, .2, 2) * lev[:, None] * db(-10)
steps = 0
for a, q, v, h in ev:
    if q in ("wind", "sing", "ride"): continue
    if q.startswith("game/step"): x = film("step_%d" % (steps % 6)); steps += 1 + int(rng.integers(3)); put(pitched(x, h * rng.uniform(.94, 1.06)), a, db(v * .5 - 5)); continue
    if q.startswith("game/"):
        x = made(q[5:])
        if x is not None: put(pitched(x, h), a, db(LEVEL.get(q[5:], -14) + max(v, -14) * .6), .22)
        continue
    put(pitched(film(q), h), a, db(v), .1)
r = noise(int(1.7 * SR)); tt = T(1.7); r *= np.exp(-tt / .42)[:, None]; r = lp(hp(r, 180), 3600); r /= np.sqrt((r ** 2).sum(0)); L = len(out) + len(r)      # open country: a short soft echo
out += np.fft.irfft(np.fft.rfft(wet, L, axis=0) * np.fft.rfft(r, L, axis=0), L, axis=0)[:len(out)] * .8
out = out[int(t0 * SR):n]; f = int(.4 * SR); out[:f] *= np.linspace(0, 1, f)[:, None]; g = int(1.2 * SR); out[-g:] *= np.linspace(1, 0, g)[:, None]
p = np.abs(out).max(); out = np.tanh(out * min(1.4, 1.1 / max(p, 1e-6))) * .92; print("loudest %.2f before, %.2f after, mean %.1f dB" % (p, np.abs(out).max(), 20 * np.log10(np.sqrt((out ** 2).mean()))))
wavfile.write(sys.argv[2], SR, (out * 32767).astype(np.int16))
