"""Poly Haven's CC0 models, slimmed for the street: each source mesh is
decimated (its normal map keeps the detail), set on its own base, and all of
them go into one props.glb without materials; the textures go beside it as
<name>_diff|nor|arm.jpg and zeina_props.gd puts them together.
Usage: python3 slim.py <folder with the polyhaven-models-* clones> [name…]
       python3 slim.py <folder> house      what stands in the houses (furniture.glb)
       python3 slim.py <folder> hotel      what stands in the hotels (hotel_props.glb)"""
import glob, json, os, re, struct, sys
import bpy, cv2
import numpy as np
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '../agls'))
from to_gltf import Glb

SRC = sys.argv[1]
OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
# model: [[output name, regex of the source meshes (joined), triangles], …], texture size
SET = {
    'concrete_road_barrier': ([['barrier_painted', '.', 2600]], 1024),
    'concrete_road_barrier_02': ([['barrier_plain', '.', 2200]], 1024),
    'exterior_aircon_unit': ([['aircon', '^exterior_aircon_unit$', 1500], ['aircon_rusted', 'rusted', 1500]], 512),
    'modular_electricity_poles': ([['power_pole_a', '^preset_03', 9000], ['power_pole_b', '^preset_02', 9000], ['power_pole_c', '^preset_01', 9000]], 1024),
    'portable_generator': ([['generator', '.', 5000]], 1024),
    'power_box_01': ([['power_box', '.', 900]], 512),
    'utility_box_01': ([['utility_box_blue', '.', 900]], 1024),
    'utility_box_02': ([['utility_box_green', '.', 900]], 1024),
    'water_manhole_cover': ([['manhole', '.', 900]], 512),
    'security_camera_01': ([['camera_wall', '.', 900]], 512),
    'Barrel_01': ([['drum_red', '.', 1200]], 512),
    'Barrel_02': ([['drum_blue_plastic', '.', 1200]], 512),
    'barrel_03': ([['drum_blue', '.', 1200]], 512),
    'can_rusted': ([['tin', '.', 260]], 512),
    'cardboard_box_01': ([['cardboard', '.', 700]], 512),
    'cement_bag': ([['cement_bag', '.', 700]], 512),
    'metal_jerrycan': ([['jerrycan_red', '.', 900]], 512),
    'metal_jerrycan_green': ([['jerrycan_green', '.', 900]], 512),
    'metal_trash_can': ([['trash_can', '.', 2600]], 1024),
    'plastic_crate_01': ([['crate_red', '.', 2600]], 512),
    'plastic_crate_02': ([['crate_yellow', '.', 2600]], 512),
    'plastic_crate_03': ([['crate_pink', '.', 2600]], 512),
    'plastic_jerrycan': ([['jerrycan_plastic', '.', 900]], 512),
    'propane_tank': ([['gas_bottle', '.', 1000]], 512),
    'small_lpg_tank': ([['gas_small', '.', 900]], 512),
    'trashbag': ([['trash_bag', '.', 1200]], 512),
    'wooden_crate_01': ([['crate_wood', '.', 1200]], 512),
    'wooden_military_crate': ([['crate_military_wood', '.', 2200]], 512),
    'old_military_crate': ([['crate_military', '.', 1800]], 512),
    'plastic_bottle_gallon': ([['bottle', '.', 380]], 512),
    'compost_bag_02': ([['sack', '.', 1000]], 512),
    'ammo_box': ([['ammo_box', '.', 700]], 512),
    'oil_tin': ([['oil_tin', '.', 500]], 512),
    'covered_car': ([['covered_car', '^covered_car$', 4528], ['covered_car_wheels', 'wheel', 3200]], 1024),
    'old_tyre': ([['tyre', '.', 1000]], 512),
    'rusted_wheel_rim_01': ([['rim', '.', 1500]], 512),
    'rollershutter_door': ([['shutter_door', '^rollershutter_door$', 552], ['shutter_door_tagged', 'graffiti', 552]], 1024),
    'rollershutter_window_01': ([['shutter_window', '^rollershutter_window_01$', 600], ['shutter_window_tagged', 'graffiti', 600]], 1024),
    'large_iron_gate': ([['iron_gate', '.', 9000]], 1024),
    'modular_chainlink_fence': ([['fence_double', '^modular_chainlink_fence_double$', 1500], ['fence_post', '^modular_chainlink_fence_post$', 700]], 1024),
    'plastic_monobloc_chair_01': ([['plastic_chair', '.', 1900]], 512),
    'wooden_stool_01': ([['stool', '.', 900]], 512),
    'worn_metal_rack': ([['rack', '.', 1500]], 512),
    'WoodenTable_01': ([['table', '.', 700]], 512),
    'hand_truck': ([['hand_truck', '.', 2400]], 512),
    'street_lamp_01': ([['wall_lamp_post', '.', 5000]], 512),
    'dead_tree_trunk': ([['log', '.', 2200]], 512),
    'dry_branches_medium_01': ([['branch_a', '_a$', 500], ['branch_b', '_b$', 500], ['branch_c', '_c$', 500]], 512),
    'boulder_01': ([['boulder', '.', 3000]], 1024),
    'namaqualand_rocks_01': ([['rock_a', '_a$', 420], ['rock_b', '_b$', 420], ['rock_c', '_c$', 420], ['rock_d', '_d$', 420]], 512),
    'namaqualand_stones_01': ([['stone_a', '_a$', 180], ['stone_b', '_b$', 180], ['stone_c', '_c$', 180], ['stone_d', '_d$', 180]], 512),
    'rock_09': ([['rock_big', '.', 1600]], 512),
    'sand_rocks_small_01': ([['sand_rocks', '.', 9000]], 1024),
    'wooden_ladder': ([['ladder', '.', 1200]], 512),
    'metal_toolbox': ([['toolbox', '.', 900]], 512),
    'rusted_spade_01': ([['spade', '.', 500]], 512),
    'dirty_football': ([['football', '.', 700]], 512),
    'barrel_stove': ([['barrel_stove', '.', 2600]], 512),
    'Television_01': ([['television', '.', 1200]], 512),
    'potted_plant_01': ([['pot_plant', '.', 6000]], 512),
    # foliage: kept as it is (its cut-out texture needs its own triangles)
    'shrub_02': ([['shrub_dry_a', '_a$', 0], ['shrub_dry_b', '_b$', 0], ['shrub_dry_c', '_c$', 0], ['shrub_dry_d', '_d$', 0]], 1024),
    'shrub_03': ([['weed_a', '_a$', 0], ['weed_b', '_b$', 0], ['weed_c', '_c$', 0], ['weed_d', '_d$', 0]], 512),
    'wild_rooibos_bush': ([['bush_b', '_b$', 0], ['bush_c', '_c$', 0], ['bush_d', '_d$', 0]], 512),
    'weed_plant_02': ([['plant_a', '_a_', 0], ['plant_b', '_b_', 0], ['plant_c', '_c_', 0]], 512),
    'grass_medium_02': ([['grass_b', '_b$', 0], ['grass_c', '_c$', 0], ['grass_d', '_d$', 0], ['grass_e', '_e$', 0]], 512),
}

