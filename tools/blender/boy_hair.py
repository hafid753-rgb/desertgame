"""The boy's hair: long, untidy, dark locks escaping the turban, after the
owner's painting (game/art/boy/source): hair falls around the face past the
jaw, a few strands cross the forehead and the scarred eye.

Real-time hair is built from clumps (cards/ribbons), not strands; in this
cel style the clumps are solid tapered ribbons with the ink outline, which
reads like the painting's sketched hair lines. Each lock:
  * a ROOT just under the turban's edge (the hairline ring the hawli leaves
    open: forehead fringe, temples, sides, nape)
  * a PATH grown downward under gravity, hugging the head: every step is
    pushed back out to the head's surface (rays toward the head centre) plus
    a small stand-off, with a little seeded wander so no two locks match
  * a RIBBON along the path lying flat on the head (width across the path,
    in the surface's tangent plane), twisting slightly and tapering from
    root to a wisp; thickness by a solidify
  * colour: near-black brown, a touch lighter toward the tips (sun-faded),
    darker at the root (ambient occlusion in vertex alpha)
Lengths stop at the jaw in front and at the nape behind, so the head bone
alone carries them (no clipping into the robe when the head turns).
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import daraa_tailor

ROOT_COL = (0.022, 0.012, 0.008)
TIP_COL = (0.075, 0.042, 0.024)
STANDOFF = 0.006


def _head_tree(body):
    dg = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(body, dg), body.matrix_world


def _surface(tree, mw, hc, p):
    """Point on the head's outer surface along the ray from p toward hc."""
    mwi = mw.inverted()
    d = (hc - p).normalized()
    o = p - d * 0.3
    loc, n, _i, _d = tree.ray_cast(mwi @ o, (mwi.to_3x3() @ d).normalized(), 1.0)
    if loc is None:
        return None, None
    return mw @ loc, (mw.to_3x3() @ n).normalized()


def _lock(tree, mw, hc, root_dir, length, rng, fall_bias, neck_y, sweep=0.0, wave=0.25):
    """Grow one strand from the surface point in direction root_dir from hc.
    sweep: sideways drift (+ = toward the boy's left) for the first half
    (fringe strands cross the brow); wave: amplitude of the sideways S-curve."""
    p, n = _surface(tree, mw, hc, hc + root_dir * 0.4)
    if p is None:
        return None
    pts = [p + n * STANDOFF]
    nrms = [n]
    steps = 14
    seg = length / steps
    freq = rng.uniform(0.6, 1.3)
    phase = rng.uniform(0.0, math.tau)
    for k in range(steps):
        q = pts[-1]
        t = k / steps
        out = Vector((q.x - hc.x, q.y - hc.y, 0.0))
        out = out.normalized() if out.length > 1e-5 else Vector((0, 0, 0))
        lateral = Vector((0, 0, 1)).cross(out).normalized() if out.length > 0.5 else Vector((1, 0, 0))
        sw = sweep * max(0.0, 1.0 - t * 1.6)
        step = Vector((0, 0, -1)) * (1.0 - min(0.8, abs(sw))) + out * fall_bias * (1.0 - t * 0.7) \
            + lateral * (wave * math.sin(phase + t * math.tau * freq) + sw)
        q2 = q + step.normalized() * seg
        s, sn = _surface(tree, mw, Vector((hc.x, neck_y if q2.z < hc.z - 0.1 else hc.y, max(q2.z, hc.z - 0.2))), q2 + out * 0.2)
        if s is not None and (q2 - s).dot(sn) < STANDOFF:
            q2 = s + sn * STANDOFF
            nrms.append(sn)
        else:
            nrms.append(nrms[-1])
        pts.append(q2)
    return pts, nrms


