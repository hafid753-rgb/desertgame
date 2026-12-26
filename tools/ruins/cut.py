"""Joins the shots of reel.gd (filmed one by one by film.gd) into one film.

  python3 tools/ruins/cut.py <folder> <out.mp4> [shot,shot,…]

In the folder: <shot>_<frame>.jpg (film.tscn -- shot=<shot> out=<folder>/<shot>) and, for the sound, <shot>.wav with
<shot>.snd.log (the same shot once more with sound=1 and --write-movie <folder>/<shot>.png --resolution 64x64). A shot's
"say" is written small in the corner of the picture. Under the game's own sound lie a low chord and single drum beats
where a shot has "beat", made by tools/breakdown/cut.py. Needs numpy, scipy, Pillow, ffmpeg."""
import os, re, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '../breakdown'))
from cut import SR, FPS, band, drum, read, write
FONT = '/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf'


def shots():
    s = open(os.path.join(HERE, 'reel.gd')).read()
    out = {}
    for name, body in re.findall(r'^\t"(\w+)": \{(.*?)^\t\},', s, re.S | re.M):
        o = dict(re.findall(r'"(\w+)": "((?:[^"\\]|\\.)*)"', body))
        o['pieces'] = []                                  # (from, pictures, what it says)
        for i, q in enumerate(o['rec'].split('+')):
            a, b = (float(v) for v in q.split(':'))
            say = o.get('say', '').split('|')
            o['pieces'].append((a, int(round((b - a) * FPS)), say[i] if i < len(say) else ''))
        o['n'] = sum(q[1] for q in o['pieces'])
        out[name] = o
    return out


def label(im, text, k, n):
    """Small, upper left (the game writes elsewhere), fading in and out."""
    a = min(1.0, max(0.0, (k - 6) / 10.0), max(0.0, (n - k - 4) / 8.0))
    if a <= 0:
        return im
    w, h = im.size
    f = ImageFont.truetype(FONT, round(h * 0.040))
    lay = Image.new('RGBA', im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    at = (round(w * 0.045), round(h * 0.115))
    d.text((at[0] + 1, at[1] + 2), text, font=f, fill=(0, 0, 0, round(165 * a)), anchor='ls')
    d.text(at, text, font=f, fill=(255, 247, 232, round(245 * a)), anchor='ls')
    return Image.alpha_composite(im.convert('RGBA'), lay).convert('RGB')


def main():
    d, out = sys.argv[1:3]
    all_ = shots()
    names = sys.argv[3].split(',') if len(sys.argv) > 3 else [q for q in all_ if 'alone' not in all_[q]]
    at, total = [], 0
    for q in names:
        at.append(total / FPS); total += all_[q]['n']
    length = total / FPS; n = int(length * SR)
    heard = np.zeros((2, n), np.float32); soft = int(0.05 * SR)
    for q, t0 in zip(names, at):
        wav = os.path.join(d, q + '.wav')
        if not os.path.exists(wav):
            print('no sound for', q); continue
        a = read(wav)
        zero = (int(re.search(r'FILM starts at frame (\d+)', open(os.path.join(d, q + '.snd.log'), errors='replace').read()).group(1)) - 1) / FPS
        late = [float(v) for v in all_[q].get('hear', '').split('+') if v]                     # a piece's sound from so much later
        for i, (a0, m_, _) in enumerate(all_[q]['pieces']):
            b0 = int(round((zero + a0 + (late[i] if i < len(late) else 0.0)) * SR)) - soft
            m = int(round(m_ / FPS * SR)) + 2 * soft
            x = a[:, max(b0, 0):b0 + m].copy() * float(all_[q].get('loud', '1'))
            r = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, 2 * soft)); x[:, :2 * soft] *= r; x[:, -2 * soft:] *= r[::-1][:x.shape[1]]
            j = int(round(t0 * SR)) - soft; s0 = max(0, -j); e = min(x.shape[1], n - j)
            heard[:, j + s0:j + e] += x[:, s0:e]
            t0 += m_ / FPS
    rng = np.random.default_rng(5)
    peak = np.abs(heard).max(); print('the game: peak %.2f, rms %.3f' % (peak, np.sqrt((heard ** 2).mean())))
    heard = np.tanh(1.6 * heard / max(peak, 1e-3)) / np.tanh(1.6)
    t = np.arange(n) / SR
    low = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f, a in ((43.65, 1.0), (43.9, 0.8), (65.4, 0.5), (65.7, 0.4), (87.3, 0.2), (130.8, 0.10), (155.6, 0.05)))
    low = band(np.tanh(low * 0.8), 0, 340); low /= np.abs(low).max()
    low = low * np.interp(t, [0, 2.0, length * 0.45, length * 0.62, length - 3.0, length], [0, 1, 0.55, 0.75, 1, 0])
    beats = np.zeros((2, n))
    for q, t0 in zip(names, at):
        v = float(all_[q].get('beat', '0'))
        if v:
            y = drum(rng, 46, v, 1.5, 0.12); i = int((t0 + 0.02) * SR); m = min(len(y), n - i); beats[:, i:i + m] += y[:m]
    mix = heard * 0.88 + low * 0.12 + beats / max(np.abs(beats).max(), 1.0) * 0.42
    mix *= np.interp(t, [0, 0.5, length - 1.6, length - 0.05], [0, 1, 1, 0])
    raw = os.path.join(d, 'mix.wav'); write(raw, mix / np.abs(mix).max() * 0.98)
    r = subprocess.run(['ffmpeg', '-hide_banner', '-i', raw, '-af', 'ebur128', '-f', 'null', '-'], capture_output=True, text=True).stderr
    lufs = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', r)[-1]); gain = -16.0 - lufs; print('loudness %.1f LUFS, %+.1f dB' % (lufs, gain))
    w, h = Image.open('%s/%s_0000.jpg' % (d, names[0])).size
    p = subprocess.Popen(['ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', '%dx%d' % (w, h), '-r', str(FPS), '-i', '-', '-i', raw,
        '-vf', 'fade=t=in:st=0:d=0.5,fade=t=out:st=%.3f:d=1.4,format=yuv420p' % (length - 1.45), '-af', 'volume=%.2fdB,alimiter=limit=0.79:attack=2:release=60:level=0' % gain,
        '-c:v', 'libx264', '-preset', 'slow', '-crf', os.environ.get('CRF', '23'), '-maxrate', '14M', '-bufsize', '22M', '-profile:v', 'high', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', '-shortest', out], stdin=subprocess.PIPE)
    for q in names:
        k = 0
        for _, m, say in all_[q]['pieces']:
            for i in range(m):
                im = Image.open('%s/%s_%04d.jpg' % (d, q, k)).convert('RGB'); k += 1
                p.stdin.write((label(im, say, i, m) if say else im).tobytes())
    p.stdin.close(); p.wait()
    print(out, '%.1f s, %d frames, %.1f MB' % (length, total, os.path.getsize(out) / 1e6))


if __name__ == '__main__':
    main()
