"""Boy v2: the journey protagonist on a full humanoid skeleton.

    pip install bpy
    python tools/blender/build_boy2.py

Base: "Mannyquin" from Cat's Godot 4 Souls-Like Template (Cat Prisbrey,
Unlicense/CC0, game/art/third_party/souls_like/) — a rigify-style DEF-skeleton
with fingers, neck and eyes that Godot retargets to SkeletonProfileHumanoid, so
the template's 85 melee/traversal clips (MeleeLib) play on the boy directly.

  * the skeleton is scaled to a ~1.5 m boy and the head enlarged a little
    (stylized teen proportions); armour, helm and hair are removed
  * the DARAA starts as a poncho: a rectangle of cloth with a head opening,
    dropped onto the T-posed body and DRAPED BY BLENDER'S CLOTH SIMULATION
    (body as collider), then styled as a daraa: V-neck, gold embroidery on the
    neck and the big chest pocket, hem band, pale bazin blue, open sides
  * hawli head wrap with an eye slit (the real eyes show through), serwal,
    leather sandals, an amulet on a cord, wrist bangles
  * clothes are skinned by transferring weights from the body; the robe's
    lower part is calmed toward the hips so it swings instead of stretching

Writes game/art/boy/boy2.glb (no animations; MeleeLib supplies them).
"""
import math
import os
import sys

import bpy  # noqa: E402
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(__file__))
import build_boy as kit  # helpers + palette  # noqa: E402
import boy_face  # noqa: E402
import boy_hair  # noqa: E402
import daraa_tailor  # noqa: E402
import hawli_wrap  # noqa: E402
import robe_weights  # noqa: E402
import strap_weights  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "game/art/third_party/souls_like/mannyquin.glb")
OUT = os.path.join(ROOT, "game/art/boy")
SCALE = 0.84
HEAD_SCALE = 1.22

DARAA = kit.srgb("#8DB3D6")
DARAA_SHADE = kit.srgb("#6F95BC")
GOLD = kit.srgb("#C79A3A")
SKIN = kit.srgb("#7A5038")


def bone_world(arm, name, tail=False):
    b = arm.data.bones[name]
    return arm.matrix_world @ (b.tail_local if tail else b.head_local)


def load_base():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    arm = bpy.data.objects["godot_rig"]
    for n in ("Armor", "Helm", "Hair", "Icosphere"):
        if n in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[n], do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    # scale the whole rig to a boy and apply, so rest lengths are in metres
    for o in bpy.context.selected_objects:
        o.select_set(False)
    arm.scale = (SCALE, SCALE, SCALE)
    bpy.context.view_layer.update()
    for o in [arm] + [c for c in arm.children]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    body = bpy.data.objects["MannyQuinn"]
    return arm, body


def enlarge_head(arm, meshes):
    """Bigger head for younger proportions: scale vertices weighted to the
    head/neck about the neck joint (mesh only; bones keep their rest)."""
    pivot = bone_world(arm, "DEF-head")
    for ob in meshes:
        vg = {g.index: g.name for g in ob.vertex_groups}
        for v in ob.data.vertices:
            w = 0.0
            for g in v.groups:
                if vg.get(g.group) in ("DEF-head", "DEF-jaw", "DEF-eye.L", "DEF-eye.R"):
                    w += g.weight
            if w > 0.0:
                p = ob.matrix_world @ v.co
                p = pivot + (p - pivot) * (1.0 + (HEAD_SCALE - 1.0) * min(1.0, w))
                v.co = ob.matrix_world.inverted() @ p


A_POSE_DEG = 58.0
# "poncho" (owner's current pick) or "daraa" (the tailored robe)
GARMENT = "poncho"


def a_pose(arm, meshes):
    """Bring the arms down into an A-pose and make it the rest pose, so the
    poncho drapes over lowered arms (no stiff panels off a T-pose). Godot's
    retargeter maps the A-pose rest back to the profile (fix_silhouette)."""
    bpy.context.view_layer.objects.active = arm
    for o in bpy.context.selected_objects:
        o.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    for side, sgn in (("L", 1.0), ("R", -1.0)):
        pb = arm.pose.bones["DEF-upper_arm." + side]
        head = pb.head.copy()
        # +angle about Y lowers the left arm (the old sign raised both arms)
        rot = Matrix.Translation(head) @ Matrix.Rotation(math.radians(A_POSE_DEG * sgn), 4, "Y") @ Matrix.Translation(-head)
        pb.matrix = rot @ pb.matrix
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    # bake the pose into the skinned meshes, then make it the rest pose
    for ob in meshes:
        for m in list(ob.modifiers):
            if m.type == "ARMATURE":
                bpy.context.view_layer.objects.active = ob
                for o in bpy.context.selected_objects:
                    o.select_set(False)
                ob.select_set(True)
                bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in meshes:
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm


def paint_smooth(ob, fn):
    """Per-vertex colours (interpolated across faces: smooth edges)."""
    me = ob.data
    if "Color" not in me.color_attributes:
        me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    ca = me.color_attributes["Color"]
    vcol = [fn(ob.matrix_world @ v.co, v.normal) for v in me.vertices]
    for poly in me.polygons:
        for li, vi in zip(poly.loop_indices, poly.vertices):
            ca.data[li].color = vcol[vi]


def recolor_body(body):
    for m in body.data.materials:
        if m and m.use_nodes:
            bsdf = m.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                for l in list(bsdf.inputs["Base Color"].links):
                    m.node_tree.links.remove(l)
                bsdf.inputs["Base Color"].default_value = SKIN
    kit.set_mat(body, "skin")
    kit.solid(body, SKIN)


def drape_poncho(arm, body):
    """A poncho sheet dropped on the T-posed body, draped by cloth simulation."""
    sh = bone_world(arm, "DEF-upper_arm.L")
    neck = bone_world(arm, "DEF-neck")
    width = 0.98          # across the shoulders, wings fall over the lowered arms
    length = 1.95         # front hem to back hem over the shoulders
    nx, ny = 44, 80
    bm = bmesh.new()
    verts = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            x = -width / 2 + width * i / nx
            y = -length / 2 + length * j / ny
            row.append(bm.verts.new((x, y, 0.0)))
        verts.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
    # head opening: a short slit across the middle, opened into an oval
    kill = [f for f in bm.faces if (f.calc_center_median().x / 0.085) ** 2 + (f.calc_center_median().y / 0.075) ** 2 < 1.0]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    poncho = kit.new_obj("Daraa", bm)
    poncho.location = Vector((0, neck.y, sh.z + 0.09))
    bpy.context.view_layer.update()
    # the sheet starts flat above the shoulders; pre-bend it a little so the
    # front and back fall on the right sides of the body
    for v in poncho.data.vertices:
        d = abs(v.co.y)
        v.co.z -= max(0.0, d - 0.12) * 0.9
    # colliders: the body, plus a soft hip "cage" so the hem hangs clear
    col = body.modifiers.new("Collision", "COLLISION")
    body.collision.thickness_outer = 0.012
    body.collision.cloth_friction = 6.0
    cl = poncho.modifiers.new("Cloth", "CLOTH")
    s = cl.settings
    s.quality = 8
    s.mass = 0.25
    s.tension_stiffness = 22
    s.compression_stiffness = 22
    s.shear_stiffness = 8
    s.bending_stiffness = 0.6
    s.air_damping = 2.0
    cl.collision_settings.use_self_collision = True
    cl.collision_settings.distance_min = 0.006
    cl.collision_settings.self_distance_min = 0.004
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 70
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = 70
    for f in range(1, 71):
        scene.frame_set(f)
    # bake the draped shape into the mesh
    dg = bpy.context.evaluated_depsgraph_get()
    ev = poncho.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    poncho.modifiers.clear()
    old = poncho.data
    poncho.data = me
    bpy.data.meshes.remove(old)
    me.transform(poncho.matrix_world)
    poncho.matrix_world = Matrix.Identity(4)
    body.modifiers.remove(col)
    # a little thickness and smoothing so it reads as cloth
    sm = poncho.modifiers.new("smooth", "CORRECTIVE_SMOOTH")
    sm.iterations = 4
    sub = poncho.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    kit.apply_mods(poncho)
    for p in poncho.data.polygons:
        p.use_smooth = True
    return poncho


