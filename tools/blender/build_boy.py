"""Build the journey protagonist (a young Mauritanian boy) on the KayKit
Rig_Medium skeleton, so every one of its 76 CC0 clips plays on him.

    pip install bpy
    python tools/blender/build_boy.py

Writes game/art/boy/boy.glb (skinned body + clothes + all animations) and
game/art/boy/takouba.glb (the oversized Saharan sword, unskinned).

How the rig is reused: the chibi rest pose is re-proportioned (BotW-like
teen proportions, head about 1/6 of the height, ~1.5 m) by moving bone heads
and changing bone lengths while keeping every bone's direction and roll.
KayKit clips are rotation-driven (location keys are small pose-space deltas),
so the clips keep their meaning on the longer limbs.

Everything here is generated from primitives; no third-party meshes.
"""
import math
import os
import sys

import bpy  # noqa: E402  (bpy must load before bmesh)
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RIG = os.path.join(ROOT, "game/art/rig/hafid_rig.glb")
OUT = os.path.join(ROOT, "game/art/boy")

# --- palette (sRGB) ----------------------------------------------------------
def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c] + [1.0]

SKIN = srgb("#6E4A34")
SKIN_DARK = srgb("#3A2619")
TUNIC = srgb("#D8CDB8")       # undyed bazin, slightly warm
TUNIC_TRIM = srgb("#C79A3A")  # gold/yellow embroidery thread
SERWAL = srgb("#565B6E")      # dark grey-indigo trousers
HAWLI = srgb("#22306A")       # indigo
HAWLI_TRIM = srgb("#2E3D80")
LEATHER = srgb("#6A4128")
LEATHER_DARK = srgb("#3E2516")
EYE = srgb("#E9DFC9")
IRIS = srgb("#2A1A10")
STEEL = srgb("#B9B8B2")
STEEL_DARK = srgb("#6F706E")
BRASS = srgb("#B38B3E")

# --- target proportions (Blender: Z up, the rig faces -Y) ---------------------
ANKLE_Z, KNEE_Z, HIP_Z = 0.075, 0.40, 0.725
LEG_X = 0.085
SHOULDER = Vector((0.13, 0.0, 1.165))
UPPER_ARM, LOWER_ARM, WRIST, HAND = 0.245, 0.215, 0.04, 0.085
HEAD_BASE = 1.225
HEAD_LEN = 0.27


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_rig():
    bpy.ops.import_scene.gltf(filepath=RIG)
    arm = None
    for o in list(bpy.data.objects):
        if o.type == "ARMATURE":
            arm = o
        else:
            bpy.data.objects.remove(o, do_unlink=True)
    arm.name = "BoyRig"
    return arm


