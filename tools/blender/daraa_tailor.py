"""Tailored daraa (boy v3): a long coat / poncho cut, lofted around the body
instead of a cloth-simulated sheet.

The flat cloth-sim sheet read as a flat card with spiky hems. This builds the
garment the way a trench coat or a poncho is cut, then styles it as a daraa:

  body    rings lofted from the neckline to the ankle. Each ring is a soft
          superellipse fitted to the torso/legs (arms excluded) plus ease,
          flaring A-line below the chest so it hangs and never pinches at
          the waist. Folds are radial waves whose depth grows toward the
          hem (and break the hem line). The sides are open from the hips
          down (the daraa's open sides), with the serwal showing.
  sleeves wide bell sleeves lofted along upper arm -> forearm, sagging
          below the arm like the daraa's broad side panels, open at the wrist
  styling V-neck, gold embroidery on the neckline, the big chest pocket,
          piping on the slits, hem bands; fold AO baked into vertex alpha
          (the toon shader reads it), fold crests a little lighter
  cloth   solidified to a real thickness (inner shell darker)

Weights: the body panel takes body weights with the arm bones removed (no
armpit tearing), the hem is calmed toward the hips; the sleeves are weighted
along their own bone chain.
"""
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.kdtree import KDTree

N_THETA = 128
HEM_Z = 0.15
SLIT_Z = 0.66          # side slits open below this height
NECK_RX, NECK_RY = 0.078, 0.072


def _bw(arm, name, tail=False):
    b = arm.data.bones[name]
    return arm.matrix_world @ (b.tail_local if tail else b.head_local)


def _torso_profile(body):
    """Per-height (z) extents of the torso and legs, arms and hands excluded."""
    vg = {g.index: g.name for g in body.vertex_groups}
    slabs = {}
    for v in body.data.vertices:
        w = sum(g.weight for g in v.groups if any(k in vg[g.group] for k in ("arm", "hand", "f_", "thumb", "palm")))
        if w > 0.25:
            continue
        p = body.matrix_world @ v.co
        k = int(round(p.z / 0.025))
        s = slabs.setdefault(k, [9.0, -9.0, 9.0, -9.0])
        s[0] = min(s[0], p.x); s[1] = max(s[1], p.x); s[2] = min(s[2], p.y); s[3] = max(s[3], p.y)

    def at(z):
        k = z / 0.025
        k0 = int(math.floor(k))
        out = []
        for kk in (k0, k0 + 1):
            # nearest existing slab
            d = 0
            while kk + d not in slabs and kk - d not in slabs and d < 20:
                d += 1
            out.append(slabs.get(kk + d) or slabs.get(kk - d))
        t = k - k0
        a, b = out
        return [a[i] * (1 - t) + b[i] * t for i in range(4)]
    return at


def _smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _rings(arm, body):
    """Ring parameters top -> bottom: (z, rx, ry, cy)."""
    prof = _torso_profile(body)
    neck = _bw(arm, "DEF-neck")
    sh = _bw(arm, "DEF-upper_arm.L")
    top = neck.z + 0.025
    zs = []
    z = top
    while z > HEM_Z:
        zs.append(z)
        z -= 0.018 if z > 1.05 else 0.022
    zs.append(HEM_Z)
    rings = []
    chest_z = 1.06
    for z in zs:
        x0, x1, y0, y1 = prof(z)
        rx = max(abs(x0), abs(x1)) + 0.035
        ry = (y1 - y0) * 0.5 + 0.035
        cy = (y1 + y0) * 0.5
        if z > sh.z - 0.02:
            # neckline to shoulder slope: a gentle curve from the collar out
            k = _smoothstep(top, sh.z - 0.02, z)     # 0 at the collar, 1 at the shoulder
            rx = NECK_RX + (max(rx, sh.x + 0.05) - NECK_RX) * math.sin(k * math.pi * 0.5)
            ry = NECK_RY + (max(ry, 0.115) - NECK_RY) * math.sin(k * math.pi * 0.5)
            cy = neck.y + (cy - neck.y) * k
        elif z > chest_z:
            rx = max(rx, sh.x + 0.05)
            ry = max(ry, 0.12)
        else:
            s = (chest_z - z) / (chest_z - HEM_Z)
            rx = max(rx, sh.x + 0.05 + 0.14 * s ** 1.15)
            ry = max(ry, 0.125 + 0.1 * s ** 1.1)
        rings.append([z, rx, ry, cy])
    # measurements are noisy slab extents: smooth them along the height
    # (otherwise every slab shows as a horizontal ridge)
    for _ in range(6):
        sm = [r[:] for r in rings]
        for i in range(1, len(rings) - 1):
            if rings[i][0] > sh.z:
                continue
            for c in (1, 2, 3):
                sm[i][c] = 0.25 * rings[i - 1][c] + 0.5 * rings[i][c] + 0.25 * rings[i + 1][c]
        rings = sm
    # a robe hangs: below the shoulders it never gets narrower going down
    for i in range(1, len(rings)):
        if rings[i][0] < sh.z - 0.05:
            rings[i][1] = max(rings[i][1], rings[i - 1][1])
            rings[i][2] = max(rings[i][2], rings[i - 1][2])
    return rings


