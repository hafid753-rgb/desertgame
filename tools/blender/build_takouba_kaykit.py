"""Oversized takouba from KayKit's CC0 two-handed sword (KayKit Character Pack:
Adventurers 1.0, Kay Lousberg, CC0). The straight double-edged blade and cross
guard are close to a takouba; it is narrowed (slimmer blade, shorter guard) and
scaled so the grip sits at the origin and the tip ~1.3 m up (+Y in Godot).

    python tools/blender/build_takouba_kaykit.py <path to sword_2handed.gltf>
Writes game/art/third_party/kaykit/takouba_kaykit.glb (texture embedded).
"""
import os
import sys

import bpy  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game/art/third_party/kaykit/takouba_kaykit.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1])
obs = [o for o in bpy.data.objects if o.type == "MESH"]
for o in obs:
    # glTF +Y is Blender +Z: narrow across (x, y), lengthwise 0.66
    o.scale = (o.scale.x * 0.42, o.scale.y * 0.5, o.scale.z * 0.66)
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False)
print("TAKOUBA_KAYKIT", OUT)
