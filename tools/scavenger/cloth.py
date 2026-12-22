"""Garments cut from the body's own surface and draped with Blender's cloth:
the pattern is bigger than the man and held at the collar, the belt, the cuffs
and the boots, so it folds where cloth has to go somewhere."""
import numpy as np
import bpy


def cut(b, keep, group='helper-tights'):
    """The body's tight surface where keep(face centre) says so."""
    V = b['V']
    F = [f for f, g in zip(b['F'], b['G']) if g == group and keep(V[f].mean(0))]
    ids = sorted({i for f in F for i in f}); m = {i: k for k, i in enumerate(ids)}
    return V[ids], [[m[i] for i in f] for f in F], ids


def obj(name, V, F):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in V], [], F); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    return o


def apply(o, *mods):
    bpy.context.view_layer.objects.active = o
    for m in mods:
        bpy.ops.object.modifier_apply(modifier=m.name)


def subdiv(o, n):
    m = o.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = n; apply(o, m)


def verts(o):
    a = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get('co', a); return a.reshape(-1, 3)


def norms(o):
    a = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get('normal', a); return a.reshape(-1, 3)


def put(o, V):
    o.data.vertices.foreach_set('co', np.asarray(V, float).ravel()); o.data.update()


def group(o, name, w):
    g = o.vertex_groups.get(name) or o.vertex_groups.new(name=name)
    for i in np.nonzero(np.asarray(w) > 1e-4)[0]:
        g.add([int(i)], float(w[i]), 'REPLACE')
    return g


def collider(o, thick=0.004):
    o.modifiers.new('c', 'COLLISION'); o.collision.thickness_outer = thick; o.collision.thickness_inner = 0.02
    o.collision.cloth_friction = 12


def trim(o, at, normal):
    """Cuts the mesh at a plane and throws away what lies along `normal`."""
    import bmesh
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=tuple(at), plane_no=tuple(normal), dist=0.0008, clear_outer=True)
    bm.to_mesh(o.data); bm.free(); o.data.update()


def drape(o, pin, grow, frames, stiff=8.0, bend=0.35, mass=0.35, self_dist=0.004, quality=7, gravity=1.0, grow_group=None, pressure=0.0, pattern=None):
    """pin: 0..1 per vertex; grow: how much bigger the cloth is than its cut."""
    group(o, 'pin', pin)
    m = o.modifiers.new('cloth', 'CLOTH'); s = m.settings; c = m.collision_settings
    s.quality = quality; s.mass = mass; s.air_damping = 2.0
    s.tension_stiffness = s.compression_stiffness = stiff; s.shear_stiffness = stiff * 0.4; s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = 10; s.shear_damping = 5; s.bending_damping = 1
    s.vertex_group_mass = 'pin'; s.pin_stiffness = 1.0
    if grow_group is not None:
        group(o, 'grow', grow_group); s.vertex_group_shrink = 'grow'; s.shrink_min = 0.0; s.shrink_max = -grow
    else:
        s.shrink_min = -grow
    if pattern is not None:      # the cloth's own (longer) shape
        o.shape_key_add(name='Basis', from_mix=False); k = o.shape_key_add(name='pattern', from_mix=False)
        k.data.foreach_set('co', np.asarray(pattern, float).ravel()); k.value = 0.0; s.rest_shape_key = k
    if pressure:
        s.use_pressure = True; s.uniform_pressure_force = pressure
    s.effector_weights.gravity = gravity
    c.collision_quality = 2; c.distance_min = 0.003; c.use_self_collision = self_dist > 0; c.self_distance_min = max(self_dist, 0.001); c.self_friction = 5
    m.point_cache.frame_start = 1; m.point_cache.frame_end = frames
    sc = bpy.context.scene
    import time; t0 = time.time()
    for f in range(1, frames + 1):
        sc.frame_set(f)
        if f in (2, 6, 20):
            print('frame', f, 'verts', len(o.data.vertices), 'verts, %.1f s' % (time.time() - t0), flush=True)
    dg = bpy.context.evaluated_depsgraph_get(); ev = o.evaluated_get(dg); V = np.empty(len(ev.data.vertices) * 3); ev.data.vertices.foreach_get('co', V)
    o.modifiers.remove(m)
    if pattern is not None:
        o.shape_key_clear()
    put(o, V.reshape(-1, 3)); sc.frame_set(1)
    return o


def ring(o, axis_a, axis_b):
    """Distance along and off the line a-b, for every vertex."""
    V = verts(o); d = axis_b - axis_a; L = np.linalg.norm(d); d = d / L
    t = (V - axis_a) @ d; r = V - axis_a - t[:, None] * d
    return t / L, r, np.linalg.norm(r, axis=1)