def _superellipse(theta, rx, ry, n=2.4):
    c, s = math.cos(theta), math.sin(theta)
    x = rx * math.copysign(abs(c) ** (2.0 / n), c)
    y = ry * math.copysign(abs(s) ** (2.0 / n), s)
    return x, y


def _fold(theta, z, s):
    """Fold field: radial offset (m) and a crest term in [-1, 1]."""
    w = 0.6 * math.sin(9 * theta + 1.3 + 1.8 * z) + 0.4 * math.sin(5 * theta + 0.4 - 2.5 * z) \
        + 0.18 * math.sin(17 * theta + 2.0)
    amp = 0.04 * s ** 0.9
    return amp * w, w


def build_body(arm, body, colors):
    """colors: dict of named sRGB colours (DARAA, SHADE, GOLD)."""
    rings = _rings(arm, body)
    neck = _bw(arm, "DEF-neck")
    chest = _bw(arm, "DEF-spine.003")
    chest_z = 1.14   # folds begin just under the arms
    bm = bmesh.new()
    grid = []
    info = {}      # vert -> (theta, z, crest, s)
    nr = len(rings)
    for j, (z, rx, ry, cy) in enumerate(rings):
        s = max(0.0, (chest_z - z) / (chest_z - HEM_Z))
        row = []
        for i in range(N_THETA):
            th = 2 * math.pi * i / N_THETA
            x, y = _superellipse(th, rx, ry)
            df, crest = _fold(th, z, s)
            r = math.hypot(x, y) + 1e-6
            x += x / r * df
            y += y / r * df
            v = bm.verts.new((x, y + cy, z))
            info[v] = (th, z, crest, s)
            row.append(v)
        grid.append(row)
    slit_cols = set()
    for i in range(N_THETA):
        th = 2 * math.pi * (i + 0.5) / N_THETA
        if abs(math.cos(th)) > math.cos(math.pi / N_THETA * 1.01):
            slit_cols.add(i)
    for j in range(nr - 1):
        for i in range(N_THETA):
            if i in slit_cols and rings[j][0] < SLIT_Z:
                continue
            a, b = grid[j][i], grid[j][(i + 1) % N_THETA]
            c, d = grid[j + 1][(i + 1) % N_THETA], grid[j + 1][i]
            bm.faces.new((a, d, c, b))
    # V-neck at the front (-y)
    v_top = neck.z + 0.03
    v_bot = chest.z - 0.07
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y < neck.y and v_bot < c.z < v_top:
            half = 0.012 + 0.07 * (c.z - v_bot) / (v_top - v_bot)
            if abs(c.x) < half:
                kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # the deleted faces leave a stair-stepped edge: slide the V's boundary
    # vertices onto the V line so the neckline is a clean cut
    for v in bm.verts:
        if v.is_boundary and v.co.y < neck.y and v_bot - 0.03 < v.co.z < v_top + 0.01:
            half = 0.012 + 0.07 * max(0.0, (v.co.z - v_bot)) / (v_top - v_bot)
            if abs(v.co.x) < half + 0.03:
                v.co.x = math.copysign(half, v.co.x if abs(v.co.x) > 1e-4 else 1.0)
    _outward(bm, lambda v: Vector((v.co.x, v.co.y - neck.y, 0.0)))
    _clear_body(bm, body, 0.016)

    D, SH, G = colors["DARAA"], colors["SHADE"], colors["GOLD"]
    pz0, pz1 = chest.z - 0.2, chest.z - 0.06

    def paint(v):
        th, z, crest, s = info.get(v, (0, v.co.z, 0, 0))
        p = v.co
        front = p.y < neck.y
        col = D
        # neckline embroidery
        if front and v_bot - 0.02 < p.z < v_top + 0.01:
            half = 0.012 + 0.07 * (p.z - v_bot) / (v_top - v_bot)
            if abs(abs(p.x) - half) < 0.016:
                col = G
        # the big chest pocket on the wearer's left (+x)
        if front and 0.035 < p.x < 0.16 and pz0 < p.z < pz1:
            u = (p.x - 0.035) / 0.125
            w = (p.z - pz0) / (pz1 - pz0)
            edge = min(u, 1 - u, w, 1 - w) < 0.1
            tri = abs((u * 4) % 1.0 - 0.5) * 2 > w * 1.6 and w < 0.55
            if edge or tri:
                col = G
        if p.z < HEM_Z + 0.045 and p.z > HEM_Z + 0.03:
            col = G
        # piping along the side slits
        if p.z < SLIT_Z and abs(math.cos(th)) > 0.995:
            col = G
        # fold shading: crests lighter, valleys darker + baked AO in alpha
        k = 0.5 + 0.5 * crest
        tone = 0.9 + 0.12 * k if s > 0 else 1.0
        ao = 1.0 - (1.0 - k) * 0.55 * min(1.0, s * 1.6)
        base = col if col is G else (D[0] * tone, D[1] * tone, D[2] * tone, 1.0)
        if col is D and v.normal.z < -0.5:
            base = SH
        return (base[0], base[1], base[2], ao)
    me = bpy.data.meshes.new("DaraaBody")
    vcols = {v.index: paint(v) for v in bm.verts}
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Daraa", me)
    bpy.context.scene.collection.objects.link(ob)
    _write_colors(ob, vcols)
    return ob


