"""What the people's things are made of and what the desert did to them, with the scavenger's own recipes (paint.py) for
wear, dust, leather, canvas and metal. bake.py calls paint(c) for the texels of one part; WHO says whose they are."""
import os
import numpy as np
import paint as P0
from paint import S, full, bell, away, cloth, fray, seam, leather, strapleather, webbing, canvas, metal, prepare, ss, nrm, FIT, F, cells, GRIME, SAND, MUD, NS
import noise3 as nz
from cast import PEOPLE
ME = PEOPLE[os.environ['WHO']]; CL = ME['cloth']; SD = ME['seed'] * 10; GEAR = CL.get('gear', {}); R_ = np.random.default_rng(ME['seed'])
# how much of the fine weave the game lays over each stuff
mix = lambda a, b, t: a + (np.asarray(b, np.float32) - a) * (np.clip(t, 0, 1)[:, None] if np.ndim(t) else float(np.clip(t, 0, 1)))
WEAVE = dict(Daraa=.55, Shirt=.9, Pants=.9, Wrap=.75, Canvas=1.0, Webbing=.6, Leather=0, Brass=0, Wood=0, Tyre=0)


def lizard(P, col, a, b, seed):
    """Desert field dress: brush strokes lying across the body, brown and green over sand."""
    q = P + .010 * np.stack([F(P, 60, 3, seed + 1), 0 * P[:, 0], F(P, 45, 3, seed + 2)], 1); n1, n2 = F(q, (170, 170, 34), 4, seed + 3, gain=.42), F(q + .7, (150, 150, 27), 4, seed + 4, gain=.42); e = .018 * F(P, (26, 26, 3), 2, seed + 5)
    col = mix(col, S(a), ss(n1 + e, .13, .165) * .96); return mix(col, S(b), ss(n2 + e, .20, .235) * .96)


def worn(c, k, **kw):
    """Cloth of one of the three kinds, before its seams."""
    d = CL[k]; a = dict(bleach=.30, mud=.40, dust=.28, blot=.10); a.update(kw)
    if d['kind'] == 'camo':
        col, r, me, h = cloth(c, d['base'], d['light'], d['dark'], **a); lum = (col / np.maximum(full(c, d['base']), 1e-4)).mean(1, keepdims=True); pat = lizard(c.P, full(c, d['base']), d['a'], d['b'], SD); pat = mix(pat, S(d['light']), .06 + .10 * F(c.P, 200, 3, SD + 9)); keep = np.clip(1.22 - a['dust'], .4, 1); return mix(col, pat * np.clip(lum, .35, 1.7), keep), r, me, h
    return cloth(c, d['base'], d['light'], d['dark'], **a)


def neckline(P): return np.where(P[:, 2] > 1.318, np.abs(P[:, 0]) - np.interp(P[:, 2], [1.318, 1.333, 1.378, 1.44, 1.52, 1.60], [.0, .014, .030, .058, .090, .104]), np.hypot(P[:, 0], P[:, 2] - 1.318))


