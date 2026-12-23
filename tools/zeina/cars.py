"""The district's cars: a 1980s saloon and a pickup, made here (no make's
design). Each body is the meeting of its side, front and plan outlines, rounded
and hollowed as a distance field, cut for windows, wheels and doors, meshed and
thinned; its panel gaps, lamps, grille and trim are painted into one sheet per
car (side, top, front and rear views). Alpha is where the paint's colour goes.
Usage: python3 cars.py   -> cars.glb, tex/car_<name>_{diff,nor,mask}"""
import math, os, sys
import cv2
import numpy as np
from scipy.ndimage import map_coordinates
from shapely.geometry import Polygon
from skimage.measure import marching_cubes
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import bpy
import kit
from kit import Mesh, Book, rot
OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
kit.TILE.update(carplain=1.0, seat=0.6)
B = Book(); S = 0.0125


def poly_sdf(P, xs, ys, r=0.0, rc=0.0):
    """Signed distance on the grid (len(ys), len(xs)), negative inside; r rounds the corners that stick out, rc the others."""
    g = Polygon(P).buffer(0)
    if r:
        g = g.buffer(-r, quad_segs=6).buffer(r, quad_segs=6)
    if rc:
        g = g.buffer(rc, quad_segs=6).buffer(-rc, quad_segs=6)
    Q = np.array(g.exterior.coords)[:-1]; X, Y = np.meshgrid(xs, ys); p = np.stack([X.ravel(), Y.ravel()], 1).astype(np.float32); d2 = np.full(len(p), 1e9, np.float32); ins = np.zeros(len(p), bool)
    for a, b in zip(Q, np.roll(Q, -1, 0)):
        ab = b - a; t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0, 1); q = p - a - t[:, None] * ab; d2 = np.minimum(d2, (q * q).sum(1).astype(np.float32))
        c = (a[1] > p[:, 1]) != (b[1] > p[:, 1]); ins ^= c & (p[:, 0] < (b[0] - a[0]) * (p[:, 1] - a[1]) / ((b[1] - a[1]) or 1e-12) + a[0])
    d = np.sqrt(d2); d[ins] *= -1; return d.reshape(X.shape)


smax = lambda a, b, k: 0.5 * (a + b + np.sqrt((a - b) ** 2 + k * k)); smin = lambda a, b, k: -smax(-a, -b, k)


class Field:
    def __init__(self, lo, hi):
        self.lo = np.array(lo); self.n = np.ceil((np.array(hi) - lo) / S).astype(int) + 1; self.x, self.y, self.z = [self.lo[i] + np.arange(self.n[i]) * S for i in range(3)]
        self.X, self.Y, self.Z = np.meshgrid(self.x, self.y, self.z, indexing='ij')

    def view(self, P, a, b, r=0.0, rc=0.0, warp=None):
        """The outline P seen along the third axis: a, b are 'x','y','z'. warp shifts b."""
        A, Bv = getattr(self, a.upper()), getattr(self, b.upper()); Bv = Bv if warp is None else Bv + warp; st = 0.006; P = np.array(P, float)
        xs = np.arange(min(A.min(), P[:, 0].min()) - 0.1, max(A.max(), P[:, 0].max()) + 0.1, st); ys = np.arange(min(Bv.min(), P[:, 1].min()) - 0.1, max(Bv.max(), P[:, 1].max()) + 0.1, st); D = poly_sdf(P, xs, ys, r, rc)
        return map_coordinates(D, [(Bv - ys[0]) / st, (A - xs[0]) / st], order=1, mode='nearest').astype(np.float32)


def at(F, V, p):
    return map_coordinates(V, ((p - F.lo) / S).T, order=1, mode='nearest')


def mirror(P):
    P = np.array(P, float); return np.vstack([P, (P * [-1, 1])[::-1]])


def crease(F, v, pairs):
    """Marching cubes rounds every corner off, unevenly: points close to where two surfaces meet are put on their line."""
    E = np.eye(3) * S * 0.5; grad = lambda V, p: np.stack([at(F, V, p + e) - at(F, V, p - e) for e in E], 1) / S
    for A, B_ in pairs:
        k = np.nonzero((np.abs(at(F, A, v)) < S * 0.75) & (np.abs(at(F, B_, v)) < S * 0.75))[0]; p = v[k].copy()
        for _ in range(4):
            for V in (A, B_):
                g = grad(V, p); p -= g * (at(F, V, p) / np.maximum((g * g).sum(1), 0.2))[:, None]
        ok = np.linalg.norm(p - v[k], axis=1) < S * 1.2; v[k[ok]] = p[ok]
    return v


def surface(F, V, want, pairs=()):
    """Mesh V = 0, mirrored in z, thinned to `want` triangles; `pairs`: see crease(). Returns points, faces (k, 3)."""
    v, f, _, _ = marching_cubes(np.pad(V, 1, constant_values=1.0), 0.0); v = crease(F, (v - 1) * S + F.lo, pairs)
    f = f[np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1) > 1e-12]
    keep = v[f][:, :, 2].max(1) > 0.0; f = f[keep]; v[:, 2] = np.where(np.abs(v[:, 2]) < S * 0.51, 0.0, v[:, 2]); flat = (v[f][:, :, 2] <= 0).all(1); f = f[~flat]
    me = bpy.data.meshes.new('b'); me.from_pydata(v.tolist(), [], f.tolist()); ob = bpy.data.objects.new('b', me); bpy.context.collection.objects.link(ob)
    m = ob.modifiers.new('m', 'MIRROR'); m.use_axis = (False, False, True); m.use_clip = True; m.merge_threshold = 0.004; d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = min(1.0, want / (2 * len(f))); d.use_collapse_triangulate = True; d.use_symmetry = True; d.symmetry_axis = 'Z'
    dg = bpy.context.evaluated_depsgraph_get(); q = bpy.data.meshes.new_from_object(ob.evaluated_get(dg)); q.calc_loop_triangles()
    P = np.empty(len(q.vertices) * 3); q.vertices.foreach_get('co', P); T = np.empty(len(q.loop_triangles) * 3, int); q.loop_triangles.foreach_get('vertices', T); bpy.data.objects.remove(ob); return P.reshape(-1, 3), T.reshape(-1, 3)


# --- the sheet: where each view lies in the 2048 square, 440 pixels a metre ----------------------------------------
PX = 440.0
VIEWS = {'side': (10, 8, -2.45, 1.80), 'top': (10, 740, -2.45, 0.92), 'front': (10, 1580, -0.92, 1.24), 'rear': (850, 1580, -0.92, 1.24)}      # left, top, first u, highest v


def uv_of(view, u, v):
    l, t, u0, v1 = VIEWS[view]; return np.stack([(l + (u - u0) * PX) / 2048, (t + (v1 - v) * PX) / 2048], -1)