def style_daraa(poncho, arm):
    """V-neck, embroidery, hem band: the poncho becomes a daraa."""
    neck = bone_world(arm, "DEF-neck")
    chest = bone_world(arm, "DEF-spine.003")
    me = poncho.data
    bm = bmesh.new()
    bm.from_mesh(me)
    v_top = neck.z + 0.02
    v_bot = chest.z - 0.08
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y < neck.y - 0.02 and v_bot < c.z < v_top:
            half = 0.012 + 0.075 * (c.z - v_bot) / (v_top - v_bot)
            if abs(c.x) < half:
                kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(me)
    bm.free()
    zs = [v.co.z for v in me.vertices]
    hem = min(zs)

    def col(p, n):
        front = p.y < neck.y - 0.02
        if front and v_bot - 0.02 < p.z < v_top + 0.01:
            half = 0.012 + 0.075 * (p.z - v_bot) / (v_top - v_bot)
            if abs(abs(p.x) - half) < 0.02:
                return GOLD
        # the big embroidered chest pocket (wearer's left, +x)
        pz0, pz1 = chest.z - 0.2, chest.z - 0.07
        if front and 0.03 < p.x < 0.15 and pz0 < p.z < pz1:
            u = (p.x - 0.03) / 0.12
            v = (p.z - pz0) / (pz1 - pz0)
            edge = min(u, 1 - u, v, 1 - v) < 0.11
            tri = abs((u * 4) % 1.0 - 0.5) * 2 > v * 1.6 and v < 0.55
            return GOLD if (edge or tri) else DARAA
        if p.z < hem + 0.035:
            return GOLD
        return DARAA_SHADE if n.z < -0.6 else DARAA
    paint_smooth(poncho, col)
    kit.set_mat(poncho, "cloth")


def build_extras(arm, body):
    parts = []
    head = bone_world(arm, "DEF-head")
    head_t = bone_world(arm, "DEF-head", True)
    eye = bone_world(arm, "DEF-eye.L")
    hc = Vector((0, head.y + 0.005, head.z + 0.1 * HEAD_SCALE))
    r = Vector((0.098, 0.112, 0.125)) * HEAD_SCALE
    # hawli: a fitted tagelmust (wound turban + litham veil, eye opening)
    wrap = hawli_wrap.build_hawli(arm, body, {"TURBAN": kit.srgb("#263A86"), "TURBAN_LIP": kit.srgb("#3A50A6"),
                                              "VEIL": kit.srgb("#22337A")}, HEAD_SCALE, open_face=FACE_OPEN, wound=True, eye_z=EYE_Z)
    kit.set_mat(wrap, "cloth")
    parts.append(("head", wrap))
    if FACE_FROM_PAINTING and LONG_HAIR:
        # hair escaping the turban (the painting's untidy locks); the turban's
        # front edge is ez(bone) + 0.094, the eyes sit at EYE_Z
        hair = boy_hair.build_hair(arm, body, eye.z + 0.094, EYE_Z)
        kit.set_mat(hair, "hair")
        parts.append(("head", hair))
    neck = bone_world(arm, "DEF-neck")
    collar = kit.lathe("HawliNeck", [(neck.z + 0.07, 0.065), (neck.z + 0.03, 0.08), (neck.z - 0.02, 0.105)],
                       seg=22, squash_y=0.85, wobble=0.05, center=Vector((0, neck.y, 0)))
    kit.solid(collar, kit.HAWLI)
    kit.set_mat(collar, "cloth")
    parts.append(("transfer", collar))
    # serwal and sandals
    for side, sx in (("L", 1.0), ("R", -1.0)):
        th = bone_world(arm, "DEF-thigh." + side)
        kn = bone_world(arm, "DEF-shin." + side)
        an = bone_world(arm, "DEF-foot." + side)
        toe = bone_world(arm, "DEF-toe." + side, True)
        mid = kn.lerp(an, 0.55)
        leg = kit.skin_tube("Serwal", [th + Vector((0, 0, 0.02)), kn, mid, an + Vector((0, 0, 0.03))],
                            [(0, 1), (1, 2), (2, 3)], [(0.1, 0.1), (0.082, 0.082), (0.068, 0.066), (0.046, 0.046)], subsurf=2)
        kit.solid(leg, kit.SERWAL)
        kit.set_mat(leg, "cloth")
        parts.append(("transfer", leg))
        # owner: sandals, not babouches. A leather sole under the foot (the
        # foot bones: sole at z 0, heel y +0.075, toe tip y -0.165) and three
        # straps: toe thong, instep band, heel sling. Bare toes show.
        for ob in build_sandal(an, sx):
            kit.set_mat(ob, "skin")
            parts.append(("transfer", ob))

    # (the old straight chest strap is replaced by build_baldric's loop)
    return parts


