"""A good hotel's own furniture: made beds and slept-in ones, padded headboards,
bedside tables and lamps, desks, curtains, sofas, tables under a cloth, basket
swings, the reception desk. Cloth and cushions are really let fall and blown up
(Blender's cloth, through the bpy module); wood, brass and stone are built with
kit.py. Every corner knows how much light reaches it (its colour's alpha), and
the close detail comes from small repeating textures, so a whole bed is about
four thousand triangles and no texture of its own.
A piece stands on the ground at its middle, its front towards +z; what hangs
has its top at y = 0.
Usage: python3 hotel.py tex <folder of Poly Haven texture sets>    (h_*.jpg)
       python3 hotel.py [name ...]                                  (hotel.glb)"""
import math
import os
import sys

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import kit
from kit import Book, Mesh

OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
kit.TILE.update(h_linen=0.55, h_velvet=0.55, h_walnut=1.1, h_marble=1.6, h_weave=0.62, h_rattan=0.30, h_leather=0.9, h_shade=0.5, brass=1.0, plain=1.0, gloss=1.0, irongrey=1.0, mirror=1.0)
W1 = (1.0, 1.0, 1.0)


def hexa(h, k=1.0):
    return tuple(min(1.0, int(h[i:i + 2], 16) / 255.0 * k) for i in (0, 2, 4))


LINEN, IVORY, BLUE, TEAL, COPPER = hexa('ece8de'), hexa('d9cfba'), hexa('244f66'), hexa('335f63'), hexa('a0623c')
WALNUT, BLACK, SAND = (1.0, 1.0, 1.0), hexa('24211f'), hexa('b99c74')


# --- textures ----------------------------------------------------------------------------------

def noise(n, cells, rng, octaves=4):
    """Seamless smooth noise, 0..1."""
    out = np.zeros((n, n), np.float32); amp = 1.0; tot = 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        g = rng.random((c, c)).astype(np.float32); g = np.pad(g, 2, mode='wrap')
        m = cv2.resize(g, None, fx=n / c, fy=n / c, interpolation=cv2.INTER_CUBIC); k = int(round(2 * n / c)); out += m[k:k + n, k:k + n] * amp; tot += amp; amp *= 0.5
    return np.clip(out / tot, 0, 1)


