"""The 36 house plans of the larger town (12 types, 3 plans each), as data.
A floor is rows from the street to the back: "depth: KINDwidth KINDwidth ...",
in metres. Run it to check and draw them: python3 plans.py <out folder>
[footprints.json]. Sizes follow JICA's 2018 master plan (700 m2 plots in
Tevragh Zeina, 225 m2 in the denser quarters) and room lists of houses on sale;
the plans themselves are drawn for the game, not measured from real houses."""
import json
import math
import sys

NAMES = dict(S='salon', M='guest salon', F='family salon', D='dining', B='bedroom', K='kitchen', W='wash', H='hall', C='corridor', T='stairs',
             Y='yard', V='veranda', E='terrace', A='garage', P='shop', R='store', N='office', O='bare room', X='')
PASS = set('SMFDHCTYVEO')                  # one may walk through these
# type: name, [ (plot w, d, setback, floors [(times, rows)], things in the plot) ]
T = [
 ('1 Older single-storey, garden', [
  (25, 28, 7, [(1, '2.2:V16|5:S8 H3 B5|1.5:C16|4.5:B5 W2.5 K4 B4.5')], 'guard garden tank'),
  (25, 28, 6, [(1, '5:V6 H2.5 S6.5|1.5:C15|4.5:K3.5 W2 B4.5 B5')], 'guard garden tent'),
  (24, 29, 7, [(1, '4:B4.5 H5 B4.5|6:B4.5 S5 K4.5|3:W2.5 R2 B5 W2 R2.5')], 'guard garden kitchen')]),
 ('2 New single-storey, inner yard', [
  (17, 24, 3, [(1, '5:A5.5 H2.5 S5|1.5:C13|4.5:K4 Y7 C2|4.5:B5.5 W2 B5.5')], 'staff'),
  (17, 24, 3, [(1, '5:S6 H2 M5|5:K4 F4.5 Y4.5|1.3:C13|4.5:B5 W3 B5')], 'staff tank'),
  (17, 25, 4, [(1, '5:S7 H2 Y4|4.5:K4 W3 C2 Y4|4.5:B7 C2 Y4|4.5:W3 B10')], 'staff')]),
 ('3 Two-storey family villa', [
  (16, 20, 4, [(1, '5:M5 H2.5 S4.5|3:W2 K3 H2.5 T4.5|4:B5 F7'), (1, '5:B5 H2.5 B4.5|3:W2 W3 H2.5 T4.5|4:B5 F7')], 'guard tank'),
  (16, 20, 4, [(1, '4.5:A4.5 H2.5 M5|2.5:T4.5 H2.5 W2 R3|4.5:K4.5 F7.5'), (1, '4.5:E4.5 H2.5 B5|2.5:T4.5 H2.5 W5|4.5:B4.5 B7.5')], 'staff'),
  (15, 22, 5, [(1, '5:S7.5 H2.5|3:W2 T5.5 H2.5|5:K4 F6'), (1, '5:B7.5 H2.5|3:W2 T5.5 H2.5|5:B5 B5')], 'guard garden')]),
 ('4 Grand villa, double staircase', [
  (35, 43, 12, [(1, '6.5:M8 H6 S8|5.5:W3 B5 T6 F8|5:K8 D14'), (1, '6.5:B8 H6 B8|5.5:W3 B5 T6 B8|5:B8 F6 B8')], 'guard garden pool tent kitchen'),
  (35, 40, 12, [(1, '6:M9 H6 S9|5:W3 D6 T6 F9|5:K9 X6 B9'), (1, '6:B9 H6 B9|5:W3 B6 T6 F9|5:E9 X6 B9')], 'guard garden staff kitchen'),
  (33, 42, 11, [(1, '6:M8 H4 S8|2:C20|6:B6 Y8 T6|6:K6 D8 F6'), (1, '6:B8 H4 B8|2:C20|6:B6 X8 T6|6:E6 B5 F9')], 'guard garden tent')]),
 ('5 Modern villa, rooftop flat', [
  (20, 24, 5, [(1, '5:A5 H3 S6|3:T5 H3 W2 K4|5:B5 F9'), (1, '5:V5 H3 S6|3:T5 H3 W2 K4|5:B5 B9'), (1, '5:E14|3:T5 H3 W2 K4|5:B5 S9')], 'guard'),
  (17, 24, 5, [(1, '5:S8 H4|3:K5 T3 H4|6:B6 F6'), (1, '5:B8 H4|3:W5 T3 H4|6:B6 B6'), (1, '5:E12|3:W5 T3 E4|6:B6 F6')], 'garden'),
  (20, 25, 6, [(1, '5:X6 H3 S6|3:T6 H3 W2 K4|5:D6 F9'), (1, '5:X6 H3 B6|3:T6 H3 W6|5:B6 B9'), (1, '5:X6 E9|3:T6 E9|5:E6 F5 B4')], 'pool guard')]),
 ('6 Small attached courtyard house', [
  (12, 16, 0, [(1, '4.5:M5 H2 B5|4:K3 Y9|3:W3 Y9|4.5:B6 B6')], ''),
  (12, 16, 0, [(1, '7:Y12|5:S7 B5|4:K4 W2 B6')], ''),
  (12, 16, 0, [(1, '5:S7 Y5|4:B7 Y5|4:B7 Y5|3:W3 K4 Y5')], '')]),
 ('7 Attached two-storey', [
  (10, 13, 0, [(1, '4.5:M5 H2 T3|4:W2 Y5 K3|4.5:S6 B4'), (1, '4.5:B5 H2 T3|4:X7 C1.3 W1.7|4.5:B5 F5')], ''),
  (10, 14, 2.5, [(1, '5:A4.5 H2.5 T3|1.5:C10|5:K3 W2 S5'), (1, '5:B4.5 H2.5 T3|1.5:C10|5:B4 W2 B4')], ''),
  (10, 14.5, 0, [(1, '6:Y7 T3|5:S7 B3|3.5:K3 W1.5 B5.5'), (1, '6:X7 T3|5:B6 F4|3.5:W3 B7')], '')]),
 ('8 House with shops in front', [
  (15, 15, 0, [(1, '5:P4.5 P4.5 P4 H2|5:W2 K4 Y9|5:S8 B7')], ''),
  (15, 15, 0, [(1, '5:P5 P5 T3 H2|5:K5 F8 H2|5:B6 W2 B7'), (1, '5:S10 T3 H2|5:K5 F8 H2|5:B6 W2 B7')], ''),
  (13, 15, 0, [(1, '5:P5 P5 H3|5:P5 Y5 H3|5:K3 S5 B5')], '')]),
 ('9 Unfinished, bare concrete', [
  (18, 24, 5, [(1, '6:O6 O6|3:T5 O7|4:O12'), (1, '6:E12|3:T5 E7|4:E12')], 'blocks'),
  (16, 22, 4, [(2, '5:O5 O5|3:T4 O6|5:O10'), (1, '5:E10|3:T4 E6|5:E10')], 'blocks'),
  (18, 22, 5, [(1, '5:O5 H2 O5|5:O4 O3 O5')], 'blocks')]),
 ('10 Apartments, 4 floors', [
  (24, 24, 1, [(1, '5.5:P4 P5 H2 P5 P4|4:R9 T2 R9|5.5:B4 S5 H2 S5 B4|3:W3 K6 X2 K6 W3'), (3, '5.5:B4 S5 H2 S5 B4|4:W3 K6 T2 K6 W3|5.5:B4 S5 H2 S5 B4|3:W3 K6 X2 K6 W3')], ''),
  (20, 20, 3, [(4, '5:B3 S4 H2 S4 B3|1.3:C7 T2 C7|4.5:K2.5 W1.5 B3 T2 B3 W1.5 K2.5')], 'guard'),
  (25, 20, 4, [(4, '1.5:C21|4.5:S4.5 S4.5 T3 S4.5 S4.5|4:B3 W1.5 B3 W1.5 R3 W1.5 B3 W1.5 B3')], 'guard')]),
 ('11 Tall block, 6-7 floors, shops', [
  (26, 24, 1, [(1, '6:P5 P5 H2 P5 P5|5:R10 T2 R10|6:P5 P5 H2 P5 P5'), (5, '6:B4 S6 H2 S6 B4|5:W3 K7 T2 K7 W3|6:B4 S6 H2 S6 B4')], ''),
  (24, 24, 2, [(1, '6:P7 H6 P7|5:P7 T6 R7|6:N10 N10'), (6, '6:N7 H6 N7|5:N7 T6 N7|6:N10 N10')], ''),
  (24, 20, 2, [(1, '6:P5 H5 D5 P5|2:C20|6:K5 T5 W5 R5'), (5, '6:B5 B5 B5 B5|2:C20|6:B5 T5 W5 B5')], '')]),
 ('12 Shacks and tents, empty plot', [
  (20, 25, 9, [(1, '4:O4 O4')], 'tent hangar latrine'),
  (20, 25, 10, [(1, '3.5:O3.5')], 'tent tent hangar latrine'),
  (18, 22, 8, [(1, '3:O4 Y3 O3')], 'hangar latrine')]),
]


