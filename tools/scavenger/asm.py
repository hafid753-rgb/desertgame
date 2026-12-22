"""The game mesh as Blender objects with the painted textures; renders to check them. python3 asm.py <view> [samples] [sets]"""
import sys, os
from lib import *
W = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work') + '/'


def material(st, double=True):
    m = bpy.data.materials.new('Scav ' + st); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; L = nt.links
    def tx(k, data): t = nt.nodes.new('ShaderNodeTexImage'); t.image = img(W + 'tx_%s_%s.png' % (st, k), data); return t
    L.new(tx('c', False).outputs[0], b.inputs['Base Color']); s = nt.nodes.new('ShaderNodeSeparateColor'); L.new(tx('r', True).outputs[0], s.inputs[0]); L.new(s.outputs[1], b.inputs['Roughness']); L.new(s.outputs[2], b.inputs['Metallic']); n = nt.nodes.new('ShaderNodeNormalMap'); L.new(tx('n', True).outputs[0], n.inputs['Color']); L.new(n.outputs[0], b.inputs['Normal'])
    if st in ('coat', 'cloth'): b.inputs['Sheen Weight'].default_value = .12; b.inputs['Sheen Roughness'].default_value = .45; b.inputs['Specular IOR Level'].default_value = .25
    return m


def part_mesh(q, i, mat):
    vm, uf, uv = q['vm'], q['uf'], q['uv']; V = q['lv'][vm]; me = bpy.data.meshes.new(q['name']); me.vertices.add(len(V)); me.vertices.foreach_set('co', V.astype(np.float32).ravel()); me.loops.add(len(uf) * 3); me.loops.foreach_set('vertex_index', uf.astype(np.int32).ravel()); me.polygons.add(len(uf)); me.polygons.foreach_set('loop_start', np.arange(len(uf), dtype=np.int32) * 3); me.polygons.foreach_set('loop_total', np.full(len(uf), 3, np.int32)); me.polygons.foreach_set('use_smooth', np.ones(len(uf), bool)); me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv[uf.ravel()].astype(np.float32).ravel()); me.update(); me.validate()
    me.normals_split_custom_set_from_vertices([tuple(x) for x in q['vn']]); me.materials.append(mat); o = bpy.data.objects.new(q['name'], me); bpy.context.collection.objects.link(o); return o