def relief(h, k):
    """A height map's normal map (OpenGL green)."""
    dx = np.roll(h, -1, 1) - np.roll(h, 1, 1); dy = np.roll(h, -1, 0) - np.roll(h, 1, 0); n = np.dstack([-dx * k, dy * k, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True); return n


def put(name, rgb=None, nor=None, alpha=None):
    t = os.path.join(OUT, 'tex')
    if rgb is not None:
        im = np.clip(rgb * 255, 0, 255).astype(np.uint8)[:, :, ::-1]
        if alpha is not None:
            cv2.imwrite(os.path.join(t, name + '_diff.png'), np.dstack([im, (alpha * 255).astype(np.uint8)]), [cv2.IMWRITE_PNG_COMPRESSION, 9])
        else:
            cv2.imwrite(os.path.join(t, name + '_diff.jpg'), im, [cv2.IMWRITE_JPEG_QUALITY, 88])
    if nor is not None:
        cv2.imwrite(os.path.join(t, name + '_nor.jpg'), np.clip((nor * 0.5 + 0.5) * 255, 0, 255).astype(np.uint8)[:, :, ::-1], [cv2.IMWRITE_JPEG_QUALITY, 90])


def textures(src):
    rng = np.random.default_rng(5); N = 512

    def get(m, f, n=N):
        return cv2.resize(cv2.imread(os.path.join(src, m, f + '.jpg')), (n, n), interpolation=cv2.INTER_AREA).astype(np.float32)[:, :, ::-1] / 255.0

    def grey(a, mean, span=1.0):                     # the weave alone, for any colour on top
        g = a.mean(2); g = (g - g.mean()) * span / max(g.mean(), 0.05) * mean + mean; return np.repeat(np.clip(g, 0, 1)[:, :, None], 3, 2)
    for name, m, mean, span in (('h_linen', 'rough_linen', 0.90, 0.9), ('h_velvet', 'velour_velvet', 0.84, 1.2)):
        put(name, grey(get(m, 'diff'), mean, span), get(m, 'nor') * 2 - 1)
    w = get('natural_walnut_veneer', 'diff'); g = w.mean(2, keepdims=True); g = (g - g.min()) / (g.max() - g.min())
    put('h_walnut', np.array([0.23, 0.135, 0.085]) + g * np.array([0.27, 0.185, 0.125]), get('natural_walnut_veneer', 'nor') * 2 - 1)
    put('h_parquet', cv2.resize(get('herringbone_parquet', 'diff', 1024), (768, 768), interpolation=cv2.INTER_AREA) * np.array([0.92, 0.86, 0.80]), get('herringbone_parquet', 'nor', 768) * 2 - 1); put('h_leather', grey(get('fabric_leather_02', 'diff'), 0.8, 1.3), get('fabric_leather_02', 'nor') * 2 - 1)
    # marble: folded noise makes the veins
    n1, n2, n3 = noise(N, 3, rng, 5), noise(N, 5, rng, 5), noise(N, 2, rng, 3)
    v = 1 - np.abs(np.sin((n1 * 3.1 + n2 * 0.9) * math.pi)) ** 0.28; v2 = 1 - np.abs(np.sin((n2 * 4.3 + n3 * 1.3) * math.pi)) ** 0.18
    m = np.array([0.90, 0.88, 0.84]) * (0.94 + 0.1 * n3[..., None]) - v[..., None] * np.array([0.50, 0.47, 0.40]) * (0.35 + 0.65 * n2[..., None]) - v2[..., None] * np.array([0.16, 0.20, 0.28]) * 0.6
    put('h_marble', np.clip(m, 0.05, 1), np.dstack([np.zeros((N, N)), np.zeros((N, N)), np.ones((N, N))]))
    # the lobby's polished tiles: four of 0.8 m, each its own cut of a warm stone, thin joints
    n = 1024; fl = np.zeros((n, n, 3), np.float32); h = np.ones((n, n), np.float32); a1, a2 = noise(n, 4, rng, 6), noise(n, 7, rng, 6)
    for i in range(2):
        for j in range(2):
            q = np.roll(np.roll(a1, i * 311 + 77, 0), j * 201 + 31, 1); r = np.roll(np.roll(a2, i * 97, 0), j * 401, 1)
            cloud = np.array([0.80, 0.735, 0.64]) * (0.93 + 0.13 * q[..., None]) * (0.985 + 0.03 * rng.random()); vein = (1 - np.abs(np.sin((q * 2.3 + r) * math.pi)) ** 0.22)[..., None]
            s = np.s_[i * 512:(i + 1) * 512, j * 512:(j + 1) * 512]; fl[s] = (cloud - vein * np.array([0.13, 0.14, 0.15]))[s]
    for k in (0, 512):
        for ax in (0, 1):
            s = [slice(None)] * 2; s[ax] = slice(k, k + 3); fl[tuple(s)] = fl[tuple(s)] * 0.45 + np.array([0.20, 0.17, 0.14]) * 0.4; h[tuple(s)] = 0
    put('h_floor', fl, relief(cv2.GaussianBlur(h, (0, 0), 0.8), 1.2))
    # the woven stuff on the runners and cushions: bands of lozenges in the tent's colours
    n = 512; y, x = np.mgrid[0:n, 0:n] / n; w = np.zeros((n, n, 3), np.float32); w[:] = hexa('1f4257')
    cream, rust, gold, dark = (np.array(hexa(c)) for c in ('e4d6b6', '9c4a2c', 'c99a4c', '1a2329'))

    def band(y0, y1, c):
        w[(y >= y0) & (y < y1)] = c

    def loz(yc, r, cells, c, inner=None):
        u = np.abs((x * cells) % 1 - 0.5) * 2; q = np.abs(y - yc) / r; w[(u + q) < 1] = c
        if inner is not None:
            w[(u + q) < 0.5] = inner
    for yc, c1, c2 in ((0.25, cream, rust), (0.75, gold, dark)):
        band(yc - 0.150, yc - 0.138, cream); band(yc + 0.138, yc + 0.150, cream); loz(yc, 0.115, 6, c1, c2); loz(yc - 0.125, 0.012, 24, gold); loz(yc + 0.125, 0.012, 24, gold)
    for yc in (0.0, 0.5, 1.0):
        band(yc - 0.045, yc + 0.045, rust); band(yc - 0.010, yc + 0.010, dark); loz(yc, 0.030, 16, cream)
    thread = 0.80 + 0.2 * np.sin(x * 2 * math.pi * 128) * np.sin(y * 2 * math.pi * 128); hh = thread + 0.4 * w.mean(2)
    put('h_weave', w * (0.86 + 0.16 * thread[..., None]) * (0.93 + 0.12 * noise(n, 8, rng)[..., None]), relief(hh.astype(np.float32), 1.6))
    # a corridor's carpet: lattice of eight-pointed stars, 1 m
    u, v3 = (x * 4) % 1 - 0.5, (y * 4) % 1 - 0.5; sq = np.maximum(np.abs(u), np.abs(v3)); di = (np.abs(u) + np.abs(v3)) / math.sqrt(2); star = np.minimum(sq, di)
    c = np.zeros((n, n, 3), np.float32); c[:] = hexa('5d2a22'); c[star < 0.33] = hexa('b98a4e'); c[star < 0.305] = hexa('3d1d1c'); c[star < 0.17] = hexa('8a3d2b'); c[star < 0.13] = hexa('caa56b'); c[star < 0.09] = hexa('4a211d')
    pile = noise(n, 64, rng, 3); put('h_carpet', c * (0.72 + 0.5 * pile[..., None]), relief(pile, 3.0))
    # open cane: strands over and under, holes between them
    n = 256; y, x = np.mgrid[0:n, 0:n] / n; k = 6; fx, fy = (x * k) % 1, (y * k) % 1; ax, ay = np.abs(fx - 0.5), np.abs(fy - 0.5); over = ((np.floor(x * k) + np.floor(y * k)) % 2) == 0
    sx, sy = ax < 0.30, ay < 0.30; hs = np.where(sx, np.sqrt(np.maximum(0, 1 - (ax / 0.30) ** 2)), 0) * np.where(over, 1.0, 0.62); ht = np.where(sy, np.sqrt(np.maximum(0, 1 - (ay / 0.30) ** 2)), 0) * np.where(over, 0.62, 1.0); hh = np.maximum(hs, ht).astype(np.float32)
    put('h_rattan', np.array(hexa('b98d57')) * (0.45 + 0.6 * hh[..., None]) * (0.85 + 0.25 * noise(n, 16, rng)[..., None]), relief(hh, 2.2), ((sx | sy) * 1.0).astype(np.float32))


# --- cloth -------------------------------------------------------------------------------------

def bl():
    import bpy
    return bpy


def solid(P, T):
    """A thing the cloth falls on (glTF axes)."""
    bpy = bl(); me = bpy.data.meshes.new('s'); me.from_pydata([(p[0], -p[2], p[1]) for p in P], [], [tuple(int(i) for i in t) for t in T]); ob = bpy.data.objects.new('s', me); bpy.context.collection.objects.link(ob)
    ob.modifiers.new('c', 'COLLISION'); ob.collision.thickness_outer = 0.006; ob.collision.cloth_friction = 12; return ob


def boxy(c, s):
    c, h = np.array(c, float), np.array(s, float) / 2; P = [c + h * [i, j, k] for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    return P, [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]]


def fresh():
    bpy = bl(); bpy.ops.wm.read_factory_settings(use_empty=True)


def cloth(P, F, solids, frames, pressure=0.0, mass=0.25, bend=1.5, tension=25.0, shrink=0.0, pins=None, own=True, gravity=1.0, damp=3.0):
    """Points and quads let go for so many frames; the points where they came to rest."""
    bpy = bl(); sc = bpy.context.scene; me = bpy.data.meshes.new('c'); me.from_pydata([(p[0], -p[2], p[1]) for p in P], [], [tuple(int(i) for i in f) for f in F]); ob = bpy.data.objects.new('c', me); bpy.context.collection.objects.link(ob)
    if pins is not None:
        vg = ob.vertex_groups.new(name='pin'); vg.add([int(i) for i in pins], 1.0, 'REPLACE')
    for s in solids:
        solid(*s)
    m = ob.modifiers.new('cloth', 'CLOTH'); st = m.settings; st.quality = 7; st.mass = mass; st.tension_stiffness = st.compression_stiffness = tension; st.shear_stiffness = tension * 0.6; st.bending_stiffness = bend; st.air_damping = damp; st.shrink_min = shrink
    st.effector_weights.gravity = gravity
    if pins is not None:
        st.vertex_group_mass = 'pin'
    if pressure:
        st.use_pressure = True; st.uniform_pressure_force = pressure
    cs = m.collision_settings; cs.use_collision = True; cs.distance_min = 0.006; cs.collision_quality = 3; cs.use_self_collision = own; cs.self_distance_min = 0.006
    m.point_cache.frame_start = 1; m.point_cache.frame_end = frames; sc.frame_end = frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data; co = np.empty(len(e.vertices) * 3, np.float32); e.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    return np.stack([co[:, 0], co[:, 2], -co[:, 1]], 1).astype(float)


def grid(w, l, nu, nv):
    """Flat sheet at y = 0: points, quads."""
    u, v = np.meshgrid(np.linspace(-w / 2, w / 2, nu), np.linspace(-l / 2, l / 2, nv)); i = np.arange(nu * nv).reshape(nv, nu)
    return np.stack([u, np.zeros_like(u), v], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)


def normals(P, T):
    n = np.zeros_like(P); f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    for k in range(3):
        np.add.at(n, T[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def thin(P, U, T, want):
    """Fewer triangles; the normals stay those of the fine shape."""
    bpy = bl(); from scipy.spatial import cKDTree
    n0 = normals(P, T); me = bpy.data.meshes.new('d'); me.from_pydata([tuple(p) for p in P], [], [tuple(int(i) for i in t) for t in T]); uv = me.uv_layers.new(name='uv'); L = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', L); uv.data.foreach_set('uv', U[L].astype(np.float32).reshape(-1))
    ob = bpy.data.objects.new('d', me); bpy.context.collection.objects.link(ob); d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = min(1.0, want / len(T)); d.use_collapse_triangulate = True; dg = bpy.context.evaluated_depsgraph_get(); m2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); m2.calc_loop_triangles()
    co = np.empty(len(m2.vertices) * 3, np.float32); m2.vertices.foreach_get('co', co); co = co.reshape(-1, 3).astype(float); uu = np.empty(len(m2.loops) * 2, np.float32); m2.uv_layers.active.data.foreach_get('uv', uu); uu = uu.reshape(-1, 2); vi = np.empty(len(m2.loops), np.int32); m2.loops.foreach_get('vertex_index', vi); lt = np.empty(len(m2.loop_triangles) * 3, np.int32); m2.loop_triangles.foreach_get('loops', lt)
    q, inv = np.unique(np.hstack([vi[lt, None].astype(np.float32), np.round(uu[lt], 4)]), axis=0, return_inverse=True); v = q[:, 0].astype(int); bpy.data.objects.remove(ob)
    d3, near = cKDTree(P).query(co[v], k=3); w = 1 / (d3 + 1e-4); N = (n0[near] * w[..., None]).sum(1); return co[v], N, q[:, 1:3].astype(float), inv.reshape(-1, 3)


def lay(m, mat, P, F, U, want, C=W1, puff=None, back=True):
    """A cloth as a thing with two sides: `puff` lifts its outside along the normal."""
    T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); n = normals(P, T); s = np.sign(n[:, 1].sum()) or 1.0; n = n * s
    if s < 0:
        T = T[:, [0, 2, 1]]
    Q = P + n * (0.003 if puff is None else puff[:, None]); p, nn, u, t = thin(Q, U, T, want); add(m, mat, p, nn, t, u, C)
    if back:
        p, nn, u, t = thin(P - n * 0.002, U, T, want // 3); add(m, mat, p, -nn, t, u, tuple(c * 0.92 for c in C))


def add(m, mat, P, N, T, U, C=W1):
    m.add(mat, P, N, T, np.asarray(U) / kit.TILE.get(mat, 1.0), C)


def cushion(w, d, h, pressure=2.2, nu=22, nv=16, frames=26, seed=1, bend=0.6, shrink=-0.03):
    """Two sheets sewn at the rim and blown up: points round the middle, quads, uv."""
    fresh(); P, F = grid(w, d, nu, nv); a, b = P[:, 0] / (w / 2), P[:, 2] / (d / 2); P[:, 0] *= np.sqrt(1 - 0.16 * b ** 4); P[:, 2] *= np.sqrt(1 - 0.16 * a ** 4); n = len(P); rim = np.zeros((nv, nu), bool); rim[[0, -1]] = True; rim[:, [0, -1]] = True; rim = rim.reshape(-1); idx = np.where(rim, np.arange(n), -1); k = n; low = []
    for i in range(n):
        if not rim[i]:
            idx[i] = k; low.append(P[i]); k += 1
    rng = np.random.default_rng(seed); A = np.vstack([P + [0, 0.012, 0] * (~rim)[:, None], np.array(low) - [0, 0.012, 0]]); A[:, 1] += rng.normal(0, 0.0015, len(A)); F2 = np.vstack([F, idx[F][:, ::-1]])
    Q = cloth(A, F2, [], frames, pressure, 0.2, bend, 18.0, shrink, None, False, 0.0); k = h / max(np.ptp(Q[:, 1]), 1e-3); Q[:, 1] = (Q[:, 1] - Q[:, 1].mean()) * k; Q -= [Q[:, 0].mean(), 0, Q[:, 2].mean()]
    U = np.vstack([P[:, [0, 2]], np.array(low)[:, [0, 2]] + [w, 0]]); return Q, F2, U


def stuffed(m, mat, cu, at, yaw=0.0, pitch=0.0, roll=0.0, want=300, C=W1, size=(1, 1, 1)):
    Q, F, U = cu; R = kit.rot(yaw, pitch, roll); P = Q * np.array(size) @ R.T + np.array(at); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); mid = P.mean(0); f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    if (f * (P[T].mean(1) - mid)).sum() < 0:
        T = T[:, [0, 2, 1]]
    p, n, u, t = thin(P, U, T, want); add(m, mat, p, n, t, u, C)


def soft_box(m, mat, c, s, r, C=W1, n=3, bulge=0.0):
    """An upholstered block: rounded edges, its faces a little full."""
    s = np.array(s, float); g = np.linspace(-1, 1, 2 * n + 1); cu = []
    for a in range(3):
        u, w = (a + 1) % 3, (a + 2) % 3
        for sg in (-1, 1):
            A, B = np.meshgrid(g, g); P = np.zeros(A.shape + (3,)); P[..., a] = sg; P[..., u] = A; P[..., w] = B; cu.append((P, a, sg))
    h = s / 2
    for P, a, sg in cu:
        q = P * h; core = np.clip(q, -(h - r), h - r); # push the grid out to the rims so that the round edge gets its lines
        t = np.sign(P) * (1 - (1 - np.abs(P)) ** 1.6); q = t * h; q[..., a] = sg * h[a]; core = np.clip(q, -(h - r), h - r); d = q - core; L = np.linalg.norm(d, axis=-1, keepdims=True); N = np.where(L > 1e-9, d / np.maximum(L, 1e-9), 0); flat = L[..., 0] < 1e-6; N[flat] = np.eye(3)[a] * sg; S = core + N * r
        if bulge:
            u, w = (a + 1) % 3, (a + 2) % 3; S[..., a] += sg * bulge * (1 - P[..., u] ** 2) * (1 - P[..., w] ** 2)
        S = S + np.array(c, float); i = np.arange(S.shape[0] * S.shape[1]).reshape(S.shape[:2]); T = np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
        u, w = (a + 1) % 3, (a + 2) % 3; uv = S[..., [u, w] if a != 1 else [0, 2]].reshape(-1, 2); add(m, mat, S.reshape(-1, 3), N.reshape(-1, 3), T, uv, C)


# --- how much light reaches each corner ---------------------------------------------------------

def shade(m, floor=True, rays=48, reach=1.2, low=0.30, wall=None):
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    V, off = [], 0; F = []
    for mat, d in m.parts.items():
        P, T = np.vstack(d[0]), np.vstack(d[3]); V.append(P); F.append(T + off); off += len(P)
    V, F = np.vstack(V), np.vstack(F); tri = V[F]
    ext = []
    if floor:
        ext.append([[-9, 0, -9], [9, 0, 9], [9, 0, -9]]); ext.append([[-9, 0, -9], [-9, 0, 9], [9, 0, 9]])
    if wall is not None:
        ext.append([[-9, -9, wall], [9, 9, wall], [9, -9, wall]]); ext.append([[-9, -9, wall], [-9, 9, wall], [9, 9, wall]])
    if ext:
        tri = np.concatenate([tri, np.array(ext, float)])
    sc = rs.EmbreeScene(); TriangleMesh(sc, tri.astype(np.float32)); k = np.arange(rays) + 0.5; ph = k * math.pi * (3 - math.sqrt(5)); z = np.sqrt(1 - k / rays * 0.98); r = np.sqrt(1 - z * z); D = np.stack([r * np.cos(ph), r * np.sin(ph), z], 1)
    for mat, d in m.parts.items():
        P, N = np.vstack(d[0]), np.vstack(d[1]); N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); a = np.where(np.abs(N[:, :1]) < 0.9, [[1.0, 0, 0]], [[0, 1.0, 0]]); s = np.cross(a, N); s /= np.linalg.norm(s, axis=1, keepdims=True); t = np.cross(N, s)
        W = D[None, :, 0:1] * s[:, None] + D[None, :, 1:2] * t[:, None] + D[None, :, 2:3] * N[:, None]; O = np.repeat((P + N * 0.004)[:, None], rays, 1); hit = sc.run(O.reshape(-1, 3).astype(np.float32), W.reshape(-1, 3).astype(np.float32), query='DISTANCE').reshape(len(P), rays); o = np.clip(hit / reach, 0, 1).mean(1); o = low + (1 - low) * o
        i = 0
        for c in d[4]:
            c[:, 3] = o[i:i + len(c)]; i += len(c)
    return m