def floor(text):
    """-> [(kind, x0, y0, x1, y1)], width, depth"""
    out, y, w0 = [], 0.0, None
    for row in text.split('|'):
        d, cells = row.split(':')
        x = 0.0
        for c in cells.split():
            w = float(c[1:]); out.append((c[0], round(x, 2), round(y, 2), round(x + w, 2), round(y + float(d), 2))); x += w
        assert w0 is None or abs(x - w0) < 0.01, ('rows of different width', text, x, w0)
        w0 = x; y += float(d)
    return out, w0, y


def shared(a, b):
    """The middle and direction of the wall two rooms share, if a door fits."""
    if abs(a[4] - b[2]) < .01 or abs(b[4] - a[2]) < .01:
        lo, hi = max(a[1], b[1]), min(a[3], b[3])
        if hi - lo >= 0.95: return ((lo + hi) / 2, a[4] if abs(a[4] - b[2]) < .01 else a[2], 'h')
    if abs(a[3] - b[1]) < .01 or abs(b[3] - a[1]) < .01:
        lo, hi = max(a[2], b[2]), min(a[4], b[4])
        if hi - lo >= 0.95: return (a[3] if abs(a[3] - b[1]) < .01 else a[1], (lo + hi) / 2, 'v')


def doors(rooms, ground):
    """A way into every room: a door each from the first room that leads there."""
    seen, out = [], []
    for i, r in enumerate(rooms):
        front = r[2] == 0 and (r[0] in PASS or r[0] in 'PA')
        if ground and (front or (r[0] == 'P' and (r[1] == 0 or r[3] == max(q[3] for q in rooms) or r[4] == max(q[4] for q in rooms)))): seen.append(i)
        if not ground and r[0] == 'T': seen.append(i)
    for i in seen:
        r = rooms[i]
        if ground and r[2] == 0 and r[0] in 'HPA': out.append(((r[1] + r[3]) / 2, 0, 'h'))
    todo = list(seen)
    for soft in (0, 1):                         # second round: a wash, store or terrace may open off a bedroom, kitchen or shop
        todo = list(seen)
        while todo:
            i = todo.pop(0)
            for j, b in enumerate(rooms):
                if j in seen or b[0] == 'X': continue
                if rooms[i][0] in PASS or (soft and (b[0] in 'WRE' or b[0] == rooms[i][0] == 'N')):
                    s = shared(rooms[i], b)
                    if s: seen.append(j); todo.append(j); out.append(s)
    return out, [r for i, r in enumerate(rooms) if i not in seen and r[0] != 'X']


