"""Pictures of the rig: body beside skeleton (Workbench).
python3 film_rig.py <AGLS Content> <rig.blend> <out dir> <still|clip[:step][,clip..]> [view]"""
import os, sys, math
import numpy as np
import bpy
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import agls_clip
AG, BL, OUT, WHAT = sys.argv[1:5]
VIEW = sys.argv[5] if len(sys.argv) > 5 else 'body'
SK = os.path.join(AG, 'AdvancedLocomotionV4/CharacterAssets/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset')
bpy.ops.wm.open_mainfile(filepath=BL)
sc = bpy.context.scene
rig, body = bpy.data.objects['North_rig'], bpy.data.objects['North_stand_in']
SKIP = {'Controls', 'AGLS root and IK'}
for b in rig.data.bones:                 # drawn bones must follow, skinned or not
    b.use_deform = True
RIGHT = (0.870, 0.492) if WHAT != 'still' else (1.0, 0.0)   # the camera's
v, f, col, own = [], [], [], []
for b in rig.data.bones:
    c = b.collections[0].name
    if c in SKIP and b.name != 'BackpackAttach':
        continue
    L = b.length
    r = min(max(L * 0.12, 0.0026), 0.017) * (0.8 if c.startswith('Added') else 1.0)
    pts = [(0, 0, 0), (r, L * .14, 0), (0, L * .14, r), (-r, L * .14, 0), (0, L * .14, -r), (0, L, 0)]
    i = len(v)
    v += [b.matrix_local @ Vector(p) for p in pts]
    tri = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)]
    f += [tuple(i + k for k in t) for t in tri]
    col += [tuple(b.color.custom.normal)] * 8
    own += [b.name] * 6
me = bpy.data.meshes.new('bones')
me.from_pydata(v, [], f)
bo = bpy.data.objects.new('bones', me)
sc.collection.objects.link(bo)
mats = {}
for p, c in zip(me.polygons, col):
    k = tuple(round(x, 3) for x in c)
    if k not in mats:
        m = bpy.data.materials.new(str(k)); m.diffuse_color = (*[x ** 2.2 for x in k], 1)
        me.materials.append(m); mats[k] = len(me.materials) - 1
    p.material_index = mats[k]
for nm in set(own):
    bo.vertex_groups.new(name=nm).add([i for i, o in enumerate(own) if o == nm], 1, 'REPLACE')
bo.modifiers.new('rig', 'ARMATURE').object = rig
# the body twice: dressed, and as a glass shell round the bones
gap = 0.72 if VIEW == 'body' else 0.0
shell = body.copy(); shell.data = body.data.copy(); sc.collection.objects.link(shell)
shell.data.materials.clear()
gm = bpy.data.materials.new('glass'); gm.diffuse_color = (.80, .86, .95, .09); shell.data.materials.append(gm)
E1 = bpy.data.objects.new('e1', None); E2 = bpy.data.objects.new('e2', None)
for ob, dx in ((body, -gap), (shell, gap), (bo, gap)):       # slide after posing
    ob.parent = None
    g = bpy.data.node_groups.new('slide', 'GeometryNodeTree')
    g.interface.new_socket('G', in_out='INPUT', socket_type='NodeSocketGeometry'); g.interface.new_socket('G', in_out='OUTPUT', socket_type='NodeSocketGeometry')
    a, b, t = g.nodes.new('NodeGroupInput'), g.nodes.new('NodeGroupOutput'), g.nodes.new('GeometryNodeTransform')
    t.inputs['Translation'].default_value = (dx * RIGHT[0], dx * RIGHT[1], 0)
    g.links.new(a.outputs[0], t.inputs[0]); g.links.new(t.outputs[0], b.inputs[0])
    ob.modifiers.new('slide', 'NODES').node_group = g
