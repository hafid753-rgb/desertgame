"""The plan and the heights of the Sheraton as drawings with numbers on them, for
docs/sheraton: laid over the pictures standalone_pictures.py takes without any
perspective, so every line lies where the building has it. The measures come
from sheraton_plan.py and from the files themselves, none is typed in here.
And its paints side by side, from the generators.

Usage: python3 standalone_drawings.py <folder with flat_above.jpg, flat_front.png, flat_street.png> <folder to write>"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
from sheraton_plan import B, BRONZE, DARK, DARKLATT, L, LATT, LEAFWOOD, OCHRE, PALELATT, ROOF, SITE, SLAT, SLIM, TILE, WHITE, WOOD  # noqa: E402
from standalone import HOTEL, surfaces  # noqa: E402
from standalone_pictures import FLAT  # noqa: E402

PAPER, INK, SOFT, MARK = (247, 243, 234), (38, 33, 28), (120, 108, 94), (158, 58, 34)
INTER = '/usr/share/fonts/opentype/inter/Inter-%s.otf'
NORTH = np.array([0.1961, 0.0, -0.9805])                       # a metre to the north in the game's world (cut.py)
# what the numbers on the plan stand for is told in docs/sheraton/README.md; (U, V)
PLACES = {1: (28.3, -9.6), 2: (18.5, 10.5), 3: (50.0, 3.9), 4: (-2.1, 4.6), 5: (-22.6, 11.5), 6: (-9.3, -5.2), 7: (42.5, 41.5), 8: (51.0, 54.2), 9: (29.6, 29.6), 10: (21.4, 48.0), 11: (31.5, 86.5), 12: (-31.8, 77.5), 13: (0.5, 66.5),
          14: (112.3, -8.3), 15: (112.9, 16.5), 16: (100.0, 34.0), 17: (62.5, 80.0), 18: (28.3, -28.5), 19: (113.0, -27.5), 20: (71.0, -13.5), 21: (-12.0, -82.0), 22: (-34.0, -96.0), 23: (28.4, -90.0), 24: (-30.0, -20.5), 25: (-62.5, -106.0)}


def font(size, kind='SemiBold'):
    return ImageFont.truetype(INTER % kind, size)


def text(d, at, s, size, col=INK, anchor='mm', kind='SemiBold', back=None):
    f = font(size, kind)
    if back:
        x0, y0, x1, y1 = d.textbbox(at, s, f, anchor=anchor)
        k = size * 0.28
        d.rounded_rectangle((x0 - k, y0 - k, x1 + k, y1 + k), k, fill=back)
    d.text(at, s, col, f, anchor=anchor)


def dashed(d, a, b, col, w=2, on=14, off=10):
    a, b = np.array(a, float), np.array(b, float)
    n = np.linalg.norm(b - a)
    for s in np.arange(0, n, on + off):
        p, q = a + (b - a) * s / n, a + (b - a) * min(s + on, n) / n
        d.line((*p, *q), fill=col, width=w)


def span(d, a, b, s, size=30, above=True, col=INK):
    """A measure between two points, with ticks at its ends."""
    a, b = np.array(a, float), np.array(b, float)
    w = (b - a) / np.linalg.norm(b - a)
    n = np.array([-w[1], w[0]])
    d.line((*a, *b), fill=col, width=3)
    for p in (a, b):
        d.line((*(p - n * 11), *(p + n * 11)), fill=col, width=3)
    text(d, tuple((a + b) / 2 + (0, -size * 0.78 if above else size * 0.78)), s, size)


def number(d, at, n, r=25):
    x, y = at
    d.ellipse((x - r - 4, y - r - 4, x + r + 4, y + r + 4), fill=(255, 255, 255))
    d.ellipse((x - r, y - r, x + r, y + r), fill=MARK)
    d.text((x, y), str(n), (255, 255, 255), font(round(r * 1.22), 'Bold'), anchor='mm')


def plan(src, out):
    im = Image.open(os.path.join(src, 'flat_above.jpg')).convert('RGB')
    im = Image.blend(im, Image.new('RGB', im.size, (255, 255, 255)), 0.16)
    d = ImageDraw.Draw(im)
    _, to, wide, _, _ = FLAT['flat_above']
    k = im.width / wide
    at = lambda u, v: (im.width / 2 + (u - to[0]) * k, im.height / 2 + (-v - to[2]) * k)
    for n, (u, v) in PLACES.items():
        number(d, at(u, v), n)
    # fifty metres, and where the north is
    x, y = im.width - 60 - 50 * k, im.height - 52
    d.rounded_rectangle((x - 26, y - 62, x + 50 * k + 26, y + 30), 12, fill=PAPER)
    span(d, (x, y), (x + 50 * k, y), '50 m', 32)
    n = SITE.back(np.array([[0, 0, 0], NORTH * 100]))
    n = np.asarray(n[1]) - np.asarray(n[0])
    n = np.array([n[0], -n[1]]) / np.linalg.norm(n)
    c = np.array([im.width - 92, 1000.0])
    d.ellipse((*(c - 58), *(c + 58)), fill=PAPER)
    side = np.array([-n[1], n[0]])
    tip, foot = c + n * 40 , c - n * 34
    d.polygon([tuple(tip), tuple(foot + side * 15), tuple(foot + n * 9), tuple(foot - side * 15)], fill=INK)
    text(d, tuple(c + n * 76), 'N', 34, back=PAPER)
    im.save(os.path.join(out, 'plan.jpg'), quality=88)


def heights(src, name, out, to_, left, right, up, down, levels, spans, tags, size=1600):
    """An elevation on paper: levels (height, words), spans (from, to, height, words) and tags (along, height, words), metres."""
    im = Image.open(os.path.join(src, name + '.png')).convert('RGBA')
    along, to, wide, _, _ = FLAT[name]
    k0 = im.width / wide
    mid = to[0] if along[2] else -to[2]
    k = size / (right - left)                                # pixels a metre on the paper
    im = im.resize((round(im.width * k / k0), round(im.height * k / k0)), Image.LANCZOS)
    page = Image.new('RGB', (size, round((up - down) * k)), PAPER)
    x, y = lambda s: (s - left) * k, lambda h: (up - h) * k
    d = ImageDraw.Draw(page)
    page.paste(im, (round(x(mid) - im.width / 2), round(y(to[1]) - im.height / 2)), im)
    for s, a, b, words, strong in levels:                       # (a > b: they stand on the left)
        dashed(d, (x(min(a, b)), y(s)), (x(max(a, b)), y(s)), INK if strong else SOFT, 3 if strong else 2)
        c, e = INK if strong else SOFT, x(b) + (122 if b > a else -10)
        text(d, (e, y(s)), '%.2f m' % s, 27, anchor='rm', col=c)
        text(d, (e + 16 if b > a else e - 124, y(s)), words, 27, anchor='lm' if b > a else 'rm', col=c)
    for a, b, h, words in spans:
        span(d, (x(a), y(h)), (x(b), y(h)), words, 29)
    for s, h, words in tags:
        text(d, (x(s), y(h)), words, 25, back=(255, 255, 255))
    page.save(os.path.join(out, to_), quality=90)


PAINTS = [('Walls', OCHRE), ('Crests, borders, slabs', WHITE), ('Clay roofs', TILE), ('Window hoods, beams', WOOD), ('Slats of the pergolas', SLAT), ('Lattice, front', LATT),
          ('Lattice, garden', PALELATT), ('Shutters, gate leaves', DARKLATT), ('Hotel doors', LEAFWOOD), ('Conference doors', BRONZE), ('Letters, rails', DARK)]


def colours(out):
    w, h, across = 400, 210, 4
    page = Image.new('RGB', (w * across, h * -(-len(PAINTS) // across)), PAPER)
    d = ImageDraw.Draw(page)
    for i, (name, c) in enumerate(PAINTS):
        x, y, c = i % across * w, i // across * h, tuple(round(v * 255) for v in c[:3])
        d.rounded_rectangle((x + 14, y + 14, x + w - 14, y + h - 74), 10, fill=c)
        text(d, (x + 18, y + h - 52), name, 25, anchor='lm')
        text(d, (x + 18, y + h - 22), '#%02X%02X%02X' % c, 23, SOFT, 'lm')
    page.save(os.path.join(out, 'colours.png'))


def main():
    src, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    box = {}
    for k in 'abfgc':
        P = np.concatenate([a['P'] for a in surfaces(os.path.join(HOTEL, 'near_%s.ruin' % k))[1].values()])
        box[k] = P.min(0), P.max(0)
    crest = float(max(box['a'][1][1], box['b'][1][1]))          # the highest corner of all
    plan(src, out)
    colours(out)
    storeys = ['Ground floor', '1st floor', '2nd floor', '3rd floor', '4th floor', '5th floor', '6th floor']
    line = lambda a, b: [(h, a, b, w, i == 0) for i, (h, w) in enumerate(zip(L, storeys))] + [(ROOF, a, b, 'Roof', False), (crest, a, b, 'Highest point', True)]
    hall = box['c']
    heights(src, 'flat_front', out, 'front_heights.jpg', -59, 133, 47, -13.5, line(58.5, -21.5),
            [(SLIM[0], 56.45, -10.6, '%.1f m' % (56.45 - SLIM[0])), (69.2, float(hall[1][0]), -10.6, '%.1f m' % (hall[1][0] - 69.2))],
            [(28.3, -4.4, 'Main entrance'), (112.3, -4.4, 'Conference entrance'), (-9.3, -4.4, 'Café entrance'), (50.0, -4.4, 'Great tower')])
    heights(src, 'flat_street', out, 'street_heights.jpg', -21.5, 98, 47, -8.5, line(-19, 70.2),
            [(-1.75, float(B(46.2, 0)[1]), -5.2, '%.1f m' % (B(46.2, 0)[1] + 1.75))], [(4.0, 24.5, 'Great tower'), (54.5, 20.3, 'Stair tower'), (-9.6, 13.4, 'Portico')])


if __name__ == '__main__':
    main()