# --- the pieces ---------------------------------------------------------------------------------

def base(m, w, l, C=BLUE):
    m.box('irongrey', (0, 0.05, 0), (w - 0.10, 0.10, l - 0.10), 0, BLACK); soft_box(m, 'h_velvet', (0, 0.21, 0), (w, 0.24, l), 0.03, C, 3, 0.004); soft_box(m, 'h_linen', (0, 0.45, 0), (w - 0.02, 0.25, l - 0.02), 0.055, tuple(c * 0.97 for c in LINEN), 3, 0.012)
    for y in (0.355, 0.545):
        m.tube('h_linen', [(x, y, z) for x, z in ring(w - 0.03, l - 0.03, 0.05)], 0.007, 4, tuple(c * 0.86 for c in LINEN))


def ring(w, l, r):
    p = []
    for k, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(4):
            a = (k + i / 3) * math.pi / 2; p.append((sx * (w / 2 - r) + math.cos(a) * r, sz * (l / 2 - r) + math.sin(a) * r))
    return p + p[:1]


W, L, TOP = 1.90, 2.05, 0.575


def quilt(P, nu, nv, seed, thick=0.034):
    """A duvet's own fullness: thick in the middle of its fields, thin at the rim."""
    rng = np.random.default_rng(seed); u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv)); e = np.minimum(np.minimum(u, 1 - u) * 7, np.minimum(v, 1 - v) * 6); e = np.clip(e, 0, 1) ** 0.5; f = np.abs(np.sin(u * 4 * math.pi)) ** 0.35 * np.abs(np.sin(v * 3 * math.pi)) ** 0.35; k = noise(64, 6, rng, 3); k = cv2.resize(k, (nu, nv)); return ((thick * (0.55 + 0.45 * f) + 0.016 * (k - 0.5)) * e + 0.003).reshape(-1)