HOUSE = {
    'old_bed_frame': ([['bed_iron', '.', 2200]], 512),
    'painted_wooden_cabinet': ([['cabinet_white', '.', 1500]], 512),
    'painted_wooden_nightstand': ([['nightstand', '.', 470]], 512),
    'painted_wooden_shelves': ([['shelf_red', '.', 520]], 512),
    'Shelf_01': ([['shelf_white', '.', 182]], 512),
    'steel_frame_shelves_01': ([['rack_steel', '.', 900]], 512),
    'wooden_bookshelf_worn': ([['bookshelf', '.', 900]], 512),
    'metal_office_desk': ([['desk_metal', '.', 1700]], 512),
    'vintage_cabinet_01': ([['buffet', '.', 4200]], 1024),
    'wooden_table_02': ([['table_wood', '.', 196]], 512),
    'small_wooden_table_01': ([['table_small', '.', 700]], 512),
    'painted_wooden_chair_01': ([['chair_wood', '.', 724]], 512),
    'SchoolDesk_01': ([['desk_school', '.', 800]], 512),
    'electric_stove': ([['stove', '.', 2000]], 512),
    'television_02': ([['tv', '.', 1000]], 512),
    'boombox': ([['boombox', '.', 1400]], 512),
    'vintage_radio_transceiver': ([['radio_set', '.', 3200]], 512),
    'ceiling_fan': ([['ceiling_fan', '.', 1500]], 512),
    'wall_clock': ([['wall_clock', '.', 500]], 256),
    'hanging_picture_frame_01': ([['picture_frame', '.', 260]], 256),
    'throw_pillows_01': ([['pillows', '.', 900]], 512),
    'wicker_basket_01': ([['basket_low', '.', 1300]], 512),
    'wicker_basket_02': ([['basket_tall', '.', 1300]], 512),
    'wooden_bucket_01': ([['bucket_wood', '.', 700]], 512),
    'plastic_container': ([['box_plastic', '.', 800]], 512),
    'wooden_crate_02': ([['crate_long', '.', 700]], 512),
    'metal_tool_chest': ([['tool_chest', '.', 1700]], 512),
    'hanging_industrial_lamp': ([['lamp_hanging', '.', 900]], 512),
    'lightbulb_01': ([['bulb', '.', 300]], 256),
    'Lantern_01': ([['lantern', '.', 1500]], 512),
    'crowbar_01': ([['crowbar', '.', 260]], 256),
    'hatchet': ([['hatchet', '.', 420]], 256),
    'machete': ([['machete', '.', 340]], 256),
    'plastic_broom': ([['broom', '.', 700]], 256),
}


