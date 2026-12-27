#!/usr/bin/env python3
"""Generate Hafid's placeholder sound effects procedurally (original, CC0-able).

Usage: python3 tools/gen_sfx.py   -> writes game/audio/*.wav (22.05 kHz, mono, 16-bit)
Each jinn attack has its own sound so it can be read by ear, not only by eye colour.
"""
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "game", "audio")
rng = np.random.default_rng(7)


def t(sec):
    return np.linspace(0, sec, int(SR * sec), endpoint=False)


def env(n, attack=0.005, release=0.2, sec=None):
    x = np.ones(n)
    a = max(1, int(attack * SR))
    r = max(1, int(release * SR))
    x[:a] = np.linspace(0, 1, a)
    x[-r:] *= np.linspace(1, 0, r) ** 2
    return x


def lowpass(x, alpha):
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc)
        y[i] = acc
    return y


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


def sweep(f0, f1, sec):
    tt = t(sec)
    f = np.linspace(f0, f1, tt.size)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def save(name, x, gain=0.8):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = np.clip(x / peak * gain, -1, 1)
    data = (x * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def whoosh(sec, a0, a1):
    n = noise(sec)
    alphas = np.linspace(a0, a1, n.size)
    y = np.zeros_like(n)
    acc = 0.0
    for i, v in enumerate(n):
        acc += alphas[i] * (v - acc)
        y[i] = acc
    return y * np.sin(np.linspace(0, np.pi, n.size))


def main():
    save("swing", whoosh(0.16, 0.05, 0.35), 0.5)
    hit = sweep(180, 60, 0.18) * env(int(SR * 0.18), 0.001, 0.15) + lowpass(noise(0.18), 0.4) * env(int(SR * 0.18), 0.001, 0.17) * 0.6
    save("hit", hit, 0.9)
    tp = t(0.6)
    parry = sum(np.sin(2 * np.pi * f * tp) * np.exp(-tp * d) for f, d in [(1320, 7), (1980, 9), (2640, 12), (3520, 15)])
    save("parry", parry + lowpass(noise(0.6), 0.6) * np.exp(-tp * 60) * 0.8, 0.8)
    save("block", sweep(140, 90, 0.12) * env(int(SR * 0.12), 0.001, 0.1) + lowpass(noise(0.12), 0.2) * 0.5, 0.7)
    save("dodge", whoosh(0.22, 0.02, 0.12), 0.45)
    tq = t(0.5)
    save("perfect", np.sin(2 * np.pi * np.cumsum(np.linspace(600, 1500, tq.size)) / SR) * np.exp(-tq * 6), 0.6)
    save("hurt", sweep(300, 120, 0.22) * env(int(SR * 0.22), 0.002, 0.18) + lowpass(noise(0.22), 0.3) * 0.4, 0.8)
    for i, f in enumerate([520, 660, 880]):
        tt = t(0.12)
        save("tier%d" % (i + 1), np.sin(2 * np.pi * f * tt) * np.exp(-tt * 30), 0.5)
    tf = t(0.55)
    crackle = noise(0.55) * (rng.uniform(0, 1, tf.size) > 0.97) * 1.5
    save("fire", lowpass(noise(0.55), 0.25) * np.exp(-tf * 4) + crackle * np.exp(-tf * 5) + sweep(90, 50, 0.55) * np.exp(-tf * 6) * 0.6, 0.85)
    save("wind", whoosh(0.5, 0.01, 0.2), 0.6)
    save("jump", sweep(220, 380, 0.1) * env(int(SR * 0.1), 0.002, 0.08) * 0.6 + whoosh(0.1, 0.05, 0.1), 0.4)
    save("land", lowpass(noise(0.1), 0.1) * env(int(SR * 0.1), 0.001, 0.09), 0.5)
    save("glide", whoosh(0.7, 0.01, 0.06), 0.4)
    save("grab", lowpass(noise(0.07), 0.3) * env(int(SR * 0.07), 0.001, 0.06), 0.4)
    # Jinn telegraphs: three clearly different shapes.
    ts = t(0.6)
    save("tel_swipe", sweep(200, 420, 0.6) * np.minimum(1, ts * 3) * 0.7 + lowpass(noise(0.6), 0.05) * 0.4, 0.6)
    tl = t(0.9)
    save("tel_lunge", (np.sign(np.sin(2 * np.pi * 70 * tl)) * 0.3 + np.sin(2 * np.pi * 140 * tl)) * np.minimum(1, tl * 1.5) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * tl)), 0.6)
    tb = t(1.2)
    save("tel_burst", sweep(60, 160, 1.2) * np.minimum(1, tb * 1.2) + lowpass(noise(1.2), 0.02) * tb, 0.65)
    tbn = t(1.2)
    save("banish", sweep(400, 1200, 1.2) * np.exp(-tbn * 2.5) * 0.5 + whoosh(1.2, 0.01, 0.1), 0.6)
    # (after the others, on its own generator, so the earlier takes stay
    # byte-identical)
    srng = np.random.default_rng(11)

    def snoise(sec):
        return srng.uniform(-1, 1, int(SR * sec))

    # Footsteps on sand: a soft heel thump (~70-90 Hz, the body's weight
    # arriving) under a short granular crunch (grains shearing: band-limited
    # noise broken into ~2 ms grains), three takes so a walk never repeats.
    for k in range(3):
        sec = 0.16
        ts = t(sec)
        f0 = 70 + 12 * k
        thump = np.sin(2 * np.pi * f0 * ts) * np.exp(-ts * 38)
        grains = lowpass(snoise(sec), 0.35 + 0.08 * k) - lowpass(snoise(sec), 0.05)
        gate = (srng.uniform(0, 1, ts.size // 44 + 1) > 0.45).repeat(44)[:ts.size]
        crunch = grains * gate * np.exp(-ts * (22 + 4 * k)) * np.minimum(1, ts * 400)
        save("step%d" % (k + 1), thump * 0.9 + crunch * 0.7, 0.45)

    # Water. What one hears of it are bubbles: each rings at about
    # 3.26 m/s divided by its radius (Minnaert), a little higher as it rises,
    # and dies away in a few hundredths of a second; under many of them
    # the water that is pushed aside rushes softly.
    wrng = np.random.default_rng(23)

    def bubbles(x, count, first, last, small, big, loud):
        for _ in range(count):
            at = int(wrng.uniform(first, last) * SR)
            r = np.exp(wrng.uniform(np.log(small), np.log(big)))
            f = 3.26 / r
            fade = 0.13 / f + 0.0072 * f ** -0.5 * 1.8
            tt2 = t(min(fade * 7, (x.size - at) / SR - 0.001))
            tone = np.sin(2 * np.pi * f * (tt2 + 0.9 * tt2 * tt2 / max(fade * 14, 1e-3))) * np.exp(-tt2 / fade)
            x[at:at + tt2.size] += tone * np.minimum(1, tt2 * 2500) * loud * (r / big) ** 0.7 * wrng.uniform(0.35, 1.0)
        return x

    def rush(sec, slow, up, down):
        z = wrng.uniform(-1, 1, int(SR * sec))
        z = lowpass(lowpass(z, slow), slow) - lowpass(z, 0.03)
        tz = t(sec)
        return z / np.max(np.abs(z)) * np.minimum(1, tz / up) * np.exp(-np.maximum(tz - up, 0) / down)

    # wading: the leg pushes in, the water closes behind it
    for k in range(3):
        x = rush(0.75, 0.16 + 0.03 * k, 0.05, 0.13) * 0.55 + np.roll(rush(0.75, 0.10, 0.09, 0.10), int(0.17 * SR)) * 0.30
        save("wade%d" % (k + 1), bubbles(x, 26, 0.02, 0.50, 0.0011, 0.0060, 0.34), 0.45)
    # a handful out of the bucket, and what runs back through his fingers
    x = rush(1.5, 0.22, 0.03, 0.06) * 0.35
    bubbles(x, 16, 0.02, 0.26, 0.0012, 0.0050, 0.40)
    bubbles(x, 11, 0.42, 1.30, 0.0010, 0.0022, 0.55)
    save("dip", x, 0.45)

    # Sliding over sand on both feet: the hiss of grains that shear under
    # them, deeper and thinner as he slows, on a soft push of the landing.
    krng = np.random.default_rng(31)
    sec = 1.05
    ts = t(sec)
    slows = np.clip(1 - ts / sec, 0, 1)
    z = krng.uniform(-1, 1, ts.size)
    acc1 = acc2 = 0.0
    y = np.zeros(ts.size)
    for i, v in enumerate(z):                      # (its colour falls with his speed)
        a1 = 0.10 + 0.42 * slows[i]
        acc1 += a1 * (v - acc1)
        acc2 += 0.035 * (acc1 - acc2)
        y[i] = acc1 - acc2
    size = 30
    gate = krng.uniform(0.45, 1.0, ts.size // size + 1).repeat(size)[:ts.size]
    hiss = y * gate * np.minimum(1, ts / 0.012) * slows ** 1.5
    push = np.sin(2 * np.pi * (74 * ts - 30 * ts ** 2)) * np.exp(-ts * 16)
    save("skid", hiss + push * 0.5, 0.5)

    # A blade going into a jinn: a light cut, the last of a row, a heavy or
    # finishing one. ("hit" is a short click; the blows had no weight.) First
    # the blow itself, low, falling fast and driven a little so that a small
    # loudspeaker has its overtones; on it a knock, what is hard in it, and
    # the dull tearing of the smoke. The blade is held in there for a moment
    # (Player._sinks_in); when it comes out it tears once more, brighter, and
    # after a heavy one the ground goes on for a while.
    crng = np.random.default_rng(47)

    def cnoise(n):
        return crng.uniform(-1, 1, n)

    for k, (sec, f0, f1, dies, drive, comes_out, ground) in enumerate([
            (0.60, 230, 84, 0.062, 1.9, 0.15, 0.06),
            (0.95, 205, 70, 0.092, 2.6, 0.30, 0.16),
            (1.30, 190, 60, 0.120, 3.2, 0.38, 0.26)]):
        tc = t(sec)
        n = tc.size
        fall = f1 + (f0 - f1) * np.exp(-tc / 0.032)
        turns = 2 * np.pi * np.cumsum(fall) / SR
        thud = np.tanh((np.sin(turns) + 0.45 * np.sin(2 * turns + 0.6)) * np.exp(-tc / dies) * drive + 0.25 * np.exp(-tc / dies)) * np.minimum(1, tc * 900)
        knock = (np.sin(2 * np.pi * (330 - 45 * k) * tc) + 0.6 * np.sin(2 * np.pi * (535 - 60 * k) * tc)) * np.exp(-tc / (0.020 + 0.004 * k))
        grains = crng.uniform(0.25, 1.0, n // 26 + 1).repeat(26)[:n]
        dull = (lowpass(cnoise(n), 0.30) - lowpass(cnoise(n), 0.05)) * grains * np.exp(-tc / (0.040 + 0.012 * k))
        tears = tc - comes_out
        opens = np.where(tears < 0, np.exp(np.minimum(tears, 0) / 0.030), np.exp(-np.maximum(tears, 0) / (0.055 + 0.022 * k)))
        z = cnoise(n)
        bright = (lowpass(z, 0.62) - lowpass(z, 0.16)) * grains * opens
        deep = lowpass(lowpass(cnoise(n), 0.022), 0.03)
        deep = deep / np.max(np.abs(deep)) * np.minimum(1, tc / 0.03) * np.exp(-tc / (0.10 + ground * 0.5))
        x = thud * 0.8 + knock * 0.75 + dull * 3.4 + bright * (0.85 + 0.15 * k) + deep * ground
        x = np.tanh(x / np.max(np.abs(x)) * (2.4 + 0.5 * k))          # (dense, as a blow is: its peak alone would leave the rest faint)
        save("cut%d" % (k + 1), x * np.minimum(1, (sec - tc) / 0.05), 0.95)

    # A body that is thrown on its back in the sand: the shoulders first, the
    # legs a moment after them, each a dull blow; the sand is pressed out from
    # under it, and rains down again.
    frng = np.random.default_rng(53)
    sec = 1.1
    tf = t(sec)
    n = tf.size
    x = np.zeros(n)
    for at, much, f0, f1, dies in [(0.0, 1.0, 175, 62, 0.105), (0.085, 0.55, 150, 58, 0.080)]:
        u = np.maximum(tf - at, 0)
        turns = 2 * np.pi * np.cumsum(np.where(tf >= at, f1 + (f0 - f1) * np.exp(-u / 0.036), 0.0)) / SR
        x += 0.9 * much * np.tanh((np.sin(turns) + 0.5 * np.sin(2 * turns + 0.5)) * np.exp(-u / dies) * 2.4) * np.minimum(1, u * 700)
    z = frng.uniform(-1, 1, n)
    x += 3.0 * (lowpass(z, 0.34) - lowpass(z, 0.06)) * np.minimum(1, tf / 0.008) * np.exp(-tf / 0.085)
    z = frng.uniform(-1, 1, n)
    drops = frng.uniform(0, 1, n // 18 + 1).repeat(18)[:n] ** 3
    x += 1.1 * (lowpass(z, 0.80) - lowpass(z, 0.30)) * drops * np.exp(-((tf - 0.30) / 0.16) ** 2)
    x = np.tanh(x / np.max(np.abs(x)) * 2.4)
    save("fall", x * np.minimum(1, (sec - tf) / 0.08), 0.95)

    # He is struck himself: a light blow, a hard one. ("hurt" is a short
    # falling whistle.) A dull blow on a body in thick cloth, the slap of the
    # cloth on it, and the breath that is driven out of him.
    srng = np.random.default_rng(59)
    for k, (sec, f0, f1, dies, breath) in enumerate([(0.55, 190, 78, 0.070, 0.10), (0.85, 170, 62, 0.110, 0.15)]):
        tk = t(sec)
        n = tk.size
        turns = 2 * np.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-tk / 0.030)) / SR
        thud = np.tanh((np.sin(turns) + 0.45 * np.sin(2 * turns + 0.4)) * np.exp(-tk / dies) * (2.0 + 0.8 * k)) * np.minimum(1, tk * 700)
        z = srng.uniform(-1, 1, n)
        slap = (lowpass(z, 0.42) - lowpass(z, 0.10)) * np.exp(-tk / 0.018) * np.minimum(1, tk * 1500)
        flaps = np.clip(tk - 0.05, 0, None)
        z = srng.uniform(-1, 1, n)
        beats = 0.5 + 0.5 * np.sin(2 * np.pi * (15 * flaps - 9 * flaps ** 2))
        cloth = (lowpass(z, 0.30) - lowpass(z, 0.08)) * beats ** 2 * (flaps > 0) * np.exp(-flaps / 0.13)
        z = srng.uniform(-1, 1, n)
        out = np.clip(tk - 0.025, 0, None)
        breathes = (lowpass(z, 0.24) - lowpass(z, 0.12)) * np.minimum(1, out / 0.02) * np.exp(-(out / breath) ** 2)
        x = thud * 0.9 + slap * 2.4 + cloth * (0.7 + 0.3 * k) + breathes * 1.5
        x = np.tanh(x / np.max(np.abs(x)) * (2.2 + 0.4 * k))
        save("struck%d" % (k + 1), x * np.minimum(1, (sec - tk) / 0.05), 0.95)
    print("wrote", len(os.listdir(OUT)), "files to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
