"""Shared helpers: Reom base, morphs, materials, lights, renders."""
import bpy, numpy as np, os, math, glob
from mathutils import Vector
REOM = 'res/cmdb/characters/reom/'
MATS = ['Sclera_Cornea', 'Iris', 'Pupil', 'Face', 'Torso', 'Arms', 'Legs', 'Mouth', 'Tongue', 'Gums', 'Teeth']


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def reom():
    """-> dict(V, F, mi, uv(per loop), attrs)"""
    bpy.ops.wm.open_mainfile(filepath=REOM + 'char.blend'); o = bpy.data.objects['cm_reom']; me = o.data; n = len(me.vertices)
    V = np.empty(n * 3); me.vertices.foreach_get('co', V); mi = np.empty(len(me.polygons), int); me.polygons.foreach_get('material_index', mi); uv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get('uv', uv)
    return dict(V=V.reshape(-1, 3), F=[list(p.vertices) for p in me.polygons], mi=mi, uv=uv.reshape(-1, 2))


def morph(name, layer='L2'):
    p = REOM + 'morphs/%s/%s' % (layer, name)
    if os.path.exists(p + '.npy'):
        return np.load(p + '.npy'), None
    z = np.load(p + '.npz'); return z['delta'], z['idx']


def mesh(name, V, F, mi=None, uv=None, mats=(), smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(map(float, v)) for v in V], [], [list(map(int, f)) for f in F])
    if uv is not None: me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.asarray(uv, float).ravel())
    for m in mats: me.materials.append(m)
    if mi is not None: me.polygons.foreach_set('material_index', np.asarray(mi, np.int32))
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.update(); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); return o


def img(path, data=False):
    im = bpy.data.images.load(path, check_existing=True); im.colorspace_settings.name = 'Non-Color' if data else 'sRGB'; return im