def person(V, R, sub=2):
    """Skin, eyes, hair, as in look.py."""
    mats = skin_mats('4K', .72, .0016, (.90, .91, .82)); m = mats[3]; nt = m.node_tree; nt.nodes.clear(); N, Lk = nt.nodes, nt.links; b = N.new('ShaderNodeBsdfPrincipled'); o = N.new('ShaderNodeOutputMaterial'); Lk.new(b.outputs[0], o.inputs[0])
    def tex(f, d, nt_=nt): t = nt_.nodes.new('ShaderNodeTexImage'); t.image = img(W + f, d); return t
    Lk.new(tex('face_c.png', False).outputs[0], b.inputs['Base Color']); Lk.new(tex('face_r.png', True).outputs[0], b.inputs['Roughness']); bp = N.new('ShaderNodeBump'); bp.inputs['Distance'].default_value = .002; h = tex('face_h.png', True); h.interpolation = 'Cubic'; Lk.new(h.outputs[0], bp.inputs['Height']); Lk.new(bp.outputs[0], b.inputs['Normal']); b.inputs['Subsurface Weight'].default_value = .10; b.inputs['Subsurface Radius'].default_value = (.008, .003, .0015); b.inputs['Subsurface Scale'].default_value = 1; b.inputs['Specular IOR Level'].default_value = .42
    e = mats[0].node_tree; bs = [n for n in e.nodes if n.type == 'BSDF_PRINCIPLED'][0]; src = bs.inputs['Base Color'].links[0].from_socket; hs = e.nodes.new('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = .55; hs.inputs['Value'].default_value = .82; e.links.new(src, hs.inputs['Color']); e.links.new(hs.outputs[0], bs.inputs['Base Color'])
    ob = mesh('m', V, R['F'], R['mi'], R['uv'], mats); s = ob.modifiers.new('s', 'SUBSURF'); s.render_levels = sub
    H = np.load(W + 'hair.npy', allow_pickle=True).item(); hm = bpy.data.materials.new('hair'); hm.use_nodes = True; ht = hm.node_tree; hb = ht.nodes['Principled BSDF']; a = ht.nodes.new('ShaderNodeVertexColor'); a.layer_name = 'Col'; t = tex('hair_a.png', False, ht); mx = ht.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1; sc_ = ht.nodes.new('ShaderNodeVectorMath'); sc_.operation = 'SCALE'; sc_.inputs[3].default_value = 2.6; ht.links.new(t.outputs[0], sc_.inputs[0]); ht.links.new(sc_.outputs[0], mx.inputs[6]); ht.links.new(a.outputs[0], mx.inputs[7]); ht.links.new(mx.outputs[2], hb.inputs['Base Color']); ht.links.new(t.outputs[1], hb.inputs['Alpha']); hb.inputs['Roughness'].default_value = .48; hb.inputs['Specular IOR Level'].default_value = .30
    for k in ('brows', 'lashes', 'beard', 'hair'):
        p = H[k]; q = mesh(k, p['V'], p['F'], mats=[hm], smooth=True); u = q.data.uv_layers.new(name='uv'); u.data.foreach_set('uv', p['uv'][p['F'].ravel()].ravel()); c = q.data.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.c_[p['C'], np.ones(len(p['C']))].ravel()); q.data.normals_split_custom_set_from_vertices([tuple(x) for x in p['N']])
        if k == 'lashes': lm = bpy.data.materials.new('lash'); lm.use_nodes = True; lm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.02, .015, .012, 1); q.data.materials[0] = lm


if __name__ == '__main__':
    view_, smp = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 24; sets = sys.argv[3].split(',') if len(sys.argv) > 3 else ('coat', 'cloth', 'gear'); fit = np.load(W + 'fit.npy', allow_pickle=True).item(); R = reom(); clear(); person(fit['V'], R); low = np.load(W + 'low.npy', allow_pickle=True); mt = {}
    for i, q in enumerate(low):
        if q['set'] in sets and q['name'] not in os.environ.get('HIDE', '').split(','): mt.setdefault(q['set'], None) or mt.__setitem__(q['set'], material(q['set'])); part_mesh(q, i, mt[q['set']])
    studio(1.25, key=330) if view_ not in ('head', 'chest') else studio(1.55, key=260); floor((.10, .085, .07))
    VW = dict(head=(26, (0, -.01, 1.665), 1.15, 85, (1000, 1150)), full=(28, (0, 0, .94), 5.6, 85, (900, 1500)), front=(0, (0, 0, .94), 5.6, 85, (900, 1500)), back=(205, (0, 0, .94), 5.6, 85, (900, 1500)), side=(-60, (0, 0, .94), 5.6, 85, (900, 1500)), chest=(18, (0, 0, 1.36), 2.4, 85, (1100, 1100)), neck=(38, (0, 0, 1.46), 1.35, 85, (1000, 900)), rarm=(200, (-.34, 0, 1.30), 1.3, 85, (1000, 900)), rchest=(-12, (-.15, 0, 1.38), 1.2, 85, (1000, 900)), hips=(10, (0, 0, .90), 2.6, 85, (1100, 1200)), arm=(60, (.25, 0, 1.38), 1.9, 85, (1100, 1000)), pack=(200, (0, .15, 1.28), 2.4, 85, (1000, 1200)), legs=(20, (0, 0, .30), 2.4, 85, (1100, 1100)))
    az, tg, d, l, rs = VW[view_]; shot('out/asm_%s.jpg' % view_, az, tg, d, l, rs, smp); print('DONE asm', view_)
