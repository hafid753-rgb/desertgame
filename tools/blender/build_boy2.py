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
    belgha babouches, sword strap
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
import daraa_tailor  # noqa: E402
import hawli_wrap  # noqa: E402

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
                                              "VEIL": kit.srgb("#22337A")}, HEAD_SCALE)
    kit.set_mat(wrap, "cloth")
    parts.append(("head", wrap))
    neck = bone_world(arm, "DEF-neck")
    collar = kit.lathe("HawliNeck", [(neck.z + 0.07, 0.065), (neck.z + 0.03, 0.08), (neck.z - 0.02, 0.105)],
                       seg=22, squash_y=0.85, wobble=0.05, center=Vector((0, neck.y, 0)))
    kit.solid(collar, kit.HAWLI)
    kit.set_mat(collar, "cloth")
    parts.append(("transfer", collar))
    # serwal and babouches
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
        heel = Vector((an.x, an.y + 0.045, 0.035))
        mid2 = Vector((an.x, (an.y + toe.y) * 0.5, 0.035))
        tip = Vector((an.x, toe.y + 0.01, 0.022))
        shoe = kit.skin_tube("Babouche", [heel, mid2, tip], [(0, 1), (1, 2)],
                             [(0.038, 0.034), (0.043, 0.036), (0.012, 0.012)], subsurf=2)
        kit.paint(shoe, lambda p, n: kit.BABOUCHE_DARK if p.z < 0.012 else kit.BABOUCHE)
        kit.set_mat(shoe, "skin")
        parts.append(("transfer", shoe))
    ch = bone_world(arm, "DEF-spine.003")
    hp = bone_world(arm, "DEF-hips")
    strap = kit.tube_along("Strap", Vector((-0.12, ch.y - 0.15, ch.z + 0.1)), Vector((0.17, hp.y - 0.19, hp.z + 0.05)),
                           0.011, 0.011, seg=6, rings=4)
    kit.solid(strap, kit.LEATHER_DARK)
    kit.set_mat(strap, "skin")
    parts.append(("transfer", strap))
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


def main():
    arm, body = load_base()
    eyes = [bpy.data.objects[n] for n in ("Eyes", "Lashes") if n in bpy.data.objects]
    enlarge_head(arm, [body] + eyes)
    a_pose(arm, [body] + eyes)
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
    for kind, ob in extras:
        if ob.name.startswith("Serwal"):
            daraa_tailor.push_out(ob, body, 0.012)    # knees showed through
    to_join = []
    for kind, ob in extras:
        if kind == "head":
            vg = ob.vertex_groups.new(name="DEF-head")
            vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")
        else:
            kit.transfer_weights(body, ob, arm)
        kit.parent_to(ob, arm)
        to_join.append(ob)
    calm_hem(poncho, bone_world(arm, "DEF-hips").z)
    kit.parent_to(poncho, arm)
    # keep the body (with its own armature modifier) and eyes as they are;
    # join the clothes into one mesh
    clothes = kit.join([poncho] + sleeves + to_join, "Clothes")
    mods = [m for m in clothes.modifiers if m.type == "ARMATURE"]
    for m in mods[1:]:
        clothes.modifiers.remove(m)
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in [arm, body, clothes] + eyes:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "boy2.glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_apply=False, export_yup=True, export_skins=True,
                              export_vertex_color="ACTIVE")
    print("BOY2 tris body", sum(len(p.vertices) - 2 for p in body.data.polygons),
          "clothes", sum(len(p.vertices) - 2 for p in clothes.data.polygons))


if __name__ == "__main__":
    main()