bpy.ops.mesh.primitive_plane_add(size=30)
fl = bpy.context.object
fm = bpy.data.materials.new('floor'); fm.diffuse_color = (.20, .21, .23, 1); fl.data.materials.append(fm)
sh = sc.display.shading
sh.light, sh.color_type, sh.show_shadows, sh.shadow_intensity = 'STUDIO', 'MATERIAL', True, .25
sh.show_cavity = True
sh.show_xray = False
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.render_aa = '8'
sc.view_settings.view_transform = 'Standard'
w = sc.world or bpy.data.worlds.new('w'); sc.world = w; w.color = (.20, .21, .23)
sh.background_type = 'WORLD'
# average each texture into the material's plain colour (Workbench has one colour mode)
for m in body.data.materials:
    tex = [n for n in m.node_tree.nodes if n.type == 'TEX_IMAGE' and 'normal' not in n.image.name and 'nor' not in n.image.name]
    if tex:
        im = tex[0].image
        px = np.empty(len(im.pixels), np.float32); im.pixels.foreach_get(px)
        c = px.reshape(-1, 4)[::97, :3]; c = c[c.sum(1) > .15].mean(0)
        m.diffuse_color = (*c, 1)
PAL = {'Skin': (.42, .24, .15), 'Forearms': (.42, .24, .15), 'Groom': (.02, .018, .016), 'Twill': (.11, .16, .08), 'Canvas': (.17, .17, .14), 'Webbing': (.17, .13, .07),
       'Waxed leather': (.09, .06, .05), 'Hide gloves': (.05, .05, .05), 'Hardware': (.4, .38, .33), 'Rubber': (.03, .03, .03)}
for m in body.data.materials:
    if m.name in PAL:
        m.diffuse_color = (*PAL[m.name], 1)
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam


def look(at, frm, lens):
    cam.data.lens = lens
    cam.location = Vector(frm)
    cam.rotation_euler = (Vector(at) - cam.location).to_track_quat('-Z', 'Y').to_euler()


os.makedirs(OUT, exist_ok=True)
if WHAT == 'still':
    sc.render.resolution_x, sc.render.resolution_y = 1400, 1400
    if VIEW == 'body':
        look((0, 0, .93), (0, -6.4, 1.05), 72)
    elif VIEW == 'hand':
        body.hide_render = True
        look((.60, -.03, 1.07), (.15, -.75, 1.35), 85)
    elif VIEW == 'face':
        body.hide_render = True
        look((0, 0, 1.72), (.42, -.95, 1.78), 85)
    elif VIEW == 'back':
        look((0, 0, .93), (0, 5.6, 1.35), 72)
    sc.render.filepath = os.path.join(OUT, 'still_%s.png' % VIEW)
    bpy.ops.render.render(write_still=True)
else:
    files = {fn[:-7]: os.path.join(d, fn) for d, _, fs in os.walk(AG) for fn in fs if fn.endswith('.uasset')}
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sh.show_shadows = sh.show_cavity = False
    sc.display.render_aa = 'FXAA'
    # a thinner shell: its hidden layers cost the most
    shell.shape_key_clear()
    dm = shell.modifiers.new('thin', 'DECIMATE'); dm.ratio = .12
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.modifier_move_to_index(modifier='thin', index=0)
    bpy.ops.object.modifier_apply(modifier='thin')
    STEP = 1
    k = 0
    for spec in WHAT.split(','):
        name, _, lim = spec.partition(':')
        act, n, wpos = agls_clip.put(rig, files[name], SK)
        for fr in ([int(q) for q in lim.split('+')] if '+' in lim else range(0, min(n, int(lim or n)), STEP)):
            sc.frame_set(fr + 1)
            p = wpos['pelvis'][fr][:3, 3]
            c = Vector((p[0], p[1], p[2] * .9 + .08))
            look(c, c + Vector((2.6, -4.6, .75)), 52)
            sc.render.filepath = os.path.join(OUT, '%05d.png' % k); k += 1
            bpy.ops.render.render(write_still=True)
        print('CLIP', name, n, 'to', k, flush=True)