HOTEL = {
    'modern_arm_chair_01': ([['armchair_wood', '.', 2000]], 512),
    'mid_century_lounge_chair': ([['armchair_lounge', '.', 2200]], 512),
    'sofa_02': ([['sofa_leather', '.', 2000]], 512),
    'coffee_table_round_01': ([['coffee_round', '.', 900]], 512),
    'modern_coffee_table_01': ([['coffee_wood', '.', 700]], 512),
    'side_table_tall_01': ([['side_table', '.', 900]], 512),
    'modern_wooden_cabinet': ([['sideboard', '.', 2600]], 512),
    'dining_chair_02': ([['chair_dining', '.', 1900]], 512),
    'bar_chair_round_01': ([['stool_bar', '.', 1500]], 512),
    'outdoor_table_chair_set_01': ([['chair_folding', 'chair_01', 1500], ['table_folding', 'table', 1100]], 512),
    'planter_box_01': ([['planter_wood', '.', 800]], 512),
    'ornate_mirror_01': ([['mirror_gilt', '.', 1300]], 512),
    'vintage_suitcase': ([['suitcase_a', '_01_', 1300], ['suitcase_b', '_02_', 1300]], 512),
    'ceramic_vase_01': ([['vase_white', '.', 600]], 256),
    'antique_ceramic_vase_01': ([['vase_blue', '.', 700]], 512),
    'brass_vase_01': ([['vase_brass', '.', 800]], 256),
    'hanging_picture_frame_02': ([['frame_white', '.', 260]], 256),
    'vintage_electric_kettle': ([['kettle_electric', '.', 1200]], 256),
    'alarm_clock_01': ([['alarm_clock', '.', 800]], 256),
    'wine_bottles_01': ([['wine_a', 'alsace', 420], ['wine_b', 'bordeaux', 420], ['wine_c', 'champagne', 420]], 256),
    'wooden_bowl_01': ([['bowl_wood', '.', 600]], 256),
}


def save(g, path, doc):
    doc.update(accessors=g.accs, bufferViews=g.views, buffers=[{'byteLength': len(g.bin)}])
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    b = bytes(g.bin) + b'\0' * (-len(g.bin) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(b)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(b), 0x004E4942) + b)


def arrays(ob):
    """Per material: positions, normals, uvs (glTF axes) and triangles."""
    me = ob.data
    me.calc_loop_triangles()
    nl = len(me.loops)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    vi = np.empty(nl, np.int32); me.loops.foreach_get('vertex_index', vi)
    no = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get('vector', no); no = no.reshape(-1, 3)
    uv = np.zeros(nl * 2, np.float32)
    if me.uv_layers:
        me.uv_layers.active.data.foreach_get('uv', uv)
    uv = uv.reshape(-1, 2)
    lt = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get('loops', lt); lt = lt.reshape(-1, 3)
    mi = np.empty(len(me.loop_triangles), np.int32); me.loop_triangles.foreach_get('material_index', mi)
    out = {}
    for m in np.unique(mi):
        L = lt[mi == m]
        u, inv = np.unique(np.hstack([vi[L.reshape(-1), None].astype(np.float32), np.round(no[L.reshape(-1)], 2), np.round(uv[L.reshape(-1)], 5)]), axis=0, return_inverse=True)
        v = u[:, 0].astype(np.int32)
        P = co[v]
        N = u[:, 1:4]; N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
        U = u[:, 4:6].copy(); U[:, 1] = 1 - U[:, 1]
        name = me.materials[m].name if m < len(me.materials) and me.materials[m] else 'x'
        out[re.sub(r'\.\d+$', '', name).replace(' ', '_')] = (P[:, [0, 2, 1]] * [1, 1, -1], N[:, [0, 2, 1]] * [1, 1, -1], U, inv.reshape(-1, 3))
    return out


def slim(ob, want):
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if want and n > want:
        # weld first: a mesh split along its uv seams tears when it is thinned
        w = ob.modifiers.new('w', 'WELD'); w.merge_threshold = 1e-5
        d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = want / n; d.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        ob.modifiers.clear(); ob.data = me
        me.polygons.foreach_set('use_smooth', np.ones(len(me.polygons), bool)); me.set_sharp_from_angle(angle=np.radians(44))
    return n, sum(len(p.vertices) - 2 for p in ob.data.polygons)