def reproportion(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    old = {b.name: (b.head.copy(), b.tail.copy(), b.roll) for b in eb}
    for b in eb:
        b.use_connect = False

    def put(name, head, length=None):
        b = eb[name]
        h0, t0, roll = old[name]
        d = (t0 - h0)
        L = d.length if length is None else length
        b.head = head
        b.tail = head + d.normalized() * L
        b.roll = roll

    put("hips", Vector((0, 0, 0.68)), 0.12)
    put("spine", Vector((0, 0, 0.80)), 0.20)
    put("chest", Vector((0, 0, 1.00)), 0.20)
    put("head", Vector((0, 0, HEAD_BASE)), HEAD_LEN)
    for s, sx in (("l", 1.0), ("r", -1.0)):
        sh = Vector((SHOULDER.x * sx, 0, SHOULDER.z))
        put("upperarm." + s, sh, UPPER_ARM)
        el = eb["upperarm." + s].tail.copy()
        put("lowerarm." + s, el, LOWER_ARM)
        wr = eb["lowerarm." + s].tail.copy()
        put("wrist." + s, wr, WRIST)
        hd = eb["wrist." + s].tail.copy()
        put("hand." + s, hd, HAND)
        h0 = old["hand." + s][0]
        slot_off = (old["handslot." + s][0] - h0) * 0.8
        put("handslot." + s, hd + slot_off)
        # legs
        put("upperleg." + s, Vector((LEG_X * sx, 0, HIP_Z)), HIP_Z - KNEE_Z)
        kn = eb["upperleg." + s].tail.copy()
        put("lowerleg." + s, kn, kn.z - ANKLE_Z)
        an = eb["lowerleg." + s].tail.copy()
        put("foot." + s, an, 0.095)
        toe = eb["foot." + s].tail.copy()
        put("toes." + s, toe, 0.11)
        # controls follow the joints they drive (keep lengths)
        foot_shift = an - old["foot." + s][0]
        for c in ("control-toe-roll.", "control-heel-roll.", "control-foot-roll.",
                  "heelIK.", "IK-foot.", "IK-toe."):
            put(c + s, old[c + s][0] + foot_shift)
        put("kneeIK." + s, old["kneeIK." + s][0] + (kn - old["lowerleg." + s][0]))
        put("elbowIK." + s, old["elbowIK." + s][0] + (el - old["lowerarm." + s][0]))
        put("handIK." + s, old["handIK." + s][0] + (wr - old["wrist." + s][0]))
    bpy.ops.object.mode_set(mode="OBJECT")
    anatomy = {"hips", "spine", "chest", "head"} | {
        n + s for s in (".l", ".r") for n in
        ("upperarm", "lowerarm", "wrist", "hand", "upperleg", "lowerleg", "foot", "toes")}
    for b in arm.data.bones:
        b.use_deform = b.name in anatomy


# --- mesh helpers --------------------------------------------------------------
def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def paint(ob, fn):
    """fn(world_pos, normal) -> rgba for every face corner."""
    me = ob.data
    if "Color" not in me.color_attributes:
        me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    ca = me.color_attributes["Color"]
    for poly in me.polygons:
        c = Vector((0, 0, 0))
        for vi in poly.vertices:
            c += me.vertices[vi].co
        c /= len(poly.vertices)
        for li in poly.loop_indices:
            ca.data[li].color = fn(ob.matrix_world @ c, poly.normal)


def solid(ob, col):
    paint(ob, lambda p, n: col)


def set_mat(ob, name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ob.data.materials.clear()
    ob.data.materials.append(m)


def skin_tube(name, pts, edges, radii, subsurf=2):
    """Skin-modifier body part: pts list of Vector, radii list of (rx, ry)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in pts], edges, [])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    sk = ob.modifiers.new("skin", "SKIN")
    sk.use_smooth_shade = True
    for i, r in enumerate(radii):
        me.skin_vertices[0].data[i].radius = r
    me.skin_vertices[0].data[0].use_root = True
    if subsurf:
        ss = ob.modifiers.new("sub", "SUBSURF")
        ss.levels = subsurf
        ss.render_levels = subsurf
    apply_mods(ob)
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def lathe(name, profile, seg=20, squash_y=0.78, center=Vector((0, 0, 0)), open_top=True,
          open_bottom=True, wobble=0.0):
    """Surface of revolution around Z. profile: [(z, r)] from top to bottom."""
    bm = bmesh.new()
    rings = []
    for k, (z, r) in enumerate(profile):
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            rr = r * (1.0 + wobble * math.sin(a * 3 + k) * (k / max(1, len(profile) - 1)))
            ring.append(bm.verts.new(center + Vector((math.cos(a) * rr, math.sin(a) * rr * squash_y, z))))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    if not open_top:
        bm.faces.new(list(reversed(rings[0])))
    if not open_bottom:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_obj(name, bm)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def tube_along(name, a, b, r0, r1, seg=14, rings=4, flare=0.0):
    """Open tube from a to b (sleeves)."""
    axis = (b - a)
    L = axis.length
    rot = axis.normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
    prof = []
    for k in range(rings + 1):
        t = k / rings
        prof.append((L * t, r0 + (r1 - r0) * t + flare * t * t))
    ob = lathe(name, prof, seg, squash_y=1.0)
    ob.data.transform(Matrix.Translation(a) @ rot)
    return ob


# --- the boy -------------------------------------------------------------------
def build_body():
    parts = []
    # torso + neck + limbs as one skin mesh (mostly hidden by clothes)
    P = [Vector((0, 0, 0.74)), Vector((0, 0.005, 0.90)), Vector((0, 0.0, 1.07)), Vector((0, 0, 1.19)),
         Vector((0, 0.0, 1.26))]
    R = [(0.115, 0.085), (0.105, 0.075), (0.125, 0.08), (0.05, 0.05), (0.045, 0.045)]
    E = [(0, 1), (1, 2), (2, 3), (3, 4)]
    for sx in (1.0, -1.0):
        sh = Vector((SHOULDER.x * sx, 0, SHOULDER.z))
        el = sh + Vector((UPPER_ARM * sx, 0.006, 0))
        wr = el + Vector((LOWER_ARM * sx, -0.006, 0))
        hd = wr + Vector(((WRIST + HAND) * sx, 0, -0.005))
        base = len(P)
        P += [sh, el, wr, hd]
        R += [(0.045, 0.045), (0.034, 0.034), (0.026, 0.024), (0.03, 0.016)]
        E += [(2, base), (base, base + 1), (base + 1, base + 2), (base + 2, base + 3)]
        hp = Vector((LEG_X * sx, 0, HIP_Z))
        kn = Vector((LEG_X * sx, -0.004, KNEE_Z))
        an = Vector((LEG_X * sx, 0.004, ANKLE_Z + 0.01))
        toe = Vector((LEG_X * sx, -0.12, 0.025))
        base = len(P)
        P += [hp, kn, an, toe]
        R += [(0.07, 0.07), (0.045, 0.045), (0.032, 0.032), (0.035, 0.022)]
        E += [(0, base), (base, base + 1), (base + 1, base + 2), (base + 2, base + 3)]
    body = skin_tube("Body", P, E, R, subsurf=2)
    solid(body, SKIN)
    set_mat(body, "skin")
    parts.append(body)

    # thumbs (small nubs, read as hands not paddles)
    for sx in (1.0, -1.0):
        base = Vector(((SHOULDER.x + UPPER_ARM + LOWER_ARM + 0.04) * sx, -0.02, 1.16))
        th = skin_tube("Thumb", [base, base + Vector((0.035 * sx, -0.035, -0.005))], [(0, 1)],
                       [(0.013, 0.013), (0.011, 0.011)], subsurf=1)
        solid(th, SKIN)
        set_mat(th, "skin")
        parts.append(th)

    # head: an egg, slightly long at the back of the skull
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.095, 0.11, 0.122), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 0.008, HEAD_BASE + 0.125), verts=bm.verts)
    head = new_obj("Head", bm)
    for p in head.data.polygons:
        p.use_smooth = True
    solid(head, SKIN_DARK)  # only seen through the eye slit
    set_mat(head, "skin")
    parts.append(head)

    # eyes: almond whites with a dark iris, set just behind the slit
    for sx in (1.0, -1.0):
        for col, sc, dy in ((EYE, (0.022, 0.006, 0.011), 0.0), (IRIS, (0.011, 0.004, 0.011), -0.004)):
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=1.0)
            bmesh.ops.scale(bm, vec=sc, verts=bm.verts)
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(-0.12 * sx, 3, "Y"), verts=bm.verts)
            bmesh.ops.translate(bm, vec=(0.036 * sx, -0.104 + dy, HEAD_BASE + 0.142), verts=bm.verts)
            e = new_obj("Eye", bm)
            for p in e.data.polygons:
                p.use_smooth = True
            solid(e, col)
            set_mat(e, "skin")
            parts.append(e)
    return parts


def build_clothes():
    parts = []
    # --- hawli: a turban wrap over the whole head, an eye slit at the front
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=18, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.112, 0.124, 0.14), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 0.006, HEAD_BASE + 0.13), verts=bm.verts)
    slit_z = HEAD_BASE + 0.142
    kill = [f for f in bm.faces if abs(f.calc_center_median().z - slit_z) < 0.016
            and f.calc_center_median().y < -0.07 and abs(f.calc_center_median().x) < 0.075]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    # wrap bands: push alternate rings out a little so it reads as wound cloth
    for v in bm.verts:
        band = math.sin((v.co.z - HEAD_BASE) * 95.0 + math.atan2(v.co.x, v.co.y) * 1.0)
        v.co += (v.co - Vector((0, 0.006, HEAD_BASE + 0.13))).normalized() * 0.004 * band
    wrap = new_obj("HawliWrap", bm)
    for p in wrap.data.polygons:
        p.use_smooth = True
    paint(wrap, lambda p, n: HAWLI_TRIM if abs(math.sin((p.z - HEAD_BASE) * 95.0)) > 0.97 else HAWLI)
    set_mat(wrap, "cloth")
    parts.append(wrap)
    # loose cloth over the neck and shoulders (the hawli's lower turns)
    collar = lathe("HawliNeck", [(1.27, 0.07), (1.235, 0.085), (1.20, 0.115), (1.17, 0.15)],
                   seg=22, squash_y=0.82, wobble=0.06)
    solid(collar, HAWLI)
    set_mat(collar, "cloth")
    parts.append(collar)
    # a short hanging end at the back of the head (the long tails are a
    # runtime verlet ribbon, see HawliScarf)
    tail = lathe("HawliKnot", [(HEAD_BASE + 0.09, 0.03), (HEAD_BASE + 0.03, 0.04), (HEAD_BASE - 0.03, 0.025)],
                 seg=10, squash_y=0.6, center=Vector((0, 0.115, 0)), open_top=False, open_bottom=False)
    solid(tail, HAWLI)
    set_mat(tail, "cloth")
    parts.append(tail)

    # --- tunic (a short daraa hitched up for walking), side vents
    prof = [(1.205, 0.075), (1.17, 0.15), (1.10, 0.16), (1.00, 0.15), (0.88, 0.14),
            (0.78, 0.145), (0.68, 0.175), (0.58, 0.205), (0.52, 0.215)]
    tunic = lathe("Tunic", prof, seg=26, squash_y=0.72)
    # cut short side vents so the legs can stride
    me = tunic.data
    bm = bmesh.new()
    bm.from_mesh(me)
    vent = [f for f in bm.faces if f.calc_center_median().z < 0.63
            and abs(f.calc_center_median().y) < 0.035 and abs(f.calc_center_median().x) > 0.15]
    bmesh.ops.delete(bm, geom=vent, context="FACES")
    bm.to_mesh(me)
    bm.free()

    def tunic_col(p, n):
        if p.z < 0.545 or (p.z > 1.13 and abs(p.x) < 0.07 and p.y < 0):
            return TUNIC_TRIM
        # the large embroidered chest pocket, a little left of centre
        if 0.98 < p.z < 1.09 and -0.02 < p.x < 0.07 and p.y < -0.05:
            return TUNIC_TRIM if (abs(p.z - 1.035) > 0.038 or abs(p.x - 0.025) > 0.035) else TUNIC
        return TUNIC
    paint(tunic, tunic_col)
    set_mat(tunic, "cloth")
    parts.append(tunic)
    for sx in (1.0, -1.0):
        a = Vector((0.10 * sx, 0, 1.165))
        b = Vector(((SHOULDER.x + UPPER_ARM + 0.03) * sx, 0.004, 1.155))
        sl = tube_along("Sleeve", a, b, 0.06, 0.082, seg=16, rings=4, flare=0.008)
        paint(sl, lambda p, n, sx=sx: TUNIC_TRIM if abs(p.x) > SHOULDER.x + UPPER_ARM + 0.012 else TUNIC)
        set_mat(sl, "cloth")
        parts.append(sl)
    # sash belt
    belt = lathe("Sash", [(0.80, 0.148), (0.765, 0.15), (0.74, 0.152)], seg=26, squash_y=0.73, wobble=0.02)
    solid(belt, LEATHER)
    set_mat(belt, "skin")
    parts.append(belt)
    # sword strap across the chest (right shoulder to left hip)
    strap = tube_along("Strap", Vector((-0.12, -0.11, 1.15)), Vector((0.15, -0.10, 0.80)), 0.012, 0.012, seg=6, rings=3)
    strap.data.transform(Matrix.Scale(1.0, 4))
    solid(strap, LEATHER_DARK)
    set_mat(strap, "skin")
    parts.append(strap)
    strap2 = tube_along("StrapBack", Vector((-0.12, 0.10, 1.15)), Vector((0.15, 0.10, 0.80)), 0.012, 0.012, seg=6, rings=3)
    solid(strap2, LEATHER_DARK)
    set_mat(strap2, "skin")
    parts.append(strap2)

    # --- serwal: wide at the thigh, gathered at the ankle
    for sx in (1.0, -1.0):
        hp = Vector((LEG_X * sx * 0.8, 0, HIP_Z + 0.02))
        kn = Vector((LEG_X * sx, -0.006, KNEE_Z))
        cf = Vector((LEG_X * sx, 0.0, 0.19))
        an = Vector((LEG_X * sx, 0.004, ANKLE_Z + 0.045))
        leg = skin_tube("Serwal", [hp, kn, cf, an], [(0, 1), (1, 2), (2, 3)],
                        [(0.098, 0.098), (0.075, 0.072), (0.066, 0.064), (0.045, 0.045)], subsurf=2)
        solid(leg, SERWAL)
        set_mat(leg, "cloth")
        parts.append(leg)
        # ankle cuff
        cuff = lathe("Cuff", [(ANKLE_Z + 0.075, 0.046), (ANKLE_Z + 0.045, 0.046)], seg=14, squash_y=1.0,
                     center=Vector((LEG_X * sx, 0.004, 0)))
        solid(cuff, TUNIC_TRIM)
        set_mat(cuff, "cloth")
        parts.append(cuff)
        # sandal sole and toe strap (naïl)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(0.07, 0.2, 0.014), verts=bm.verts)
        bmesh.ops.translate(bm, vec=(LEG_X * sx, -0.04, 0.007), verts=bm.verts)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=2, affect="EDGES")
        sole = new_obj("Sole", bm)
        solid(sole, LEATHER)
        set_mat(sole, "skin")
        parts.append(sole)
        st = lathe("SandalStrap", [(0.05, 0.05), (0.035, 0.052)], seg=14, squash_y=0.75,
                   center=Vector((LEG_X * sx, -0.06, 0)))
        solid(st, LEATHER)
        set_mat(st, "skin")
        parts.append(st)
    return parts


def build_takouba():
    """Oversized takouba: long straight double-edged blade, short cross
    guard, leather-wrapped grip, flat disc pommel. Grip centre at the
    origin, blade along +Z (Godot +Y)."""
    parts = []
    blade_len = 1.12
    bm = bmesh.new()
    # tapered, diamond-section blade with a rounded tip
    secs = 10
    rings = []
    for k in range(secs + 1):
        t = k / secs
        z = 0.17 + blade_len * t
        w = 0.034 * (1.0 - 0.35 * t) * (1.0 if t < 0.92 else max(0.05, (1 - t) / 0.08))
        th = 0.0065 * (1.0 - 0.3 * t)
        rings.append([bm.verts.new((w, 0, z)), bm.verts.new((0, th, z)), bm.verts.new((-w, 0, z)), bm.verts.new((0, -th, z))])
    for k in range(secs):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    blade = new_obj("Blade", bm)
    paint(blade, lambda p, n: STEEL_DARK if abs(p.x) < 0.006 else STEEL)
    set_mat(blade, "metal")
    parts.append(blade)
    # cross guard
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(0.17, 0.03, 0.025), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 0, 0.155), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=2, affect="EDGES")
    guard = new_obj("Guard", bm)
    solid(guard, BRASS)
    set_mat(guard, "metal")
    parts.append(guard)
    # grip (wrapped leather bands)
    grip = lathe("Grip", [(0.145, 0.02), (0.0, 0.022), (-0.13, 0.02)], seg=10, squash_y=0.85,
                 open_top=False, open_bottom=False)
    paint(grip, lambda p, n: LEATHER if int((p.z + 1.0) * 55) % 2 == 0 else LEATHER_DARK)
    set_mat(grip, "skin")
    parts.append(grip)
    pom = lathe("Pommel", [(-0.13, 0.02), (-0.15, 0.045), (-0.17, 0.045), (-0.18, 0.02)], seg=16, squash_y=0.5,
                open_top=False, open_bottom=False)
    solid(pom, BRASS)
    set_mat(pom, "metal")
    parts.append(pom)
    return parts


def join(parts, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    return ob


def auto_weight(ob, arm):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")


def transfer_weights(src, dst, arm):
    for vg in src.vertex_groups:
        if vg.name not in dst.vertex_groups:
            dst.vertex_groups.new(name=vg.name)
    m = dst.modifiers.new("dt", "DATA_TRANSFER")
    m.object = src
    m.use_vert_data = True
    m.data_types_verts = {"VGROUP_WEIGHTS"}
    m.vert_mapping = "POLYINTERP_NEAREST"
    bpy.context.view_layer.objects.active = dst
    for o in bpy.context.selected_objects:
        o.select_set(False)
    dst.select_set(True)
    bpy.ops.object.datalayout_transfer(modifier="dt")
    bpy.ops.object.modifier_apply(modifier="dt")


def rigid(ob, bone):
    vg = ob.vertex_groups.new(name=bone)
    vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")


def calm_hem(ob):
    hips = ob.vertex_groups.get("hips") or ob.vertex_groups.new(name="hips")
    legs = [ob.vertex_groups[n] for n in ("upperleg.l", "upperleg.r", "lowerleg.l", "lowerleg.r") if n in ob.vertex_groups]
    for v in ob.data.vertices:
        z = (ob.matrix_world @ v.co).z
        if z > 0.80:
            continue
        k = min(1.0, (0.80 - z) / 0.22)
        keep = 1.0 - 0.55 * k
        tot = 0.0
        for g in v.groups:
            grp = ob.vertex_groups[g.group]
            if grp in legs:
                grp.add([v.index], g.weight * keep, "REPLACE")
        hips.add([v.index], 0.55 * k, "ADD")


def parent_to(ob, arm):
    ob.parent = arm
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm


def main():
    reset()
    arm = import_rig()
    reproportion(arm)
    body_parts = build_body()
    body = body_parts[0]
    auto_weight(body, arm)
    # everything else: classify, weight, then join into one skinned mesh
    head_parts = [p for p in body_parts[1:] if p.name.startswith(("Head", "Eye"))]
    thumbs = [p for p in body_parts[1:] if p.name.startswith("Thumb")]
    clothes = build_clothes()
    for p in head_parts + [c for c in clothes if c.name.startswith(("HawliWrap", "HawliKnot"))]:
        rigid(p, "head")
        parent_to(p, arm)
    for t in thumbs:
        rigid(t, "hand.l" if sum(v.co.x for v in t.data.vertices) > 0 else "hand.r")
        parent_to(t, arm)
    for c in clothes:
        if c.name.startswith(("HawliWrap", "HawliKnot")):
            continue
        transfer_weights(body, c, arm)
        if c.name.startswith("Tunic"):
            calm_hem(c)
        parent_to(c, arm)
    mesh = join([body] + head_parts + thumbs + clothes, "Boy")
    # body.parent was set by ARMATURE_AUTO; make sure one armature modifier
    mods = [m for m in mesh.modifiers if m.type == "ARMATURE"]
    for m in mods[1:]:
        mesh.modifiers.remove(m)
    mesh.modifiers[0].object = arm
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    mesh.select_set(True)
    arm.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "boy.glb"), export_format="GLB", use_selection=True,
        export_animations=True, export_animation_mode="ACTIONS", export_apply=False,
        export_yup=True, export_skins=True, export_vertex_color="ACTIVE",
        export_all_vertex_colors=False)
    tris = sum(len(p.vertices) - 2 for p in mesh.data.polygons)
    print("BOY triangles:", tris)

    # sword in its own file
    for o in list(bpy.data.objects):
        o.select_set(False)
    sw = join(build_takouba(), "Takouba")
    sw.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "takouba.glb"), export_format="GLB", use_selection=True,
        export_animations=False, export_yup=True, export_vertex_color="ACTIVE")
    print("TAKOUBA triangles:", sum(len(p.vertices) - 2 for p in sw.data.polygons))


if __name__ == "__main__":
    main()