def skin_mats(res='4K', mel=.45, bump=.0009, tint=(1, 1, 1), sss=.12):
    out = []
    T = REOM + 'textures/%s/' % res
    for m in MATS:
        mt = bpy.data.materials.new(m); mt.use_nodes = True; nt = mt.node_tree; N, L = nt.nodes, nt.links; b = N['Principled BSDF']; out.append(mt)
        def tex(p, d=False):
            t = N.new('ShaderNodeTexImage'); t.image = img(p, d); return t
        if m in ('Face', 'Torso', 'Arms', 'Legs'):
            a, d, c = tex(T + 'LightSkin_%s_BaseColor.jpg' % m), tex(T + 'DarkSkin_%s_BaseColor.jpg' % m), tex(T + '%s_ChannelPack.png' % m, True)
            mx = N.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[0].default_value = mel; L.new(a.outputs[0], mx.inputs[6]); L.new(d.outputs[0], mx.inputs[7])
            tn = N.new('ShaderNodeMix'); tn.data_type = 'RGBA'; tn.blend_type = 'MULTIPLY'; tn.inputs[0].default_value = 1; tn.inputs[7].default_value = (*tint, 1); L.new(mx.outputs[2], tn.inputs[6]); L.new(tn.outputs[2], b.inputs['Base Color'])
            s = N.new('ShaderNodeSeparateColor'); L.new(c.outputs[0], s.inputs[0]); L.new(s.outputs[0], b.inputs['Roughness'])
            bp = N.new('ShaderNodeBump'); bp.inputs['Distance'].default_value = bump; bp.inputs['Strength'].default_value = 1; L.new(s.outputs[1], bp.inputs['Height']); L.new(bp.outputs[0], b.inputs['Normal'])
            b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Radius'].default_value = (.012, .004, .002); b.inputs['Subsurface Scale'].default_value = 1; b.inputs['Specular IOR Level'].default_value = .4
        elif m == 'Sclera_Cornea':
            a = tex(T + 'EyeSclera_BaseColor.jpg'); o = tex(T + 'EyeSclera_Cornea_Opacity.jpg', True); L.new(a.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .06
            tr = N.new('ShaderNodeBsdfTransparent'); gl = N.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = .02; fr = N.new('ShaderNodeFresnel'); fr.inputs[0].default_value = 1.376; m1 = N.new('ShaderNodeMixShader'); L.new(fr.outputs[0], m1.inputs[0]); L.new(tr.outputs[0], m1.inputs[1]); L.new(gl.outputs[0], m1.inputs[2])
            m2 = N.new('ShaderNodeMixShader'); L.new(o.outputs[0], m2.inputs[0]); L.new(m1.outputs[0], m2.inputs[1]); L.new(b.outputs[0], m2.inputs[2]); L.new(m2.outputs[0], N['Material Output'].inputs[0])
        elif m == 'Iris':
            a = tex(T + 'Iris_BaseColor_Edit.jpg'); h = N.new('ShaderNodeHueSaturation'); h.inputs['Value'].default_value = .55; h.inputs['Saturation'].default_value = 1.1; L.new(a.outputs[0], h.inputs['Color']); L.new(h.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .5
        else:
            b.inputs['Base Color'].default_value = {'Pupil': (.002, .002, .002, 1), 'Mouth': (.25, .06, .05, 1), 'Tongue': (.35, .10, .09, 1), 'Gums': (.35, .10, .09, 1), 'Teeth': (.65, .58, .47, 1)}[m]; b.inputs['Roughness'].default_value = .35
    return out


def world(sky=(.55, .62, .75), strength=.6):
    w = bpy.data.worlds.new('w'); bpy.context.scene.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (*sky, 1); w.node_tree.nodes['Background'].inputs[1].default_value = strength


def light(loc, target, power, size, col=(1, 1, 1)):
    l = bpy.data.lights.new('l', 'AREA'); l.energy = power; l.size = size; l.color = col; o = bpy.data.objects.new('l', l); bpy.context.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o


def studio(z=1.2, bg=.10, key=230):
    world((.42, .47, .55), bg * 2.2); light((-2.2, -2.6, z + 1.7), (0, 0, z), key, 1.2, (1, .92, .82)); light((2.8, -1.8, z + .3), (0, 0, z), 45, 2.4, (.72, .84, 1)); light((1.5, 2.6, z + 1.2), (0, 0, z + .2), 300, .9, (1, .84, .66)); light((-1.8, 2.4, z + .6), (0, 0, z), 90, .9, (.7, .82, 1))
    m = mesh('bg', [(-9, 5, -2), (9, 5, -2), (9, 5, 7), (-9, 5, 7)], [[0, 1, 2, 3]]); mt = bpy.data.materials.new('bg'); mt.use_nodes = True; b = mt.node_tree.nodes['Principled BSDF']; b.inputs[0].default_value = (.055, .052, .05, 1); b.inputs['Roughness'].default_value = 1; m.data.materials.append(mt)


def floor(col=(.32, .30, .28)):
    o = mesh('floor', [(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [[0, 1, 2, 3]]); m = bpy.data.materials.new('floor'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (*col, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .9; o.data.materials.append(m); return o


def shot(path, az, target, dist, lens=85, res=(700, 1000), samples=48, el=0.0, engine='CYCLES'):
    sc = bpy.context.scene; sc.render.engine = engine; sc.render.resolution_x, sc.render.resolution_y = res; sc.render.resolution_percentage = 100
    if engine == 'CYCLES':
        sc.cycles.device = 'CPU'; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.use_adaptive_sampling = True; sc.cycles.adaptive_threshold = .03; sc.cycles.max_bounces = 5; sc.cycles.transparent_max_bounces = 16
    sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Medium High Contrast'; sc.render.image_settings.file_format = 'JPEG'; sc.render.image_settings.quality = 93
    c = bpy.data.objects.get('cam') or bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    if c.name not in bpy.context.collection.objects: bpy.context.collection.objects.link(c)
    sc.camera = c; c.data.type = 'PERSP'; c.data.lens = lens; c.data.sensor_width = 36; c.data.sensor_fit = 'VERTICAL' if res[1] > res[0] else 'HORIZONTAL'; c.data.sensor_height = 36
    a, e = math.radians(az), math.radians(el); t = Vector(target); c.location = t + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist; c.rotation_euler = (t - c.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = path; bpy.ops.render.render(write_still=True); return path


def joints(V, kind='rigify'):
    z = np.load(REOM + 'joints/%s.npz' % kind); nm = [s.decode() for s in bytes(z['names']).split(b'\0')]; out = {}; k = 0
    for n, c in zip(nm, map(int, z['cnt'])):
        i, w = z['idx'][k:k + c], z['weights'][k:k + c]; out[n.replace('joint_', '')] = (V[i] * w[:, None]).sum(0) / w.sum(); k += c
    return out


def weights(kind='rigify', n=8434):
    z = np.load(REOM + 'weights/%s.npz' % kind); nm = [s.decode() for s in bytes(z['names']).split(b'\0')]; out = {}; k = 0
    for m, c in zip(nm, map(int, z['cnt'])):
        w = np.zeros(n); w[z['idx'][k:k + c]] = z['weights'][k:k + c]; out[m] = w; k += c
    return out


def shape(w):
    """The default man plus shape controls."""
    V = np.load(REOM + 'morphs/L1/Default.npy').astype(float).copy()
    for k, v in w.items():
        d, i = morph(k)
        if i is None: V += d * v
        else: V[i] += d * v
    return V


def sheet(files, out, cols, size=None):
    from PIL import Image
    im = [Image.open(f) for f in files]; w, h = size or im[0].size; rows = -(-len(im) // cols); S = Image.new('RGB', (w * cols, h * rows))
    for k, a in enumerate(im): S.paste(a.resize((w, h)), ((k % cols) * w, (k // cols) * h))
    S.save(out, quality=92)


def brush(V, c, r, d, amp, sym=True, p=2.0, along=None):
    """A soft push at c (metres), radius r, direction d (or 'n' with N given), amp metres."""
    c, d = np.asarray(c, float), np.asarray(d, float); r = np.broadcast_to(np.asarray(r, float), 3)
    for sx in ((1, -1) if sym else (1,)):
        m = np.array([sx, 1, 1.]); q = (V - c * m) / r; w = np.clip(1 - (q ** 2).sum(1), 0, 1) ** p; V += w[:, None] * d * m * amp
    return V