class Sheet:
    """What is painted: diffuse, paint mask, height, roughness, rust. Drawn at twice the size."""
    def __init__(self):
        n = 4096; self.col = np.full((n, n, 3), 255, np.float32); self.paint = np.full((n, n), 1.0, np.float32); self.h = np.zeros((n, n), np.float32); self.rough = np.full((n, n), 0.42, np.float32); self.rust = np.zeros((n, n), np.float32); self.metal = np.zeros((n, n), np.float32)

    def px(self, view, P):
        P = np.asarray(P, float); return np.round(uv_of(view, P[:, 0], P[:, 1]) * 4096 * 16).astype(np.int32)

    def fill(self, view, P, col=None, h=None, rough=None, r=0.0, metal=0.0, both=True, add=False, soft=0.0, rust=None):
        if r:
            P = np.array(Polygon(P).buffer(-r).buffer(r, quad_segs=8).exterior.coords)
        for sg in ((1, -1) if view != 'side' and both else (1,)):
            Q = np.array(P, float); Q = Q * [1, sg] if view == 'top' else Q * [sg, 1]
            m = np.zeros((4096, 4096), np.uint8); cv2.fillPoly(m, [self.px(view, Q)], 255, cv2.LINE_AA, 4); m = m.astype(np.float32) / 255
            if soft:
                m = cv2.GaussianBlur(m, (0, 0), soft * PX * 2)
            if col is not None:
                self.col += (np.array(col[::-1], np.float32) * 255 - self.col) * m[..., None]; self.paint *= 1 - m; self.metal += (metal - self.metal) * m
            if rough is not None:
                self.rough += (rough - self.rough) * m
            if h is not None:
                self.h = self.h + h * m if add else self.h + (h - self.h) * m
            if rust is not None:
                self.rust = np.maximum(self.rust, rust * m)
        return self

    def line(self, view, P, w=0.007, depth=-1.0, dark=0.25, both=True, close=False):
        for sg in ((1, -1) if view != 'side' and both else (1,)):
            Q = np.array(P, float); Q = Q * [1, sg] if view == 'top' else Q * [sg, 1]
            m = np.zeros((4096, 4096), np.uint8); cv2.polylines(m, [self.px(view, Q)], close, 255, max(1, int(round(w * PX * 2))), cv2.LINE_AA, 4); m = m.astype(np.float32) / 255
            self.h += (depth - self.h) * m; self.col *= 1 - (1 - dark) * m[..., None]; edge = cv2.GaussianBlur(m, (0, 0), 0.016 * PX * 2); self.rust = np.maximum(self.rust, np.clip(edge * 3.0, 0, 0.62)); self.rough = np.maximum(self.rough, m * 0.8)
        return self

    def save(self, name):
        rng = np.random.default_rng(3); n = cv2.resize(rng.random((64, 64), np.float32), (4096, 4096), interpolation=cv2.INTER_CUBIC) * 0.35 + cv2.resize(rng.random((512, 512), np.float32), (4096, 4096), interpolation=cv2.INTER_CUBIC) * 0.2
        h = cv2.GaussianBlur(self.h, (0, 0), 1.6) * 5.0 + n * 0.8 * self.paint; gx, gy = cv2.Sobel(h, cv2.CV_32F, 1, 0, ksize=3) / 8, cv2.Sobel(h, cv2.CV_32F, 0, 1, ksize=3) / 8; k = 1 / np.sqrt(gx * gx + gy * gy + 1); nor = np.dstack([k, gy * k, -gx * k]) * 0.5 + 0.5
        z = lambda a, s=2048: cv2.resize(a, (s, s), interpolation=cv2.INTER_AREA)
        cv2.imwrite(OUT + '/tex/car_%s_diff.png' % name, np.dstack([np.clip(z(self.col), 0, 255), np.clip(z(self.paint), 0, 1) * 255]).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
        cv2.imwrite(OUT + '/tex/car_%s_nor.jpg' % name, (z(nor) * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92]); cv2.imwrite(OUT + '/tex/car_%s_mask.jpg' % name, (np.clip(np.dstack([z(self.metal, 1024), z(self.rough, 1024), z(self.rust, 1024)]), 0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 88])


def skin(m, mat, inner, F, hull, P, T, dark=None):
    """The body's outside on the sheet; its inside, the walls of its gaps and what `dark` (of the triangles' middles) says, plain."""
    q = P[T]; c = q.mean(1); fn = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]); fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12); ab = lambda p: p * [1, 1, 0] + np.abs(p) * [0, 0, 1]
    e = 0.004; g = np.stack([at(F, hull, ab(P) + np.eye(3)[i] * e) - at(F, hull, ab(P) - np.eye(3)[i] * e) for i in range(3)], 1); g[:, 2] *= np.where(P[:, 2] < 0, -1, 1); g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
    out = (np.abs(at(F, hull, ab(c))) < 0.0075) & (np.abs((fn * g[T].mean(1)).sum(1)) > 0.45); cc = np.abs(fn); d = c.copy()
    if dark is not None:
        out &= ~dark(ab(c), cc)
    s = np.where((fn * g[T].mean(1)).sum(1) < 0, -1.0, 1.0)
    for view in ('side', 'top', 'front', 'rear'):
        if view == 'side':
            k = out & (cc[:, 2] >= np.maximum(cc[:, 0] * 0.8, cc[:, 1] * 0.9))
        elif view == 'top':
            k = out & ~((cc[:, 2] >= np.maximum(cc[:, 0] * 0.8, cc[:, 1] * 0.9))) & (cc[:, 1] >= cc[:, 0] * 0.62)
        else:
            k = out & ~((cc[:, 2] >= np.maximum(cc[:, 0] * 0.8, cc[:, 1] * 0.9))) & ~(cc[:, 1] >= cc[:, 0] * 0.62) & ((c[:, 0] > 0) if view == 'front' else (c[:, 0] <= 0))
        t = T[k]
        if not len(t):
            continue
        p = P[t].reshape(-1, 3); n = g[t].reshape(-1, 3); f = np.repeat(fn[k] * s[k][:, None], 3, 0); bad = (n * f).sum(1) < 0.62; n[bad] = f[bad]
        U = uv_of(view, *{'side': (p[:, 0], p[:, 1]), 'top': (p[:, 0], p[:, 2]), 'front': (p[:, 2], p[:, 1]), 'rear': (p[:, 2], p[:, 1])}[view]); m.add(mat, p, n, np.arange(len(p)), U)
    t = T[~out]
    if len(t):
        # the inside faces away from the metal: towards where the shell's own field grows
        p = P[t].reshape(-1, 3); n = np.repeat(fn[~out], 3, 0); m.add(inner, p, n, np.arange(len(p)), p[:, :2])


def glass(m, F, cab, windows, want=700):
    """The panes: the cabin's surface just inside its skin, where the windows are."""
    v, f, _, _ = marching_cubes(cab + 0.013, 0.0); v = v * S + F.lo; c = v[f].mean(1); k = at(F, windows, c) < 0.012; f = f[k]; u, inv = np.unique(f, return_inverse=True); v, f = v[u], inv.reshape(-1, 3)
    me = bpy.data.meshes.new('g'); me.from_pydata(v.tolist(), [], f.tolist()); ob = bpy.data.objects.new('g', me); bpy.context.collection.objects.link(ob); d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = min(1.0, want / 2 / len(f)); q = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); q.calc_loop_triangles()
    P = np.empty(len(q.vertices) * 3); q.vertices.foreach_get('co', P); P = P.reshape(-1, 3); T = np.empty(len(q.loop_triangles) * 3, int); q.loop_triangles.foreach_get('vertices', T); T = T.reshape(-1, 3); bpy.data.objects.remove(ob)
    for s in (1, -1):
        p = P * [1, 1, s]; e = 0.02; g = np.stack([at(F, cab, P + np.eye(3)[i] * e) - at(F, cab, P - np.eye(3)[i] * e) for i in range(3)], 1) * [1, 1, s]; m.add('carglass', p, g, T, np.stack([p[:, 0] * 0.5, -p[:, 1]], 1) if False else np.stack([(p[:, 0] + p[:, 2]) * 0.5, 1.4 - p[:, 1]], 1))


def seal(m, F, cab, P, view, r=0.011, n=54, C=(0.05, 0.05, 0.052)):
    """A rubber seal round an opening: its outline (rounded), laid on the cabin's skin."""
    g = Polygon(P).buffer(-0.032).buffer(0.032, quad_segs=5).exterior; q = np.array([g.interpolate(t, normalized=True).coords[0] for t in np.linspace(0, 1, n)]); out = []
    for a, b in q:
        t = np.linspace(0.30, 0.90, 241) if view == 'side' else (np.linspace(1.30, 0.15, 461) if view == 'front' else np.linspace(-1.60, -0.30, 521))
        p = np.stack([np.full_like(t, a), np.full_like(t, b), t], 1) if view == 'side' else np.stack([t, np.full_like(t, b), np.full_like(t, abs(a))], 1); d = at(F, cab, p)
        k = np.nonzero(d < 0)[0]; i = (k[-1] if view == 'side' else k[0]) if len(k) else len(t) // 2; c = p[i].copy(); c[2] = c[2] if view == 'side' else a; out.append(c)
    out = np.array(out)
    for s in ((1, -1) if view == 'side' else (1,)):
        m.tube('carplain', out * [1, 1, s], r, 6, C)


def lip(m, F, hull, P, depth=0.034, r=0.015, n=80, C=(0.045, 0.045, 0.047)):
    """The rubber behind a door's gap, on the body: no daylight comes through it."""
    g = Polygon(P).buffer(-0.03, quad_segs=6).buffer(0.03, quad_segs=6).exterior; t = np.linspace(0.95, 0.40, 276); out = []
    for i in np.linspace(0, 1, n):
        a, b = g.interpolate(i, normalized=True).coords[0]; k = np.nonzero(at(F, hull, np.stack([np.full_like(t, a), np.full_like(t, b), t], 1)) < -depth)[0]; out.append((a, b, t[k[0]] if len(k) else out[-1][2]))
    for s in (1, -1):
        m.tube('carplain', np.array(out) * [1, 1, s], r, 6, C)


