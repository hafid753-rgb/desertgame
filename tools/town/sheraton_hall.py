"""The Sheraton's conference centre: a low front with five arched windows beside
the hotel, a deep porch with three pointed arches and the name over them, a
white dome behind it and the great hall. Measured like the hotel itself
(tools/town/sheraton.py), nearly all of it on the picture of the compound; the
hall's far sides are in none and are made up to fit."""
from sheraton_plan import *  # noqa: F403
from sheraton_plan import _unit3

LINE, FOOT, DECK, STEP = -1.55, 8.20, 0.45, -0.40              # the front's V; the foot of the crests; the terrace before the windows, the porch's floor
WINDOWS = [75.62 + 6.395 * i for i in range(5)]
PORCH = (106.65, 117.90, -14.90, LINE)                         # U, U, V, V
BOX = (119.70, 130.35, LINE, 7.90)
GREAT = (69.20, 127.10, 130.50, 20.20, 26.90, 56.50)           # the hall: U left, right, right of its deeper half; V front, front of that half, back
MID = (69.20, 107.50, 9.20, 8.50)                              # the step between: U, U, its front's V, its top
BLOCK = (107.50, 117.50, 1.30, 14.10, 9.75)                    # what the dome stands on: U, U, V, V, the crest's foot
LEAD = (0.17, 0.155, 0.145, 0.55)


def oval(P, cx, cy):
    """Half an outline, from the right foot to the top, and its mirror image."""
    P = [(cx + x, y) for x, y in P] + [(cx - x, y) for x, y in P[::-1]]
    return Polygon(P).buffer(0)


def merlon(s, y, k=1.0):
    """The stepped piece between the domes of the porch's crest."""
    h = [(0.90, 0), (0.90, 0.13), (0.64, 0.16), (0.60, 0.34), (0.50, 0.46), (0.40, 0.50), (0.40, 0.60), (0.22, 0.62), (0.22, 0.84)]
    return Polygon([(s + x * k, y + q * k) for x, q in h] + [(s - x * k, y + q * k) for x, q in h[::-1]])