def check():
    bad = 0
    for name, plans in T:
        for n, (pw, pd, back, floors, _) in enumerate(plans):
            stairs = None
            for k, (_, text) in enumerate(floors):
                rooms, w, d = floor(text)
                if w > pw or d + back > pd: print('TOO BIG', name, 'abc'[n], w, d, 'plot', pw, pd); bad += 1
                _, lost = doors(rooms, k == 0)
                if lost: print('NO WAY IN', name, 'abc'[n], 'floor', k, lost); bad += 1
                st = [r[1:] for r in rooms if r[0] == 'T']
                if len(floors) > 1 and (not st or (stairs and st != stairs)): print('STAIRS', name, 'abc'[n], k); bad += 1
                stairs = st
    return bad


COL = dict(S='f3d9a4', M='f0c987', F='f6e3b8', D='efd9b5', B='bcd3ea', K='f3b7a0', W='a9dcd8', H='eeeeee', C='eeeeee', T='c9c2dd', Y='e9d9b6', V='dfe8c8',
           E='e6e0d4', A='cfcfcf', P='f59f8b', R='d8cbb8', N='c8d8c0', O='cdc7be')
YARD = dict(guard=('guard', 3, 3, 'd9b99b'), staff=('staff', 5, 3, 'd9b99b'), kitchen=('kitchen', 4, 3, 'f3b7a0'), tent=('tent', 6, 5, 'ffffff'), pool=('pool', 5, 8, '7cc4e8'),
            garden=('garden', 6, 4, 'a8c98a'), tank=('water', 2, 2, '8fb4c9'), hangar=('hangar', 4, 5, 'd2b48c'), latrine=('WC', 1.5, 1.5, 'a9dcd8'), blocks=('blocks', 3, 2, 'b5b0a8'))