def wells(xs, y, R):
    """The wheel wells: their round wall and the plate behind the wheel, for skin()'s `dark`."""
    return lambda c, n: np.any([(np.hypot(c[:, 0] - x, c[:, 1] - y) < R + 0.012) & (n[:, 2] < 0.8) | (np.hypot(c[:, 0] - x, c[:, 1] - y) < R) & (c[:, 2] < 0.60) for x in xs], 0)


def seats(m, x, y, n=2, C=(0.16, 0.15, 0.14), back=0.62, wide=0.50):
    for i in range(n):
        z = (i - (n - 1) / 2) * 0.66 if n > 1 else 0; w = wide if n > 1 else 1.22
        m.box('carplain', (x, y + 0.10, z), (0.52, 0.17, w), 0.05, C); m.box('carplain', (x - 0.28, y + 0.42, z), (0.15, back, w * 0.96), 0.05, C, roll=0.22); m.box('carplain', (x - 0.37, y + 0.83, z), (0.09, 0.18, 0.26), 0.035, C, roll=0.2)


def wheelring(m, c, C=(0.03, 0.03, 0.03), tilt=-0.42, r=0.185):
    t = np.linspace(0, 2 * math.pi, 19); R = rot(roll=tilt); P = [np.array(c) + R @ np.array([0, r * math.sin(a), r * math.cos(a)]) for a in t]; m.tube('carplain', P, 0.013, 6, C); m.box('carplain', c, (0.03, 0.07, 0.30), 0.01, C, roll=tilt); m.rod('carplain', c, np.array(c) + R @ np.array([0.38, 0, 0]), 0.025, sides=7, C=C)