def pillows(m, seed, spots, C=LINEN):
    for i, (w, d, h, at, yaw, pitch, roll, mat, c, want) in enumerate(spots):
        stuffed(m, mat, cushion(w, d, h, 2.6 if mat == 'h_linen' else 2.2, seed=seed + i), at, yaw, pitch, roll, want, c)


def bed_made(m):
    base(m, W, L); fresh(); w, l, nu, nv = 2.62, 1.92, 88, 64; P, F = grid(w, l, nu, nv); U = P[:, [0, 2]].copy(); P = P + [0.0, TOP + 0.05, 0.30]; rng = np.random.default_rng(3); P[:, 1] += rng.normal(0, 0.002, len(P))
    Q = cloth(P, F, [boxy((0, 0.29, 0), (W, 0.57, L)), boxy((0, -0.05, 0), (9, 0.1, 9))], 46, 0, 0.35, 3.0, 20.0); lay(m, 'h_linen', Q, F, U, 1500, LINEN, quilt(Q, nu, nv, 4))
    # the sheet turned down over it
    top = Q.reshape(nv, nu, 3); pf = quilt(Q, nu, nv, 4).reshape(nv, nu); r = 11; G = top[:r].copy(); n = normals(Q, np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]])).reshape(nv, nu, 3); n *= np.sign(n[..., 1].sum()); G = G + n[:r] * (pf[:r, :, None] + 0.008 + 0.012 * np.sin(np.linspace(0, math.pi, r))[:, None, None]); U2 = U.reshape(nv, nu, 2)[:r].reshape(-1, 2); i = np.arange(r * nu).reshape(r, nu); F2 = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4); lay(m, 'h_linen', G.reshape(-1, 3), F2, U2, 260, tuple(c * 1.03 for c in LINEN), None, False)
    # the runner across its foot
    a = np.arange(39, 52); G = top[a] + n[a] * (pf[a, :, None] + 0.010); U3 = np.stack(np.meshgrid(np.linspace(0, w, nu), np.linspace(0, 0.62, len(a))), -1).reshape(-1, 2); i = np.arange(len(a) * nu).reshape(len(a), nu); F3 = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4); lay(m, 'h_weave', G.reshape(-1, 3), F3, U3, 420, W1, None, False)
    y = TOP + 0.02; pillows(m, 11, [(0.74, 0.50, 0.20, (-0.44, y + 0.20, -0.86), 0.03, 1.12, 0.02, 'h_linen', LINEN, 300), (0.74, 0.50, 0.20, (0.44, y + 0.20, -0.87), -0.04, 1.10, -0.02, 'h_linen', LINEN, 300), (0.70, 0.46, 0.18, (-0.42, y + 0.155, -0.66), -0.05, 0.80, 0.0, 'h_linen', tuple(c * 0.98 for c in LINEN), 300), (0.70, 0.46, 0.18, (0.43, y + 0.155, -0.65), 0.07, 0.78, 0.0, 'h_linen', LINEN, 300), (0.42, 0.42, 0.15, (0.03, y + 0.175, -0.47), 0.12, 0.98, 0.0, 'h_weave', W1, 260)])


def bed_slept(m):
    """Left in a hurry: the duvet dragged off to one side, pillows anywhere."""
    base(m, W, L); fresh(); w, l, nu, nv = 2.62, 1.92, 88, 64; P, F = grid(w, l, nu, nv); U = P[:, [0, 2]].copy(); u, v = P[:, 0], P[:, 2]; a = 0.42; q = np.stack([u * 0.72, TOP + 0.20 + 0.11 * np.sin(u * 13 + v * 3.0) + 0.05 * np.sin(v * 9 + 1.0 + u * 2.0), v * 0.86], 1); R = kit.rot(a); P = q @ R.T + [0.62, 0, 0.32]
    Q = cloth(P, F, [boxy((0, 0.29, 0), (W, 0.57, L)), boxy((0, -0.05, 0), (9, 0.1, 9))], 64, 0, 0.35, 2.0, 18.0); lay(m, 'h_linen', Q, F, U, 1900, LINEN, quilt(Q, nu, nv, 8, 0.028))
    y = TOP; pillows(m, 31, [(0.74, 0.50, 0.19, (-0.46, y + 0.16, -0.80), 0.22, 0.75, 0.05, 'h_linen', LINEN, 300), (0.74, 0.50, 0.19, (0.30, y + 0.09, -0.62), -0.5, 0.08, 0.06, 'h_linen', LINEN, 300), (0.70, 0.46, 0.17, (-1.30, 0.10, 0.25), 0.9, 0.10, 0.0, 'h_linen', tuple(c * 0.94 for c in LINEN), 300), (0.42, 0.42, 0.14, (-0.35, y + 0.08, 0.30), 0.7, 0.05, 0.0, 'h_weave', W1, 260)])


def bed_bare(m):
    """Mattress and base alone, one pillow left."""
    base(m, W, L, tuple(c * 0.9 for c in BLUE)); pillows(m, 51, [(0.74, 0.50, 0.16, (0.38, TOP + 0.07, -0.70), 0.4, 0.05, 0.0, 'h_linen', tuple(c * 0.88 for c in LINEN), 300)])


