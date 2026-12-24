"""Joins what film.gd filmed into one film, with the sound each camera heard.

  python3 tools/breakdown/cut.py trailer <frames prefix> <work folder> <out.mp4> <sound.wav>:<log>:<shots> [...]

The frames are <prefix>_<shot>_<frame>.jpg. A sound is what film.gd took down with sound=1 (Godot's --write-movie), its
log (it says at which frame the film's clock began) and the shots it was made with (as in only=). Shots that overlap in
time need two of them, as they need two passes of pictures. Under the game's sound lie a wind and, for a cut of this
name, a low drum: both are made here, out of noise and sines. Needs numpy, scipy, ffmpeg. CRF=18 in the
environment gives a copy to keep."""
import os, re, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR, FPS = 48000, 30
HERE = os.path.dirname(os.path.abspath(__file__))


def shots(name):
    """[(from, frames)] of a cut in cuts.gd whose shots are all timed from the start."""
    s = open(os.path.join(HERE, 'cuts.gd')).read()
    s = s[s.index('"%s"' % name):]
    out = []
    for a, l in re.findall(r'\["", ([\d.]+), ([\d.]+), \{"cam"', s):
        n = round(float(l) * FPS)
        out.append((float(a), n if abs(float(l) * FPS - n) < 1e-6 else int(float(l) * FPS - 0.03) + 1))
    return out


def band(x, lo, hi):
    if lo:
        x = sosfilt(butter(2, lo / (SR / 2), 'high', output='sos'), x)
    return sosfilt(butter(2, hi / (SR / 2), output='sos'), x)


def read(path):
    w = wave.open(path)
    a = np.frombuffer(w.readframes(w.getnframes()), {2: '<i2', 4: '<i4'}[w.getsampwidth()]).astype(np.float32)
    a /= float(1 << (8 * w.getsampwidth() - 1))
    a = a.reshape(-1, w.getnchannels()).T[:2]
    assert w.getframerate() == SR, w.getframerate()
    return a


def write(path, x):
    w = wave.open(path, 'wb')
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(x, -1, 1).T * 32767).astype('<i2').tobytes()); w.close()


# --- wind and drum ---------------------------------------------------------------------------

def wind(n, rng):
    """Two bands of noise that swell on their own, not quite the same in each ear."""
    both = rng.standard_normal(n)
    out = []
    for _ in range(2):
        x = 0.75 * both + 0.65 * rng.standard_normal(n)
        g, h = (band(rng.standard_normal(n), 0, f) for f in (0.35, 0.8))
        g, h = ((v - v.min()) / (v.max() - v.min()) for v in (g, h))
        out.append(band(x, 90, 420) * (0.35 + 0.9 * g) + band(x, 500, 1500) * (0.05 + 0.35 * h ** 2))
    x = np.array(out)
    return x / np.abs(x).max()


def drum(rng, f=58.0, vel=1.0, dec=0.85, slap=0.25):
    """A kettledrum: the modes of its skin and the hand's slap."""
    n = int(2.4 * SR); s = np.arange(n) / SR; y = np.zeros(n)
    for r, a, d in ((1, 1, 1), (1.59, .45, .62), (2.14, .28, .45), (2.65, .16, .35), (3.16, .10, .28), (3.6, .06, .2)):
        ff = f * r * (1 + 0.10 * np.exp(-s * 28) * vel)
        y += a * np.sin(2 * np.pi * np.cumsum(ff) / SR + rng.uniform(0, 0.4)) * np.exp(-s / (dec * d * 0.42))
    c = band(rng.standard_normal(n), 0, 900 + 1600 * vel) * np.exp(-s * 70)
    y = np.tanh(2.4 * y / np.abs(y).max()) / np.tanh(2.4)                 # (overtones: a telephone's speaker has nothing below 200 Hz)
    return (y + slap * c / np.abs(c).max()) * (1 - np.exp(-s * 900)) * vel


