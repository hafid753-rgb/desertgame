"""the film's sound taken apart for the game: his face (the first thirteen seconds, without the wind), his standing up without the wind (it starts when the button is pressed), wind and running sand as loops, steps, falling stars.  play_sound.py out_dir
made by the film's own script (tools/teaser/src/sound.py), at the film's own levels"""
import sys, os, subprocess as sp, numpy as np
S = os.environ["FILM_WORK"]; sys.path[:0] = [S + "/tz/src"]; import sound as D; from scipy.signal import fftconvolve; from scipy.io import wavfile
ONLY = sys.argv[2:]; O = sys.argv[1].rstrip("/") + "/"; os.makedirs(O, exist_ok=True); SR = D.SR; T0 = 304 / 24.


def mix(sec): D.T = sec; D.N = int(SR * sec); D.tt = np.arange(D.N) / SR; D.M = D.Mix(); return D.M
def heard(m, tail=1.): ir = D.room(); w = np.stack([fftconvolve(D.high(m.wet[k], 110), ir[k])[:D.N] for k in range(2)]); return np.stack([D.high(c, 24) for c in m.dry + w * .95 * tail])
def soft(x): return np.clip(np.tanh(x * 1.06) / np.tanh(1.06) * .92, -.94, .94)
def save(n, x, q=5):
    if ONLY and n not in ONLY: return
    p = "/tmp/film_pack/%s.wav" % n; wavfile.write(p, SR, (np.clip(x, -1, 1).T * 32767).astype(np.int16)); sp.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", O + n + ".ogg"], check=True); print(n, "%.1f s" % (x.shape[-1] / SR), "peak %.2f" % np.abs(x).max(), "loud %.1f dB" % (20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-9)), os.path.getsize(O + n + ".ogg") // 1000, "kB")


m = mix(26.2); D.wind(); dice = D.rng.bit_generator.state; D.faceshot(); D.back(); x = heard(m) * D.ss(26.15, 25.15, D.tt) ** 1.2; k = .72 / np.percentile(np.maximum(*np.abs(x)), 99.9); print("film's level x %.3f" % k)
D.rng.bit_generator.state = dice; m = mix(19.); D.faceshot(); x = heard(m) * k * D.ss(19., 16.5, D.tt); save("face", soft(x))
D.rng = np.random.default_rng(2026); m = mix(31.); D.back(); x = heard(m) * k; i = int(T0 * SR); x = x[:, i:] * D.ss(31., 28.5, D.tt[i:]); save("stand", soft(x))


def loop(G, sec, seed, g):                                      # a noise that joins its own beginning: made longer, its end laid over its start
    over = 2.; m = mix(sec + over); y = D.air(G, seed) * D.db(g) * np.sqrt(2) * .8 ** 0; n = int(sec * SR); o = int(over * SR); w = np.sqrt(np.linspace(0, 1, o)); y[:, :o] = y[:, :o] * w + y[:, n:n + o] * w[::-1]; return y[:, :n]
def body(f, t): f = np.maximum(f, 1.); return np.exp(-(np.log(f / (150 * 1.3)) / .85) ** 2) * .9 * (1 + .28 * D.wob(t, .23, 4)) + .10 * np.exp(-(np.log(f / 90.) / .7) ** 2)
def sing(f, t):
    f = np.maximum(f, 1.); b = 0.
    for c, w, a, s in ((430, .11, .55, 1), (690, .085, .34, 2), (1120, .10, .16, 3)): b = b + a * np.exp(-(np.log(f / (c * (1 + .16 * D.wob(t, .31, s)))) / w) ** 2)
    return b + D.db(-11.) * np.exp(-(np.log(f / 6200.) / .42) ** 2) * (.55 + .45 * D.wob(t, .9, 8))
a, b = loop(body, 21., 10, -16.5) * k, loop(sing, 17., 20, -16.5) * k; save("wind", a * 2.); save("sing", b * 2.)                          # (twice as loud as in the film: the game turns them down by 6 dB, they keep their fine parts)
r = np.random.default_rng(7)
for q in range(6):                                              # a foot goes into sand: it gives way, runs, and his robe moves with it
    m = mix(.9); m.add(D.scrape(.24 + .05 * r.random(), 420, 3400 + 700 * r.random(), 700 + q, 100), .03, -26.5, 0, .05); m.add(D.sub(98 + 12 * r.random(), 58, .15, .02, .5), .07, -29.5, 0, .04); m.add(D.scrape(.34, 900, 5200, 720 + q, 170), .15, -34., 0, .06); m.add(D.rustle(.42, 740 + q), .10, -33., 0, .06); x = heard(m) * k * D.ss(.9, .7, D.tt); save("step_%d" % q, soft(x * 2.), 3)
for q, (d, p) in enumerate(((.95, (.5, -.35)), (1.15, (-.45, .4)), (.85, (.1, -.6)))):        # a star falls, far off
    m = mix(4.2); n = int(SR * (d + .55)); t = np.arange(n) / SR; e = np.clip(np.sin(np.pi * np.clip(t / d, 0, 1)), 0, 1) ** .8 * .8 + .06 * np.exp(-t * 2); x = D.rng.normal(size=n); w = np.linspace(0, 1, n); y = (D.band(x, 1100, 3600) * (1 - w) ** 1.5 * .75 + D.band(x, 260, 900) * (.4 + .6 * w)) * e; pan = (np.linspace(*p, n) + 1) * np.pi / 4; m.add(np.stack([y * np.cos(pan), y * np.sin(pan)]), .1, -31., wet=.35); m.add(D.sub(54, 32, 1.4, .12, .05), .14, -24., p[0] * .5, .3); m.add(D.glass(((62, 69, 74), (57, 64, 69), (60, 65, 72))[q], 1.6, .6, .06, 90 + q), .08, -31., wet=.6); x = heard(m) * k * D.ss(4.2, 3.4, D.tt); save("star_%d" % q, soft(x * 2.), 3)