# =================================================================================================================
def saloon():
    F = Field((-2.42, 0.10, -0.0125), (2.28, 1.50, 0.93)); X, Y, Z = F.X, F.Y, F.Z; crown = 0.045 * (Z / 0.8) ** 2
    low = [(2.03, 0.27), (2.10, 0.40), (2.115, 0.58), (2.085, 0.715), (2.01, 0.768), (1.50, 0.852), (0.86, 0.915), (-1.28, 0.945), (-1.75, 0.940), (-2.20, 0.905), (-2.275, 0.845), (-2.29, 0.58), (-2.235, 0.34), (-1.70, 0.235), (1.66, 0.225)]
    front = mirror([(0.0, 0.18), (0.70, 0.20), (0.775, 0.26), (0.822, 0.42), (0.842, 0.60), (0.838, 0.72), (0.815, 0.80), (0.772, 0.905), (0.72, 1.10), (0.0, 1.12)])
    planv = [(2.14, 0.0), (2.13, 0.40), (2.085, 0.64), (1.99, 0.765), (1.70, 0.825), (1.10, 0.86), (-1.20, 0.86), (-1.85, 0.825), (-2.17, 0.755), (-2.27, 0.62), (-2.31, 0.35), (-2.315, 0.0), (-2.315, -0.5), (2.14, -0.5)]
    body = smax(smax(F.view(low, 'x', 'y', 0.05, 0.05, crown), F.view(front, 'z', 'y', 0.02, 0.0), 0.035), F.view(planv, 'x', 'z', 0.05), 0.05)
    cab_s = [(1.03, 0.80), (0.96, 0.905), (0.30, 1.338), (0.12, 1.382), (-0.35, 1.402), (-0.80, 1.385), (-0.98, 1.340), (-1.46, 0.955), (-1.50, 0.80)]
    cab_f = mirror([(0.0, 0.75), (0.80, 0.80), (0.775, 0.925), (0.625, 1.325), (0.560, 1.385), (0.0, 1.46)]); cab_p = [(1.10, 0.0), (1.06, 0.40), (0.90, 0.72), (0.6, 0.80), (-1.0, 0.80), (-1.34, 0.72), (-1.50, 0.45), (-1.53, 0.0), (-1.53, -0.5), (1.10, -0.5)]
    cab = smax(smax(F.view(cab_s, 'x', 'y', 0.06, 0.0, 0.030 * (Z / 0.6) ** 2), F.view(cab_f, 'z', 'y', 0.05), 0.030), F.view(cab_p, 'x', 'z', 0.05), 0.05)
    hull = smin(body, cab, 0.014)
    R = 0.36
    for xw in (1.315, -1.325):
        d = np.hypot(X - xw, (Y - 0.325) * np.where(Y > 0.325, 1.0, 0.9)) - R; hull = smax(hull, -np.maximum(d, 0.46 - Z), 0.006)
    # windows
    sidew = [[(0.735, 0.945), (0.215, 1.292), (-0.215, 1.322), (-0.215, 0.945)], [(-0.300, 0.945), (-0.300, 1.322), (-0.735, 1.300), (-1.005, 1.075), (-1.045, 0.950)]]
    win = np.minimum(*[np.maximum(F.view(w, 'x', 'y', 0.028), 0.47 - Z) for w in sidew]); scr = mirror([(0.0, 0.955), (0.655, 0.955), (0.520, 1.318), (0.0, 1.335)]); back = mirror([(0.0, 0.985), (0.600, 0.985), (0.490, 1.300), (0.0, 1.315)])
    fw = np.maximum(F.view(scr, 'z', 'y', 0.04), 0.22 - X); bw = np.maximum(F.view(back, 'z', 'y', 0.04), X + 0.95); win = np.minimum(win, np.minimum(fw, bw))
    cavity = np.maximum.reduce([hull + 0.030, X - 1.02, -1.50 - X, 0.285 - Y]); boot = np.maximum.reduce([hull + 0.05, X + 1.60, 0.45 - Y])
    shell = np.maximum.reduce([hull, -cavity, -win]); m = Mesh('car_saloon'); P, T = surface(F, shell, 11500); skin(m, 'car_saloon', 'carplain_dark', F, hull, P, T, wells((1.315, -1.325), 0.325, R))
    # bumpers, lamps' shelf, mirrors, handles, wipers, pipe
    blk = (0.10, 0.10, 0.105)
    for x, sg, xe in ((2.145, 1, 1.70), (-2.325, -1, -1.82)):
        zz = np.linspace(-0.80, 0.80, 13); arc = [x - sg * (0.085 * (abs(z) / 0.80) ** 2.4) for z in zz]
        for h0, h1, o, c in ((0.375, 0.485, 0.0, blk), (0.415, 0.440, 0.012, (0.62, 0.62, 0.60))):
            G = np.array([[(ax + sg * o, h, z) for ax, z in zip(arc, zz)] for h in (h0, h1)]); m.sheet('carplain', G if sg > 0 else G[:, ::-1], c)
            m.sheet('carplain', np.array([[(ax + sg * o, h1, z) for ax, z in zip(arc, zz)], [(ax - sg * 0.11, h1, z * 0.97) for ax, z in zip(arc, zz)]])[:, ::(1 if sg > 0 else -1)], c); m.sheet('carplain', np.array([[(ax - sg * 0.11, h0, z * 0.97) for ax, z in zip(arc, zz)], [(ax + sg * o, h0, z) for ax, z in zip(arc, zz)]])[:, ::(1 if sg > 0 else -1)], c)
        for s in (-1, 1):
            m.box('carplain', ((arc[-1] + xe) / 2, 0.43, s * 0.835), (abs(arc[-1] - xe), 0.11, 0.035), 0.012, blk)
    for s in (-1, 1):
        m.box('carplain', (0.70, 0.985, s * 0.885), (0.10, 0.105, 0.175), 0.03, blk); m.box('carplain', (0.72, 0.945, s * 0.80), (0.05, 0.03, 0.10), 0.01, blk); m.box('carmirror', (0.648, 0.985, s * 0.885), (0.004, 0.085, 0.15))
        for x in (-0.115, -0.965):
            m.box('carplain', (x, 0.815, s * 0.842), (0.135, 0.022, 0.022), 0.007, (0.55, 0.55, 0.53))
        m.rod('carplain', (0.90, 0.955, s * 0.30 - 0.05), (0.60, 1.165, s * 0.30 + 0.26), 0.006, sides=5, C=blk)
    m.rod('carplain', (-2.33, 0.285, 0.45), (-1.9, 0.29, 0.45), 0.022, sides=8, C=(0.25, 0.22, 0.20)); m.box('carplain', (0, 0.255, 0), (3.9, 0.05, 1.25), 0.02, (0.06, 0.055, 0.05))
    glass(m, F, cab, win)
    for w in sidew:
        seal(m, F, cab, w, 'side')
    seal(m, F, cab, scr, 'front'); seal(m, F, cab, back, 'rear')
    for xw in (1.315, -1.325):
        for s in (-1, 1):
            q = []
            for a in np.linspace(-0.15, math.pi + 0.15, 25):
                x, y = xw + R * math.cos(a), 0.325 + R * math.sin(a); t = np.linspace(0.95, 0.6, 141); d = at(F, body, np.stack([np.full_like(t, x), np.full_like(t, y), t], 1)); k = np.nonzero(d < 0)[0]; q.append([x, y, s * (t[k[0]] if len(k) else 0.80)])
            m.tube('carplain', q, 0.012, 6, blk)
    m.box('carplain', (0.80, 0.83, 0), (0.42, 0.20, 1.36), 0.05, (0.13, 0.12, 0.115)); wheelring(m, (0.50, 0.92, -0.36)); seats(m, 0.02, 0.30); seats(m, -0.80, 0.32, 1); B.put(m)
    m = Mesh('car_taxi_sign'); m.box('carplain', (0, 0.075, 0), (0.16, 0.13, 0.46), 0.03, (0.93, 0.80, 0.20)); m.box('carplain', (0, 0.008, 0), (0.20, 0.016, 0.40), 0.004, blk); B.put(m)

    s = Sheet(); W = lambda *p: list(p); grey, black = (0.62, 0.62, 0.60), (0.035, 0.035, 0.038)
    for w in sidew:                                                    # rubber and bright trim round the side windows
        q = np.array(Polygon(w).buffer(0.034, join_style=1).exterior.coords); s.fill('side', q, (0.55, 0.55, 0.53), 0.5, 0.30, metal=0.7); q = np.array(Polygon(w).buffer(0.020, join_style=1).exterior.coords); s.fill('side', q, black, 0.2, 0.75)
    door1 = [(0.795, 0.925), (0.805, 0.60), (0.775, 0.300), (-0.215, 0.295), (-0.258, 0.95), (-0.258, 1.345)]; door2 = [(-0.258, 0.295), (-0.845, 0.300), (-0.93, 0.52), (-1.085, 0.72), (-1.105, 0.945)]
    s.line('side', door1); s.line('side', door2); s.line('side', [(0.795, 0.925), (0.25, 1.345)], 0.005); s.line('side', [(1.02, 0.905), (1.02, 0.77), (0.84, 0.72), (0.80, 0.70)], 0.006); s.line('side', [(-1.50, 0.955), (-1.56, 0.60), (-1.66, 0.36)], 0.005)
    s.fill('side', W((1.98, 0.545), (1.98, 0.600), (-2.16, 0.600), (-2.16, 0.545)), black, 0.7, 0.8); s.fill('side', W((1.98, 0.568), (1.98, 0.577), (-2.16, 0.577), (-2.16, 0.568)), grey, 0.9, 0.35, metal=0.8)
    for xw in (1.315, -1.325):
        s.fill('side', [(xw + 0.405 * math.cos(a), 0.325 + 0.405 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 48)], h=0.35, rust=0.85, soft=0.004); s.fill('side', [(xw + 0.362 * math.cos(a), 0.325 + 0.362 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 48)], black, 0.0, 0.9)
    s.fill('side', W((1.98, 0.640), (1.98, 0.735), (1.885, 0.735), (1.885, 0.640)), (0.78, 0.33, 0.05), 0.4, 0.25, r=0.01); s.fill('side', W((-2.10, 0.66), (-2.10, 0.84), (-2.24, 0.84), (-2.24, 0.66)), (0.42, 0.03, 0.02), 0.4, 0.25, r=0.012); s.fill('side', W((1.02, 0.655), (1.02, 0.685), (0.945, 0.685), (0.945, 0.655)), (0.80, 0.36, 0.06), 0.5, 0.3, r=0.006)
    for x in (-0.115, -0.965):
        s.fill('side', W((x + 0.075, 0.792), (x + 0.075, 0.838), (x - 0.075, 0.838), (x - 0.075, 0.792)), (0.10, 0.10, 0.10), -0.8, 0.6, r=0.012)
    s.fill('side', W((2.2, 0.18), (2.2, 0.30), (-2.4, 0.30), (-2.4, 0.18)), rust=0.9, soft=0.03); s.fill('side', W((0.9, 0.22), (0.9, 0.275), (-0.95, 0.275), (-0.95, 0.22)), black, 0.1, 0.8)
    s.line('side', [(-1.53, 0.70), (-1.53, 0.80), (-1.65, 0.80), (-1.65, 0.70)], 0.005, close=True)
    s.line('side', [(2.1, 0.790), (0.9, 0.838), (-2.28, 0.862)], 0.010, 0.55, 0.96)            # the crease under the windows
    s.line('top', [(2.055, 0.0), (2.045, 0.40), (1.98, 0.70), (1.90, 0.742), (0.99, 0.742), (0.955, 0.70), (0.985, 0.0)]); s.line('top', [(-1.545, 0.0), (-1.53, 0.60), (-1.56, 0.665), (-2.215, 0.665), (-2.24, 0.60), (-2.25, 0.0)])
    s.line('top', [(1.98, 0.46), (1.02, 0.52)], 0.016, 0.9, 0.97); s.fill('top', W((1.00, 0.0), (0.985, 0.62), (0.90, 0.60), (0.92, 0.0)), black, -0.4, 0.8)
    for i in range(16):
        s.line('top', [(0.985, 0.05 + i * 0.034), (0.915, 0.05 + i * 0.034)], 0.010, 0.5, 1.6)
    s.line('top', [(0.24, 0.590), (-0.96, 0.590)], 0.016, -0.8, 0.35); s.fill('top', W((1.95, 0.70), (1.95, 0.0), (1.0, 0.0), (1.0, 0.70)), rust=0.30, soft=0.10); s.fill('top', W((0.15, 0.5), (0.15, 0.0), (-0.85, 0.0), (-0.85, 0.5)), rust=0.25, soft=0.08)
    # the face: grille between two pairs of lamps
    s.fill('front', W((-0.38, 0.505), (0.38, 0.505), (0.38, 0.725), (-0.38, 0.725)), grey, 0.6, 0.28, r=0.012, metal=0.9, both=False); s.fill('front', W((-0.365, 0.522), (0.365, 0.522), (0.365, 0.708), (-0.365, 0.708)), (0.02, 0.02, 0.022), -0.9, 0.7, r=0.006, both=False)
    for i in range(9):
        y = 0.536 + i * 0.0205; s.fill('front', W((-0.36, y), (0.36, y), (0.36, y + 0.008), (-0.36, y + 0.008)), (0.13, 0.13, 0.135), 0.1, 0.45, both=False)
    s.fill('front', W((-0.018, 0.52), (0.018, 0.52), (0.018, 0.71), (-0.018, 0.71)), grey, 0.7, 0.3, metal=0.9, both=False)
    s.fill('front', W((0.395, 0.505), (0.745, 0.505), (0.745, 0.725), (0.395, 0.725)), black, 0.1, 0.7, r=0.01); s.fill('front', W((0.405, 0.520), (0.655, 0.520), (0.655, 0.712), (0.405, 0.712)), (0.66, 0.68, 0.68), 0.6, 0.12, r=0.012, metal=0.3); s.fill('front', W((0.672, 0.520), (0.738, 0.520), (0.738, 0.712), (0.672, 0.712)), (0.80, 0.34, 0.05), 0.6, 0.18, r=0.008)
    for i in range(11):
        s.line('front', [(0.425 + i * 0.0215, 0.526), (0.425 + i * 0.0215, 0.706)], 0.004, 0.25, 0.80)
    s.fill('front', [(0.53 + 0.062 * math.cos(a), 0.616 + 0.062 * math.sin(a)) for a in np.linspace(0, 6.28, 24)], (0.50, 0.51, 0.50), 0.75, 0.08, metal=0.5); s.line('front', [(-0.80, 0.735), (0.80, 0.735)], 0.007, both=False)
    s.fill('front', W((-0.50, 0.275), (0.50, 0.275), (0.50, 0.345), (-0.50, 0.345)), black, -0.6, 0.8, r=0.01, both=False); s.fill('front', W((-0.9, 0.18), (0.9, 0.18), (0.9, 0.33), (-0.9, 0.33)), rust=0.8, soft=0.03, both=False)
    s.fill('rear', W((0.430, 0.625), (0.775, 0.625), (0.775, 0.815), (0.430, 0.815)), black, 0.2, 0.6, r=0.01)
    for a, b, c in ((0.440, 0.520, (0.62, 0.62, 0.60)), (0.528, 0.640, (0.44, 0.02, 0.015)), (0.648, 0.766, (0.72, 0.26, 0.03))):
        s.fill('rear', W((a, 0.636), (b, 0.636), (b, 0.804), (a, 0.804)), c, 0.6, 0.16, r=0.005)
    for i in range(7):
        s.line('rear', [(0.44, 0.655 + i * 0.022), (0.765, 0.655 + i * 0.022)], 0.004, 0.2, 0.75)
    s.fill('rear', W((-0.28, 0.640), (0.28, 0.640), (0.28, 0.800), (-0.28, 0.800)), black, -0.7, 0.8, r=0.01, both=False); s.line('rear', [(-0.70, 0.835), (0.70, 0.835)], 0.007, both=False); s.line('rear', [(0.41, 0.835), (0.41, 0.565), (0.0, 0.565)], 0.006); s.fill('rear', W((-0.9, 0.18), (0.9, 0.18), (0.9, 0.36), (-0.9, 0.36)), rust=0.8, soft=0.03, both=False)
    for v, y, x in (('front', 0.43, 0.0), ('rear', 0.72, 0.0)):
        plate(s, v, x, y)
    s.save('saloon')


