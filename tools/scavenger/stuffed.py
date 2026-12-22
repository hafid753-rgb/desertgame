"""Filled bags: a sewn box of cloth, a little too big, blown out until it wrinkles by itself."""
import numpy as np, bpy
import cloth as C
from shapes import block


def fill(w, h, d, seg=34, stiff=30, bend=1.0, press=20, grow=.04, frames=30, power=12.0, seed=1, back=True):
    """-> V (centred), F. The back wall stays flat. Works at rucksack size whatever the real size is."""
    k = .33 / max(w, h); P, F = block((w * k / 2, h * k / 2, d * k / 2), seg, power); r = np.random.default_rng(seed); o = C.obj('bag', P + r.normal(size=P.shape) * .0004, F); C.group(o, 'pin', (P[:, 2] < -d * k / 2 + .004) * 1.0 if back else np.zeros(len(P)))
    mc = o.modifiers.new('cloth', 'CLOTH'); s = mc.settings; s.quality = 8; s.mass = .30; s.air_damping = 4; s.tension_stiffness = s.compression_stiffness = stiff; s.shear_stiffness = stiff * .5; s.bending_stiffness = bend; s.tension_damping = s.compression_damping = 10; s.shear_damping = 5; s.bending_damping = 1.0; s.vertex_group_mass = 'pin'; s.shrink_min = -grow; s.use_pressure = True; s.uniform_pressure_force = press; s.effector_weights.gravity = 0; mc.collision_settings.use_self_collision = False; mc.point_cache.frame_end = frames; sc = bpy.context.scene
    for i in range(1, frames + 1): sc.frame_set(i)
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); a = np.empty(len(ev.data.vertices) * 3); ev.data.vertices.foreach_get('co', a); B = a.reshape(-1, 3) / k; sc.frame_set(1); bpy.data.objects.remove(o); return B, [list(map(int, q)) for q in F]