def daraa(c):
    """Damask cotton, stiff and a little shiny where it is clean: embroidery round the neck and on the big pocket over the heart."""
    d = CL['daraa']; P = c.P; x, y, z = P.T; hem = float(c.aux.all.data[:, 2].min()); oil = d.get('oil', 0); col, r, me, h = worn(c, 'daraa', low=(hem + .34, hem + .04), mud=.50, dust=.26, bleach=.34, blot=.09, rough=.80); T, L, D = S(d['stitch']), S(d['light']), S(d['dark']); wv = F(P, 70, 3, SD + 11); fine = F(P, 9, 3, SD + 12)
    # the woven pattern of bazin: lozenges that show only as a change of shine
    u = np.arctan2(x, -(y - .012)) * 175; v = z * 1000; q = np.abs((u / 46 + v / 62) % 1 - .5) + np.abs((u / 46 - v / 62) % 1 - .5); dm = ss(np.abs(q - .5), .10, .04) * .7 + ss(q, .16, .10); clean = np.clip(1 - 1.3 * ss(hem + .40 - z, 0, .3), 0, 1); r = r - .13 * dm * clean; col = col * (1 + .045 * dm * clean)[:, None]
    f = (y < .045) & (z > 1.20); e = neckline(P) * 1000                                  # mm from the opening's edge
    if f.any():
        a = np.degrees(np.arctan2(x, z - 1.318)); s = np.where(z > 1.318, z * 1000 * 1.05, a * .4); zig = np.abs((s / 9) % 1 - .5) * 2; loop = np.hypot((s / 13 % 1 - .5) * 13, (e - 25)); thr = .75 + .25 * np.sin(s * 2 * np.pi / 1.25 + e * 1.1); band = f & (e < 44) & (e > -6)
        w = ss(e, 1.2, 2.0) * ss(5.6 - e, 0, .8) + ss(1.15 - np.abs(e - 9.5 - 3.2 * zig), 0, .7) + ss(1.0 - np.abs(e - 16.8), 0, .5) + ss(1.1 - np.abs(loop - 4.2), 0, .7) + ss(1.3 - loop, 0, .6) + ss(.9 - np.abs(e - 33.5 - 1.4 * np.sin(s * 2 * np.pi / 13)), 0, .5); w = np.clip(w, 0, 1) * band * ss(F(P, 14, 4, SD + 13), -.55, -.30); col = mix(col, T * (.55 + .55 * thr)[:, None], w * .92); h = h + .34 * w * thr; r = r - .16 * w * clean
    # the pocket: a big one over the heart, hanging a little, its mouth worked like the neck
    px, pz = .098, 1.245; q = P - np.array([px, 0, pz]); a, b = q[:, 0] * 1000 * 1.12 + 3 * wv, q[:, 2] * 1000; m = (y < .02) & (np.abs(a) < 92) & (np.abs(b) < 104); ed = np.minimum(74 - np.abs(a), 86 - np.abs(b)); seam(col, h, ed, np.where(74 - np.abs(a) < 86 - np.abs(b), b, a), m & (ed > -14) & (ed < 30), T, L, D, 60, .8, SD + 14, rows=(2.2, 5.4)); up = 86 - b; g = m & (ed > 0) & (up < 26); zg = np.abs((a / 10) % 1 - .5) * 2; w = np.clip(ss(1.1 - np.abs(up - 11 - 3.4 * zg), 0, .7) + ss(1.0 - np.abs(up - 19), 0, .5) + ss(1.3 - np.hypot((a / 10 % 1 - .5) * 10, up - 11.5), 0, .6), 0, 1) * g; col = mix(col, T, w * .85); h = h + .30 * w; col = mix(col, D, .22 * m * (ed > 0) * ss(b, 60, 86))
    for s_, sx in (('l', 1), ('r', -1)): seam(col, h, (y - .018) * 1000 * sx, z * 1000, (x * sx > .10) & (z < 1.30), T * .9, L, D, 8, .9, SD + 15)
    g = away(c.aux.all, P, .03); seam(col, h, g - 1.5, z * 900 + u, (g < 22) & (z < 1.10), T, L, D, 11, .8, SD + 16, rows=(9.0,)); tear = (z < hem + .13); col, h = fray(c, col, h, np.where(tear, g, 99.), d['light'], 3.0, SD + 17)
    # sweat and dirt: under the belt, under the arms, down the front; and what a man wipes on himself
    A = FIT; sw = np.maximum.reduce([bell(np.linalg.norm(P - A['upperarm_' + s_] + np.array([0, 0, .10]), axis=1), .085) for s_ in 'lr'] + [.8 * bell((z - 1.045), .030)]); col = mix(col, D, .42 * sw * (.7 + .6 * wv)); r = r + .06 * sw
    if oil: k = ss(F(P, 95, 5, SD + 18) + .35 * F(P, 14, 4, SD + 19) + .55 * bell(z - .92, .16) * (y < .05) + .25 * bell(z - 1.20, .10) * (y < 0), .42, .60) * oil; col = mix(col, S('14120E'), .80 * k); r = r - .22 * k; hand = ss(F(P, (34, 34, 80), 4, SD + 20), .30, .52) * bell(z - .84, .13) * (np.abs(x) > .07) * oil; col = mix(col, S('1C1813'), .55 * hand)
    return col, np.clip(r, .35, 1), me, h