def plate(s, view, x, y):
    s.fill(view, [(x - 0.25, y - 0.055), (x + 0.25, y - 0.055), (x + 0.25, y + 0.055), (x - 0.25, y + 0.055)], (0.86, 0.85, 0.80), 0.5, 0.4, r=0.006, both=False)
    w, h = int(0.5 * PX * 2), int(0.11 * PX * 2); im = np.zeros((h, w), np.uint8); cv2.putText(im, '4182 AF 05', (18, 72), cv2.FONT_HERSHEY_DUPLEX, 2.05, 255, 5, cv2.LINE_AA); im = im if view == 'rear' else im
    c = (uv_of(view, np.array([x - 0.25]), np.array([y + 0.055]))[0] * 4096).round().astype(int); a = im.astype(np.float32)[..., None] / 255; reg = s.col[c[1]:c[1] + h, c[0]:c[0] + w]; a = a if view == 'rear' else a[:, ::1]
    # seen from in front of the car its right is on our left: the front view's u runs the other way
    a = a[:, ::-1] if view == 'front' else a; reg *= 1 - a * 0.95


def engine(m):
    """Under the bonnet: an old four-cylinder and what hangs round it. x to the nose, z to its right."""
    c = 'carplain'; iron, alu, blk, rub, rusty = (0.17, 0.165, 0.155), (0.42, 0.41, 0.39), (0.05, 0.05, 0.052), (0.035, 0.035, 0.037), (0.24, 0.125, 0.07); red, white = (0.42, 0.05, 0.03), (0.62, 0.60, 0.52)
    m.box(c, (1.66, 0.69, 0.0), (0.62, 0.30, 0.38), 0.03, iron); m.box(c, (1.66, 0.865, 0.0), (0.60, 0.07, 0.27), 0.012, alu); m.box(c, (1.655, 0.930, 0.0), (0.55, 0.075, 0.165), 0.024, (0.10, 0.17, 0.25)); m.lathe(c, [(0.0, 0.0), (0.030, 0.0), (0.030, 0.022), (0.024, 0.028), (0.0, 0.028)], (1.83, 0.966, 0.0), 12, C=blk)
    for x in np.linspace(1.44, 1.88, 6): m.rod(c, (x, 0.905, 0.075), (x, 0.905, 0.092), 0.008, sides=6, C=alu); m.rod(c, (x, 0.905, -0.092), (x, 0.905, -0.075), 0.008, sides=6, C=alu)
    for i, x in enumerate((1.45, 1.59, 1.73, 1.87)):                          # exhaust on one side, intake on the other, a lead to every plug
        m.tube(c, [(x, 0.845, 0.13), (x, 0.850, 0.20), (x * 0.93 + 0.116, 0.80, 0.265), (x * 0.70 + 0.49, 0.70, 0.28)], 0.021, 7, rusty); m.tube(c, [(x, 0.85, -0.13), (x, 0.885, -0.19), (x * 0.6 + 0.66, 0.90, -0.25)], 0.020, 7, alu); m.tube(c, [(x, 0.885, 0.10), (x, 0.965, 0.115), (1.50 + 0.03 * i, 1.000 - 0.004 * i, 0.10), (1.38, 0.955, 0.11 + 0.012 * i)], 0.0055, 5, (0.30, 0.12, 0.02))
    m.tube(c, [(1.42, 0.70, 0.28), (1.90, 0.70, 0.28)], 0.030, 8, rusty); m.lathe(c, [(0.0, 0.0), (0.038, 0.0), (0.042, 0.05), (0.030, 0.07), (0.0, 0.072)], (1.375, 0.885, 0.13), 12, C=blk); m.box(c, (1.65, 0.895, -0.255), (0.42, 0.055, 0.075), 0.02, alu)
    m.lathe(c, [(0.0, 0.0), (0.140, 0.0), (0.146, 0.010), (0.146, 0.068), (0.138, 0.078), (0.045, 0.084), (0.018, 0.084), (0.016, 0.098), (0.0, 0.098)], (1.63, 0.925, -0.275), 22, C=blk); m.tube(c, [(1.74, 0.960, -0.34), (1.86, 0.965, -0.42), (2.02, 0.935, -0.47), (2.12, 0.90, -0.49)], 0.034, 9, rub)
    m.box(c, (2.120, 0.755, 0.0), (0.045, 0.36, 0.86), 0.006, (0.075, 0.075, 0.072)); m.box(c, (2.118, 0.945, 0.0), (0.066, 0.045, 0.86), 0.012, blk); m.lathe(c, [(0.0, 0.0), (0.030, 0.0), (0.030, 0.014), (0.0, 0.016)], (2.118, 0.968, 0.25), 12, C=alu); m.box(c, (2.080, 0.755, 0.0), (0.020, 0.33, 0.46), 0.006, blk)
    for z in np.linspace(-0.42, 0.42, 57): m.box(c, (2.096, 0.755, z), (0.004, 0.34, 0.0035), 0, (0.16, 0.155, 0.14))
    for a in np.linspace(0, 2 * math.pi, 6)[:-1]: m.box(c, (2.045, 0.755 + 0.085 * math.sin(a), 0.085 * math.cos(a)), (0.012, 0.115, 0.055), 0.004, (0.30, 0.29, 0.10), pitch=0.0, yaw=0.0)
    for y, z, r in ((0.755, 0.0, 0.050), (0.62, 0.0, 0.072), (0.80, 0.215, 0.040), (0.665, -0.215, 0.050)): m.rod(c, (1.975, y, z), (2.010, y, z), r, sides=16, C=iron)
    q = [(0.805, 0.0), (0.842, 0.205), (0.800, 0.257), (0.60, 0.075), (0.545, 0.0), (0.62, -0.250), (0.700, -0.262), (0.805, 0.0)]; m.tube(c, [(1.993, y, z) for y, z in q], 0.007, 5, rub); m.rod(c, (1.80, 0.80, 0.215), (1.97, 0.80, 0.215), 0.062, sides=14, C=alu); m.rod(c, (1.80, 0.665, -0.225), (1.97, 0.665, -0.225), 0.058, sides=12, C=iron)
    m.tube(c, [(2.09, 0.935, 0.12), (2.02, 0.965, 0.11), (1.96, 0.950, 0.07), (1.94, 0.90, 0.02)], 0.022, 9, rub); m.tube(c, [(2.10, 0.62, -0.30), (2.03, 0.60, -0.28), (1.94, 0.64, -0.12)], 0.024, 9, rub)
    m.box(c, (1.985, 0.845, 0.575), (0.235, 0.185, 0.165), 0.008, blk); m.box(c, (1.985, 0.942, 0.575), (0.238, 0.014, 0.168), 0.004, (0.20, 0.20, 0.20))
    for x, col, w in ((2.065, red, [(1.99, 0.985, 0.42), (1.86, 0.96, 0.33), (1.82, 0.84, 0.25)]), (1.905, blk, [(1.80, 0.985, 0.52), (1.62, 0.93, 0.50), (1.45, 0.90, 0.47)])): m.rod(c, (x, 0.948, 0.575), (x, 0.968, 0.575), 0.011, sides=8, C=alu); m.box(c, (x, 0.970, 0.565), (0.032, 0.014, 0.045), 0.004, col); m.tube(c, [(x, 0.970, 0.55)] + w, 0.0085, 6, col)
    m.box(c, (2.01, 0.870, -0.625), (0.150, 0.165, 0.110), 0.022, white); m.lathe(c, [(0.0, 0.0), (0.027, 0.0), (0.027, 0.020), (0.0, 0.022)], (2.01, 0.952, -0.625), 12, C=(0.04, 0.10, 0.28)); m.tube(c, [(2.05, 0.93, -0.60), (2.09, 0.965, -0.40), (2.12, 0.972, -0.10), (2.118, 0.972, 0.22)], 0.007, 5, rub)
    m.rod(c, (1.245, 0.935, -0.46), (1.310, 0.935, -0.46), 0.112, 0.100, 20, C=blk); m.rod(c, (1.310, 0.935, -0.46), (1.455, 0.935, -0.46), 0.020, sides=10, C=alu); m.box(c, (1.395, 0.978, -0.46), (0.095, 0.040, 0.045), 0.010, white)
    m.box(c, (1.2415, 0.90, 0.0), (0.010, 0.20, 1.10), 0.003, (0.15, 0.135, 0.115)); m.tube(c, [(1.27, 0.985, 0.62), (1.27, 0.995, 0.30), (1.265, 0.99, 0.0), (1.27, 0.995, -0.25)], 0.011, 6, rub); m.tube(c, [(1.27, 0.985, 0.62), (1.50, 0.965, 0.665), (1.80, 0.945, 0.665), (1.93, 0.955, 0.63)], 0.009, 6, rub)
    m.tube(c, [(1.27, 0.90, 0.24), (1.40, 0.93, 0.27), (1.55, 0.88, 0.22)], 0.013, 7, rub); m.tube(c, [(1.27, 0.90, 0.31), (1.42, 0.945, 0.34), (1.60, 0.90, 0.24)], 0.013, 7, rub); m.box(c, (2.158, 0.955, 0.0), (0.030, 0.030, 0.090), 0.006, alu)