def headboard(m):
    """3.7 m of walnut panels, the middle padded in channels, a brass line on top."""
    h = 2.06; m.box('h_walnut', (0, h / 2, 0.02), (3.70, h, 0.04), 0.004)
    for i in range(6):
        w = 3.70 / 6; m.box('h_walnut', (-1.85 + w * (i + 0.5), h / 2, 0.052), (w - 0.012, h - 0.02, 0.026), 0.004)
    n = 9; w = 2.20 / n
    for i in range(n):                                          # each channel a bellied column
        c = -1.10 + w * (i + 0.5); g = np.linspace(-1, 1, 9); y = np.concatenate([[0.30, 0.312, 0.34], np.linspace(0.42, 1.40, 4), [1.48, 1.508, 1.52]]); e = np.array([0, .55, .9, 1, 1, 1, 1, .9, .55, 0]); G = np.array([[[c + x * w * 0.496, yy, 0.07 + 0.055 * (1 - abs(x) ** 2.6) ** 0.5 * k] for x in g] for yy, k in zip(y, e)]); m.sheet('h_velvet', G[::-1], BLUE)
    m.box('brass', (0, h + 0.006, 0.035), (3.70, 0.012, 0.075), 0.002)
    for x in (-1.12, 1.12):
        m.box('brass', (x, 0.91, 0.075), (0.012, 1.26, 0.03), 0.002)
    for s in (-1, 1):                                           # reading lamps
        m.rod('brass', (s * 1.30, 1.22, 0.06), (s * 1.30, 1.22, 0.085), 0.034, sides=12); m.tube('brass', [(s * 1.30, 1.22, 0.085), (s * 1.30, 1.26, 0.13), (s * 1.26, 1.32, 0.19), (s * 1.20, 1.33, 0.23)], 0.006, 5); m.rod('brass', (s * 1.20, 1.335, 0.20), (s * 1.17, 1.29, 0.31), 0.018, 0.024, 10)


def nightstand(m):
    m.box('h_walnut', (0, 0.33, 0), (0.58, 0.34, 0.44), 0.008); m.box('h_marble', (0, 0.51, 0.003), (0.60, 0.022, 0.46), 0.004)
    for y in (0.245, 0.410):
        m.box('h_walnut', (0, y, 0.222), (0.545, 0.150, 0.016), 0.004, (1.12, 1.10, 1.08)); m.box('brass', (0, y + 0.062, 0.236), (0.20, 0.010, 0.014), 0.002)
    for x in (-0.25, 0.25):
        for z in (-0.18, 0.18):
            m.rod('brass', (x, 0, z), (x, 0.165, z), 0.009, 0.013, 8)


def lamp_table(m):
    m.lathe('h_marble', [(0.0, 0.0), (0.085, 0.0), (0.088, 0.012), (0.082, 0.026), (0.03, 0.032)], sides=18); m.lathe('plain', [(0.030, 0.030), (0.062, 0.055), (0.088, 0.105), (0.092, 0.150), (0.074, 0.200), (0.038, 0.240), (0.020, 0.262), (0.022, 0.275), (0.012, 0.280)], sides=20, C=COPPER); m.rod('brass', (0, 0.275, 0), (0, 0.36, 0), 0.008, sides=8)
    m.lathe('h_shade', [(0.185, 0.315), (0.150, 0.555)], sides=24, C=IVORY); m.lathe('h_shade', [(0.147, 0.553), (0.182, 0.317)], sides=24, C=tuple(c * 0.9 for c in IVORY))
    for r, y in ((0.186, 0.315), (0.151, 0.555)):
        m.tube('brass', [(math.cos(a) * r, y, math.sin(a) * r) for a in np.linspace(0, 2 * math.pi, 25)], 0.003, 4)


def desk(m):
    """A wall desk 2.5 m long, the bar's cupboard under its left end."""
    m.box('h_walnut', (0, 0.755, 0), (2.50, 0.045, 0.55), 0.006); m.box('h_walnut', (0.38, 0.675, 0.01), (1.62, 0.115, 0.50), 0.004, (0.92, 0.92, 0.92)); m.box('h_walnut', (-0.86, 0.40, 0.0), (0.70, 0.665, 0.52), 0.006); m.box('irongrey', (-0.86, 0.035, -0.01), (0.66, 0.07, 0.46), 0, BLACK)
    for x in (-1.03, -0.69):
        m.box('h_walnut', (x, 0.40, 0.268), (0.336, 0.63, 0.018), 0.004, (1.10, 1.08, 1.06))
    for x in (-0.885, -0.835):
        m.box('brass', (x, 0.44, 0.283), (0.010, 0.24, 0.014), 0.002)
    for x in (0.0, 0.40, 0.80):
        m.box('h_walnut', (x + 0.02, 0.675, 0.262), (0.385, 0.098, 0.016), 0.004, (1.10, 1.08, 1.06)); m.box('brass', (x + 0.02, 0.694, 0.276), (0.13, 0.009, 0.012), 0.002)
    for z in (-0.22, 0.22):
        m.box('irongrey', (1.20, 0.366, z), (0.035, 0.732, 0.035), 0.003, BLACK)
    m.box('irongrey', (1.20, 0.05, 0), (0.030, 0.030, 0.44), 0.002, BLACK); m.box('h_leather', (0.42, 0.781, 0.04), (0.62, 0.006, 0.38), 0.002, hexa('6b3d25'))


def mirror(m):
    """Round, 0.94 m, hung on the wall (z = 0) by its middle."""
    r = 0.47; k = np.linspace(0, 2 * math.pi, 41); m.add('mirror', [(0, 0, 0.022)] + [(math.cos(a) * r, math.sin(a) * r, 0.022) for a in k], [(0, 0, 1)] * 42, [[0, i, i + 1] for i in range(1, 41)], [(0, 0)] * 42); m.tube('brass', [(math.cos(a) * r, math.sin(a) * r, 0.018) for a in k], 0.016, 8)


def curtain(m, w=0.95, h=3.14, folds=8, seed=2, drop=0.0, C=SAND):
    """Drawn aside: a bunch of deep folds under a rail, a hem that swings out."""
    rng = np.random.default_rng(seed); nu, nv = folds * 6 + 1, 11; ph = rng.uniform(-0.5, 0.5, folds + 2); am = rng.uniform(0.75, 1.2, folds + 2); G = np.zeros((nv, nu, 3)); U = np.zeros((nv, nu, 2))
    for i in range(nv):
        t = i / (nv - 1); tie = math.exp(-((t - 0.52) / 0.30) ** 2) * 0.10
        for j in range(nu):
            s = j / (nu - 1); f = s * folds; k = int(min(f, folds - 1)); fr = f - k; a = am[k] * (1 - fr) + am[k + 1] * fr; x = (s - 0.5) * w * (1.0 - tie + 0.10 * t * t); z = 0.055 * a * math.sin(f * 2 * math.pi + ph[k] * t * 1.2) * (0.62 + 0.55 * t) * (1 - tie * 0.45) + 0.02 * math.sin(3 * t + s * 2); y = -t * h - drop * (s ** 2) * (1 - t) ** 2
            G[i, j] = [x + 0.014 * math.cos(f * 2 * math.pi) * t, y, z]; U[i, j] = [s * w * 2.4, t * h]
    m.sheet('h_linen', G, C, both=True, U=U.reshape(-1, 2) / kit.TILE['h_linen'])


def rail(m):
    m.rod('irongrey', (-1.60, 0, 0), (1.60, 0, 0), 0.014, sides=8, C=BLACK)
    for x in (-1.62, 1.62):
        m.lathe('brass', [(0.0, -0.022), (0.024, -0.01), (0.024, 0.01), (0.0, 0.022)], (x, 0, 0), 10)