def shirt(c):
    """A shirt under a daraa, or an army jacket: placket, two chest pockets with flaps, epaulettes' seams, cuffs."""
    P = c.P; x, y, z = P.T; d = CL['shirt']; col, r, me, h = worn(c, 'shirt', low=(.98, .84), mud=.22, dust=.22, bleach=.18, blot=.12); L, D = S(d['light']), S(d['dark']); T = mix(S(d['base'])[None], L, .45)[0]; A = FIT; arm = np.abs(x) > .205; coat = 'daraa' not in ME['wear']
    for s_, sx in (('l', 1), ('r', -1)):
        a, e = A['upperarm_' + s_], A['lowerarm_' + s_]; u = nrm(e - a); w = P - (a + u * .004); ax = nrm(np.cross(u, [0, 0, 1.])); ay = np.cross(u, ax); seam(col, h, (w @ u) * 1000, np.arctan2(w @ ay, w @ ax) * 95, (np.linalg.norm(P - a, axis=1) < .17) & (x * sx > .07), T, L, D, 8, 1.2, SD + 21)
    if coat:
        f = (y < .03) & (np.abs(x) < .06) & (z < 1.47); seam(col, h, x * 1000 - 17, z * 1000, f, T, L, D, 60, .9, SD + 22, rows=(0, -30)); seam(col, h, 19 - x * 1000, z * 1000, f, T, L, D, 60, .6, SD + 23, rows=())
        for zb in (1.425, 1.345, 1.265, 1.185, 1.105, .985, .915): dd = np.hypot(x - .001, z - zb) * 1000; k = f & (dd < 11); q = 1 - ss(dd, 6.6, 7.3); hole = ss(np.minimum(np.hypot(x * 1000 - 2.6, (z - zb) * 1000), np.hypot(x * 1000 + .6, (z - zb) * 1000)), 1.0, .6); col[k] = col[k] + (mix(np.repeat((D * 1.2)[None], k.sum(), 0), GRIME, hole[k]) - col[k]) * q[k][:, None]; r[k] = r[k] + (.42 - r[k]) * q[k]; h[k] += q[k] * (1.0 + .3 * bell(dd[k] - 5.8, .7) - .6 * hole[k]) - .3 * bell(dd[k] - 7.8, 1.0)
        for sx in (1, -1):                                                    # chest pockets
            a, b = (x * sx - .098) * 1000 * 1.10, (z - 1.322) * 1000; m = (y < .06) & (np.abs(a) < 80) & (np.abs(b) < 92); ed = np.minimum(62 - np.abs(a), 72 - np.abs(b)); seam(col, h, ed, np.where(62 - np.abs(a) < 72 - np.abs(b), b, a), m & (ed > -12) & (ed < 26), T, L, D, 60, .8, SD + 24, rows=(2, 6)); h += .5 * ss(ed, -.4, .4) * m; fl = b - (18 - 13 * (1 - np.abs(a) / 62)); k = m & (ed > 0); col = mix(col, D, .50 * bell(fl + 1.2, 2.2) * k); h = h + .7 * ss(fl, -.6, .6) * k; seam(col, h, fl - 2.5, a, k & (fl < 12), T, L, D, 60, .7, SD + 25, rows=(0, 4)); dd = np.hypot(a, b - 14); q = (1 - ss(dd, 6.2, 7.0)) * m; col = mix(col, D * 1.15, q); h = h + .9 * q
        g = away(c.aux.all, P, .03); seam(col, h, g - 1.0, z * 700 + x * 900, (g < 34) & (arm | (z < .95)), T, L, D, 60, .9, SD + 26, rows=(20,)); seam(col, h, (y - .018) * 1000, z * 1000, (x > .10) & ~arm & (z < 1.36), T, L, D, 8, 1.0, SD + 27); seam(col, h, -(y - .018) * 1000, z * 1000, (x < -.10) & ~arm & (z < 1.36), T, L, D, 8, 1.0, SD + 28); seam(col, h, z * 1000 - 1432, x * 1000, (y > .05) & (np.abs(x) < .19), T, L, D, 8, .9, SD + 29)
        for s_, sx in (('l', 1), ('r', -1)): sw = bell(np.linalg.norm(P - A['upperarm_' + s_] + np.array([0, 0, .09]), axis=1), .075); col = mix(col, D, .34 * sw)
        sh = ss(z, 1.33, 1.50) * ss(c.N[:, 2], .1, .7); col = mix(col, L, .16 * sh * (.7 + F(P, 70, 4, SD + 30)))
    else: g = away(c.aux.all, P); col, h = fray(c, col, h, np.where(x > .3, g, 99.0), d['light'], 4.0)
    col = mix(col, D, .30 * ss(z, 1.44, 1.54) * (np.abs(x) < .14)); return col, r, me, h