def draw(folder):
    from PIL import Image, ImageDraw, ImageFont
    f = lambda s, b='': ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf' % b, s)
    for sheet in range(3):
        rows = []
        for name, plans in T[sheet * 4:sheet * 4 + 4]:
            m = max(sum([p[0]] + [floor(t)[1] + 3 for _, t in p[3][1:]]) for p in plans)
            s = min(760 / m, 600 / max(p[1] for p in plans))
            H = int(max(p[1] for p in plans) * s) + 120
            im = Image.new('RGB', (2400, H), 'white'); d = ImageDraw.Draw(im); d.text((20, 10), name, font=f(32, '-Bold'), fill='black')
            for n, (pw, pd, back, floors, things) in enumerate(plans):
                x0, y0 = 20 + n * 795, 88
                rect = lambda a, b, c, e, **k: d.rectangle([x0 + a * s, y0 + (pd - e) * s, x0 + c * s, y0 + (pd - b) * s], **k)      # the street is below
                rect(0, 0, pw, pd, fill='#eadfc6', outline='#7a5a3a', width=4)
                at, side = pw, None
                for k, (times, text) in enumerate(floors):
                    rooms, w, dd = floor(text)
                    ox, oy = ((pw - w) / 2 if k == 0 else at + 3), back
                    if k == 0: gx = ox
                    else: at = ox + w
                    for r in rooms:
                        if r[0] == 'X': continue
                        rect(ox + r[1], oy + r[2], ox + r[3], oy + r[4], fill='#' + COL[r[0]], outline='#222', width=3)
                        t = NAMES[r[0]]; w_, h_ = (r[3] - r[1]) * s, (r[4] - r[2]) * s
                        for z in (17, 14, 11, 9):
                            if d.textlength(t, font=f(z)) < w_ - 6 and z < h_ - 4:
                                d.text((x0 + (ox + (r[1] + r[3]) / 2) * s, y0 + (pd - oy - (r[2] + r[4]) / 2) * s), t, font=f(z), fill='black', anchor='mm'); break
                    for x, y, o in doors(rooms, k == 0)[0]:
                        a, b = (.45, .12) if o == 'h' else (.12, .45)
                        rect(ox + x - a, oy + y - b, ox + x + a, oy + y + b, fill='#ffffff')
                    lab = 'ground' if k == 0 else ('floor %d' % k if times == 1 else 'floors 1-%d' % times)
                    if k == 0 and times > 1: lab = 'floors 0-%d' % (times - 1)
                    d.text((x0 + (ox if k else 0) * s, y0 - 24), 'abc'[n] + '  ' + '%gx%g m plot, ' % (pw, pd) * (k == 0) + lab, font=f(17), fill='#333')
                    if k == 0: G = (ox, oy, ox + w, oy + dd)
                used = [G]                                              # what stands in the plot, wherever it finds room
                for t in things.split():
                    nm, a, b, c = YARD[t]; done = False
                    for q, e in ((a, b), (b, a), (a * .7, b * .7), (b * .7, a * .7)):
                        for yy in [i * .5 for i in range(int(pd * 2))]:
                            for xx in [i * .5 for i in range(int(pw * 2))]:
                                r = (xx + .2, yy + .2, xx + q, yy + e)
                                if done or r[2] > pw - .2 or r[3] > pd - .2 or (yy < 3 and abs((r[0] + r[2]) / 2 - pw / 2) < 3): continue
                                if all(r[2] < u[0] - .4 or r[0] > u[2] + .4 or r[3] < u[1] - .4 or r[1] > u[3] + .4 for u in used):
                                    done = True; used.append(r); rect(*r, fill='#' + c, outline='#555', width=2)
                                    d.text((x0 + (r[0] + r[2]) / 2 * s, y0 + (pd - (r[1] + r[3]) / 2) * s), nm, font=f(12), fill='black', anchor='mm')
                    if not done: print('no room for', t, name, 'abc'[n])
                if back: rect(pw / 2 - 1.6, -.15, pw / 2 + 1.6, .2, fill='#2f5d6e')           # the gate
            rows.append(im)
        S = Image.new('RGB', (2400, sum(r.height for r in rows)), 'white'); y = 0
        for r in rows: S.paste(r, (0, y)); y += r.height
        S.save('%s/plans_%d.png' % (folder, sheet + 1)); print(S.size)


def fit(path):
    """How many real footprints (w, d) some plan covers when stretched by no more than 15 %."""
    P = []
    for name, plans in T[:11]:
        for p in plans:
            _, w, d = floor(p[3][0][1]); P.append((w, d, name))
    L = [q for q in json.load(open(path)) if 90 <= q[0] * q[1] <= 800]; n = 0; by = {}
    for u, v in L:
        best = min((max(abs(math.log(a / w)), abs(math.log(b / d))), nm) for w, d, nm in P for a, b in ((u, v), (v, u)))
        if best[0] <= math.log(1.15): n += 1; by[best[1]] = by.get(best[1], 0) + 1
    print('footprints 90-800 m2:', len(L), 'fitted within 15%%: %.0f%%' % (100 * n / len(L)))
    for k in sorted(by, key=lambda k: int(k.split()[0])): print('  ', k, by[k])


if __name__ == '__main__':
    bad = check(); print('faults:', bad)
    draw(sys.argv[1])
    if len(sys.argv) > 2: fit(sys.argv[2])