def _ribbon(bm, vcols, pts, nrms, width, twist, rng):
    rows = []
    n = len(pts)
    for i, p in enumerate(pts):
        t = i / (n - 1)
        fwd = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        side = fwd.cross(nrms[i]).normalized()
        ang = twist * t
        side = (side * math.cos(ang) + nrms[i] * math.sin(ang)).normalized()
        w = width * (1.0 - t) ** 1.3 + 0.0008
        col = [ROOT_COL[c] + (TIP_COL[c] - ROOT_COL[c]) * t for c in range(3)]
        ao = 0.55 + 0.45 * min(1.0, t * 2.0)
        a = bm.verts.new(p - side * w * 0.5)
        b = bm.verts.new(p + side * w * 0.5)
        vcols[a] = (col[0], col[1], col[2], ao)
        vcols[b] = (col[0], col[1], col[2], ao)
        rows.append((a, b))
    for i in range(n - 1):
        a, b = rows[i]
        c, d = rows[i + 1]
        bm.faces.new((a, b, d, c))


def build_hair(arm, body, brow_z, eye_z, seed=11):
    """brow_z: the turban's front edge (hairline); eye_z: eye centres."""
    rng = random.Random(seed)
    bw = lambda nme: arm.matrix_world @ arm.data.bones[nme].head_local
    head = bw("DEF-head")
    neck_y = bw("DEF-neck").y
    hc = Vector((0.0, head.y + 0.005, eye_z + 0.02))
    tree, mw = _head_tree(body)
    bm = bmesh.new()
    vcols = {}

    def dir_at(th_deg, z):
        th = math.radians(th_deg)
        d = Vector((math.sin(th), -math.cos(th), 0.0)) * 0.8 + Vector((0, 0, (z - hc.z) * 6.0))
        return d.normalized()

    # clumps: (angle from the front in degrees, root height, length, outward
    # fall, sweep across the brow); each clump is 2-3 thin strands
    specs = []
    # fringe: loose strands from under the brim sweeping across the brow,
    # one toward the scarred eye (as in the painting)
    specs += [(-6.0, brow_z - 0.003, 0.075, 0.04, 0.9), (8.0, brow_z - 0.003, 0.09, 0.04, -1.1), (20.0, brow_z - 0.005, 0.08, 0.05, -0.6)]
    # framing clumps at the temples, falling in front of the ears to the jaw
    for s_ in (-1.0, 1.0):
        for k, th in enumerate((38.0, 48.0, 58.0, 68.0)):
            specs.append((s_ * th, brow_z - 0.010 - 0.006 * k, 0.12 + 0.014 * k, 0.10, 0.0))
    # sides and back: the turban's edge drops toward the nape
    for th in range(78, 181, 11):
        for s_ in (-1.0, 1.0):
            if th >= 180 and s_ > 0:
                continue
            drop = 0.045 * (1.0 - math.cos(math.radians(th))) * 0.5
            specs.append((s_ * th, brow_z - 0.015 - drop, 0.10 + rng.uniform(0.0, 0.035), 0.16, 0.0))
    made = 0
    for th, z, length, fall, sweep in specs:
        th += rng.uniform(-3.0, 3.0)
        for strand in range(rng.choice((2, 3))):
            d = dir_at(th + rng.uniform(-2.5, 2.5), z + rng.uniform(-0.004, 0.004))
            got = _lock(tree, mw, hc, d, length * rng.uniform(0.8, 1.15), rng, fall, neck_y,
                        sweep * (1.0 if th > 0 else -1.0) if sweep else 0.0, rng.uniform(0.15, 0.35))
            if got is None:
                continue
            _ribbon(bm, vcols, got[0], got[1], rng.uniform(0.004, 0.008), rng.uniform(-0.8, 0.8), rng)
            made += 1
    bm.verts.index_update()
    keep = {v.index: vcols[v] for v in bm.verts}
    me = bpy.data.meshes.new("Hair")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Hair", me)
    bpy.context.scene.collection.objects.link(ob)
    daraa_tailor._write_colors(ob, keep)
    daraa_tailor.thicken(ob, 0.0025)
    print("HAIR strands %d, tris %d" % (made, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
    return ob