def pants(c):
    P = c.P; x, y, z = P.T; d = CL['pants']; wide = 'seroual' in ME['wear']['pants']; col, r, me, h = worn(c, 'pants', low=(.62, .28), mud=.45, dust=.34, bleach=.14, blot=.14); T, L, D = mix(S(d['base'])[None], S(d['light']), .5)[0], S(d['light']), S(d['dark']); A = FIT
    for s_, sx in (('l', 1), ('r', -1)):
        hp, kn, an = A['thigh_' + s_], A['calf_' + s_], A['foot_' + s_]; cy = np.interp(z, [an[2], kn[2], hp[2]], [an[1], kn[1], hp[1]]); cx = np.interp(z, [an[2], kn[2], hp[2]], [an[0], kn[0], hp[0]]); m = x * sx > 0; seam(col, h, (y - cy) * 1000 * sx, z * 1000, m & ((x - cx) * sx > 0), T, L, D, 8, 1.2, SD + 41); kz = bell(z - kn[2], .080) * bell(x - kn[0], .065) * (y < cy); col = mix(col, L, .34 * kz * (.7 + F(P, 18, 4, SD + 42))); col = mix(col, MUD, .30 * kz * ss(F(P, 30, 4, SD + 43), .0, .5))
        if not wide:                                                          # field trousers: a pocket on each thigh, a patch on each knee
            q = (P - np.array([hp[0], hp[1], 0])); ang = np.degrees(np.arctan2(q[:, 0] * sx, -q[:, 1])); a, b = (ang - 78) * 1.75, (z - .700) * 1000; mm = m & (np.abs(a) < 92) & (np.abs(b) < 112) & ((x - cx) * sx > -.01); ed = np.minimum(74 - np.abs(a), 92 - np.abs(b)); seam(col, h, ed, np.where(74 - np.abs(a) < 92 - np.abs(b), b, a), mm & (ed > -12) & (ed < 26), T, L, D, 60, .9, SD + 44, rows=(2, 6)); h += .6 * ss(ed, -.4, .4) * mm; fl = b - 38; k = mm & (ed > 0); col = mix(col, D, .5 * bell(fl + 1.2, 2.4) * k); h = h + .8 * ss(fl, -.6, .6) * k; seam(col, h, fl - 2.5, a, k & (fl < 12), T, L, D, 60, .7, SD + 45, rows=(0, 4))
            a, b = (x - kn[0]) * 1000 * 1.15, (z - kn[2] - .005) * 1000; mm = m & (y < cy) & (np.abs(a) < 84) & (np.abs(b) < 122); ed = np.minimum(70 - np.abs(a), 104 - np.abs(b)); seam(col, h, ed, a + b, mm & (ed > -10) & (ed < 22), T, L, D, 60, .7, SD + 46, rows=(2,))
    if wide: g = away(c.aux.all, P, .05); col = mix(col, S('B9A06C'), .0)
    seam(col, h, x * 1000, z * 1000, (np.abs(x) < .03) & (z > .82), T, L, D, 7, 1.0, SD + 47); return col, r, me, h