def paint_eyes(arm, eyes):
    """The souls-like base has blank eyeballs: paint a sclera, a dark-brown
    iris and a pupil around each eye's forward axis (vertex colours; the
    Godot eye material reads them)."""
    centres = {s: bone_world(arm, "DEF-eye." + s) for s in ("L", "R")}
    for ob in eyes:
        if ob.name != "Eyes":
            continue
        me = ob.data
        ca = me.color_attributes.get("Color") or me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        white, iris, pupil = kit.srgb("#EFE9E0"), kit.srgb("#3A2416"), kit.srgb("#0B0806")
        cols = []
        for v in me.vertices:
            p = ob.matrix_world @ v.co
            c = centres["L"] if (p - centres["L"]).length < (p - centres["R"]).length else centres["R"]
            d = (p - c).normalized()
            fwd = d.dot(Vector((0, -1, 0)))
            col = pupil if fwd > 0.93 else (iris if fwd > 0.74 else white)
            cols.append((col[0], col[1], col[2], 1.0))
        if ca.domain == "CORNER":
            for poly in me.polygons:
                for li, vi in zip(poly.loop_indices, poly.vertices):
                    ca.data[li].color = cols[vi]
        else:
            for i, c in enumerate(cols):
                ca.data[i].color = c
        me.color_attributes.active_color = ca
        print("EYES verts", len(me.vertices))


## iratimen (Tuareg sandals): a broad sole of natural tan leather, its edge
## dark with wear, and straps dyed deep red-brown, clearly darker than the
## skin (#8A492A) so the bare foot reads between them
SANDAL_SOLE = kit.srgb("#3E2516")
SANDAL_TOP = kit.srgb("#B4844F")
SANDAL_STRAP = kit.srgb("#4A1C14")
SILVER = kit.srgb("#C9CDD2")


def _slab(name, outline, z0, z1):
    """Extruded closed outline (list of (x, y)) between z0 and z1."""
    bm = bmesh.new()
    bot = [bm.verts.new((x, y, z0)) for x, y in outline]
    top = [bm.verts.new((x, y, z1)) for x, y in outline]
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit.new_obj(name, bm)


def build_sandal(an, sx):
    cx = an.x + 0.004 * sx
    heel_y, toe_y = 0.082, -0.172
    out = []
    pts = []
    for i in range(28):
        a = 2 * math.pi * i / 28
        t = 0.5 - 0.5 * math.cos(a)              # 0 at the heel, 1 at the toe
        y = heel_y + (toe_y - heel_y) * t
        w = 0.036 + 0.014 * math.sin(math.pi * min(1.0, t * 1.25)) ** 0.8   # wider at the ball
        if t > 0.85:
            w *= 1.0 - (t - 0.85) / 0.15 * 0.45
        pts.append((cx + math.sin(a) * w * sx * (1.0 if math.sin(a) * sx > 0 else 0.92), y))
    sole = _slab("SandalSole", pts, -0.016, -0.002)
    kit.paint(sole, lambda p, n: SANDAL_TOP if p.z > -0.004 and n.z > 0.5 else SANDAL_SOLE)
    out.append(sole)
    inner = an.x - 0.026 * sx
    outer = an.x + 0.03 * sx
    straps = [
        # toe thong: between the big toe and the second toe up to the instep
        ([Vector((inner + 0.012 * sx, -0.128, 0.0)), Vector((inner + 0.016 * sx, -0.105, 0.03)),
          Vector((an.x, -0.07, 0.05))], (0.0045, 0.0035)),
        # instep band, over the arch
        ([Vector((outer + 0.008 * sx, -0.07, 0.0)), Vector((outer, -0.068, 0.04)), Vector((an.x, -0.066, 0.06)),
          Vector((inner, -0.064, 0.042)), Vector((inner - 0.008 * sx, -0.062, 0.0))], (0.008, 0.0035)),
        # heel sling round the back of the ankle
        ([Vector((outer + 0.006 * sx, 0.02, 0.012)), Vector((outer + 0.004 * sx, 0.06, 0.035)), Vector((an.x, 0.088, 0.04)),
          Vector((inner - 0.004 * sx, 0.06, 0.035)), Vector((inner - 0.006 * sx, 0.02, 0.012))], (0.006, 0.0035)),
    ]
    # ankle wraps (the lineup's sandals): two straps cross up from the
    # instep band's sides over the instep to a cuff wound round the ankle
    # over the serwal hem
    cuff_z = 0.07
    ac = Vector((an.x, 0.006, cuff_z))
    cuff = []
    for i in range(13):
        a = math.tau * i / 12
        cuff.append(ac + Vector((math.cos(a) * 0.05, math.sin(a) * 0.056, 0.006 * math.sin(a * 2.0))))
    straps.append((cuff, (0.0055, 0.003)))
    straps.append(([Vector((outer, -0.066, 0.03)), Vector((an.x - 0.004 * sx, -0.045, 0.062)), Vector((inner + 0.004 * sx, -0.02, cuff_z))], (0.005, 0.003)))
    straps.append(([Vector((inner, -0.064, 0.03)), Vector((an.x + 0.004 * sx, -0.043, 0.06)), Vector((outer - 0.004 * sx, -0.018, cuff_z))], (0.005, 0.003)))
    for chain, r in straps:
        st = kit.skin_tube("SandalStrap", chain, [(i, i + 1) for i in range(len(chain) - 1)], [r] * len(chain), subsurf=1)
        kit.solid(st, SANDAL_STRAP)
        out.append(st)
    return out