def screen(m):
    """A television on the wall (z = 0), hung by its middle."""
    m.box('plain', (0, 0, 0.035), (1.24, 0.71, 0.028), 0.006, BLACK); m.box('gloss', (0, 0.004, 0.0505), (1.205, 0.675, 0.004), 0.0, hexa('0d0f12')); m.box('plain', (0, 0, 0.012), (0.42, 0.30, 0.024), 0.0, BLACK)


def monitor(m):
    m.box('plain', (0, 0.315, 0.0), (0.54, 0.325, 0.022), 0.006, BLACK); m.box('gloss', (0, 0.318, 0.0125), (0.515, 0.295, 0.004), 0.0, hexa('0d0f12')); m.box('plain', (0, 0.12, -0.03), (0.05, 0.20, 0.02), 0.004, BLACK); m.box('plain', (0, 0.008, -0.02), (0.22, 0.016, 0.17), 0.004, BLACK)
    m.box('plain', (0, 0.012, 0.24), (0.43, 0.022, 0.135), 0.004, hexa('38383a'))
    for r in range(4):
        m.box('plain', (0, 0.0245, 0.195 + r * 0.030), (0.40, 0.006, 0.024), 0.001, hexa('57585a'))


def sofa(m, w=2.50, C=TEAL):
    """Three seats, loose cushions, brass sleds."""
    d = 0.94; soft_box(m, 'h_velvet', (0, 0.235, 0.02), (w, 0.20, d - 0.06), 0.035, C, 3); soft_box(m, 'h_velvet', (0, 0.53, -d / 2 + 0.115), (w, 0.62, 0.23), 0.07, C, 3, 0.006)
    for s in (-1, 1):
        soft_box(m, 'h_velvet', (s * (w / 2 - 0.105), 0.43, 0.02), (0.21, 0.42, d - 0.06), 0.065, C, 3, 0.006)
        for z in (-0.33, 0.35):
            m.box('brass', (s * (w / 2 - 0.16), 0.068, z), (0.05, 0.135, 0.028), 0.003)
        m.box('brass', (s * (w / 2 - 0.16), 0.008, 0.01), (0.05, 0.016, 0.72), 0.003)
    k = (w - 0.44) / 3; seat = cushion(k * 1.03, 0.70, 0.20, 3.0, 20, 18, 24, 3, 2.0); back = cushion(k * 1.0, 0.50, 0.21, 2.8, 20, 16, 24, 5, 1.4)
    for i in (-1, 0, 1):
        stuffed(m, 'h_velvet', seat, (i * k, 0.415, 0.10), 0, 0, 0, 330, tuple(c * 1.05 for c in C)); stuffed(m, 'h_velvet', back, (i * k, 0.70, -0.20), 0.02 * i, 1.32, 0, 300, tuple(c * 1.02 for c in C))
    for x, y, c in ((-w / 2 + 0.40, 0.25, 7), (w / 2 - 0.42, -0.3, 9)):
        stuffed(m, 'h_weave', cushion(0.44, 0.44, 0.15, 2.4, 16, 16, 24, c), (x, 0.70, 0.02), y, 1.12, 0.1, 230)


def counter(m, w=7.0):
    """The reception: a fluted walnut front between a brass kick and a marble top that runs down both ends."""
    d = 1.15; m.box('h_marble', (0, 1.075, 0), (w, 0.05, d), 0.004)
    for s in (-1, 1):
        m.box('h_marble', (s * (w / 2 - 0.03), 0.525, 0), (0.06, 1.05, d), 0.004)
    m.box('h_walnut', (0, 0.565, 0.02), (w - 0.12, 0.97, d - 0.16), 0.0, (0.8, 0.8, 0.8)); m.box('brass', (0, 0.045, d / 2 - 0.09), (w - 0.12, 0.09, 0.02), 0.002); n = 62; k = (w - 0.12) / n
    for i in range(n):
        x = -(w - 0.12) / 2 + k * (i + 0.5); a = np.linspace(0, math.pi, 6); P, N, T, U = [], [], [], []
        for y in (0.09, 1.05):
            for q in a:
                P.append((x + math.cos(q) * k * 0.47, y, d / 2 - 0.062 + math.sin(q) * k * 0.47)); N.append((math.cos(q), 0, math.sin(q))); U.append((i * 0.31 + q * k * 0.5, y))
        for j in range(5):
            T += [[j, j + 1, j + 7], [j, j + 7, j + 6]]
        add(m, 'h_walnut', P, N, T, U, (1.08, 1.05, 1.02) if i % 2 else (0.98, 0.97, 0.96))
    m.box('h_walnut', (0, 0.74, -d / 2 + 0.24), (w - 0.14, 0.035, 0.44), 0.003)


def pendant(m, lit=False):
    """Hung from y = 0: a rod, a brass cap and a blown glass globe."""
    m.rod('brass', (0, 0, 0), (0, -0.60, 0), 0.005, sides=6); m.lathe('brass', [(0.0, -0.600), (0.030, -0.602), (0.046, -0.640), (0.048, -0.690)], sides=14); s = 0.105; m.lathe('h_bulb' if lit else 'gloss', [(s * math.sin(a), -0.775 - s * math.cos(a)) for a in np.linspace(0.02, math.pi - 0.45, 9)], sides=16, C=hexa('fff0d2') if lit else hexa('8d8778'))


def table_laid(m):
    """A square table under a white cloth."""
    fresh(); s = 0.92; nu = nv = 60; P, F = grid(1.62, 1.62, nu, nv); U = P[:, [0, 2]].copy(); P = P + [0, 0.80, 0]; rng = np.random.default_rng(1); P[:, 1] += rng.normal(0, 0.002, len(P)); Q = cloth(P, F, [boxy((0, 0.755, 0), (s, 0.045, s))], 44, 0, 0.3, 0.35, 15.0); lay(m, 'h_linen', Q, F, U, 1150, LINEN)
    m.rod('irongrey', (0, 0.02, 0), (0, 0.74, 0), 0.040, sides=10, C=BLACK); m.lathe('irongrey', [(0.27, 0.0), (0.275, 0.012), (0.24, 0.024), (0.04, 0.05)], sides=18, C=BLACK)


def table_stone(m):
    """The terrace's: a pale stone top on one foot."""
    m.box('h_marble', (0, 0.745, 0), (1.40, 0.034, 0.84), 0.008); m.box('irongrey', (0, 0.715, 0), (0.62, 0.02, 0.42), 0.002, BLACK)
    for x in (-0.30, 0.30):
        m.box('irongrey', (x, 0.37, 0), (0.06, 0.70, 0.06), 0.004, BLACK); m.box('irongrey', (x, 0.012, 0), (0.07, 0.024, 0.62), 0.004, BLACK)