def main():
    only = sys.argv[2:]
    kind = only[0] if only in (['house'], ['hotel']) else ''
    if kind:
        only = []
    whole = {'house': 'furniture', 'hotel': 'hotel_props'}.get(kind, 'props')
    g, meta = Glb(), {}
    mats, meshes, nodes = [], [], []
    for model, (parts, size) in {'house': HOUSE, 'hotel': HOTEL}.get(kind, SET).items():
        if only and model not in only:
            continue
        src = glob.glob('%s/polyhaven-models-*/%s/1k/*.gltf' % (SRC, model))
        if not src:
            print('MISSING', model); continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=src[0])
        obs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
        j = json.load(open(src[0]))
        used = set()
        for name, rx, want in parts:
            sel = [o for o in obs if re.search(rx, o.name)]
            if not sel:
                print('NO PART', model, name, [o.name for o in obs][:8]); continue
            bpy.ops.object.select_all(action='DESELECT')
            cp = []
            for o in sel:
                c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c)
                c.data.transform(o.matrix_world); c.matrix_world.identity(); c.parent = None; cp.append(c)
            for c in cp:
                c.select_set(True)
            bpy.context.view_layer.objects.active = cp[0]
            if len(cp) > 1:
                bpy.ops.object.join()
            ob = bpy.context.view_layer.objects.active
            a, b = slim(ob, want)
            A = arrays(ob)
            P = np.vstack([x[0] for x in A.values()])
            off = np.array([(P[:, 0].min() + P[:, 0].max()) / 2, P[:, 1].min(), (P[:, 2].min() + P[:, 2].max()) / 2])
            prims = []
            for mat, (p, n, u, t) in A.items():
                key = mat
                used.add(mat)
                if key not in mats:
                    mats.append(key)
                prims.append({'attributes': {'POSITION': g.add((p - off).astype(np.float32), 'VEC3', minmax=True, target=34962), 'NORMAL': g.add(n.astype(np.float32), 'VEC3', target=34962),
                                             'TEXCOORD_0': g.add(u.astype(np.float32), 'VEC2', target=34962)}, 'indices': g.add(t.astype(np.uint32).reshape(-1), 'SCALAR', comp=5125, target=34963), 'material': mats.index(key)})
            meshes.append({'name': name, 'primitives': prims}); nodes.append({'name': name, 'mesh': len(meshes) - 1})
            print('%-22s %7d -> %5d tris  %s' % (name, a, b, (P.max(0) - P.min(0)).round(2)))
        # its textures
        for m in j['materials']:
            nm = m['name'].replace(' ', '_')
            if nm not in used:
                continue
            pb = m.get('pbrMetallicRoughness', {})
            ent = {'alpha': m.get('alphaMode', 'OPAQUE'), 'double': m.get('doubleSided', False), 'cutoff': m.get('alphaCutoff', 0.5)}
            for slot, ref in (('diff', pb.get('baseColorTexture')), ('arm', pb.get('metallicRoughnessTexture')), ('nor', m.get('normalTexture'))):
                if not ref:
                    continue
                f = os.path.join(os.path.dirname(src[0]), j['images'][j['textures'][ref['index']]['source']]['uri'])
                im = cv2.imread(f, cv2.IMREAD_UNCHANGED)
                if im.ndim == 3 and im.shape[2] == 4 and ent['alpha'] == 'OPAQUE':
                    im = im[:, :, :3]
                if im.shape[0] > size:
                    im = cv2.resize(im, (size * im.shape[1] // im.shape[0], size), interpolation=cv2.INTER_AREA)
                fn = '%s_%s.%s' % (nm, slot, 'png' if im.ndim == 3 and im.shape[2] == 4 else 'jpg')
                cv2.imwrite(os.path.join(OUT, 'tex', fn), im, [cv2.IMWRITE_JPEG_QUALITY, 90])
                ent[slot] = fn
            ent['metal'] = pb.get('metallicFactor', 1.0); ent['rough'] = pb.get('roughnessFactor', 1.0); ent['color'] = pb.get('baseColorFactor', [1, 1, 1, 1])
            if kind == 'hotel':
                ent['dust'] = 0.32                      # (under a roof)
            meta[nm] = ent
    doc = {'asset': {'version': '2.0', 'generator': 'slim.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes, 'materials': [{'name': m} for m in mats]}
    save(g, os.path.join(OUT, whole + ('.glb' if not only else '_part.glb')), doc)
    json.dump(meta, open(os.path.join(OUT, whole + ('.json' if not only else '_part.json')), 'w'), indent=1, sort_keys=True)
    print('tex %.1f MB, glb %.1f MB' % (sum(os.path.getsize(f) for f in glob.glob(OUT + '/tex/*')) / 1e6, os.path.getsize(os.path.join(OUT, whole + ('.glb' if not only else '_part.glb'))) / 1e6))


main()