def score(at, length, n, rng):
    """For the trailer's twenty-one shots: single beats while we meet them, a slow figure from the first shot of the
    player's own view, nothing while the pickup starts, a quick one from the four's rush till they are gone."""
    dry = np.zeros((2, n))

    def put(t, y, pan=0.0):
        i = int(t * SR)
        if 0 <= i < n:
            m = min(len(y), n - i)
            dry[0, i:i + m] += y[:m] * (1 - max(0, pan) * 0.6); dry[1, i:i + m] += y[:m] * (1 + min(0, pan) * 0.6)

    def figure(a, b, bpm, pat, v0, v1):
        q, k = 60.0 / bpm, 0
        while True:
            for p, vel, f in pat:
                t = a + (k * 4 + p) * q
                if t >= b - 0.05:
                    return
                g = v0 + (v1 - v0) * (t - a) / (b - a)
                put(t + rng.normal(0, 0.004), drum(rng, f * rng.uniform(0.985, 1.015), vel * g * rng.uniform(0.9, 1.05), 0.7 if f > 70 else 0.95, 0.30), rng.uniform(-0.25, 0.25))
            k += 1

    put(at[0] + 0.02, drum(rng, 46, 0.85, 1.5, 0.10))
    for i, v in ((1, 0.40), (2, 0.45), (3, 0.50)):
        put(at[i], drum(rng, 52, v, 1.2, 0.11))
    put(at[4], drum(rng, 44, 1.0, 1.6, 0.15))
    figure(at[5], at[10], 104, [(0, 1.0, 54), (1.5, 0.55, 54), (2, 0.75, 60), (2.75, 0.35, 84), (3.5, 0.42, 84)], 0.50, 0.85)
    put(at[10] + 0.1, drum(rng, 44, 0.55, 1.7, 0.05))
    put(at[12], drum(rng, 43, 1.0, 1.7, 0.2))
    figure(at[12] + 60 / 126 * 2, at[20], 126, [(0, 1.0, 54), (0.75, 0.45, 84), (1.5, 0.7, 60), (2, 0.85, 54), (2.75, 0.45, 84), (3, 0.6, 60), (3.5, 0.5, 84)], 0.55, 0.95)
    put(at[18] - 0.02, drum(rng, 43, 0.9, 1.6, 0.2)); put(at[20], drum(rng, 41, 1.0, 2.0, 0.2)); put(length - 2.3, drum(rng, 41, 0.55, 2.0, 0.08))
    s = np.arange(int(2.2 * SR)) / SR
    wet = np.array([fftconvolve(dry[c], band(rng.standard_normal(len(s)), 0, 2600) * np.exp(-s * 3.2) * (1 - np.exp(-s * 60)))[:n] for c in range(2)])
    x = dry / np.abs(dry).max() * 0.80 + wet / np.abs(wet).max() * 0.30
    t = np.arange(n) / SR
    low = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in ((43.65, 1.0), (43.9, 0.8), (65.4, 0.45), (65.75, 0.35), (87.3, 0.16), (130.8, 0.05)))
    low = band(np.tanh(low * 0.8), 0, 300)
    env = np.interp(t, [0, 0.5, at[4], at[10], at[10] + 0.6, at[12], at[12] + 0.3, at[18], at[19], at[20], length - 2.5, length], [0, .55, .8, 1.0, .25, .25, .9, 1.0, 1.2, .8, .55, 0])
    x += low * env / np.abs(low).max() * 0.16
    return x / np.abs(x).max()


# --- the film --------------------------------------------------------------------------------

def main():
    name, prefix, work, out = sys.argv[1:5]
    cut = shots(name)
    at = [0.0]
    for _, n in cut:
        at.append(at[-1] + n / FPS)
    length = at[-1]; n = int(round(length * SR))
    seq = os.path.join(work, 'seq'); os.makedirs(seq, exist_ok=True)
    for f in os.listdir(seq):
        os.remove(os.path.join(seq, f))
    k = 0
    for i, (_, frames) in enumerate(cut):
        for f in range(frames):
            p = '%s_%02d_%04d.jpg' % (prefix, i, f)
            assert os.path.exists(p), p
            os.symlink(os.path.abspath(p), os.path.join(seq, '%05d.jpg' % k)); k += 1
    heard = np.zeros((2, n), np.float32)
    soft = int(0.045 * SR)
    for spec in sys.argv[5:]:
        wav, log, which = spec.rsplit(':', 2)
        a = read(wav); zero = (int(re.search(r'FILM starts at frame (\d+)', open(log).read()).group(1)) - 1) / FPS          # (the mixer is a frame behind)
        for i in map(int, which.split(',')):
            b0 = int(round((zero + cut[i][0]) * SR)) - soft
            m = int(round(cut[i][1] / FPS * SR)) + 2 * soft
            x = a[:, max(b0, 0):b0 + m].copy()
            r = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, 2 * soft)); x[:, :2 * soft] *= r; x[:, -2 * soft:] *= r[::-1][:x.shape[1]]
            j = int(round(at[i] * SR)) - soft; s0 = max(0, -j); e = min(x.shape[1], n - j)
            heard[:, j + s0:j + e] += x[:, s0:e]
    rng = np.random.default_rng(4)
    peak = np.abs(heard).max(); print('the game: peak %.2f, rms %.3f' % (peak, np.sqrt((heard ** 2).mean())))
    heard = np.tanh(1.9 * heard / peak) / np.tanh(1.9)                    # (the shots' first milliseconds down to what follows them)
    mix = heard * 0.90 + wind(n, rng) * 0.10
    if len(cut) == 21:
        mix = mix + score(at, length, n, rng) * 0.50
    t = np.arange(n) / SR
    mix = mix * np.interp(t, [0, 0.35, length - 1.4, length - 0.05], [0, 1, 1, 0])
    raw = os.path.join(work, 'mix.wav'); write(raw, mix / np.abs(mix).max() * 0.98)
    r = subprocess.run(['ffmpeg', '-hide_banner', '-i', raw, '-af', 'ebur128', '-f', 'null', '-'], capture_output=True, text=True).stderr
    lufs = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', r)[-1]); gain = -15.0 - lufs; print('loudness %.1f LUFS, %+.1f dB' % (lufs, gain))
    subprocess.check_call(['ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', '-framerate', str(FPS), '-i', os.path.join(seq, '%05d.jpg'), '-i', raw,
        '-vf', 'fade=t=in:st=0:d=0.35,fade=t=out:st=%.3f:d=1.3,format=yuv420p' % (length - 1.35), '-af', 'volume=%.2fdB,alimiter=limit=0.79:attack=2:release=60:level=0' % gain,
        '-c:v', 'libx264', '-preset', 'slow', '-crf', os.environ.get('CRF', '25'), '-maxrate', '16M', '-bufsize', '24M', '-profile:v', 'high', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', '-shortest', out])
    print(out, '%.1f s, %d frames, %.1f MB' % (length, k, os.path.getsize(out) / 1e6))


if __name__ == '__main__':
    main()
