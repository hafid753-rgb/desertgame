"""The rig's .blend -> game/art/survivor/NorthRig.glb (gitignored) and its
.import, with the same BoneMap and rest fixes as the AGLS clips.
python3 tools/north/export_game.py <rig.blend>"""
import os, sys
import bpy
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '../agls'))
import godot_import
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
rig, body = bpy.data.objects['North_rig'], bpy.data.objects['North_stand_in']
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for b in [b for b in rig.data.edit_bones if b.name.startswith('CTRL_')]:
    rig.data.edit_bones.remove(b)
bpy.ops.object.mode_set(mode='OBJECT')
for p in rig.pose.bones:
    p.custom_shape = None
    for c in list(p.constraints):
        p.constraints.remove(c)
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True); body.select_set(True)
out = os.path.abspath(os.path.join(HERE, '../../game/art/survivor/NorthRig.glb'))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False, export_def_bones=False,
                          export_all_influences=True, export_yup=True, export_morph=True, export_apply=False, export_vertex_color='ACTIVE')
imp = out + '.import'
if os.path.exists(imp):
    os.remove(imp)
godot_import.write_import(out)
t = open(imp).read().replace('third_party/agls/NorthRig.glb', 'survivor/NorthRig.glb').replace('gltf/embedded_image_handling=1', 'gltf/embedded_image_handling=3')
import re
t = re.sub(r'"PATH:[^"]*"', '"PATH:North_rig/Skeleton3D"', t, count=1)     # where glTF puts his skeleton
# the clips' root motion moves the capsule; on his own root bone it would move
# him a second time (UE locks the root while it extracts it)
t = t.replace('"bone_map/Root":&"root"', '"bone_map/Root":&""')
open(imp, 'w').write(t)
print('wrote', out, os.path.getsize(out) // 1024, 'KB', len(rig.data.bones), 'bones')