def build_sleeve(arm, side, colors):
    sx = 1.0 if side == "L" else -1.0
    a = _bw(arm, "DEF-upper_arm." + side)
    e = _bw(arm, "DEF-forearm." + side)
    w = _bw(arm, "DEF-forearm." + side, True)
    start = a + Vector((-0.04 * sx, 0, 0.0))
    end = w + (w - e).normalized() * 0.03
    pts, rad, bones = [], [], []
    n = 18
    for k in range(n + 1):
        t = k / n
        if t < 0.5:
            p = start.lerp(e, t / 0.5)
        else:
            p = e.lerp(end, (t - 0.5) / 0.5)
        pts.append(p)
        rad.append(0.07 + 0.012 * t + 0.085 * _smoothstep(0.35, 1.0, t) ** 1.3)
        bones.append(t)
    bm = bmesh.new()
    rows = []
    M = 28
    info = {}
    D, G = colors["DARAA"], colors["GOLD"]
    for k, p in enumerate(pts):
        d = (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized()
        up = Vector((0, 0, 1))
        u = d.cross(up).normalized()
        if u.length < 0.5:
            u = Vector((0, 1, 0))
        v = u.cross(d).normalized()
        r = rad[k]
        # the bell sags below the arm (world down) like the daraa's panels
        sag = Vector((0, 0, -1)) * (r - rad[0]) * 0.55
        row = []
        for i in range(M):
            ph = 2 * math.pi * i / M
            fold = 1.0 + 0.09 * math.sin(6 * ph + k * 0.3) * bones[k]
            q = p + sag + (u * math.cos(ph) + v * math.sin(ph)) * r * fold
            vv = bm.verts.new(q)
            info[vv] = (bones[k], math.sin(6 * ph + k * 0.3))
            row.append(vv)
        rows.append(row)
    for k in range(n):
        for i in range(M):
            bm.faces.new((rows[k][i], rows[k][(i + 1) % M], rows[k + 1][(i + 1) % M], rows[k + 1][i]))
    _outward(bm, lambda vv: vv.co - pts[min(n, max(0, round(info[vv][0] * n)))])
    me = bpy.data.meshes.new("Sleeve" + side)
    vcols = {}
    for vv in bm.verts:
        t, cr = info[vv]
        col = G if t > 0.93 else D
        tone = 0.92 + 0.08 * (0.5 + 0.5 * cr)
        base = col if col is G else (D[0] * tone, D[1] * tone, D[2] * tone, 1.0)
        vcols[vv.index] = (base[0], base[1], base[2], 1.0 - 0.3 * (0.5 - 0.5 * cr) * t)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Sleeve" + side, me)
    bpy.context.scene.collection.objects.link(ob)
    _write_colors(ob, vcols)
    # weights along the arm chain
    ga = ob.vertex_groups.new(name="DEF-upper_arm." + side)
    gf = ob.vertex_groups.new(name="DEF-forearm." + side)
    for k, row in enumerate(rows):
        t = bones[k]
        wf = _smoothstep(0.38, 0.62, t)
        for i in range(M):
            idx = k * M + i
            ga.add([idx], 1.0 - wf, "REPLACE")
            gf.add([idx], wf, "REPLACE")
    return ob


def _clear_body(bm, body, gap):
    """Keep every garment vertex at least `gap` outside the body surface
    (shoulders, shoulder blades and seat used to poke through)."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(body, dg)
    mw = body.matrix_world
    for _ in range(3):
        moved = 0
        pushed = []
        for v in bm.verts:
            loc, nrm, idx, dist = tree.find_nearest(mw.inverted() @ v.co)
            if loc is None:
                continue
            loc = mw @ loc
            nrm = (mw.to_3x3() @ nrm).normalized()
            d = (v.co - loc).dot(nrm)
            if d < gap:
                v.co += nrm * (gap - d)
                moved += 1
                pushed.append(v)
        # relax only around pushed spots so they blend in (folds elsewhere stay)
        ring = set(pushed)
        for v in pushed:
            for e in v.link_edges:
                ring.add(e.other_vert(v))
        if ring:
            bmesh.ops.smooth_vert(bm, verts=list(ring), factor=0.3, use_axis_x=True, use_axis_y=True, use_axis_z=False)
        if moved == 0:
            break


def _outward(bm, radial):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    score = sum(v.normal.dot(radial(v)) for v in bm.verts)
    if score < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.normal_update()


def _write_colors(ob, vcols):
    me = ob.data
    ca = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        poly.use_smooth = True
        for li, vi in zip(poly.loop_indices, poly.vertices):
            ca.data[li].color = vcols[vi]


def thicken(ob, t=0.007):
    """Solidify, darken the inner shell (seen through the neck and slits)."""
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = t
    sol.offset = -1.0     # grow inward: the fitted surface stays outside
    sol.use_rim = True
    sol.use_even_offset = False    # even offset spikes on near-degenerate hem faces
    sol.shell_vertex_group = "inner"
    ob.vertex_groups.new(name="inner")
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="solid")
    g = ob.vertex_groups.get("inner")
    me = ob.data
    inner = set()
    if g:
        for v in me.vertices:
            for gg in v.groups:
                if gg.group == g.index and gg.weight > 0.5:
                    inner.add(v.index)
        ob.vertex_groups.remove(g)
    ca = me.color_attributes["Color"]
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            if vi in inner:
                c = ca.data[li].color
                ca.data[li].color = (c[0] * 0.62, c[1] * 0.62, c[2] * 0.7, c[3] * 0.6)


def weight_body(ob, body, arm):
    """Body weights by nearest body vertices (inverse-distance), with arm,
    hand and finger bones removed and renormalised."""
    vg = {g.index: g.name for g in body.vertex_groups}
    kd = KDTree(len(body.data.vertices))
    for v in body.data.vertices:
        kd.insert(body.matrix_world @ v.co, v.index)
    kd.balance()
    banned = ("upper_arm", "forearm", "hand", "f_", "thumb", "palm", "eye", "jaw")
    groups = {}
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        acc = {}
        tot = 0.0
        for (co, idx, dist) in kd.find_n(p, 8):
            bv = body.data.vertices[idx]
            wd = 1.0 / (dist + 0.01) ** 2
            for g in bv.groups:
                name = vg[g.group]
                if any(b in name for b in banned):
                    continue
                acc[name] = acc.get(name, 0.0) + g.weight * wd
                tot += g.weight * wd
        if tot <= 0.0:
            acc = {"DEF-spine.003": 1.0}
            tot = 1.0
        for name, w in acc.items():
            if w / tot < 0.02:
                continue
            if name not in groups:
                groups[name] = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            groups[name].add([v.index], w / tot, "REPLACE")


def hug(ob, target, gap=0.01):
    """Snap a strap/accessory onto the garment surface (no floating)."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(target, dg)
    tw = target.matrix_world
    ow = ob.matrix_world
    for v in ob.data.vertices:
        p = ow @ v.co
        loc, nrm, idx, dist = tree.find_nearest(tw.inverted() @ p)
        if loc is None:
            continue
        loc = tw @ loc
        nrm = (tw.to_3x3() @ nrm).normalized()
        d = (p - loc).dot(nrm)
        # keep the strap's own thickness, but rest it on the cloth
        p = p - nrm * (d - gap - 0.011) if d > gap + 0.011 else p + nrm * (gap - d)
        v.co = ow.inverted() @ p


# --- Poncho (owner: "I don't like this robe, try a poncho") ------------------------
#
# One piece of cloth over the head: a bell that falls from the collar over the
# shoulders and the upper arms, its hem pointed front and back (a square of
# cloth worn on the diagonal) and lifted at the sides where the forearms come
# out. Styled like the daraa: pale bazin blue, gold-embroidered V-neck and
# pocket, and woven bands above the hem. Under it a white cotton shirt
# (narrow sleeves) and the serwal.

PONCHO_SIDE_Z = 0.80      # hem height at the sides (forearms come out below)
PONCHO_TIP_Z = 0.52       # hem height at the front and back points


def _poncho_rings(arm, body):
    neck = _bw(arm, "DEF-neck")
    sh = _bw(arm, "DEF-upper_arm.L")
    el = _bw(arm, "DEF-forearm.L")
    top = neck.z + 0.025
    zs = []
    z = top
    while z > PONCHO_TIP_Z - 0.02:
        zs.append(z)
        z -= 0.016
    rings = []
    for z in zs:
        # bell: collar -> over the shoulder point -> past the elbows
        if z > sh.z:
            k = _smoothstep(top, sh.z, z)
            rx = NECK_RX + (sh.x + 0.07 - NECK_RX) * math.sin(k * math.pi * 0.5)
            ry = NECK_RY + (0.14 - NECK_RY) * math.sin(k * math.pi * 0.5)
        else:
            s = (sh.z - z) / (sh.z - PONCHO_TIP_Z)
            rx = sh.x + 0.07 + (el.x + 0.09 - sh.x - 0.07) * min(1.0, s * 1.6) + 0.04 * s
            ry = 0.14 + 0.1 * s ** 0.8
        rings.append([z, rx, ry, neck.y * (1.0 - _smoothstep(top, sh.z, z)) + 0.01])
    return rings


def build_poncho(arm, body, colors):
    rings = _poncho_rings(arm, body)
    neck = _bw(arm, "DEF-neck")
    chest = _bw(arm, "DEF-spine.003")
    sh = _bw(arm, "DEF-upper_arm.L")
    bm = bmesh.new()
    grid = []
    info = {}
    nr = len(rings)
    for j, (z, rx, ry, cy) in enumerate(rings):
        row = []
        for i in range(N_THETA):
            th = 2 * math.pi * i / N_THETA
            # hem line: low at front/back (|sin| = 1), high at the sides
            hem = PONCHO_SIDE_Z + (PONCHO_TIP_Z - PONCHO_SIDE_Z) * abs(math.sin(th)) ** 1.6
            x, y = _superellipse(th, rx, ry, 2.0)
            s = max(0.0, (sh.z - z) / (sh.z - PONCHO_TIP_Z))
            df, crest = _fold(th, z, s * 0.9)
            r = math.hypot(x, y) + 1e-6
            x += x / r * df
            y += y / r * df
            zz = max(z, hem)          # rows below the hem collapse onto it
            v = bm.verts.new((x, y + cy, zz))
            info[v] = (th, z, crest, s, hem)
            row.append(v)
        grid.append(row)
    for j in range(nr - 1):
        for i in range(N_THETA):
            a, b = grid[j][i], grid[j][(i + 1) % N_THETA]
            c, d = grid[j + 1][(i + 1) % N_THETA], grid[j + 1][i]
            # drop faces entirely below the hem (collapsed)
            if min(info[a][1], info[b][1]) < min(info[a][4], info[b][4]) - 0.017 and \
               info[c][1] < info[c][4] - 0.017 and info[d][1] < info[d][4] - 0.017:
                continue
            bm.faces.new((a, d, c, b))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.002)
    v_top = neck.z + 0.03
    v_bot = chest.z - 0.04
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y < neck.y and v_bot < c.z < v_top:
            half = 0.012 + 0.065 * (c.z - v_bot) / (v_top - v_bot)
            if abs(c.x) < half:
                kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    for v in bm.verts:
        if v.is_boundary and v.co.y < neck.y and v_bot - 0.03 < v.co.z < v_top + 0.01:
            half = 0.012 + 0.065 * max(0.0, (v.co.z - v_bot)) / (v_top - v_bot)
            if abs(v.co.x) < half + 0.03:
                v.co.x = math.copysign(half, v.co.x if abs(v.co.x) > 1e-4 else 1.0)
    _outward(bm, lambda v: Vector((v.co.x, v.co.y - neck.y, 0.0)))
    _clear_body(bm, body, 0.02)
    # finer mesh around the neck so the vertex-colour embroidery is crisp
    # (new vertices inherit the fold info of their nearest original vertex)
    from mathutils.kdtree import KDTree
    orig = [v for v in bm.verts if v in info]
    kd = KDTree(len(orig))
    for k, v in enumerate(orig):
        kd.insert(v.co, k)
    kd.balance()
    region = [f for f in bm.faces if f.calc_center_median().z > v_bot - 0.14
              and Vector((f.calc_center_median().x, f.calc_center_median().y - neck.y, 0)).length < 0.2]
    edges = list({e for f in region for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=2, use_grid_fill=True)
    for v in bm.verts:
        if v not in info:
            co, k, dist = kd.find(v.co)
            info[v] = info[orig[k]]
    D, SH, G = colors["DARAA"], colors["SHADE"], colors["GOLD"]
    IND = colors.get("INDIGO", (0.08, 0.12, 0.32, 1.0))
    pz0, pz1 = chest.z - 0.19, chest.z - 0.06

    def paint(v):
        th, z, crest, s, hem = info.get(v, (0, v.co.z, 0, 0, PONCHO_SIDE_Z))
        p = v.co
        front = p.y < neck.y
        col = D
        # owner: embroidery at the NECK only; the body and hem stay one colour.
        # A gold V border with an indigo inner line and gold dots, a collar
        # band all round the neck opening, and a chain of small diamonds
        # running down from the point of the V.
        if front and v_bot - 0.02 < p.z < v_top + 0.01:
            half = 0.012 + 0.065 * (p.z - v_bot) / (v_top - v_bot)
            d = abs(abs(p.x) - half)
            if d < 0.011:
                col = G
            elif 0.017 < d < 0.024:
                col = IND
            elif 0.03 < d < 0.04 and ((p.z - v_bot) / 0.022) % 1.0 < 0.45:
                col = G
        if p.z > v_top - 0.016 and (p - Vector((0.0, neck.y, p.z))).length < 0.16:
            col = G
        if front and v_bot - 0.11 < p.z < v_bot - 0.01:
            f = ((v_bot - p.z) / 0.033) % 1.0
            if abs(p.x) + abs(f - 0.5) * 0.034 < 0.017:
                col = G if abs(p.x) + abs(f - 0.5) * 0.034 > 0.007 else IND
        k = 0.5 + 0.5 * crest
        tone = 0.9 + 0.12 * k
        ao = 1.0 - (1.0 - k) * 0.5 * min(1.0, s * 1.6)
        base = (col[0] * tone, col[1] * tone, col[2] * tone, 1.0) if col is D else col
        return (base[0], base[1], base[2], ao)
    me = bpy.data.meshes.new("PonchoBody")
    vcols = {v.index: paint(v) for v in bm.verts}
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Daraa", me)
    bpy.context.scene.collection.objects.link(ob)
    _write_colors(ob, vcols)
    return ob


def build_shirt_sleeve(arm, side, color):
    """Narrow white cotton shirt sleeve, shoulder to wrist."""
    sx = 1.0 if side == "L" else -1.0
    a = _bw(arm, "DEF-upper_arm." + side)
    e = _bw(arm, "DEF-forearm." + side)
    w = _bw(arm, "DEF-forearm." + side, True)
    start = a + Vector((-0.03 * sx, 0, 0.02))
    pts, rad = [], []
    n = 14
    for k in range(n + 1):
        t = k / n
        p = start.lerp(e, t / 0.5) if t < 0.5 else e.lerp(w - (w - e).normalized() * 0.02, (t - 0.5) / 0.5)
        pts.append(p)
        rad.append(0.045 + 0.013 * _smoothstep(0.0, 0.25, t) - 0.012 * t + 0.008 * _smoothstep(0.85, 1.0, t))
    bm = bmesh.new()
    rows = []
    M = 16
    for k, p in enumerate(pts):
        d = (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized()
        u = d.cross(Vector((0, 0, 1))).normalized()
        if u.length < 0.5:
            u = Vector((0, 1, 0))
        v = u.cross(d).normalized()
        rows.append([bm.verts.new(p + (u * math.cos(2 * math.pi * i / M) + v * math.sin(2 * math.pi * i / M)) * rad[k]
                                  * (1.0 + 0.05 * math.sin(3 * 2 * math.pi * i / M + k))) for i in range(M)])
    for k in range(n):
        for i in range(M):
            bm.faces.new((rows[k][i], rows[k][(i + 1) % M], rows[k + 1][(i + 1) % M], rows[k + 1][i]))
    _outward(bm, lambda vv: vv.co - pts[min(n, max(0, round((vv.index // M))))])
    me = bpy.data.meshes.new("Shirt" + side)
    vcols = {vv.index: (color[0], color[1], color[2], 0.85 + 0.15 * (vv.index % M > M // 2)) for vv in bm.verts}
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Shirt" + side, me)
    bpy.context.scene.collection.objects.link(ob)
    _write_colors(ob, vcols)
    ga = ob.vertex_groups.new(name="DEF-upper_arm." + side)
    gf = ob.vertex_groups.new(name="DEF-forearm." + side)
    for k in range(n + 1):
        wf = _smoothstep(0.4, 0.6, k / n)
        idx = [k * M + i for i in range(M)]
        ga.add(idx, 1.0 - wf, "REPLACE")
        gf.add(idx, wf, "REPLACE")
    return ob


def weight_poncho(ob, body, arm):
    """Body weights, but the cloth over the arms follows the upper arms a
    little so lifted arms raise the poncho instead of piercing it."""
    weight_body(ob, body, arm)
    ga = {s: ob.vertex_groups.get("DEF-upper_arm." + s) or ob.vertex_groups.new(name="DEF-upper_arm." + s) for s in ("L", "R")}
    sh = _bw(arm, "DEF-upper_arm.L")
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        side = "L" if p.x > 0 else "R"
        k = _smoothstep(sh.x - 0.02, sh.x + 0.16, abs(p.x)) * _smoothstep(0.6, 1.0, p.z) * 0.65
        if k <= 0.0:
            continue
        for g in v.groups:
            grp = ob.vertex_groups[g.group]
            grp.add([v.index], g.weight * (1.0 - k), "REPLACE")
        ga[side].add([v.index], k, "ADD")


def weight_like(ob, cloth, near=12, soft=0.012):
    """`ob` lies on `cloth` (the sword's strap on the daraa) and takes its
    weights from the cloth right under it. The nearest point of the BODY is the
    wrong teacher here: under the left arm that is the forearm, and a loop of
    the strap flew up behind the shoulder with every swing of the arm. Nor does
    it take the cloth's own share in the arms and legs: a strap is drawn tight
    round the trunk.
    (strap_weights.py does the same to a finished boy2.glb.)"""
    names = {g.index: g.name for g in cloth.vertex_groups}
    limbs = ("arm", "hand", "f_", "thumb", "thigh", "shin", "foot", "toe")
    kd = KDTree(len(cloth.data.vertices))
    for v in cloth.data.vertices:
        kd.insert(cloth.matrix_world @ v.co, v.index)
    kd.balance()
    ob.vertex_groups.clear()
    for v in ob.data.vertices:
        acc = {}
        found = kd.find_n(ob.matrix_world @ v.co, near)
        d0 = min(d for _, _, d in found)
        for _, i, d in found:
            for g in cloth.data.vertices[i].groups:
                k = 1e-6 if any(q in names[g.group] for q in limbs) else 1.0
                acc[names[g.group]] = acc.get(names[g.group], 0.0) + k * g.weight / (d - d0 + soft) ** 2
        top = sorted(acc.items(), key=lambda q: -q[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        for name, w in top:
            grp = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            grp.add([v.index], w / tot, "REPLACE")


def push_out(ob, body, gap=0.01):
    """Push an existing mesh (serwal, ...) out of the body by `gap`."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    mw = ob.matrix_world
    bm.transform(mw)
    _clear_body(bm, body, gap)
    bm.transform(mw.inverted())
    bm.to_mesh(me)
    bm.free()
