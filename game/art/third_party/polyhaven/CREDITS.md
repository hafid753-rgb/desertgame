# The street's models, textures and sky

All of it is CC0 (public domain) from [Poly Haven](https://polyhaven.com), except one ground texture from
[ambientCG](https://ambientcg.com) (CC0 too). Fetched from the CC0 mirrors at `github.com/zuujis-cc0`
(`polyhaven-models-*`, `polyhaven-textures-*`, `polyhaven-hdris-*`, `ambientcg-materials-*`), then slimmed and packed by
`tools/zeina/` (`slim.py`, `trees.py`, `made.py`, `cars.py`, `ground.py`) and `tools/ruins/`.

| Files | Source |
|---|---|
| `props.glb`, `tex/<name>_*` | Poly Haven models, decimated: ammo_box, Barrel_01, Barrel_02, barrel_03, barrel_stove, boulder_01, can_rusted, cardboard_box_01, cement_bag, compost_bag_02, concrete_road_barrier, concrete_road_barrier_02, covered_car, dead_tree_trunk, dirty_football, dry_branches_medium_01, exterior_aircon_unit, grass_medium_02, hand_truck, large_iron_gate, metal_jerrycan, metal_jerrycan_green, metal_toolbox, metal_trash_can, modular_chainlink_fence, modular_electricity_poles, namaqualand_rocks_01, namaqualand_stones_01, oil_tin, old_military_crate, old_tyre, plastic_bottle_gallon, plastic_crate_01, plastic_crate_02, plastic_crate_03, plastic_jerrycan, plastic_monobloc_chair_01, portable_generator, potted_plant_01, power_box_01, propane_tank, rock_09, rollershutter_door, rollershutter_window_01, rusted_spade_01, rusted_wheel_rim_01, sand_rocks_small_01, security_camera_01, shrub_02, shrub_03, small_lpg_tank, street_lamp_01, Television_01, trashbag, utility_box_01, utility_box_02, water_manhole_cover, weed_plant_02, wild_rooibos_bush, wooden_crate_01, wooden_ladder, wooden_military_crate, wooden_stool_01, WoodenTable_01, worn_metal_rack |
| `furniture.glb`, `tex/<name>_*` | What stands in the houses, Poly Haven models, decimated: Lantern_01, SchoolDesk_01, Shelf_01, boombox, ceiling_fan, crowbar_01, electric_stove, hanging_industrial_lamp, hanging_picture_frame_01, hatchet, lightbulb_01, machete, metal_office_desk, metal_tool_chest, old_bed_frame, painted_wooden_cabinet, painted_wooden_chair_01, painted_wooden_nightstand, painted_wooden_shelves, plastic_broom, plastic_container, small_wooden_table_01, steel_frame_shelves_01, television_02, throw_pillows_01, vintage_cabinet_01, vintage_radio_transceiver, wall_clock, wicker_basket_01, wicker_basket_02, wooden_bookshelf_worn, wooden_bucket_01, wooden_crate_02, wooden_table_02 |
| `inside.glb`, `ruin_plants.glb` | Ours (`tools/ruins/inside.py`, `grow.py`): the salon's mattresses, rugs, tea tray, trunks, wardrobes, doors, what is worth taking, the heaps of rubble; reeds and dead palms |
| `trees.glb`, `tex/tree_*`, `tex/bush_*`, `tex/palm_*` | Poly Haven tree_small_02, searsia_lucida; bark palm_tree_bark. The date palm itself is ours (`trees.py`) |
| `made.glb`, `cars.glb` | Ours (`made.py`, `kit.py`, `cars.py`), wearing the Poly Haven textures below |
| `tex/m_*`, `tex/car_*` | Poly Haven weathered_planks, wood_planks_grey, green_metal_rust, blue_metal_plate, rust_coarse_01, rusty_metal_02, corrugated_iron, rusty_painted_metal, container_side, hessian_230, fabric_pattern_05, fabric_pattern_07, dirty_carpet, caban, ribbed_block_wall. `m_damask` and `m_rug` are ours, drawn by `tools/ruins/cloth.py` |
| `ground/*` | Poly Haven asphalt_02, shell_floor_01, white_plaster_02, cracked_concrete_wall, concrete_wall_003, concrete_wall_008, concrete_debris, mud_cracked_dry_riverbed_002; ambientCG PavingStones099, Tiles001, Tiles012, Tiles013 (the houses' floors) |
| `sky/late_afternoon_2k.hdr` | Poly Haven qwantani_late_afternoon_puresky |
| `../../shooter/holster*` | Ours (`tools/zeina/holster.py`), leather Poly Haven brown_leather |

The signs are lettered in Cairo (SIL Open Font Licence, `game/art/third_party/fonts/CAIRO_OFL.txt`).