def chair_cane(m):
    """The terrace's woven chair: a cane shell on black legs, a seat pad."""
    nu, nv = 15, 8; G = np.zeros((nv, nu, 3)); U = np.zeros((nv, nu, 2))
    for i in range(nv):
        t = i / (nv - 1)
        for j in range(nu):
            a = (j / (nu - 1) - 0.5) * math.pi * 1.16; top = 0.41 + 0.40 * (0.62 + 0.38 * math.cos(a)); r = 0.255 + 0.035 * t; G[i, j] = [math.sin(a) * r * 1.06, 0.41 + (top - 0.41) * t, -math.cos(a) * (r + 0.02 * t) + 0.02]; U[i, j] = [a * 0.27, (top - 0.41) * t]
    m.sheet('h_rattan', G, W1, both=True, U=U.reshape(-1, 2) / kit.TILE['h_rattan'], thick=0.012); m.tube('irongrey', [tuple(p) for p in G[-1]], 0.012, 6, BLACK); m.tube('irongrey', [tuple(p) for p in G[0]], 0.011, 6, BLACK)
    k = np.linspace(0, 2 * math.pi, 21); r = 0.262; m.tube('irongrey', [(math.sin(a) * r, 0.405, -math.cos(a) * r + 0.02) for a in k], 0.012, 6, BLACK); pad = cushion(0.50, 0.50, 0.075, 2.0, 16, 16, 22, 4); Q, F, U0 = pad; q = Q.copy(); s = np.hypot(q[:, 0], q[:, 2]); m1 = np.maximum(np.abs(q[:, 0]), np.abs(q[:, 2])); f = np.where(s > 1e-6, m1 / np.maximum(s, 1e-6), 1); q[:, 0] *= f; q[:, 2] *= f; stuffed(m, 'h_linen', (q, F, U0), (0, 0.445, 0.02), 0, 0, 0, 220, hexa('c9bda2'))
    for x, z in ((-0.20, 0.20), (0.20, 0.20), (-0.19, -0.17), (0.19, -0.17)):
        m.rod('irongrey', (x, 0.40, z), (x * 1.18, 0.0, z * 1.22), 0.012, 0.010, 7, C=BLACK)


def swing(m):
    """A basket of cane hung by one rope from y = 0, a deep cushion in it."""
    H = 1.32; cy = -1.62; nu, nv = 21, 13; G = np.zeros((nv, nu, 3)); U = np.zeros((nv, nu, 2)); rim = []

    def egg(a, b):                                              # a: round the upright axis from the back, b: 0 bottom .. pi top
        r = 0.52 * math.sin(b) * (1.0 + 0.10 * math.cos(b)); return np.array([math.sin(a) * r, cy - math.cos(b) * H / 2, -math.cos(a) * r * 0.98])
    for i in range(nv):
        b = 0.10 + (math.pi - 0.20) * i / (nv - 1); w = 0.5 * math.pi + 0.55 * abs(math.cos(b)) ** 1.5 + (0.62 if b < 0.9 else 0.0) * (1 - b / 0.9)
        for j in range(nu):
            a = (j / (nu - 1) * 2 - 1) * w; G[i, j] = egg(a, b); U[i, j] = [a * 0.45, b * 0.62]
    m.sheet('h_rattan', G, W1, both=True, U=U.reshape(-1, 2) / kit.TILE['h_rattan'], thick=0.016)
    loop = [tuple(G[i, 0]) for i in range(nv)] + [tuple(G[-1, j]) for j in range(1, nu)] + [tuple(G[i, -1]) for i in range(nv - 2, -1, -1)] + [tuple(G[0, j]) for j in range(nu - 2, -1, -1)]; m.tube('h_rope', loop, 0.017, 6, hexa('8f6a3e'))
    for k in range(1, 6):
        a = (k / 6 * 2 - 1) * math.pi * 0.5; m.tube('h_rope', [tuple(egg(a, b) * [1.015, 1, 1.015]) for b in np.linspace(0.12, math.pi - 0.12, 9)], 0.010, 5, hexa('8f6a3e'))
    m.tube('h_rope', [(0, cy + H / 2 - 0.02, 0), (0, cy + H / 2 + 0.10, 0), (0, -0.02, 0)], 0.014, 6, hexa('b7a27a')); m.lathe('brass', [(0.0, 0.0), (0.045, -0.002), (0.045, -0.014), (0.012, -0.03)], sides=12)
    pad = cushion(0.80, 0.72, 0.18, 2.6, 18, 16, 24, 6, 1.2); stuffed(m, 'h_linen', pad, (0, cy - 0.40, 0.02), 0, 0.06, 0, 300, hexa('d8ccb0')); pad = cushion(0.74, 0.58, 0.18, 2.6, 18, 16, 24, 8, 1.0); stuffed(m, 'h_linen', pad, (0, cy - 0.06, -0.33), 0, 1.36, 0, 280, hexa('d8ccb0')); stuffed(m, 'h_weave', cushion(0.40, 0.40, 0.14, 2.4, 14, 14, 22, 9), (0.14, cy - 0.12, -0.16), 0.3, 1.1, 0.1, 220)


def trough(m, w=2.6, d=0.75, h=0.72):
    """A long black planter, a rolled rim, earth in it."""
    for z in (-1, 1):
        m.box('plain', (0, h / 2, z * (d / 2 - 0.02)), (w, h, 0.04), 0.008, BLACK)
    for x in (-1, 1):
        m.box('plain', (x * (w / 2 - 0.02), h / 2, 0), (0.04, h, d - 0.08), 0.008, BLACK)
    for z in (-1, 1):
        m.box('plain', (0, h - 0.02, z * (d / 2 - 0.005)), (w + 0.03, 0.045, 0.05), 0.012, hexa('2e2a27'))
    for x in (-1, 1):
        m.box('plain', (x * (w / 2 - 0.005), h - 0.02, 0), (0.05, 0.045, d), 0.012, hexa('2e2a27'))
    rng = np.random.default_rng(3); nu, nv = 15, 6; G = np.array([[[(j / (nu - 1) - 0.5) * (w - 0.06), h - 0.075 + rng.uniform(-0.02, 0.025), (i / (nv - 1) - 0.5) * (d - 0.06)] for j in range(nu)] for i in range(nv)]); m.sheet('plain', G, hexa('5a4634'))


def trolley(m):
    """The porter's birdcage: brass hoops over a carpeted deck."""
    for s in (-1, 1):
        m.tube('brass', [(-0.50, 0.24, s * 0.27), (-0.50, 1.35, s * 0.27)] + [(-0.50 + 0.30 * (1 - math.cos(a)), 1.35 + 0.42 * math.sin(a), s * 0.27) for a in np.linspace(0.2, math.pi / 2, 6)] + [(0.50 - 0.30 * (1 - math.cos(a)), 1.35 + 0.42 * math.sin(a), s * 0.27) for a in np.linspace(math.pi / 2, 0.2, 6)] + [(0.50, 1.35, s * 0.27), (0.50, 0.24, s * 0.27)], 0.016, 8)
    m.tube('brass', [(0, 1.77, -0.27), (0, 1.77, 0.27)], 0.014, 8)
    for x in (-0.5, 0.5):
        for y in (0.62,):
            m.tube('brass', [(x, y, -0.27), (x, y, 0.27)], 0.010, 6)
    soft_box(m, 'h_velvet', (0, 0.235, 0), (1.12, 0.05, 0.62), 0.02, hexa('6b2a24'), 3); m.box('brass', (0, 0.205, 0), (1.14, 0.03, 0.64), 0.006)
    for x in (-0.43, 0.43):
        for z in (-0.23, 0.23):
            m.rod('irongrey', (x, 0.085, z - 0.018), (x, 0.085, z + 0.018), 0.085, sides=14, C=BLACK); m.rod('brass', (x, 0.12, z), (x, 0.20, z), 0.018, sides=8)


def rack(m):
    """A folding stand for a suitcase."""
    for z in (-0.20, 0.20):
        for s in (-1, 1):
            m.box('h_walnut', (0, 0.25, z), (0.032, 0.64, 0.022), 0.003, roll=s * 0.72)
    for x in (-0.21, 0.21):
        m.rod('h_walnut', (x, 0.49, -0.23), (x, 0.49, 0.23), 0.014, sides=8); m.rod('h_walnut', (x * 1.02, 0.02, -0.22), (x * 1.02, 0.02, 0.22), 0.011, sides=8)
    for z in (-0.14, 0.0, 0.14):
        m.box('h_leather', (0, 0.497, z), (0.44, 0.005, 0.045), 0.001, BLACK)