class Centre(Base):
    def centre(self):
        o, _ = self.use('c')
        self.passage(o)
        self.five(o)
        self.porch(o)
        self.annex(o)
        self.ballroom(o)
        self.cupola(o)

    def belts(self, sd, *spans):
        """The white string and the white foot that run round the whole house."""
        for a, b in spans or [(0, sd.L)]:
            sd.band(4.14, 4.37, 0.04, a, b)
            sd.band(sd.h0, 1.48, 0.05, a, b)

    def plain(self, o, a, b, y0=-1.6, y1=FOOT, dome_=True, ends=(True, True), k=0.92, belts=True, far=True, h=0.36):
        """A wall without openings, with its bands and its crest."""
        sd = self.side(a, b, y0, y1)
        if belts:
            self.belts(sd)
        sd.draw(o, self.far)
        self.crest(o, a, b, y1, ends=ends, domes=[sd.L / 2] if dome_ else [], k=k, h=h)
        return sd

    def passage(self, o):
        """The low piece next to the hotel's tower, a dark joint where it meets the hall's front."""
        u, w, v, e = 59.35, 72.25, 0.96, 5.80
        s = self.side((u, v), (w, v), -1.6, FOOT)
        self.belts(s)
        s.draw(o, self.far)
        slab(o, s.fr, 'Trim', 9.88, 9.97, DECK, FOOT, 0.0, 0.055, DARK, leave='wbt')
        self.crest(o, (u, v), (w, v), FOOT, ends=(True, False), domes=[6.70], k=0.92)
        # its west side, a door stands open on the way across to the tower
        s = self.side((u, e), (u, v), -1.6, FOOT)
        self.belts(s, (0, 1.75), (3.35, s.L))
        s.cut.append(rect(1.9, 3.2, DECK, 3.0))
        pane(o, s.fr, 2.22, 0.60, DECK, 3.0, -0.18, self.n(), 1, 1, 0.8, (0.2, 0.18, 0.15))
        pic(self.far, s.fr, 1.9, 3.2, DECK, 3.0, 0.02, GLASS, 0.4, 2)
        s.inner = rect(0.4, s.L - 0.4, DECK, DECK + 3.3)
        s.draw(o, self.far)
        self.nook(o, [(u + 0.32, v + 0.4), (u + 4.2, v + 0.4), (u + 4.2, e - 0.4), (u + 0.32, e - 0.4)], 0, y=DECK, h=3.3, skip=(3,), doors=((1, 2.0, 1.5),))
        self.crest(o, (u, e), (u, v), FOOT, k=0.80)
        self.plain(o, (GREAT[0], e), (u, e), dome_=False)
        self.floor(o, rect(u + 0.2, w, v + 0.2, e - 0.2), FOOT - 0.35)

    def five(self, o):
        """Five wide windows under flat arches, their dark lattice below and across them."""
        a, e = 72.25, PORCH[0]
        f = self.side((a, LINE), (e, LINE), -1.6, FOOT)
        with lamps(0.45):
            for u in WINDOWS:
                self.arched(f, o, u - a, 4.37, DECK, 4.40, 5.10, border=0.42, bars=3, band=(3.17, 3.77), dado=1.02)
        cuts = [0.0] + [q for u in WINDOWS for q in (u - a - 2.185, u - a + 2.185)] + [e - a]
        self.belts(f, *zip(cuts[::2], cuts[1::2]))
        f.draw(o, self.far)
        self.crest(o, (a, LINE), (e, LINE), FOOT, ends=(True, False), domes=[89.19 - a], k=0.92)
        s = self.side((a, 0.96), (a, LINE), -1.6, FOOT)
        self.belts(s)
        s.draw(o, self.far)
        self.crest(o, (a, 1.90), (a, LINE), FOOT, k=0.88, domes=[])

    def porch(self, o):
        """Three pointed arches between white lines, lattice over them, one wide arch on each side."""
        far = self.far
        u0, u1, v0, v1 = PORCH
        y0, y1, T = -1.6, 8.55, 0.72
        P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        f = self.side(P[0], P[1], y0, y1, thick=T)
        for c, a, b, top, (W, so, to), (w, si, ti), (leg, neck) in (
                (1.49, 0.27, 2.71, 6.60, (1.27, 3.80, 5.63), (1.00, 3.75, 5.20), (0.92, 3.42)),
                (5.46, 3.29, 7.74, 7.08, (2.25, 3.95, 6.62), (1.86, 3.90, 6.14), (1.76, 2.85)),
                (9.55, 8.31, 10.81, 6.55, (1.29, 3.80, 5.56), (1.02, 3.75, 5.18), (0.94, 3.43))):
            hole = rect(a, b, y0 - 0.1, top)
            out_ = arch(c, 2 * W, y0 - 0.2, so, to, 'point', 14)
            inn = arch(c, 2 * w, neck, si, ti, 'point', 14).union(rect(c - leg, c + leg, y0 - 0.2, neck + 0.01)).buffer(0)
            f.cut.append(hole)
            f.through = f.through.union(hole)
            self.shoe(o, f, hole.intersection(rect(-9, 99, so - 0.4, top)), inn, out_.intersection(hole), T, top, foot=y0)
        f.inner = rect(0.75, f.L - 0.75, y0, 7.45)
        f.draw(o, far)
        sign(o, far, f.fr, affinity.scale(word('CONFERENCE CENTER', SANS, 0.60), 0.81, 1.0, origin=(0, 0)), 112.08 - u0, 7.49, 0.12)
        for i, (a, b) in enumerate(((P[1], P[2]), (P[3], P[0]))):
            s = self.side(a, b, y0, y1, thick=0.47)               # (no deeper than the front's piers are wide)
            s.inner = rect(T if i == 0 else 0, s.L - (T if i == 1 else 0), y0, 7.45)
            p, q = (0.70, 11.80) if i == 0 else (s.L - 11.80, s.L - 0.70)
            m = (p + q) / 2
            self.sidearch(o, s, rect(p, q, y0 - 0.1, 7.40), arch(m, 10.9, y0 - 0.2, 5.38, 6.96, n=14), arch(m, 9.5, y0 - 0.2, 4.85, 6.27, n=14), (-0.42, -0.12))
        # the way in: dark glass doors with white bars, a pair of them open, a plate on the wall
        s = self.side((u0, v1), (u1, v1), y0, y1)
        LIT.append(1.0)
        a, b, h = 2.44, 7.36, 4.30
        s.cut += [rect(a, b, STEP + 0.05, h), rect(9.65, 10.35, 0.8, 4.9)]
        g = (b - a) / 4
        fr = s.fr
        for y in (3.05, h):
            slab(o, fr, 'Trim', a, b, y - 0.06, y + 0.06, -0.26, -0.14, BRONZE, leave='lr')
        for i in range(5):
            slab(o, fr, 'Trim', a + i * g - 0.05, a + i * g + 0.05, STEP, h, -0.26, -0.14, BRONZE, leave='bt')
        pane(o, fr, (a + b) / 2, b - a, 3.05, h, -0.20, self.n(), 4, 1, 0.3, (0.2, 0.18, 0.15))
        F = Frame(fr.o + UP * STEP, fr.s, fr.t, fr.n)
        for i, j, turn in ((0, 1, 0.0), (2, 1, -1.25), (2, 3, 0.55), (4, 3, 0.0)):
            self.leaf(o, F, a + i * g, a + j * g, -0.20, turn, 3.40, BRONZE)
        pic(far, fr, a, b, STEP, h, 0.02, GLASS, 0.02, 4)
        quad(o, fr, 'Lattice', 9.65, 10.35, 0.8, 4.9, -0.1, LATT)
        quad(o, fr, 'Trim', 9.65, 10.35, 0.8, 4.9, -0.2, (0.16, 0.13, 0.11, 0.8))
        for x in (1.28, 9.0):
            slab(o, fr, 'Trim', x - 0.36, x + 0.36, 1.55, 2.06, 0, 0.03, DARK, leave='w')
        s.inner = rect(1.2, 8.6, STEP, STEP + 4.75)
        s.draw(o, far)
        self.nook(o, [(u0 + 1.2, v1 + 0.32), (u0 + 8.6, v1 + 0.32), (u0 + 8.6, v1 + 6.0), (u0 + 1.2, v1 + 6.0)], 0, y=STEP + 0.05, h=4.7, skip=(0,), doors=((2, 3.7, 2.6),))
        LIT.pop()
        self.down(o, 7.35, *((u, v) for u in (109.3, 115.2) for v in (-12.2, -8.4, -4.6)), kind='porch')
        self.down(o, STEP + 4.6, (u0 + 3.2, v1 + 3.0), (u0 + 6.6, v1 + 3.0))
        # the crests: the front's is a tall band with stepped pieces between its domes
        W = u1 - u0
        p = rect(0, W, 0, 0.80)
        for sg, x in ((1, 0.0), (-1, W)):
            p = p.union(affinity.translate(affinity.scale(tip(sg), 0.72, 0.50, origin=(0, 0)), x, 0.79))
        for x, r, q in ((1.41, 0.48, 0.55), (W - 1.75, 0.48, 0.55), (5.52, 0.56, 0.80)):
            p = p.union(affinity.translate(dome(0, r, q), x, 0.79))
        for x in (3.20, 7.80):
            p = p.union(merlon(x, 0.79))
        p = affinity.translate(p.buffer(0), 0, y1)
        plate(o, p, f.fr, -0.30, 0.05, 'Trim', WHITE, back=True)
        plate(far, p.simplify(0.09), f.fr, -0.30, 0.05, 'Trim', WHITE, back=True)
        led(o, 'crest', f.fr, 0, W, y1 + 0.03, 0.12, (0.45, 1.0))
        for a, b in ((P[1], P[2]), (P[3], P[2]), (P[3], P[0])):
            self.crest(o, a, b, y1, h=0.50, k=0.92)
        self.floor(o, Polygon(P).buffer(-0.2), y1 - 0.05)
        self.ceiling(o, Polygon(P).buffer(-0.45), 7.45)

    def annex(self, o):
        """The narrow set-back wall right of the porch and the box beside it."""
        u0, u1, v0, v1 = BOX
        self.plain(o, (PORCH[1], 0.0), (u0, 0.0), dome_=False, ends=(False, False))
        self.plain(o, (PORCH[1], v0), (PORCH[1], 0.0), dome_=False, ends=(False, False))
        P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        self.plain(o, P[0], P[1])
        self.plain(o, P[1], P[2], k=0.88)
        self.plain(o, P[2], P[3], belts=False)
        self.plain(o, P[3], P[0], y0=-1.6, k=0.88)
        self.floor(o, Polygon(P).buffer(-0.2), FOOT - 0.35)

    def ballroom(self, o):
        """The great hall behind it all, with the lower roofs before it."""
        far = self.far
        u0, u1, u2, v0, v1, v2 = GREAT
        top, low = 10.18, FOOT - 0.45
        # the low roof behind the front, the walls round it that show
        self.floor(o, shapely.union_all([rect(u0 + 0.2, u1, 1.16, v0), rect(72.45, PORCH[1] - 0.2, LINE + 0.2, 2.0), rect(100.0, u1, 0.2, 2.0)]), low)
        self.plain(o, (u0, MID[2]), (u0, 5.80), y0=-1.6, dome_=False, ends=(False, False))
        self.plain(o, (u1, 7.90), (u1, v0), dome_=False, ends=(False, False))
        # the step in the middle
        a, b, v, h = MID
        self.yard(o, (a, v), (b, v), low, h)
        s = self.side((a, v0), (a, v), -1.6, h)
        self.belts(s)
        s.draw(o, far)
        self.crest(o, (a, v0), (a, v), h, ends=(False, False), domes=[], h=0.30)
        self.floor(o, rect(a + 0.1, b, v, v0), h)
        for (p, q) in (((73.5, 12.2), (90.0, 12.0)), ((90.0, 12.0), (89.5, v0)), ((96.0, 13.0), (103.6, 12.8))):
            fr = SITE.frame(p, q, h)
            W = float(np.hypot(q[0] - p[0], q[1] - p[1]))
            slab(o, fr, 'Trim', 0, W, 0, 0.32, -0.15, 0.15, WHITE, leave='b')
            slab(far, fr, 'Trim', 0, W, 0, 0.32, -0.15, 0.15, WHITE, leave='blr')
        # its own walls: bare to the front, tall arched windows to the east and to the yard in the west
        self.crest(o, (u0, v0), (u1, v0), top, h=0.40, k=0.95)
        self.yard(o, (u0, v0), (u1, v0), low, top)
        self.plain(o, (u1, v0), (u1, v1), y1=top, dome_=False, ends=(False, False), k=0.95, h=0.40)
        self.plain(o, (u1, v1), (u2, v1), y1=top, dome_=False, k=0.60, h=0.40)
        for (p, q), doors in ((((u2, v1), (u2, v2)), ()), (((u0, v2), (u0, v0)), (0, 3))):
            s = self.side(p, q, -1.6, top)
            n = 5
            w = s.L / n
            for i in range(n):
                c = (i + 0.5) * w
                if i in doors:
                    self.low_window(s, o, c, 0.0, 3.9, w=2.4, panels=((0.0, 2.9, 'g'), (3.0, 3.9, 'l')), border=0.30)
                else:
                    with lamps(0.35):
                        self.arched(s, o, c, 3.30, 0.45, 5.80, 6.70, border=0.36, bars=2, band=(4.10, 4.75), dado=1.0)
            self.belts(s, *[(i * w + (1.66 if i else 0) - (w / 2 if i else 0), i * w + w / 2 - 1.66) for i in range(n)], (s.L - w / 2 + 1.66, s.L))
            s.draw(o, far)
            self.crest(o, p, q, top, h=0.40, k=0.95)
        s = self.side((u2, v2), (u0, v2), -1.6, top)
        spans = [0.0]
        for c, w in ((9.0, 1.9), (24.0, 4.2), (30.6, 4.2), (47.0, 1.9)):
            s.cut.append(rect(c - w / 2, c + w / 2, -0.4, 3.4))
            quad(o, s.fr, 'Trim', c - w / 2, c + w / 2, -0.4, 3.4, -0.16, (0.46, 0.45, 0.42, 0.55), solid=True)
            for y in np.arange(-0.1, 3.4, 0.42):
                slab(o, s.fr, 'Trim', c - w / 2, c + w / 2, y, y + 0.05, -0.16, -0.12, (0.38, 0.37, 0.35, 0.55), leave='wlr')
            quad(far, s.fr, 'Trim', c - w / 2, c + w / 2, -0.4, 3.4, 0.03, (0.44, 0.43, 0.40, 0.55))
            spans += [c - w / 2, c + w / 2]
        spans.append(s.L)
        self.belts(s, *zip(spans[::2], spans[1::2]))
        s.draw(o, far)
        self.crest(o, (u2, v2), (u0, v2), top, h=0.40, k=0.95, domes=[15.0, 30.6, 46.0])
        self.floor(o, rect(u0 + 0.2, u1, v0 + 0.2, v2 - 0.2).union(rect(u1 - 0.1, u2 - 0.2, v1 + 0.2, v2 - 0.2)), top - 0.25)
        # a low square with a crest of its own on the hall's roof
        P = [(90.3, 25.6), (96.3, 25.6), (96.3, 38.8), (90.3, 38.8)]
        for i in range(4):
            p, q = P[i], P[(i + 1) % 4]
            self.yard(o, p, q, top - 0.25, 10.35)
            self.crest(o, p, q, 10.35, h=0.30, k=0.85)
        self.floor(o, Polygon(P).buffer(-0.2), 10.30)

    def cupola(self, o):
        """The white dome over the lobby."""
        u0, u1, v0, v1, y = BLOCK
        P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        for i in range(4):
            self.yard(o, P[i], P[(i + 1) % 4], FOOT - 0.45, y)
            self.crest(o, P[i], P[(i + 1) % 4], y, h=0.40, k=0.92)
        self.floor(o, Polygon(P).buffer(-0.2), y - 0.15)
        c, R, H, f = SITE.at((112.40, 7.40)), 3.25, 4.15, y - 0.17
        for q, n, m in ((o, 28, 9), (self.far, 14, 5)):
            t = np.linspace(0, 1, m + 1)
            h = np.sin(t * np.pi / 2)
            r = R * np.maximum(1 - h ** 1.75, 0) ** 0.58
            ring = np.linspace(0, 2 * np.pi, n + 1)
            X = c + np.stack([np.cos(ring)[None] * r[:, None], np.repeat((f + h * H)[:, None], n + 1, 1), np.sin(ring)[None] * r[:, None]], -1)
            dr, dy = np.gradient(r), np.gradient(h * H)
            k = np.hypot(dr, dy)
            N = np.stack([np.cos(ring)[None] * (dy / k)[:, None], np.repeat((-dr / k)[:, None], n + 1, 1), np.sin(ring)[None] * (dy / k)[:, None]], -1)
            i, j = np.meshgrid(np.arange(m), np.arange(n), indexing='ij')
            a = (i * (n + 1) + j).ravel()
            T = np.concatenate([np.stack([a, a + n + 1, a + 1], 1), np.stack([a + 1, a + n + 1, a + n + 2], 1)])
            U = np.stack([np.repeat(ring[None] * 3.0, m + 1, 0), np.repeat((h * H)[:, None], n + 1, 1)], -1)
            q.add('Trim', X.reshape(-1, 3), N.reshape(-1, 3), T, U.reshape(-1, 2), WHITE, (0, 0, 0, 0), (1.0, 0.0, 0.0))
            if q is o:
                q.solid.append(X.reshape(-1, 3)[T].reshape(-1, 3))
        for t in np.arange(6) * np.pi / 3 + 0.4:               # lit from its foot
            d = np.array([np.cos(t), 0.0, np.sin(t)])
            lamp(o, 'dome', c + d * (R + 0.75) + UP * (f + 0.25), UP * 0.9 - d)