def wrap(c):
    """Cotton voile, metres of it: thin, pleated, dusty on top, dark where it meets skin."""
    P = c.P; d = CL.get('wrap', CL.get('scarf')); up = np.clip(c.N[:, 2], 0, 1); z = P[:, 2]; a = F(P, 60, 4, SD + 51); col, r, me, h = cloth(c, d['base'], d['light'], d['dark'], bleach=.22, low=(.2, .1), mud=0, dust=.24, blot=.10, fold=.72, fibre=.07, rough=.93); g = F(P, (30, 30, 2.6), 3, SD + 52); g2 = F(P, 5, 3, SD + 53); col = col * (1 + .10 * g + .05 * g2)[:, None]; h = h + .16 * g + .05 * g2
    if c.name in ('scarf', 'veil'): e = away(c.aux.all, P, .02); col, h = fray(c, col, h, e, d['light'], 2.6, SD + 54); seam(col, h, e - 3.0, (P[:, 0] + P[:, 1] + P[:, 2]) * 900, e < 10, S(d['light']), S(d['light']), S(d['dark']), 60, .6, SD + 55, rows=(0,), gap=5.0)
    if c.name == 'veil': m = bell(np.linalg.norm((P - np.array([0, -.075, 1.655])) / np.array([.036, .04, .022]), axis=1), 1.0) * (P[:, 1] < 0); col = mix(col, S(d['dark']), .45 * m)                                  # damp where he breathes
    if c.name == 'wrap': low = bell(z - np.interp(P[:, 1], [-.08, .16], [1.752, 1.672]), .020); col = mix(col, S(d['dark']), .30 * low); col = mix(col, SAND, .22 * ss(up, .5, 1) * (.6 + a))
    return col, r, me, h


def canvas_(c):
    n = c.name; c.name = 'hip_flap' if n.endswith('_flap') else n; g = GEAR.get('canvas', '6F6A48'); b = S(g); hx = lambda k: ''.join('%02X' % int(np.clip((lambda v: v * 12.92 if v <= .0031308 else 1.055 * v ** (1 / 2.4) - .055)(v * k), 0, 1) * 255) for v in b); out = canvas(c, g, hx(2.0), hx(.30)); c.name = n; return out


def wood(c):
    P = c.P; g = F(P, (30, 2.2, 2.2), 4, 271); col = mix(full(c, '7A5232'), S('3A2212'), ss(g, -.1, .5) * .7); col = mix(col, S('B08A5C'), .5 * ss(c.curv, 100, 500)); return col, np.full(c.n, .62, np.float32), np.zeros(c.n, np.float32), (.05 * g).astype(np.float32)


def round_(c):
    """A cartridge: brass case, copper at the tip."""
    col, r, me, h = metal(c, 'B08A45', .30, .10, .6, .16, '4A3418'); return col, r, me, h


def tyre_(c):
    """A sole cut from a tyre: grooves round its edge, thread showing on the cut."""
    P = c.P; z = P[:, 2] * 1000; side = np.abs(c.N[:, 2]) < .6; g = F(P, 5, 3, 281); b = F(P, 20, 4, 282); col = full(c, '262421') * (1 + .22 * b + .14 * g)[:, None]; s = np.arctan2(P[:, 1] - .02, np.abs(P[:, 0]) - .175) * 90; tr = ss(np.abs((s / 11) % 1 - .5), .36, .42) * side; col = mix(col, S('6A5E4A'), .5 * tr); h = -1.1 * tr; col = mix(col, SAND, np.clip(.30 + .3 * b + .3 * np.clip(c.N[:, 2], 0, 1), 0, .7)); return col, np.full(c.n, .9, np.float32), np.zeros(c.n, np.float32), (h + .1 * g).astype(np.float32)


def leather_(c): b = GEAR.get('leather', '4A2E1B'); return strapleather(c, b) if c.wid.max() > 0 else leather(c, b, '9A7048', '1A0F08')
RECIPE = dict(Daraa=daraa, Shirt=shirt, Pants=pants, Wrap=wrap, Canvas=canvas_, Webbing=lambda c: webbing(c, GEAR.get('webbing', '56503D')), Leather=leather_, Brass=round_, Wood=wood, Tyre=tyre_)


def prepare(q, name):
    x = P0.prepare(q, 'glove_l' if name in ('daraa', 'shirt', 'pants', 'scarf', 'veil', 'wrap') or name.endswith('_flap') else name); return x


def paint(c):
    out = (np.zeros((c.n, 3), np.float32), np.zeros(c.n, np.float32), np.zeros(c.n, np.float32), np.zeros(c.n, np.float32))
    for k, nm in enumerate(c.names):
        m = np.nonzero(c.mat == k)[0]
        if not len(m): continue
        q = NS(**{a: (b[m] if isinstance(b, np.ndarray) and len(b) == c.n and a not in ('dim',) else b) for a, b in c.__dict__.items()}); q.n = len(m)
        for o, r in zip(out, RECIPE[nm](q)): o[m] = r
    return out