def setting(m, broken=False):
    """One place at table: plate, bowl, glass, knife and fork, a folded napkin."""
    P = [(0.0, 0.002), (0.075, 0.002), (0.085, 0.006), (0.128, 0.020), (0.130, 0.023), (0.086, 0.010), (0.0, 0.007)]; m.lathe('gloss', P, sides=22, C=hexa('ece8df')); m.lathe('gloss', [(0.0, 0.010), (0.045, 0.010), (0.075, 0.045), (0.078, 0.047), (0.050, 0.018), (0.0, 0.015)], sides=20, C=hexa('e4dfd2'))
    m.lathe('gloss', [(0.032, 0.0), (0.030, 0.003), (0.005, 0.008), (0.005, 0.075), (0.028, 0.100), (0.036, 0.140), (0.032, 0.185)], (0.17, 0, -0.13), 14, hexa('9fb0ae'))
    for x in (-0.165, 0.160):
        m.box('steel', (x, 0.004, 0.0), (0.016, 0.004, 0.20), 0.001, hexa('b9b9b4'))
    m.box('h_linen', (-0.225, 0.008, 0.0), (0.09, 0.014, 0.19), 0.004, hexa('c8b48e'))


def pouf(m):
    m.lathe('h_leather', [(0.0, 0.0), (0.24, 0.0), (0.285, 0.05), (0.305, 0.15), (0.295, 0.27), (0.25, 0.34), (0.12, 0.372), (0.0, 0.378)], sides=20, C=hexa('9a5a2e'))
    for k in range(10):
        a = k * math.pi / 5; m.tube('h_leather', [(math.cos(a) * r, y, math.sin(a) * r) for r, y in ((0.03, 0.380), (0.13, 0.374), (0.252, 0.343), (0.298, 0.27), (0.308, 0.15), (0.288, 0.05))], 0.005, 4, hexa('d9b26a'))


def rug(m, w=2.9, d=2.0, mat='h_weave', C=W1):
    nu, nv = 21, 15; rng = np.random.default_rng(6); k = cv2.resize(noise(32, 4, rng, 2), (nu, nv)); G = np.array([[[(j / (nu - 1) - 0.5) * w, 0.010 + 0.016 * max(0, k[i, j] - 0.45) + (0.05 if (i, j) in ((0, 0), (0, 1), (1, 0)) else 0), (i / (nv - 1) - 0.5) * d] for j in range(nu)] for i in range(nv)]); U = np.array([[[j / (nu - 1) * w * 0.62, i / (nv - 1) * d * 0.62] for j in range(nu)] for i in range(nv)]); m.sheet(mat, G, C, U=U.reshape(-1, 2) / kit.TILE[mat])
    for s in (-1, 1):                                           # its fringe
        m.sheet('h_linen', np.array([[[s * (w / 2 + 0.07 * t), 0.012 - 0.006 * t, (i / 14 - 0.5) * d] for t in (0, 1)] for i in range(15)]), hexa('d9c9a6'))


def sconce(m):
    m.box('brass', (0, 0, 0.012), (0.09, 0.26, 0.024), 0.004); m.rod('h_bulb', (0, -0.10, 0.075), (0, 0.10, 0.075), 0.042, sides=14, C=hexa('ffe9c4'))
    for y in (-0.112, 0.112):
        m.rod('brass', (0, y - 0.012, 0.075), (0, y + 0.012, 0.075), 0.050, sides=14)
    m.box('brass', (0, 0, 0.045), (0.02, 0.03, 0.06), 0.002)


def blot(m):
    """The soft shade a thing leaves on the floor: one square metre."""
    m.add('h_blot', [(-0.5, 0, -0.5), (0.5, 0, -0.5), (0.5, 0, 0.5), (-0.5, 0, 0.5)], [(0, 1, 0)] * 4, [[0, 1, 2], [0, 2, 3]], [(0, 0), (1, 0), (1, 1), (0, 1)])


def door_leaf(m, w=0.98, h=2.28, C=W1):
    """A room's door: walnut with a brass lever and its card lock; hung on x = 0, the corridor's side +z."""
    m.box('h_walnut', (w / 2, h / 2, 0), (w, h, 0.045), 0.003, C)
    for s in (-1, 1):
        for x0, x1, y0, y1 in ((0.14, w - 0.14, 0.22, 0.95), (0.14, w - 0.14, 1.08, h - 0.16)):
            for a, b in (((x0, y0), (x1, y0)), ((x0, y1), (x1, y1)), ((x0, y0), (x0, y1)), ((x1, y0), (x1, y1))):
                m.box('brass', ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, s * 0.0235), (abs(b[0] - a[0]) + 0.008, abs(b[1] - a[1]) + 0.008, 0.004))
        m.box('irongrey', (w - 0.075, 1.04, s * 0.028), (0.055, 0.21, 0.014), 0.003, BLACK); m.rod('brass', (w - 0.075, 1.0, s * 0.03), (w - 0.075, 1.0, s * 0.07), 0.009, sides=8); m.rod('brass', (w - 0.075, 1.0, s * 0.068), (w - 0.205, 1.0, s * 0.068), 0.009, sides=8)


ALL = {
    'h_bed': (bed_made, {}), 'h_bed_slept': (bed_slept, {}), 'h_bed_bare': (bed_bare, {}), 'h_headboard': (headboard, {'wall': -0.001}), 'h_nightstand': (nightstand, {}), 'h_lamp': (lamp_table, {}), 'h_desk': (desk, {}),
    'h_mirror': (mirror, {'floor': False}), 'h_curtain': (curtain, {'floor': False}), 'h_curtain_torn': (lambda m: curtain(m, 0.80, 2.86, 6, 5, 0.75), {'floor': False}), 'h_rail': (rail, {'floor': False}), 'h_screen': (screen, {'floor': False}), 'h_monitor': (monitor, {}),
    'h_sofa': (sofa, {}), 'h_sofa_two': (lambda m: sofa(m, 1.75, hexa('8f7f66')), {}), 'h_counter': (counter, {}), 'h_pendant': (pendant, {'floor': False}), 'h_pendant_lit': (lambda m: pendant(m, True), {'floor': False}), 'h_table_laid': (table_laid, {}), 'h_table_stone': (table_stone, {}), 'h_chair_cane': (chair_cane, {}),
    'h_swing': (swing, {'floor': False}), 'h_trough': (trough, {}), 'h_trolley': (trolley, {}), 'h_rack': (rack, {}), 'h_setting': (setting, {}), 'h_pouf': (pouf, {}), 'h_rug': (rug, {}), 'h_sconce': (sconce, {'floor': False}), 'h_door': (door_leaf, {'floor': False}), 'h_blot': (blot, {'floor': False}),
}


def make(k):
    f, o = ALL[k]; m = Mesh(k); f(m); return shade(m, **o)


def main():
    if sys.argv[1:2] == ['tex']:
        return textures(sys.argv[2])
    from multiprocessing import get_context
    B = Book(); want = [k for k in ALL if len(sys.argv) < 2 or k in sys.argv[1:]]
    with get_context('fork').Pool(4) as p:                       # (each worker its own Blender)
        for m in p.imap(make, want, 1):
            B.put(m)
    B.save(os.path.join(OUT, 'hotel.glb' if len(sys.argv) < 2 else 'hotel_part.glb'))


main()