def tools():
    """What he mends it with: a tin toolbox, a spanner, the rod that holds the bonnet up."""
    c = 'carplain'; steel = (0.40, 0.40, 0.39); red = (0.34, 0.055, 0.035)
    m = Mesh('car_toolbox'); m.box(c, (0, 0.085, 0), (0.42, 0.17, 0.20), 0.010, red); m.box(c, (0, 0.174, 0), (0.43, 0.012, 0.21), 0.004, (0.25, 0.04, 0.028)); m.box(c, (0, 0.255, -0.112), (0.42, 0.15, 0.022), 0.006, red, pitch=0.0); m.tube(c, [(-0.10, 0.330, -0.112), (-0.09, 0.365, -0.112), (0.09, 0.365, -0.112), (0.10, 0.330, -0.112)], 0.008, 7, steel)
    for i, (x, l, a) in enumerate(((-0.13, 0.24, 0.15), (-0.05, 0.20, -0.2), (0.04, 0.26, 0.05), (0.13, 0.18, 0.3))): m.rod(c, (x - l / 2 * math.sin(a), 0.190, -l / 2 * math.cos(a) * 0.6), (x + l / 2 * math.sin(a), 0.195, l / 2 * math.cos(a) * 0.6), 0.008, sides=6, C=steel if i % 2 else blk_)
    m.box(c, (0.02, 0.180, 0), (0.40, 0.012, 0.18), 0.003, (0.12, 0.11, 0.10)); B.put(m)
    m = Mesh('car_spanner'); m.box(c, (0, 0, 0), (0.012, 0.150, 0.0065), 0.0025, steel)                   # along y, held in its middle
    for y, k in ((0.088, 1), (-0.088, -1)):
        a = np.linspace(math.radians(40), math.radians(320), 15) if k > 0 else np.linspace(0, 2 * math.pi, 19); m.tube(c, [(0.015 * math.cos(t + math.pi / 2 * (1 if k > 0 else 0)) * 1.0, y + 0.015 * math.sin(t + math.pi / 2 * (1 if k > 0 else 0)) + 0.004 * k, 0) for t in a], 0.0058, 6, steel)
    B.put(m); m = Mesh('car_hoodprop'); m.rod(c, (0, 0, 0), (0, 0.78, 0), 0.0055, sides=6, C=(0.09, 0.09, 0.095)); B.put(m)


