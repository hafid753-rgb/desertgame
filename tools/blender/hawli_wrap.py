"""Hawli / tagelmust: a wound indigo turban and a litham veil, FITTED to the
boy's actual head (replaces the old sphere-with-a-slit, which read as a
helmet and let the chin poke out).

Construction
  * the head surface is sampled by casting rays INWARD from outside along a
    spherical grid around the head centre (first hit = outer skin, so the
    eyes, mouth interior etc. never matter); the shell sits a cloth
    thickness outside that surface
  * TURBAN (above the eye line, dropping low at the back of the head): wound
    bands ~2.6 cm wide whose lower edge laps over the band beneath (a lip
    outward, a shadowed crease under it), the band line tilted and twisted
    so the wraps cross; a slightly taller crown; a brim that rolls over the
    brow
  * LITHAM (below the eye line): looser cloth that stands off the nose and
    hangs off the chin, with vertical drape folds in front
  * EYE OPENING between the two, only across the front of the face
  * crease shading is baked into vertex alpha (the toon shader's AO input);
    the shell is solidified so the opening has a real cloth edge
"""
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import daraa_tailor

BAND_W = 0.026
GAP = 0.009            # cloth standing off the skin


def _smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def build_hawli(arm, body, colors, head_scale=1.14, open_face=False, wound=None, eye_z=None):
    """wound: the full wound turban with crossing wraps (default: as
    open_face). open_face: the litham is worn LOWERED (the face shows, as in the
    owner's painting): the turban's front edge rises to the hairline and the
    opening runs from there to below the chin; the veil stays gathered
    around the neck like a scarf."""
    bw = lambda n, tail=False: arm.matrix_world @ (arm.data.bones[n].tail_local if tail else arm.data.bones[n].head_local)
    head = bw("DEF-head")
    eye = bw("DEF-eye.L")
    hc = Vector((0.0, head.y + 0.005, head.z + 0.1 * head_scale))
    ez = eye.z
    neck_y = bw("DEF-neck").y
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(body, dg)
    mw = body.matrix_world
    mwi = mw.inverted()

    n_phi, n_th = 72, 72
    phi_max = math.radians(166.0)   # down past the chin onto the neck
    grid = []
    for i in range(n_phi + 1):
        phi = 0.02 + (phi_max - 0.02) * i / n_phi
        row = []
        for j in range(n_th):
            th = 2.0 * math.pi * j / n_th
            # th = 0 faces the front (-Y)
            d = Vector((math.sin(phi) * math.sin(th), -math.sin(phi) * math.cos(th), math.cos(phi)))
            o = hc + d * 0.45
            loc, nrm, idx, dist = tree.ray_cast(mwi @ o, (mwi.to_3x3() @ -d).normalized(), 1.0)
            r = (mw @ loc - hc).length if loc is not None else 0.11 * head_scale
            row.append([phi, th, d, r])
        grid.append(row)
    # smooth the radius field a little (ears / nose tip make spikes)
    for _ in range(2):
        new = [[c[3] for c in row] for row in grid]
        for i in range(1, n_phi):
            for j in range(n_th):
                s = grid[i][j][3] * 4 + grid[i - 1][j][3] + grid[i + 1][j][3] + grid[i][j - 1][3] + grid[i][(j + 1) % n_th][3]
                new[i][j] = s / 8.0
        for i in range(n_phi + 1):
            for j in range(n_th):
                grid[i][j][3] = new[i][j]

    turban = colors["TURBAN"]
    lip_col = colors["TURBAN_LIP"]
    veil = colors["VEIL"]
    bm = bmesh.new()
    verts = []
    vcols = {}
    slit_top = ez + 0.021
    slit_bot = ez - 0.023
    if wound is None:
        wound = open_face
    if eye_z is not None and not open_face:
        # the eye slit centred on the real eyes (the eye BONES sit ~2 cm
        # lower, which left the eyes half under the brim)
        slit_top = eye_z + 0.024
        slit_bot = eye_z - 0.022
    if open_face:
        slit_top = ez + 0.094        # the hairline (the eye BONES sit ~2 cm under the eyes): the forehead and its mark show
        slit_bot = ez - 0.118        # below the chin: the veil is lowered to the neck
    for i, row in enumerate(grid):
        vrow = []
        for j, (phi, th, d, r) in enumerate(row):
            front = max(0.0, math.cos(th))           # 1 facing forward, 0 at the sides/back
            base = hc + d * r
            z = base.z
            # below the jaw the rays reach the shoulders: wrap the neck instead
            # (a snug cylinder that the veil hangs over in front)
            z_t = ez - 0.045 - 0.045 * front      # sides/back taper sooner than the chin
            if z < z_t:
                k = _smooth(z_t, z_t - 0.045, z)
                hr = Vector((base.x - hc.x, base.y - neck_y, 0.0))
                cap = 0.064 + 0.018 * front
                if hr.length > cap:
                    hr = hr.normalized() * (hr.length + (cap - hr.length) * k)
                    base = Vector((hc.x + hr.x, neck_y + hr.y, z))
            # the turban's lower edge: at the brow in front, low over the nape
            z_edge = slit_top - 0.075 * (1.0 - math.cos(th)) * 0.5
            off = GAP
            col = turban
            ao = 1.0
            if z >= z_edge and wound:
                # a WOUND turban (references: the Trarza emir's tagelmust,
                # the Saharan lineup): bulk above the brim, a full crown, and
                # wraps that CROSS over the forehead: alternate bands tilt
                # opposite ways (each lap is wound at an angle and the next
                # crosses it), so the band lines meet in an X at the front
                h = z - z_edge
                tilt = 0.022 * math.sin(th) + 0.008 * math.sin(2.0 * th + 0.7)
                ua = (h + tilt) / BAND_W
                ub = (h - tilt) / BAND_W
                fa, fb = ua % 1.0, ub % 1.0
                use_a = int(math.floor(ua)) % 2 == 0
                f = fa if use_a else fb
                off += 0.0085 * (1.0 - f) ** 1.6           # each band's lower edge laps outward
                ao = 1.0 - 0.42 * _smooth(0.6, 1.0, f)     # crease under the next lip
                if f < 0.12:
                    col = lip_col
                off += 0.009 * _smooth(0.03, 0.0, h) * front                # brim rolls over the brow
                off += 0.018 * _smooth(0.005, 0.06, h)                      # bulk of the wound cloth
                # a full, rounded crown: a dome (zero slope at the top; the
                # (1 - phi/0.9)^2 profile used for the old cap made a cone)
                off += 0.022 * max(0.0, 1.0 - (phi / 0.9) ** 2)
            elif z >= z_edge:
                u = (z - z_edge) + 0.010 * math.sin(2.0 * th + 0.7) + 0.006 * math.sin(th)
                f = (u / BAND_W) % 1.0
                off += 0.0075 * (1.0 - f) ** 1.6           # each band's lower edge laps outward
                ao = 1.0 - 0.38 * _smooth(0.62, 1.0, f)    # crease under the next lip
                if f < 0.12:
                    col = lip_col
                off += 0.007 * _smooth(0.03, 0.0, z - z_edge) * front     # brim rolls over the brow
                off += 0.012 * max(0.0, 1.0 - phi / 0.95) ** 2            # a little taller crown
            elif open_face:
                # the lowered litham: down the cheeks it drapes in diagonal
                # folds toward the chin; under the chin it is gathered round
                # the neck in twisted rolls
                col = veil
                side = 1.0 - front
                fold = math.cos(th * 7.0 + z * 55.0)
                off += 0.004 + 0.0035 * fold * (0.4 + 0.6 * side)
                ao = 1.0 - 0.28 * max(0.0, -fold)
                if z < slit_bot + 0.03:
                    roll = 0.5 + 0.5 * math.cos((slit_bot + 0.03 - z) / 0.017 * math.tau + th * 1.2)
                    off += 0.006 + 0.010 * roll
                    ao = min(ao, 0.7 + 0.3 * roll)
            else:
                col = veil
                below = _smooth(0.0, 0.11, z_edge - z)
                off += front * (0.006 + 0.022 * below)                    # stands off nose, hangs off chin
                fold = math.cos(th * 9.0 + 0.4)
                off += 0.0045 * fold * front * below
                ao = 1.0 - 0.25 * max(0.0, -fold) * front * below - 0.15 * _smooth(0.004, 0.0, z_edge - z)
            p = base + d * off
            v = bm.verts.new(p)
            vcols[v] = (col[0], col[1], col[2], ao)
            vrow.append(v)
        verts.append(vrow)
    bm.verts.ensure_lookup_table()
    for i in range(n_phi):
        for j in range(n_th):
            a, b = verts[i][j], verts[i][(j + 1) % n_th]
            c, d2 = verts[i + 1][(j + 1) % n_th], verts[i + 1][j]
            bm.faces.new((a, d2, c, b))
    # close the crown with a fan
    top_r = sum(c[3] for c in grid[0]) / len(grid[0])
    if wound:
        # the crown closes on the average of its first ring (the ring carries
        # the crown's bulk; a fixed height left a peak), lifted a little
        ring = sum((v.co for v in verts[0]), Vector()) / len(verts[0])
        top = bm.verts.new(ring + Vector((0, 0, 0.004)))
    else:
        top = bm.verts.new(hc + Vector((0, 0, top_r * math.cos(grid[0][0][0]) + GAP + 0.012)))
    vcols[top] = (turban[0], turban[1], turban[2], 1.0)
    for j in range(n_th):
        bm.faces.new((top, verts[0][j], verts[0][(j + 1) % n_th]))
    # eye opening across the front only
    kill = []
    for f in bm.faces:
        cm = f.calc_center_median()
        rel = cm - hc
        th = math.atan2(rel.x, -rel.y)
        half = math.radians(52.0)
        if open_face:
            # wider at the cheeks than at the brow and the chin (the oval of a face)
            mid_z = (slit_top + slit_bot) * 0.5
            k = 1.0 - ((cm.z - mid_z) / ((slit_top - slit_bot) * 0.5)) ** 2
            half = math.radians(50.0 + 34.0 * max(0.0, k))
        if slit_bot < cm.z < slit_top and abs(th) < half and rel.y < 0.0:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    # clean edges: snap the opening's boundary onto the brow / veil lines
    for v in bm.verts:
        if not any(e.is_boundary for e in v.link_edges):
            continue
        if abs(v.co.z - slit_top) < 0.012:
            v.co.z = slit_top
        elif abs(v.co.z - slit_bot) < 0.012:
            v.co.z = slit_bot
        elif open_face and v.co.y < hc.y:
            # the sides of the face opening follow the grid's stair steps:
            # turn each edge vertex about the head's vertical axis onto the
            # opening's half-angle at its height (a smooth oval)
            mid_z = (slit_top + slit_bot) * 0.5
            k = 1.0 - ((v.co.z - mid_z) / ((slit_top - slit_bot) * 0.5)) ** 2
            half = math.radians(50.0 + 34.0 * max(0.0, k))
            rel = v.co - hc
            r = math.hypot(rel.x, rel.y)
            sgn = 1.0 if rel.x >= 0.0 else -1.0
            v.co.x = hc.x + sgn * r * math.sin(half)
            v.co.y = hc.y - r * math.cos(half)
    bm.verts.index_update()
    keep_cols = {v.index: vcols.get(v, (turban[0], turban[1], turban[2], 1.0)) for v in bm.verts}
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # make sure normals point away from the head centre
    f0 = bm.faces[0]
    if (f0.calc_center_median() - hc).dot(f0.normal) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Hawli")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("HawliWrap", me)
    bpy.context.scene.collection.objects.link(ob)
    daraa_tailor._write_colors(ob, keep_cols)
    daraa_tailor.thicken(ob, 0.006)
    return ob
