"""The boy's face, from the owner's painting (game/art/boy/source).

Camera projection painting: the painted face (tools/art/face_paint.py:
levelled, straightened, canvas patches filled, alpha-feathered oval) is laid
onto the head from the front, and the head is first reshaped so its features
sit where the painting has them. Two steps:

1. Landmark warp (thin-plate spline; F. L. Bookstein, "Principal warps",
   IEEE PAMI 1989, the standard tool for morphing between landmark sets).
   Source landmarks are measured on the Mannyquin head (eye centres from the
   eye bones; nose tip, mouth crease and chin from rays cast at the outer
   surface along the midline). Targets are the painting's landmarks mapped
   onto the face plane with ONE scale (S metres per texture unit) anchored at
   the eyes' midpoint, so the painting's proportions are kept exactly.
   Fixed anchors (crown, temples, jaw angles, neck) keep the warp local. The
   displacement acts in the frontal plane (x, z), weighted toward the front
   of the head; the eyeballs move with their sockets.
2. Projection: every front-facing head vertex (and the eyeballs, which carry
   the painted eyes, the open one and the scarred squint) gets the UV of its
   frontal position in the painting; those faces take the "face" material
   (toon shading over the painting, game/shaders/toon_face.gdshader). The
   texture's alpha fades the painting into the body's skin colour, which is
   matched to the painting.
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
META_PATH = os.path.join(ROOT, "game/art/boy/face_paint.json")
## metres on the face per texture unit (fitted: fit_scale)
S = 0.2


def load_meta():
    with open(META_PATH) as f:
        return json.load(f)


def _bw(arm, n):
    return arm.matrix_world @ arm.data.bones[n].head_local


def _tree(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(ob, dg), ob.matrix_world


def _front_y(tree, mw, x, z):
    """Outer surface depth (world y; the face looks toward -y) at (x, z)."""
    mwi = mw.inverted()
    o = mwi @ Vector((x, -0.6, z))
    d = (mwi.to_3x3() @ Vector((0, 1, 0))).normalized()
    loc, _n, _i, _d = tree.ray_cast(o, d, 2.0)
    return (mw @ loc).y if loc is not None else None


def _eye_centres(eyes):
    """Visible eye centres: the eyeball meshes' centroids per side (the eye
    bones sit ~2 cm lower and well inside the eyeballs)."""
    pts = [o.matrix_world @ v.co for o in eyes for v in o.data.vertices]
    r = [p for p in pts if p.x < 0.0]
    l = [p for p in pts if p.x >= 0.0]
    c = lambda q: sum(q, Vector()) / max(1, len(q))
    return c(r), c(l)


def source_landmarks(arm, body, eyes):
    tree, mw = _tree(body)
    er, el = _eye_centres(eyes)
    ez = (er.z + el.z) * 0.5
    prof = []
    z = ez + 0.03
    while z > ez - 0.16:
        y = _front_y(tree, mw, 0.0, z)
        if y is not None:
            prof.append((z, y))
        z -= 0.0015
    # nose tip: the most forward point just below the eyes
    nose = min((p for p in prof if ez - 0.05 < p[0] < ez + 0.01), key=lambda p: p[1])
    # below the nose: the mouth crease is the deepest point, the chin the
    # most forward point below that
    below = [p for p in prof if p[0] < nose[0] - 0.012]
    mouth = max((p for p in below if p[0] > nose[0] - 0.07), key=lambda p: p[1])
    chin = min((p for p in below if p[0] < mouth[0] - 0.01), key=lambda p: p[1])
    # mouth corners: across the mouth line, where the lip surface turns back
    corner = 0.021
    ys = [(x, _front_y(tree, mw, x, mouth[0])) for x in np.linspace(0.0, 0.045, 46)]
    base = ys[0][1]
    for x, y in ys[1:]:
        if y is not None and base is not None and y - base > 0.012:
            corner = x
            break
    return {
        "eye_r": (er.x, er.z), "eye_l": (el.x, el.z), "nose": (0.0, nose[0]),
        "mouth_r": (-corner, mouth[0]), "mouth_l": (corner, mouth[0]), "chin": (0.0, chin[0]),
        "_ez": ez, "_nose_y": nose[1], "_chin_y": chin[1],
    }


NAMES = ["eye_r", "eye_l", "nose", "mouth_r", "mouth_l", "chin"]


def fit_scale(meta, src):
    """S (metres per texture unit) by least squares: the painting's landmarks,
    scaled about the eyes' midpoint, land as close as possible to the head's
    own, so the warp moves the head as little as it can while the
    painting's proportions are kept exactly:
        S = sum (p_i - p0) . (q_i - q0) / sum |q_i - q0|^2
    (q: texture, with v flipped to point up like z)."""
    lm = meta["landmarks_uv"]
    u0 = (lm["eye_r"][0] + lm["eye_l"][0]) * 0.5
    v0 = (lm["eye_r"][1] + lm["eye_l"][1]) * 0.5
    num = den = 0.0
    for n in NAMES:
        q = (lm[n][0] - u0, -(lm[n][1] - v0))
        p = (src[n][0], src[n][1] - src["_ez"])
        num += p[0] * q[0] + p[1] * q[1]
        den += q[0] * q[0] + q[1] * q[1]
    return num / den


def target_landmarks(meta, src):
    global S
    S = fit_scale(meta, src)
    lm = meta["landmarks_uv"]
    u0 = (lm["eye_r"][0] + lm["eye_l"][0]) * 0.5
    v0 = (lm["eye_r"][1] + lm["eye_l"][1]) * 0.5
    ez = src["_ez"]
    print("FACE scale S = %.3f m per texture unit (eye-to-chin %.1f cm)" % (S, (lm["chin"][1] - v0) * S * 100.0))
    to3 = lambda uv: ((uv[0] - u0) * S, ez - (uv[1] - v0) * S)
    # the image's viewer-left is the boy's right (-x): u grows with +x
    return {n: to3(lm[n]) for n in ("eye_r", "eye_l", "nose", "mouth_r", "mouth_l", "chin")}, (u0, v0, ez)


def _tps_solve(P, D):
    n = len(P)
    K = np.zeros((n, n))
    for i in range(n):
        for j in range(n):
            r = np.linalg.norm(P[i] - P[j])
            K[i, j] = r * r * math.log(r) if r > 1e-9 else 0.0
    Pm = np.hstack([np.ones((n, 1)), P])
    A = np.zeros((n + 3, n + 3))
    A[:n, :n] = K
    A[:n, n:] = Pm
    A[n:, :n] = Pm.T
    b = np.zeros((n + 3, 2))
    b[:n] = D
    sol = np.linalg.solve(A + np.eye(n + 3) * 1e-9, b)
    return sol[:n], sol[n:]


def _tps_eval(P, W, A, q):
    r = np.linalg.norm(P - q, axis=1)
    U = np.where(r > 1e-9, r * r * np.log(np.maximum(r, 1e-12)), 0.0)
    return A[0] + A[1] * q[0] + A[2] * q[1] + U @ W


def warp_face(arm, body, eyes, meta):
    src = source_landmarks(arm, body, eyes)
    tgt, frame = target_landmarks(meta, src)
    names = NAMES
    ez = src["_ez"]
    head = _bw(arm, "DEF-head")
    neck = _bw(arm, "DEF-neck")
    # anchors: the warp stays on the face
    anchors = [(0.0, ez + 0.13), (-0.075, ez + 0.06), (0.075, ez + 0.06), (-0.085, ez - 0.02), (0.085, ez - 0.02),
               (-0.07, ez - 0.10), (0.07, ez - 0.10), (0.0, neck.z - 0.04), (-0.045, neck.z - 0.03), (0.045, neck.z - 0.03)]
    P = np.array([src[n] for n in names] + anchors, dtype=float)
    Q = np.array([tgt[n] for n in names] + anchors, dtype=float)
    W, A = _tps_solve(P, Q - P)
    hy = head.y

    def front_weight(p):
        # front of the head (the face looks toward -y): full on the face,
        # none from the ears back; none below the neck
        f = min(1.0, max(0.0, (hy + 0.005 - p.y) / 0.05))
        f = f * f * (3 - 2 * f)
        g = min(1.0, max(0.0, (p.z - (neck.z - 0.06)) / 0.06))
        return f * g * g * (3 - 2 * g)

    moved = 0.0
    for ob in [body] + eyes:
        mw = ob.matrix_world
        mwi = mw.inverted()
        is_eye = ob in eyes
        for v in ob.data.vertices:
            p = mw @ v.co
            w = 1.0 if is_eye else front_weight(p)
            if w <= 0.0:
                continue
            d = _tps_eval(P, W, A, np.array([p.x, p.z])) * w
            np_ = Vector((p.x + d[0], p.y, p.z + d[1]))
            moved = max(moved, (np_ - p).length)
            v.co = mwi @ np_
        ob.data.update()
    print("FACE warp: max displacement %.1f mm" % (moved * 1000.0))
    for n in names:
        print("  %-8s src (%.4f, %.4f) -> tgt (%.4f, %.4f)" % (n, src[n][0], src[n][1], tgt[n][0], tgt[n][1]))
    return frame


def project(body, eyes, meta, frame, skin):
    u0, v0, ez = frame
    oval = meta["oval_uv"]
    # the material only names the surface: the game binds the painting itself
    # (BoyModel: toon_face.gdshader + face_paint.png), so no copy is embedded
    mat = bpy.data.materials.get("face") or bpy.data.materials.new("face")
    uv_of = lambda p: (u0 + p.x / S, 1.0 - (v0 - (p.z - ez) / S))     # glTF/Godot UV: v flipped by the exporter

    def inside(p, grow=1.08):
        u = u0 + p.x / S
        v = v0 - (p.z - ez) / S
        return ((u - oval["cx"]) / oval["ax"]) ** 2 + ((v - oval["cy"]) / oval["ay"]) ** 2 < grow * grow

    # body: the face polygons take the face material and projected UVs
    me = body.data
    if "face" not in [m.name for m in me.materials if m]:
        me.materials.append(mat)
    fi = [m.name for m in me.materials].index("face")
    uvl = me.uv_layers.active or me.uv_layers.new(name="UVMap")
    mw = body.matrix_world
    nm = mw.to_3x3().inverted().transposed()
    count = 0
    for poly in me.polygons:
        c = mw @ poly.center
        n = (nm @ poly.normal).normalized()
        if n.y > -0.12 or not inside(c):
            continue
        poly.material_index = fi
        count += 1
        for li in poly.loop_indices:
            p = mw @ me.vertices[me.loops[li].vertex_index].co
            uvl.data[li].uv = uv_of(p)
    # eyeballs carry the painted eyes
    for ob in eyes:
        ob.data.materials.clear()
        ob.data.materials.append(mat)
        uvl = ob.data.uv_layers.active or ob.data.uv_layers.new(name="UVMap")
        mw2 = ob.matrix_world
        for poly in ob.data.polygons:
            for li in poly.loop_indices:
                p = mw2 @ ob.data.vertices[ob.data.loops[li].vertex_index].co
                uvl.data[li].uv = uv_of(p)
    print("FACE projected onto %d body polygons + %d eye meshes" % (count, len(eyes)))