blk_ = (0.05, 0.05, 0.05)
def pickup():
    F = Field((-2.62, 0.20, -0.0125), (2.42, 1.86, 0.95)); X, Y, Z = F.X, F.Y, F.Z; crown = 0.035 * (Z / 0.8) ** 2
    low = [(2.20, 0.46), (2.26, 0.58), (2.27, 0.80), (2.235, 0.955), (2.15, 1.010), (1.60, 1.055), (1.08, 1.090), (0.6, 1.10), (-0.52, 1.10), (-0.53, 1.085), (-2.44, 1.085), (-2.475, 1.05), (-2.475, 0.60), (-2.42, 0.50), (-1.9, 0.44), (1.80, 0.42)]
    front = mirror([(0.0, 0.36), (0.74, 0.39), (0.800, 0.46), (0.832, 0.62), (0.845, 0.84), (0.835, 0.96), (0.805, 1.065), (0.78, 1.30), (0.0, 1.30)])
    planv = [(2.29, 0.0), (2.285, 0.45), (2.25, 0.66), (2.15, 0.79), (1.95, 0.835), (1.2, 0.86), (-2.40, 0.86), (-2.475, 0.83), (-2.485, 0.0), (-2.485, -0.5), (2.29, -0.5)]
    body = smax(smax(F.view(low, 'x', 'y', 0.035, 0.03, crown), F.view(front, 'z', 'y', 0.02), 0.030), F.view(planv, 'x', 'z', 0.04), 0.040)
    cab_s = [(1.20, 0.98), (1.13, 1.09), (0.60, 1.625), (0.44, 1.685), (0.0, 1.715), (-0.33, 1.700), (-0.455, 1.640), (-0.515, 1.08), (-0.515, 0.98)]
    cab_f = mirror([(0.0, 0.95), (0.82, 0.98), (0.80, 1.11), (0.665, 1.63), (0.60, 1.695), (0.0, 1.76)]); cab_p = [(1.26, 0.0), (1.22, 0.45), (1.08, 0.74), (0.85, 0.83), (-0.46, 0.83), (-0.525, 0.76), (-0.53, 0.0), (-0.53, -0.5), (1.26, -0.5)]
    cab = smax(smax(F.view(cab_s, 'x', 'y', 0.06, 0.0, 0.030 * (Z / 0.6) ** 2), F.view(cab_f, 'z', 'y', 0.05), 0.028), F.view(cab_p, 'x', 'z', 0.04), 0.04); hull = smin(body, cab, 0.012); R = 0.425
    for xw in (1.42, -1.42):
        d = np.hypot(X - xw, Y - 0.40) - R; hull = smax(hull, -np.maximum(d, 0.46 - Z), 0.006)
    sidew = [[(0.930, 1.120), (0.470, 1.585), (-0.300, 1.618), (-0.345, 1.120)]]; win = np.maximum(F.view(sidew[0], 'x', 'y', 0.035), 0.47 - Z); scr = mirror([(0.0, 1.145), (0.690, 1.145), (0.570, 1.610), (0.0, 1.628)]); back = mirror([(0.0, 1.170), (0.600, 1.170), (0.540, 1.560), (0.0, 1.575)])
    fw = np.maximum(F.view(scr, 'z', 'y', 0.04), 0.45 - X); bw = np.maximum.reduce([F.view(back, 'z', 'y', 0.04), X + 0.42, -0.60 - X]); win = np.minimum(win, np.minimum(fw, bw))
    bed = np.maximum.reduce([X + 0.565, -2.425 - X, Z - 0.755, 0.735 - Y]); arch = np.maximum.reduce([np.abs(X + 1.42) - 0.47, 0.56 - Z, Y - 0.90]); bed = np.maximum(bed, -arch)
    cavity = np.maximum.reduce([hull + 0.030, X - 1.20, -0.485 - X, 0.47 - Y]); gap = np.maximum.reduce([np.abs(X + 0.535) - 0.0125, 0.70 - Y])
    shell = np.maximum.reduce([hull, -cavity, -win, -bed, -gap])
    # the engine bay under a bonnet that opens: its outline is the one painted on the sheet
    hood_p = [(2.19, -0.5), (2.19, 0.0), (2.17, 0.45), (2.09, 0.725), (1.20, 0.745), (1.17, 0.70), (1.20, 0.0), (1.20, -0.5)]; hood = np.maximum(F.view(hood_p, 'x', 'z', 0.03), 0.90 - Y)
    well = np.maximum(np.hypot(X - 1.42, Y - 0.40) - R, 0.46 - Z); bay = np.maximum.reduce([hull + 0.028, X - 2.165, 1.235 - X, 0.50 - Y, Z - 0.720, 0.030 - well]); shell = np.maximum.reduce([shell, -bay, -np.maximum(hood, -0.050 - hull)])
    door_p = [(0.985, 1.095), (1.000, 0.70), (0.955, 0.475), (-0.385, 0.470), (-0.415, 1.10), (-0.375, 1.655), (0.500, 1.632)]; dp = np.maximum(F.view(door_p, 'x', 'y', 0.03), 0.60 - Z)
    m = Mesh('car_pickup'); P, T = surface(F, np.maximum(shell, -dp), 13500, [(hull, dp), (hull, gap), (hull, hood)]); skin(m, 'car_pickup', 'carplain_dark', F, hull, P, T, lambda c, n: wells((1.42, -1.42), 0.40, R)(c, n) | (np.abs(c[:, 0] + 0.535) < 0.02) & (n[:, 0] > 0.5)); lip(m, F, hull, door_p)
    blk = (0.09, 0.09, 0.095)
    zz = np.linspace(-0.82, 0.82, 13); arc = [2.315 - 0.10 * (abs(z) / 0.82) ** 2.6 for z in zz]
    for h0, h1, o, c in ((0.555, 0.690, 0.0, blk),):
        m.sheet('carplain', np.array([[(ax + o, h, z) for ax, z in zip(arc, zz)] for h in (h0, h1)]), c); m.sheet('carplain', np.array([[(ax + o, h1, z) for ax, z in zip(arc, zz)], [(ax - 0.14, h1, z * 0.97) for ax, z in zip(arc, zz)]]), c); m.sheet('carplain', np.array([[(ax - 0.14, h0, z * 0.97) for ax, z in zip(arc, zz)], [(ax + o, h0, z) for ax, z in zip(arc, zz)]]), c)
    for s in (-1, 1):
        m.box('carplain', (2.06, 0.622, s * 0.845), (0.34, 0.135, 0.035), 0.012, blk); m.box('carplain', (-2.52, 0.60, s * 0.52), (0.09, 0.11, 0.42), 0.015, blk); m.box('carplain', (0.93, 1.21, s * 0.955), (0.10, 0.22, 0.15), 0.03, blk); m.box('carmirror', (0.878, 1.21, s * 0.955), (0.004, 0.19, 0.125)); m.rod('carplain', (0.92, 1.10, s * 0.82), (0.93, 1.16, s * 0.90), 0.014, sides=6, C=blk); m.rod('carplain', (1.09, 1.135, s * 0.30 - 0.05), (0.84, 1.40, s * 0.30 + 0.28), 0.006, sides=5, C=blk)
        m.box('carplain', (-1.42, 0.62, s * 0.66), (0.94, 0.02, 0.18), 0.004, blk)
    m.box('carplain', (0, 0.42, 0), (4.5, 0.09, 0.80), 0.03, (0.06, 0.055, 0.05))
    for z in (-0.38, 0.38):
        m.box('carplain', (-0.3, 0.40, z), (4.4, 0.11, 0.07), 0.01, (0.07, 0.06, 0.055))
    m.rod('carplain', (-1.42, 0.40, -0.7), (-1.42, 0.40, 0.7), 0.05, sides=8, C=(0.08, 0.07, 0.065)); m.lathe('carplain', [(0.0, -0.12), (0.12, -0.08), (0.14, 0.0), (0.12, 0.08), (0.0, 0.12)], (-1.42, 0.40, 0), 12, C=(0.08, 0.07, 0.065)); m.rod('carplain', (1.42, 0.40, -0.7), (1.42, 0.40, 0.7), 0.045, sides=8, C=(0.08, 0.07, 0.065))
    for y in np.linspace(-0.62, 0.62, 9):
        m.box('carplain', (-1.49, 0.743, y), (1.84, 0.012, 0.05), 0.003, (0.42, 0.40, 0.36))
    seal(m, F, cab, scr, 'front'); seal(m, F, cab, back, 'rear')
    for xw in (1.42, -1.42):
        for s in (-1, 1):
            q = []
            for a in np.linspace(-0.12, math.pi + 0.12, 25):
                x, y = xw + R * math.cos(a), 0.40 + R * math.sin(a); t = np.linspace(0.95, 0.6, 141); d = at(F, body, np.stack([np.full_like(t, x), np.full_like(t, y), t], 1)); k = np.nonzero(d < 0)[0]; q.append([x, y, s * (t[k[0]] if len(k) else 0.80)])
            m.tube('carplain', q, 0.020, 7, blk)
    glass(m, F, cab, np.minimum(fw, bw), 420); m.box('carplain', (1.02, 1.02, 0), (0.40, 0.22, 1.44), 0.05, (0.13, 0.12, 0.115)); seats(m, 0.12, 0.55, 2, (0.20, 0.18, 0.15), 0.66); engine(m); B.put(m)
    # the bonnet: its frame underneath, hinged at the back edge (the origin)
    HB = np.array([1.215, 1.062, 0.0]); hv = np.maximum.reduce([hull, -(hull + 0.020), hood + 0.005]); m = Mesh('car_pickup_hood'); m.at(-HB); P, T = surface(F, hv, 2600, [(hull, hood + 0.005), (hull + 0.020, hood + 0.005)]); skin(m, 'car_pickup', 'carplain_dark', F, hull, P, T)
    under = lambda x, z: next(float(y) for y in np.arange(1.12, 0.90, -0.002) if at(F, hull, np.array([[x, y, abs(z)]]))[0] < 0) - 0.030; bar = lambda a, b, r=0.016, n=9: m.tube('carplain', [(x, under(x, z), z) for x, z in np.linspace(a, b, n)], r, 6, (0.30, 0.29, 0.27))
    bar((2.10, -0.60), (2.10, 0.60)); bar((1.27, -0.62), (1.27, 0.62)); bar((2.08, -0.60), (1.28, -0.64)); bar((2.08, 0.60), (1.28, 0.64)); bar((2.08, -0.30), (1.30, 0.0)); bar((2.08, 0.30), (1.30, 0.0)); B.put(m)
    m = Mesh('car_pickup_steering'); wheelring(m, (0, 0, 0), r=0.195); B.put(m)
    # the doors, hinged at their front edge: origin on the hinge
    edge = F.view(door_p, 'x', 'y', 0.03) + 0.005; dv = np.maximum.reduce([hull, -(hull + 0.052), -win, edge, 0.62 - Z]); v, f, _, _ = marching_cubes(np.pad(dv, 1, constant_values=1.0), 0.0); v = crease(F, (v - 1) * S + F.lo, [(hull, edge), (hull + 0.052, edge)])
    me = bpy.data.meshes.new('d'); me.from_pydata(v.tolist(), [], f.tolist()); ob = bpy.data.objects.new('d', me); bpy.context.collection.objects.link(ob); d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = 1900 / len(f); d.use_collapse_triangulate = True; q = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); q.calc_loop_triangles(); P = np.empty(len(q.vertices) * 3); q.vertices.foreach_get('co', P); P = P.reshape(-1, 3); T = np.empty(len(q.loop_triangles) * 3, int); q.loop_triangles.foreach_get('vertices', T); T = T.reshape(-1, 3); bpy.data.objects.remove(ob)
    H = np.array([0.985, 0.78, 0.80])
    for n, s in (('car_pickup_door_l', -1), ('car_pickup_door_r', 1)):
        m = Mesh(n); m.at(-H * [1, 1, s]); skin(m, 'car_pickup', 'carplain_dark', F, hull, P * [1, 1, s], T[:, ::s]); m.box('carplain', (-0.265, 1.010, s * 0.846), (0.15, 0.028, 0.026), 0.008, blk); m.box('carplain', (0.15, 0.86, s * 0.775), (0.62, 0.05, 0.05), 0.015, (0.16, 0.15, 0.14))
        v, f, _, _ = marching_cubes(cab + 0.013, 0.0); v = v * S + F.lo; k = at(F, np.maximum(F.view(sidew[0], 'x', 'y', 0.035), 0.47 - Z), v[f].mean(1)) < 0.012; f = f[k][::1]; u, inv = np.unique(f, return_inverse=True); vv = v[u]; ff = inv.reshape(-1, 3); g = np.zeros_like(vv); g[:, 2] = 1; g[:, 1] = 0.25
        me = bpy.data.meshes.new('g'); me.from_pydata(vv.tolist(), [], ff.tolist()); ob = bpy.data.objects.new('g', me); bpy.context.collection.objects.link(ob); d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = 60 / len(ff); q = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); q.calc_loop_triangles(); GP = np.empty(len(q.vertices) * 3); q.vertices.foreach_get('co', GP); GP = GP.reshape(-1, 3); GT = np.empty(len(q.loop_triangles) * 3, int); q.loop_triangles.foreach_get('vertices', GT); bpy.data.objects.remove(ob)
        gg = Mesh('tmp'); seal(gg, F, cab, sidew[0], 'side')
        for mat, (p_, n_, u_, t_, c_, _) in gg.parts.items():
            p_, n_, u_, c_ = p_[0 if s > 0 else 1], n_[0 if s > 0 else 1], u_[0], c_[0]; m.add(mat, p_, n_, t_[0], u_, c_[:, :3])
        m.add('carglass', GP * [1, 1, s], np.repeat([[0, 0.25, s]], len(GP), 0), GT.reshape(-1, 3), np.stack([GP[:, 0] * 0.5, 1.7 - GP[:, 1]], 1)); B.put(m)
    m = Mesh('car_pickup_bar'); r = 0.032                                 # the bar behind the cab, with its lamps
    for z in (-0.70, 0.70):
        m.tube('carplain', [(-0.70, 0.74, z), (-0.70, 1.55, z * 0.92), (-0.70, 1.72, z * 0.80), (-0.70, 1.75, z * 0.62), (-0.70, 1.75, 0)], r, 8, blk); m.tube('carplain', [(-1.45, 1.08, z * 1.07), (-0.95, 1.50, z * 0.98), (-0.72, 1.62, z * 0.88)], r * 0.8, 7, blk)
    for z in (-0.42, -0.14, 0.14, 0.42):
        m.rod('carplain', (-0.76, 1.86, z), (-0.68, 1.86, z), 0.085, 0.092, 14, C=blk); m.rod('carlamp', (-0.682, 1.86, z), (-0.676, 1.86, z), 0.080, sides=14); m.rod('carplain', (-0.70, 1.76, z), (-0.71, 1.80, z), 0.012, sides=5, C=blk)
    B.put(m)

    s = Sheet(); W = lambda *p: list(p); grey, black = (0.62, 0.62, 0.60), (0.035, 0.035, 0.038); q = np.array(Polygon(sidew[0]).buffer(0.024, join_style=1).exterior.coords); s.fill('side', q, black, 0.2, 0.75)
    s.line('side', door_p, 0.008, close=True); s.line('side', [(-0.535, 1.09), (-0.535, 0.46)], 0.022, -1.2, 0.12); s.line('side', [(2.20, 0.985), (1.10, 1.045), (-0.50, 1.055)], 0.008, 0.5, 0.96); s.line('side', [(1.16, 1.07), (1.13, 0.86), (1.02, 0.83)], 0.006); s.line('side', [(-0.56, 0.93), (-2.47, 0.93)], 0.012, 0.6, 0.95); s.line('side', [(2.2, 0.80), (-2.47, 0.80)], 0.014, 0.6, 0.94)
    s.line('side', [(-2.395, 1.08), (-2.395, 0.52)], 0.008)
    for xw in (1.42, -1.42):
        c = lambda r: [(xw + r * math.cos(a), 0.40 + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 48)]; s.fill('side', c(0.500), black, 0.7, 0.85); s.fill('side', c(0.430), (0.02, 0.02, 0.02), 0.0, 0.9); s.fill('side', c(0.56), rust=0.8, soft=0.02)
    s.fill('side', W((2.26, 0.82), (2.26, 0.955), (2.07, 0.955), (2.07, 0.82)), (0.80, 0.35, 0.05), 0.4, 0.22, r=0.01); s.fill('side', W((-2.40, 0.74), (-2.40, 0.99), (-2.47, 0.99), (-2.47, 0.74)), (0.44, 0.03, 0.02), 0.4, 0.22); s.fill('side', W((-0.18, 0.985), (-0.18, 1.035), (-0.35, 1.035), (-0.35, 0.985)), (0.06, 0.06, 0.06), -0.8, 0.6, r=0.014)
    s.fill('side', W((2.3, 0.36), (2.3, 0.53), (-2.5, 0.53), (-2.5, 0.36)), rust=0.9, soft=0.03); s.line('side', [(-0.80, 0.86), (-0.80, 1.0), (-0.96, 1.0), (-0.96, 0.86)], 0.006, close=True)
    s.line('top', [(2.19, 0.0), (2.17, 0.45), (2.09, 0.725), (1.20, 0.745), (1.17, 0.70), (1.20, 0.0)]); s.line('top', [(2.10, 0.42), (1.22, 0.52)], 0.020, 0.9, 0.97); s.fill('top', W((1.19, 0.0), (1.175, 0.66), (1.10, 0.64), (1.115, 0.0)), black, -0.4, 0.8); s.line('top', [(0.52, 0.630), (-0.42, 0.630)], 0.016, -0.8, 0.35); s.line('top', [(-0.535, 0.0), (-0.535, 0.86)], 0.022, -1.2, 0.12); s.line('top', [(-2.40, 0.86), (-2.40, 0.0)], 0.008)
    s.fill('top', W((2.0, 0.65), (2.0, 0.0), (1.2, 0.0), (1.2, 0.65)), rust=0.30, soft=0.10); s.fill('top', W((-0.6, 0.75), (-0.6, 0.0), (-2.4, 0.0), (-2.4, 0.75)), rust=0.55, soft=0.05)
    s.fill('front', W((-0.45, 0.76), (0.45, 0.76), (0.45, 0.955), (-0.45, 0.955)), (0.16, 0.16, 0.165), 0.5, 0.5, r=0.014, both=False)
    for y in (0.772, 0.832, 0.892):
        s.fill('front', W((-0.435, y), (0.435, y), (0.435, y + 0.048), (-0.435, y + 0.048)), (0.02, 0.02, 0.022), -0.9, 0.7, r=0.006, both=False)
    s.fill('front', W((-0.05, 0.835), (0.05, 0.835), (0.05, 0.885), (-0.05, 0.885)), grey, 0.8, 0.3, r=0.012, metal=0.9, both=False); s.fill('front', W((0.470, 0.765), (0.700, 0.765), (0.700, 0.952), (0.470, 0.952)), (0.66, 0.68, 0.68), 0.6, 0.12, r=0.018, metal=0.3); s.fill('front', W((0.710, 0.765), (0.80, 0.765), (0.80, 0.952), (0.710, 0.952)), (0.80, 0.34, 0.05), 0.6, 0.18, r=0.01)
    for i in range(10):
        s.line('front', [(0.487 + i * 0.0215, 0.772), (0.487 + i * 0.0215, 0.945)], 0.004, 0.25, 0.80)
    s.fill('front', [(0.585 + 0.066 * math.cos(a), 0.858 + 0.066 * math.sin(a)) for a in np.linspace(0, 6.28, 24)], (0.50, 0.51, 0.50), 0.75, 0.08, metal=0.5); s.line('front', [(-0.82, 0.968), (0.82, 0.968)], 0.008, both=False); s.fill('front', W((-0.55, 0.46), (0.55, 0.46), (0.55, 0.54), (-0.55, 0.54)), black, -0.6, 0.8, r=0.01, both=False)
    s.line('rear', [(-0.70, 1.06), (-0.70, 0.60), (0.70, 0.60), (0.70, 1.06)], 0.009, both=False); s.line('rear', [(-0.60, 0.70), (-0.60, 0.99), (0.60, 0.99), (0.60, 0.70)], 0.018, 0.55, 0.95, both=False, close=True); s.fill('rear', W((-0.11, 0.99), (0.11, 0.99), (0.11, 1.035), (-0.11, 1.035)), (0.06, 0.06, 0.06), -0.7, 0.6, r=0.01, both=False)
    for a, b, c in ((0.70, 0.80, (0.44, 0.02, 0.015)), (0.80, 0.88, (0.72, 0.26, 0.03)), (0.88, 0.95, (0.62, 0.62, 0.60))):
        s.fill('rear', W((0.725, a), (0.83, a), (0.83, b - 0.008), (0.725, b - 0.008)), c, 0.6, 0.16, r=0.005)
    s.fill('rear', W((-0.9, 0.36), (0.9, 0.36), (0.9, 0.58), (-0.9, 0.58)), rust=0.85, soft=0.03, both=False); plate(s, 'front', 0.0, 0.62); plate(s, 'rear', 0.0, 0.78)
    s.save('pickup')


saloon(); pickup(); tools(); B.save(os.path.join(OUT, 'cars.glb'))