def _ring(name, centre, axis, r, minor, seg=20, mseg=6):
    """Torus around `axis` through `centre`."""
    bm = bmesh.new()
    q = axis.normalized().to_track_quat("Z", "Y")
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ring = []
        for k in range(mseg):
            b = 2 * math.pi * k / mseg
            rr = r + minor * math.cos(b)
            ring.append(bm.verts.new(centre + q @ Vector((math.cos(a) * rr, math.sin(a) * rr, minor * math.sin(b)))))
        rings.append(ring)
    for i in range(seg):
        for k in range(mseg):
            bm.faces.new((rings[i][k], rings[(i + 1) % seg][k], rings[(i + 1) % seg][(k + 1) % mseg], rings[i][(k + 1) % mseg]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = kit.new_obj(name, bm)
    for pp in ob.data.polygons:
        pp.use_smooth = True
    return ob


def build_details(arm, poncho):
    """Small things that make him a person: a leather amulet (tcherot) on a
    cord over the daraa, a silver bracelet and a leather wrist cord."""
    parts = []
    neck = bone_world(arm, "DEF-neck")
    chest = bone_world(arm, "DEF-spine.003")
    # amulet: a flat leather square with a silver plate, on the chest just
    # below the V; cords run up to the neck (under the litham)
    c = Vector((0.0, neck.y - 0.12, chest.z - 0.02))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((0.042, 0.012, 0.048)), verts=bm.verts)
    bmesh.ops.rotate(bm, cent=Vector(), matrix=Matrix.Rotation(math.radians(45), 3, "Y"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts)
    am = kit.new_obj("Amulet", bm)
    sub = am.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    kit.apply_mods(am)
    kit.paint(am, lambda p, n: SILVER if n.y < -0.5 and abs(p.x - c.x) + abs(p.z - c.z) < 0.014 else kit.srgb("#5A3420"))
    daraa_tailor.hug(am, poncho, 0.012)
    parts.append(am)
    top = am.matrix_world @ max((v.co for v in am.data.vertices), key=lambda v: v.z)
    for sx in (1.0, -1.0):
        cord = kit.skin_tube("AmuletCord", [top, Vector((0.035 * sx, neck.y - 0.1, neck.z - 0.02)),
                                            Vector((0.06 * sx, neck.y - 0.04, neck.z + 0.03))], [(0, 1), (1, 2)],
                             [(0.0025, 0.0025)] * 3, subsurf=1)
        daraa_tailor.hug(cord, poncho, 0.006)
        kit.solid(cord, kit.srgb("#2A1810"))
        parts.append(cord)
    # wrists: silver bangle on the right, a knotted leather cord on the left
    for side, col, minor in (("R", SILVER, 0.0055), ("L", kit.srgb("#6A2E1A"), 0.004)):
        f = bone_world(arm, "DEF-forearm." + side)
        h = bone_world(arm, "DEF-hand." + side)
        at = f.lerp(h, 0.9)
        ring = _ring("Bangle", at, h - f, 0.034, minor)
        kit.solid(ring, col)
        parts.append(ring)
    return parts


BALDRIC = kit.srgb("#5A2E1A")
BALDRIC_EDGE = kit.srgb("#3A1C10")
BRASS = kit.srgb("#B8913A")


def build_baldric(arm, poncho):
    """The sword belt (the Saharan lineup's leather straps): a 3 cm leather
    strap worn OVER the daraa in a loop over the right shoulder, where the
    takouba's hilt sits: across the chest to the left hip and back up
    behind, so the scabbard rides diagonally on the back. Laid on the cloth:
    each point snapped to the nearest daraa point and lifted along its
    normal; the strap lies flat (its width in the cloth's tangent plane).
    A brass buckle on the chest, brass studs every 6 cm, darker edges."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(poncho, dg)
    pw = poncho.matrix_world
    pwi = pw.inverted()
    neck = bone_world(arm, "DEF-neck")
    chest = bone_world(arm, "DEF-spine.003")
    hips = bone_world(arm, "DEF-hips")
    sh_r = bone_world(arm, "DEF-upper_arm.R")
    # the loop (Blender: the boy looks toward -y, his right is -x)
    ctrl = [
        Vector((sh_r.x * 0.62, neck.y, neck.z - 0.01)),          # over the right shoulder
        Vector((sh_r.x * 0.35, neck.y - 0.12, chest.z + 0.03)),
        Vector((0.02, neck.y - 0.16, chest.z - 0.06)),           # across the chest
        Vector((0.11, neck.y - 0.16, hips.z + 0.16)),
        Vector((0.17, neck.y - 0.04, hips.z + 0.10)),            # the left hip
        Vector((0.15, neck.y + 0.12, hips.z + 0.13)),
        Vector((0.0, neck.y + 0.16, chest.z - 0.02)),            # up across the back
        Vector((sh_r.x * 0.4, neck.y + 0.11, chest.z + 0.05)),
        Vector((sh_r.x * 0.62, neck.y, neck.z - 0.01)),
    ]
    # smooth the loop (Catmull-Rom), ~1 cm steps
    pts = []
    for i in range(len(ctrl) - 1):
        p0 = ctrl[i - 1] if i > 0 else ctrl[-2]
        p1, p2 = ctrl[i], ctrl[i + 1]
        p3 = ctrl[i + 2] if i + 2 < len(ctrl) else ctrl[1]
        n = max(2, int((p2 - p1).length / 0.012))
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            pts.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    # the daraa is thickened (inner and outer surfaces): cast from OUTSIDE
    # toward the body's axis so the first hit is the outer cloth
    hits = []
    for p in pts:
        axis = Vector((0.0, neck.y, p.z))
        out = p - axis
        # over the shoulder: from above too (blended in, no kink at the collar)
        up = min(1.0, max(0.0, (p.z - (neck.z - 0.12)) / 0.10))
        out += Vector((0, 0, 0.6 * up * up * (3.0 - 2.0 * up))) * out.length
        out.normalize()
        o = p + out * 0.4
        loc, nrm, _i, _d = tree.ray_cast(pwi @ o, (pwi.to_3x3() @ -out).normalized(), 0.8)
        if loc is None:
            continue
        loc = pw @ loc
        nrm = (pw.to_3x3() @ nrm).normalized()
        if nrm.dot(out) < 0.0:
            nrm = -nrm
        hits.append((p, out, (loc - p).dot(out), nrm))
    # a strap under tension bridges the folds: it lies on the cloth's upper
    # envelope (the fold crests), not in the valleys. Running max of the
    # height over +-5 cm, then smoothed; normals averaged over the window
    n = len(hits)
    W = 4
    env = [max(hits[(i + j) % n][2] for j in range(-W, W + 1)) for i in range(n)]
    for _ in range(3):
        env = [(env[i - 1] + 2.0 * env[i] + env[(i + 1) % n]) * 0.25 for i in range(n)]
    on = []
    for i, (p, out, _h, _nrm) in enumerate(hits):
        nrm = Vector((0, 0, 0))
        for j in range(-W, W + 1):
            nrm += hits[(i + j) % n][3]
        nrm = (nrm.normalized() + out).normalized()
        on.append((p + out * (env[i] + 0.008), nrm))
    bm = bmesh.new()
    cols = {}
    rows = []
    L = 0.0
    n = len(on)
    for i, (p, nrm) in enumerate(on):
        q = on[(i + 1) % n][0] - on[i - 1][0]
        side = q.normalized().cross(nrm).normalized()
        if i > 0:
            L += (p - on[i - 1][0]).length
        row = []
        for u in (-1.0, -0.7, 0.7, 1.0):
            v = bm.verts.new(p + side * 0.015 * u)
            stud = abs(u) < 0.8 and (L % 0.06) < 0.008
            c = BRASS if stud else (BALDRIC_EDGE if abs(u) > 0.9 else BALDRIC)
            cols[v] = c
            row.append(v)
        rows.append(row)
    for i in range(n):
        a, b = rows[i], rows[(i + 1) % n]
        for k in range(3):
            bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    bm.verts.index_update()
    keep = {v.index: (c[0], c[1], c[2], 1.0) for v, c in cols.items()}
    me = bpy.data.meshes.new("Baldric")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Baldric", me)
    bpy.context.scene.collection.objects.link(ob)
    daraa_tailor._write_colors(ob, keep)
    daraa_tailor.thicken(ob, 0.003)
    # laid on the robe as it hangs over his lifted arms: in to the ribs at his
    # left side, or it stands off like a hoop when the arms are down
    for v in ob.data.vertices:
        x, front = strap_weights.drawn_tight(v.co.x, -v.co.y)
        v.co.x, v.co.y = float(x), -float(front)
    parts = [ob]
    # the buckle: a brass frame on the chest
    bi = min(range(n), key=lambda i: (on[i][0] - Vector((0.03, neck.y - 0.17, chest.z - 0.07))).length)
    bp, bn = on[bi]
    fwd = (on[(bi + 1) % n][0] - on[bi - 1][0]).normalized()
    ring = _ring("BaldricBuckle", bp + bn * 0.003, bn, 0.019, 0.004, seg=4, mseg=4)
    kit.solid(ring, BRASS)
    parts.append(ring)
    return parts


def add_root(arm):
    """The humanoid profile's Root: a bone on the ground under the hips,
    pointing up, parent of the hips (Godot's SkeletonProfileHumanoid and the
    usual game rig: root motion, ground-relative attachment). The souls-like
    clips carry no Root tracks, so it stays at its rest (identity) and the
    hips keep exactly their old skeleton-space poses."""
    bpy.context.view_layer.objects.active = arm
    for o in bpy.context.selected_objects:
        o.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    root = eb.new("root")
    root.head = (0.0, 0.0, 0.0)
    root.tail = (0.0, 0.0, 0.2)
    root.roll = 0.0
    hips = eb["DEF-hips"]
    hips.use_connect = False
    hips.parent = root
    bpy.ops.object.mode_set(mode="OBJECT")


def calm_hem(ob, hip_z):
    hips = ob.vertex_groups.get("DEF-hips") or ob.vertex_groups.new(name="DEF-hips")
    legs = [ob.vertex_groups[n] for n in ob.vertex_groups.keys() if n.startswith(("DEF-thigh", "DEF-shin"))]
    for v in ob.data.vertices:
        z = (ob.matrix_world @ v.co).z
        if z > hip_z + 0.05:
            continue
        k = min(1.0, (hip_z + 0.05 - z) / 0.3)
        keep = 1.0 - 0.6 * k
        for g in v.groups:
            grp = ob.vertex_groups[g.group]
            if grp in legs:
                grp.add([v.index], g.weight * keep, "REPLACE")
        hips.add([v.index], 0.6 * k, "ADD")


## The face is the owner's painting (boy_face): the head is reshaped to its
## landmarks and the painting projected onto it; the litham is lowered.
FACE_FROM_PAINTING = True
## owner: no long hair (boy_hair kept for reference, off)
LONG_HAIR = False
## owner: "keep just the eyes for now": the litham is up (eye slit), the
## painted eyes look out of it; the open face is kept for later
FACE_OPEN = False
EYE_Z = 1.418


def main():
    global SKIN
    arm, body = load_base()
    eyes = [bpy.data.objects[n] for n in ("Eyes", "Lashes") if n in bpy.data.objects]
    enlarge_head(arm, [body] + eyes)
    a_pose(arm, [body] + eyes)
    if FACE_FROM_PAINTING:
        meta = boy_face.load_meta()
        # the painted lashes replace the mesh ones
        for o in [o for o in eyes if o.name == "Lashes"]:
            eyes.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)
        # the body's skin matches the (graded) painting
        SKIN = kit.srgb("#%02X%02X%02X" % tuple(int(round(c * 255)) for c in meta["skin_srgb"]))
        frame = boy_face.warp_face(arm, body, eyes, meta)
        global EYE_Z
        EYE_Z = frame[2]
        recolor_body(body)
        boy_face.project(body, eyes, meta, frame, SKIN)
    else:
        recolor_body(body)
        paint_eyes(arm, eyes)
    # v3: a tailored coat/poncho cut (daraa_tailor) replaces the cloth-sim
    # sheet (drape_poncho/style_daraa, kept for reference)
    cols = {"DARAA": DARAA, "SHADE": DARAA_SHADE, "GOLD": GOLD, "INDIGO": kit.srgb("#1E2F6B")}
    sleeves = []
    if GARMENT == "poncho":
        poncho = daraa_tailor.build_poncho(arm, body, cols)
        daraa_tailor.thicken(poncho)
        daraa_tailor.weight_poncho(poncho, body, arm)
        for side in ("L", "R"):
            sl = daraa_tailor.build_shirt_sleeve(arm, side, kit.srgb("#EDE6D8"))
            daraa_tailor.push_out(sl, body, 0.01)
            kit.parent_to(sl, arm)
            sleeves.append(sl)
    else:
        poncho = daraa_tailor.build_body(arm, body, cols)
        daraa_tailor.thicken(poncho)
        daraa_tailor.weight_body(poncho, body, arm)
        for side in ("L", "R"):
            sl = daraa_tailor.build_sleeve(arm, side, cols)
            daraa_tailor.thicken(sl, 0.006)
            kit.parent_to(sl, arm)
            sleeves.append(sl)
    for ob in [poncho] + sleeves:
        kit.set_mat(ob, "cloth")
    extras = build_extras(arm, body)
    for kind, ob in list(extras):
        if ob.name.startswith("Strap"):
            if GARMENT == "poncho":
                # the sword's strap runs under the poncho: not worth a mesh
                extras.remove((kind, ob))
                bpy.data.objects.remove(ob, do_unlink=True)
            else:
                daraa_tailor.hug(ob, poncho, 0.004)
    for kind, obs in (("transfer", build_details(arm, poncho)), ("on the cloth", build_baldric(arm, poncho))):
        for ob in obs:
            kit.set_mat(ob, "skin")
            extras.append((kind, ob))
    for kind, ob in extras:
        if ob.name.startswith("Serwal"):
            daraa_tailor.push_out(ob, body, 0.012)    # knees showed through
        if ob.name.startswith("SandalStrap"):
            daraa_tailor.push_out(ob, body, 0.004)    # straps rest on the skin
    to_join = []
    for kind, ob in extras:
        if kind == "head":
            vg = ob.vertex_groups.new(name="DEF-head")
            vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")
        elif kind == "transfer":
            kit.transfer_weights(body, ob, arm)
        kit.parent_to(ob, arm)
        to_join.append(ob)
    calm_hem(poncho, bone_world(arm, "DEF-hips").z)
    for kind, ob in extras:
        if kind == "on the cloth":
            daraa_tailor.weight_like(ob, poncho)
    kit.parent_to(poncho, arm)
    # keep the body (with its own armature modifier) and eyes as they are;
    # join the clothes into one mesh
    clothes = kit.join([poncho] + sleeves + to_join, "Clothes")
    mods = [m for m in clothes.modifiers if m.type == "ARMATURE"]
    for m in mods[1:]:
        clothes.modifiers.remove(m)
    add_root(arm)
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in [arm, body, clothes] + eyes:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "boy2.glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_apply=False, export_yup=True, export_skins=True,
                              export_vertex_color="ACTIVE")
    # how the robe goes with him, his shirt, and the strap that follows the robe
    robe_weights.main(os.path.join(OUT, "boy2.glb"))
    strap_weights.main(os.path.join(OUT, "boy2.glb"))
    print("BOY2 tris body", sum(len(p.vertices) - 2 for p in body.data.polygons),
          "clothes", sum(len(p.vertices) - 2 for p in clothes.data.polygons))


if __name__ == "__main__":
    main()
