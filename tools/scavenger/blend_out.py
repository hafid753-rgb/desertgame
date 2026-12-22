"""The finished man as a Blender file to open and work on: rig, meshes, textures as materials, a light and a camera.
python3 blend_out.py <out.blend> <folder with his textures>   (private, like the .glb: AGLS's joints are in it)"""
import sys, os, math
import bpy
from mathutils import Vector
OUT, TEX = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]); W = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work') + '/'
bpy.ops.wm.open_mainfile(filepath=W + 'Scavenger.blend')


def img(n, data=False):
    for e in ('.jpg', '.png'):
        if os.path.exists(os.path.join(TEX, n + e)):
            i = bpy.data.images.load(os.path.join(TEX, n + e), check_existing=True); i.colorspace_settings.name = 'Non-Color' if data else 'sRGB'; return i
    raise FileNotFoundError(n)


def nodes(name):
    m = bpy.data.materials[name]; m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); b = nt.nodes.new('ShaderNodeBsdfPrincipled'); o = nt.nodes.new('ShaderNodeOutputMaterial'); o.location = (320, 0); nt.links.new(b.outputs[0], o.inputs[0]); return m, nt, b


def tex(nt, n, data, y): t = nt.nodes.new('ShaderNodeTexImage'); t.image = img(n, data); t.location = (-620, y); return t


def full(name, s, cloth=False, skin=False):
    m, nt, b = nodes(name); L = nt.links; L.new(tex(nt, s + '_colour', False, 300).outputs[0], b.inputs['Base Color']); k = nt.nodes.new('ShaderNodeSeparateColor'); k.location = (-300, 0); L.new(tex(nt, s + '_orm', True, 0).outputs[0], k.inputs[0]); L.new(k.outputs[1], b.inputs['Roughness']); L.new(k.outputs[2], b.inputs['Metallic']); n = nt.nodes.new('ShaderNodeNormalMap'); n.location = (-300, -300); L.new(tex(nt, s + '_normal', True, -300).outputs[0], n.inputs['Color']); L.new(n.outputs[0], b.inputs['Normal'])
    if skin: b.inputs['Subsurface Weight'].default_value = .10; b.inputs['Subsurface Radius'].default_value = (.008, .003, .0015); b.inputs['Subsurface Scale'].default_value = 1; b.inputs['Specular IOR Level'].default_value = .4
    if cloth: b.inputs['Specular IOR Level'].default_value = .25


for n, s in (('Scav Coat', 'coat'), ('Scav Cloth', 'cloth'), ('Scav Gear', 'gear')): full(n, s, cloth=n != 'Scav Gear')
full('Scav Face', 'face', skin=True); full('Scav Arms', 'arms', skin=True)
m, nt, b = nodes('Scav Hair'); t = tex(nt, 'hair', False, 100); v = nt.nodes.new('ShaderNodeVertexColor'); v.layer_name = 'Color'; v.location = (-620, -200); x = nt.nodes.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = 1; x.location = (-260, 0); g = nt.nodes.new('ShaderNodeVectorMath'); g.operation = 'SCALE'; g.inputs[3].default_value = 2.6; g.location = (-430, 100); L = nt.links; L.new(t.outputs[0], g.inputs[0]); L.new(g.outputs[0], x.inputs[6]); L.new(v.outputs[0], x.inputs[7]); L.new(x.outputs[2], b.inputs['Base Color']); L.new(t.outputs[1], b.inputs['Alpha']); b.inputs['Roughness'].default_value = .55
m, nt, b = nodes('Scav Eye'); t = tex(nt, 'eye_colour', False, 100); nt.links.new(t.outputs[0], b.inputs['Base Color']); nt.links.new(t.outputs[1], b.inputs['Alpha']); b.inputs['Roughness'].default_value = .08
m, nt, b = nodes('Scav Iris'); nt.links.new(tex(nt, 'iris_colour', False, 100).outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .3
for n, c in (('Scav Pupil', (.002, .002, .002, 1)), ('Scav Lash', (.02, .015, .012, 1)), ('Scav Mouth', (.12, .03, .03, 1))):
    if n in bpy.data.materials: _, _, b = nodes(n); b.inputs['Base Color'].default_value = c; b.inputs['Roughness'].default_value = .6
# ------------------------------------------------------------------ light, camera, and the view opens with his materials on
for n, p, e, size, c in (('Key', (-2.6, -2.8, 3.2), 330, 1.6, (1, .87, .72)), ('Fill', (2.8, -2.0, 1.8), 70, 2.4, (.72, .84, 1)), ('Rim', (1.6, 2.8, 2.8), 300, 1.2, (1, .82, .62))):
    l = bpy.data.lights.new(n, 'AREA'); l.energy = e; l.size = size; l.color = c; o = bpy.data.objects.new(n, l); o.location = p; o.rotation_euler = (Vector((0, 0, 1.1)) - o.location).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(o)
cam = bpy.data.cameras.new('Camera'); cam.lens = 85; o = bpy.data.objects.new('Camera', cam); o.location = (-2.6, -4.9, 1.45); o.rotation_euler = (Vector((0, 0, .94)) - o.location).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(o); sc = bpy.context.scene; sc.camera = o; sc.render.resolution_x, sc.render.resolution_y = 1080, 1620; w = bpy.data.worlds.new('World') if not bpy.data.worlds else bpy.data.worlds[0]; sc.world = w; w.use_nodes = True; bg = [n for n in w.node_tree.nodes if n.type == 'BACKGROUND']
if bg: bg[0].inputs[0].default_value = (.30, .27, .24, 1); bg[0].inputs[1].default_value = .35
for s in bpy.data.screens:
    for a in s.areas:
        for sp in a.spaces:
            if sp.type == 'VIEW_3D': sp.shading.type = 'MATERIAL'; sp.clip_start = .01
rig = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]; rig.show_in_front = False; rig.data.display_type = 'STICK'
bpy.context.scene.render.engine = 'CYCLES'; bpy.context.scene.cycles.samples = 64; os.makedirs(os.path.dirname(OUT), exist_ok=True); bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True); bpy.ops.file.make_paths_relative(); bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True); print('>> DONE', OUT, os.path.getsize(OUT) // 1024, 'KB', [i.filepath for i in bpy.data.images][:3])
if len(sys.argv) > 3: sc.render.filepath = sys.argv[3]; sc.cycles.samples = 16; sc.render.resolution_percentage = 50; bpy.ops.render.render(write_still=True)
