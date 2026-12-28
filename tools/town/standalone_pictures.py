"""Pictures of the standalone Sheraton, taken in Blender (Cycles) from the .glb
alone: what anyone gets who opens the file. For docs/sheraton.

Usage: python3 standalone_pictures.py <file.glb> <folder> <width>x<height> <samples> [names, with commas]
(needs bpy 5; the sky is the game's own, Poly Haven, CC0)"""
import math
import os
import sys
import time

here = os.path.dirname(os.path.abspath(__file__))
SKY = os.path.join(here, '../../game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr')
# eye, looks at (file's axes: X along the front, Y up, -Z into the garden), how wide (degrees), where the sun stands
VIEWS = {
    'front': ((-24, 1.2, 74), (27, 14.5, 0), 48, (-0.62, 0.40, 0.68)),
    'front_east': ((74, 0.6, 58), (24, 13, 0), 52, (-0.35, 0.42, 0.80)),
    'portico': ((6, 0.9, 27), (29, 6.4, 0), 60, (-0.62, 0.40, 0.68)),
    'air': ((-112, 88, 118), (38, -4, -14), 44, (-0.62, 0.48, 0.60)),
    'air_garden': ((-108, 62, -122), (12, 4, -28), 46, (-0.72, 0.42, -0.42)),
    'pool': ((-60, 0.8, -82), (6, 9.5, -30), 56, (-0.75, 0.36, -0.42)),
    'arcade': ((9.5, -0.2, -66), (33, 4.4, -43), 62, (-0.75, 0.36, -0.42)),
    'conference': ((101, -0.6, 33), (119, 4.6, 2), 62, (-0.45, 0.42, 0.72)),
    'signs': ((82, 22, 58), (50, 35.0, 2), 24, (-0.35, 0.42, 0.80)),
}
# without any perspective, to measure on: looks along, middle, metres across the picture, sun, what is left away
FLAT = {
    'flat_above': ((0, -1, 0), (48, 0, 11.2), 268, (-0.5, 0.75, -0.43), ()),
    'flat_front': ((0, 0, -1), (56, 19.2, 0), 178, (-0.62, 0.55, 0.60), ('Garden', 'Forecourt', 'Pool garden', 'Drifted sand', 'Land', 'Street wall', 'desert')),
    'flat_street': ((-1, 0, 0), (0, 19.2, -29), 98, (0.70, 0.55, 0.45), ('Garden', 'Forecourt', 'Pool garden', 'Drifted sand', 'Land', 'Street wall', 'desert', 'Conference')),
}


def b(q):
    from mathutils import Vector
    return Vector((q[0], -q[2], q[1]))


def family(o):
    """A thing and everything it hangs on."""
    while o:
        yield o
        o = o.parent


def main():
    import bpy                                                  # (the drawings only want FLAT from here)
    glb, out, size, samples = sys.argv[1:5]
    names = sys.argv[5].split(',') if len(sys.argv) > 5 else [*VIEWS, *FLAT]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device, s.cycles.samples, s.cycles.use_denoising = 'CPU', int(samples), True
    s.cycles.max_bounces, s.cycles.transparent_max_bounces = 5, 32
    s.render.use_persistent_data = True
    s.render.resolution_x, s.render.resolution_y = (int(v) for v in size.split('x'))
    s.render.image_settings.quality = 88
    s.view_settings.view_transform, s.view_settings.look, s.view_settings.exposure = 'AgX', 'AgX - Medium High Contrast', -0.1
    w = bpy.data.worlds.new('sky')
    s.world = w
    w.use_nodes = True
    n, link = w.node_tree.nodes, w.node_tree.links
    e, m, c = n.new('ShaderNodeTexEnvironment'), n.new('ShaderNodeMapping'), n.new('ShaderNodeTexCoord')
    e.image = bpy.data.images.load(SKY)
    link.new(c.outputs['Generated'], m.inputs['Vector'])
    link.new(m.outputs['Vector'], e.inputs['Vector'])
    link.new(e.outputs['Color'], n['Background'].inputs['Color'])
    n['Background'].inputs['Strength'].default_value = 0.85
    # the desert round it, so that the land does not end in the sky
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(40, 0, -4.4))
    sand = bpy.data.materials.new('desert')
    sand.use_nodes = True
    sand.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.36, 0.25, 0.145, 1)
    sand.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    bpy.context.object.name = 'desert'
    bpy.context.object.data.materials.append(sand)
    lamp = bpy.data.lights.new('sun', 'SUN')
    lamp.energy, lamp.angle, lamp.color = 4.4, 0.0095, (1.0, 0.86, 0.68)
    sun = bpy.data.objects.new('sun', lamp)
    cam = bpy.data.cameras.new('camera')
    cam.clip_end = 8000
    eye = bpy.data.objects.new('camera', cam)
    s.collection.objects.link(sun)
    s.collection.objects.link(eye)
    s.camera = eye
    for k in names:
        t = time.time()
        flat = k in FLAT
        if flat:
            along, to, wide, light, away = FLAT[k]
            at = [to[i] - 300 * along[i] for i in range(3)]
        else:
            (at, to, wide, light), away = VIEWS[k], ()
        for o in bpy.data.objects:
            o.hide_render = any(p.name.startswith(away) for p in family(o)) if away else False
        s.render.film_transparent = flat and along[1] == 0
        s.render.image_settings.file_format = 'PNG' if s.render.film_transparent else 'JPEG'
        s.render.image_settings.color_mode = 'RGBA' if s.render.film_transparent else 'RGB'
        sun.rotation_euler = b(light).to_track_quat('Z', 'Y').to_euler()
        # the picture's own sun (216 degrees from its middle, clockwise) turned to where the light comes from
        d = b(light)
        m.inputs['Rotation'].default_value[2] = math.radians(-54) - math.atan2(d.y, d.x) + math.pi / 2
        cam.type = 'ORTHO' if flat else 'PERSP'
        cam.sensor_fit = 'HORIZONTAL' if flat else 'VERTICAL'
        if flat:
            cam.ortho_scale = wide
        else:
            cam.angle = math.radians(wide)
        eye.location = b(at)
        eye.rotation_euler = (b(to) - b(at)).to_track_quat('-Z', 'Y').to_euler()
        s.render.filepath = os.path.join(os.path.abspath(out), k + ('.png' if s.render.film_transparent else '.jpg'))
        bpy.ops.render.render(write_still=True)
        print('picture', k, round(time.time() - t, 1), 's', flush=True)


if __name__ == '__main__':
    main()
