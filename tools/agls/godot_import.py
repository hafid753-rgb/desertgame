"""Godot .import files for the AGLS .glb sets, with the UE-mannequin ->
humanoid BoneMap (the same one UAL2_Standard.glb.import uses: AGLS clips
are on the same mannequin skeleton). The sets and their .import files are
gitignored, so they are written here on every build; without the BoneMap
the clips aren't retargeted (no GeneralSkeleton, no humanoid bone names)."""
import os, re

HERE = os.path.dirname(os.path.abspath(__file__))
UAL2 = os.path.join(HERE, '../../game/art/third_party/ual2/UAL2_Standard.glb.import')
TEMPLATE = '''[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://game/art/third_party/agls/%s"

[params]

nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=true
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={
%s
}
gltf/naming_version=2
gltf/embedded_image_handling=1
gltf/texture_map_mode=1
'''


def bone_map_block():
    s = open(UAL2).read()
    i = s.index('"nodes": {')
    j = s.index('\n}\n}', i)
    block = s[i:j + 4]
    # AGLS's bone is "head" (UAL2's is "Head", and Godot's names are case
    # sensitive): left as it was, no clip ever moved his head.
    block = block.replace('"bone_map/Head":&"Head"', '"bone_map/Head":&"head"')
    # The man (man_body.glb.import) is imported with Fix Silhouette; the
    # clips must be too, or every bone keeps the UE mannequin's A-pose rest
    # silhouette and plays rotated by the difference (arms ~50 deg). The
    # threshold (default 15 deg) is 1 deg on both, or the spine and
    # forearms keep 9-15 deg of difference.
    if 'fix_silhouette' not in block:
        k = block.rindex('\n}\n}')
        block = block[:k] + (',\n"retarget/rest_fixer/fix_silhouette/enable": true'
                             ',\n"retarget/rest_fixer/fix_silhouette/threshold": 1.0') + block[k:]
    return block


def write_import(glb):
    """Writes (or fixes) glb + '.import' so it carries the BoneMap."""
    p = glb + '.import'
    nodes = bone_map_block()
    if os.path.exists(p):
        t = open(p).read()
        if 'bone_map/Hips' in t and 'fix_silhouette' in t and '"bone_map/Head":&"Head"' not in t:
            return
        t = re.sub(r'_subresources=\{.*?\}\n(?=gltf/)', '_subresources={\n' + nodes + '\n}\n', t, flags=re.S)
    else:
        t = TEMPLATE % (os.path.basename(glb), nodes)
    open(p, 'w').write(t)
