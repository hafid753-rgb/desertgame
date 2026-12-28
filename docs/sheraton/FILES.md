# Every file of the Sheraton

Written by `python3 tools/town/landmark_files.py`: the game stands the hotel up and is asked which files it has loaded.
The first five tables are what the hotel needs to stand in the game: **174 files, 46 MB**; with everything else it is 258 files.
Beside pictures, models, scripts and shaders lies a small `.import` or `.uid` file of Godot's; they are counted and checked, not listed.

- Are all of them in a branch? `python3 tools/town/landmark_files.py --check origin/<branch>`
- Take the hotel into another Godot project: `python3 tools/town/landmark_files.py --copy <its folder>` (then `Landmark.open("sheraton", outline)`, see [TECHNICAL.md](TECHNICAL.md))

## The hotel itself

Written by `tools/town/sheraton.py`. `near_` is drawn within 62 m, `far_` from farther off.

| File | What it is | Size |
|---|---|---:|
| [both_ground.ruin](../../game/shooter/town/landmarks/sheraton/both_ground.ruin) | the land: drives, car parks, paving, beds, stairs, walls, the pool, the drifted sand, the wall towards the street, and where 1,785 plants and things stand; 40,030 triangles | 741 kB |
| [far_a.ruin](../../game/shooter/town/landmarks/sheraton/far_a.ruin) | from afar: wing A, the main front, with the great tower, the slim tower and the west stair tower; 4,693 triangles | 67 kB |
| [far_b.ruin](../../game/shooter/town/landmarks/sheraton/far_b.ruin) | from afar: wing B, the street side with its stair tower, and the garden corner; 3,065 triangles | 44 kB |
| [far_c.ruin](../../game/shooter/town/landmarks/sheraton/far_c.ruin) | from afar: the conference centre with porch, dome and hall; 3,721 triangles | 55 kB |
| [far_f.ruin](../../game/shooter/town/landmarks/sheraton/far_f.ruin) | from afar: the front's low parts: the portico, the first-floor terraces, the west gate; 1,110 triangles | 18 kB |
| [far_g.ruin](../../game/shooter/town/landmarks/sheraton/far_g.ruin) | from afar: the garden's low parts: the arcades and the terraces on them; 1,342 triangles | 23 kB |
| [hides.bin](../../game/shooter/town/landmarks/sheraton/hides.bin) | the large faces of its walls, which hide what is behind them: the game leaves that out (made by tools/ruins/hides.py) | 31 kB |
| [near_a.ruin](../../game/shooter/town/landmarks/sheraton/near_a.ruin) | wing A, the main front, with the great tower, the slim tower and the west stair tower; 32,182 triangles | 412 kB |
| [near_b.ruin](../../game/shooter/town/landmarks/sheraton/near_b.ruin) | wing B, the street side with its stair tower, and the garden corner; 23,179 triangles | 286 kB |
| [near_c.ruin](../../game/shooter/town/landmarks/sheraton/near_c.ruin) | the conference centre with porch, dome and hall; 13,417 triangles | 189 kB |
| [near_d.ruin](../../game/shooter/town/landmarks/sheraton/near_d.ruin) | fine things before the front: railings, signs on posts, the car park's shade sails; 1,180 triangles | 16 kB |
| [near_e.ruin](../../game/shooter/town/landmarks/sheraton/near_e.ruin) | fine things in the garden: glass balustrades, the pool bar; 2,864 triangles | 35 kB |
| [near_f.ruin](../../game/shooter/town/landmarks/sheraton/near_f.ruin) | the front's low parts: the portico, the first-floor terraces, the west gate; 6,706 triangles | 96 kB |
| [near_g.ruin](../../game/shooter/town/landmarks/sheraton/near_g.ruin) | the garden's low parts: the arcades and the terraces on them; 12,107 triangles | 163 kB |
| [night.bin](../../game/shooter/town/landmarks/sheraton/night.bin) | its lamps at night: their light on every wall and on the land, in the open air, and the lamps as one sees them (made by tools/town/night.py) | 2.0 MB |

## Scripts that stand it up

| File | What it is | Size |
|---|---|---:|
| [game/shooter/town/landmark.gd](../../game/shooter/town/landmark.gd) | A real building with land of its own, for which the town has left the place free | 7 kB |
| [game/shooter/ruins/ruin_block.gd](../../game/shooter/ruins/ruin_block.gd) | A block of ruined houses | 21 kB |
| [game/shooter/town/lamps.gd](../../game/shooter/town/lamps.gd) | A landmark's lamps, when the game is played at night (-- night) | 4 kB |
| [game/shooter/phone/phone.gd](../../game/shooter/phone/phone.gd) | Whether this is the phone's game | 1 kB |
| [game/shooter/ruins/ruin_door.gd](../../game/shooter/ruins/ruin_door.gd) | What turns on hinges in the ruins | 9 kB |
| [game/shooter/ruins/small_shade.gd](../../game/shooter/ruins/small_shade.gd) | The shadows of small things, and of what stands in rooms | 2 kB |
| [game/shooter/zeina_props.gd](../../game/shooter/zeina_props.gd) | finds a small thing by its name in the models and dresses it in its material | 17 kB |
| [game/shooter/shooter_fx.gd](../../game/shooter/shooter_fx.gd) | named by the doors' script for their sound; the hotel itself makes none | 11 kB |

## Its materials

Shaders; the houses of the town share most of them. Without those that are "only named" the scripts do not start, though no part of the hotel wears them.

| File | What it is | Size |
|---|---|---:|
| [game/shooter/ruins/ruin_floor.gdshader](../../game/shooter/ruins/ruin_floor.gdshader) | Floors and roofs of the ruins | 4 kB |
| [game/shooter/ruins/ruin_heap.gdshader](../../game/shooter/ruins/ruin_heap.gdshader) | Heaps of what has come down, and the sand that lies in the rooms (`sand`) | 2 kB |
| [game/shooter/ruins/ruin_light.gdshaderinc](../../game/shooter/ruins/ruin_light.gdshaderinc) | The rooms' light, baked | 1 kB |
| [game/shooter/ruins/ruin_soot.gdshader](../../game/shooter/ruins/ruin_soot.gdshader) | only named: Smoke over a burnt window | 1 kB |
| [game/shooter/ruins/ruin_wall.gdshader](../../game/shooter/ruins/ruin_wall.gdshader) | The walls of the ruins | 9 kB |
| [game/shooter/town/basin.gdshader](../../game/shooter/town/basin.gdshader) | What is left of a pool's water | 1 kB |
| [game/shooter/town/facade.gdshader](../../game/shooter/town/facade.gdshader) | windows, lattices and wooden bays as they look from afar, each painted on one flat piece | 5 kB |
| [game/shooter/town/front.gdshader](../../game/shooter/town/front.gdshader) | only named: Doors, gates, shutters and tiles of the town's houses, off the shared sheet (fronts.gdshaderinc) | 1 kB |
| [game/shooter/town/fronts.gdshaderinc](../../game/shooter/town/fronts.gdshaderinc) | only named: The sheet of doors, gates, shutters, windows, grilles, pierced blocks and tiles that all houses share | 1 kB |
| [game/shooter/town/glow.gdshader](../../game/shooter/town/glow.gdshader) | only named: The lamps of a landmark as one sees them | 2 kB |
| [game/shooter/town/grille.gdshader](../../game/shooter/town/grille.gdshader) | only named: Windows, grilles and pierced blocks, blended | 1 kB |
| [game/shooter/town/grille.gdshaderinc](../../game/shooter/town/grille.gdshaderinc) | only named: What one can look through | 2 kB |
| [game/shooter/town/grille_near.gdshader](../../game/shooter/town/grille_near.gdshader) | only named: The same bars once more, solid, for what is near | 1 kB |
| [game/shooter/town/grounds.gdshader](../../game/shooter/town/grounds.gdshader) | The made ground of a landmark | 7 kB |
| [game/shooter/town/lamp_air.gdshaderinc](../../game/shooter/town/lamp_air.gdshaderinc) | The light of a landmark's lamps in the open air, for what stands, grows or walks there | 1 kB |
| [game/shooter/town/lamps.gdshaderinc](../../game/shooter/town/lamps.gdshaderinc) | A landmark's lamps at night, worked out beforehand | 1 kB |
| [game/shooter/town/lattice.gdshader](../../game/shooter/town/lattice.gdshader) | A wooden lattice of slanting bars one can look through | 2 kB |
| [game/shooter/town/tiles.gdshader](../../game/shooter/town/tiles.gdshader) | Clay roof tiles | 1 kB |
| [game/shooter/town/trim.gdshader](../../game/shooter/town/trim.gdshader) | Mouldings, wood and metal of the large buildings | 2 kB |
| [game/shooter/town/vitre.gdshader](../../game/shooter/town/vitre.gdshader) | The panes of the large buildings and what lies behind them | 4 kB |
| [game/shooter/town/window.gdshader](../../game/shooter/town/window.gdshader) | only named: A window of a house one cannot enter, or one far off, all in one flat piece | 4 kB |
| [game/shooter/zeina_blot.gdshader](../../game/shooter/zeina_blot.gdshader) | only named: The soft shade under a piece of furniture (its real shadow is not drawn indoors) | 1 kB |
| [game/shooter/zeina_car.gdshader](../../game/shooter/zeina_car.gdshader) | only named: A car's painted sheet | 4 kB |
| [game/shooter/zeina_carglass.gdshader](../../game/shooter/zeina_carglass.gdshader) | only named: Car windows | 1 kB |
| [game/shooter/zeina_leaf.gdshader](../../game/shooter/zeina_leaf.gdshader) | Leaves and fronds | 2 kB |
| [game/shooter/zeina_prop.gdshader](../../game/shooter/zeina_prop.gdshader) | Poly Haven's props in the district | 4 kB |

## Models of its plants and furniture

| File | What it is | Size |
|---|---|---:|
| [game/art/third_party/polyhaven/garden.glb](../../game/art/third_party/polyhaven/garden.glb) | palms, shrubs, grasses, bougainvillea, loungers, parasols, tables, lamps, signs: 35 kinds (made by tools/town/garden.py) | 616 kB |
| [game/art/third_party/polyhaven/inside.glb](../../game/art/third_party/polyhaven/inside.glb) | three heaps of rubble in it are the hotel's, the rest belongs to the houses | 2.1 MB |
| [game/art/third_party/polyhaven/props.json](../../game/art/third_party/polyhaven/props.json) | materials of the props, read before any of them is dressed | 22 kB |

## Pictures on its surfaces

`_diff` is the colour, `_nh` and `_nor` the relief. All free of rights (CC0) or our own.

| File | What it is | Size |
|---|---|---:|
| [game/art/third_party/pbr/aerial_beach_01_diff_2k.jpg](../../game/art/third_party/pbr/aerial_beach_01_diff_2k.jpg) | blown sand (Poly Haven aerial_beach_01) | 704 kB |
| [game/art/third_party/pbr/aerial_beach_01_nor_gl_2k.png](../../game/art/third_party/pbr/aerial_beach_01_nor_gl_2k.png) | blown sand (Poly Haven aerial_beach_01) | 10.3 MB |
| [game/art/third_party/polyhaven/ground/asphalt_diff.jpg](../../game/art/third_party/polyhaven/ground/asphalt_diff.jpg) | asphalt (Poly Haven asphalt_02) | 1.9 MB |
| [game/art/third_party/polyhaven/ground/asphalt_nh.jpg](../../game/art/third_party/polyhaven/ground/asphalt_nh.jpg) | asphalt (Poly Haven asphalt_02) | 2.5 MB |
| [game/art/third_party/polyhaven/ground/cast_diff.jpg](../../game/art/third_party/polyhaven/ground/cast_diff.jpg) | cast concrete, roofs (Poly Haven concrete_wall_008) | 858 kB |
| [game/art/third_party/polyhaven/ground/cast_nh.jpg](../../game/art/third_party/polyhaven/ground/cast_nh.jpg) | cast concrete, roofs (Poly Haven concrete_wall_008) | 790 kB |
| [game/art/third_party/polyhaven/ground/flags_diff.jpg](../../game/art/third_party/polyhaven/ground/flags_diff.jpg) | stamped stone paving (Poly Haven rock_tile_floor) | 480 kB |
| [game/art/third_party/polyhaven/ground/flags_nh.jpg](../../game/art/third_party/polyhaven/ground/flags_nh.jpg) | stamped stone paving (Poly Haven rock_tile_floor) | 430 kB |
| [game/art/third_party/polyhaven/ground/mud_diff.jpg](../../game/art/third_party/polyhaven/ground/mud_diff.jpg) | dry earth of the beds (Poly Haven mud_cracked_dry_riverbed_002) | 258 kB |
| [game/art/third_party/polyhaven/ground/mud_nh.jpg](../../game/art/third_party/polyhaven/ground/mud_nh.jpg) | dry earth of the beds (Poly Haven mud_cracked_dry_riverbed_002) | 582 kB |
| [game/art/third_party/polyhaven/ground/peeling_diff.jpg](../../game/art/third_party/polyhaven/ground/peeling_diff.jpg) | old plaster, on the town's houses (Poly Haven cracked_concrete_wall) | 1.7 MB |
| [game/art/third_party/polyhaven/ground/peeling_nh.jpg](../../game/art/third_party/polyhaven/ground/peeling_nh.jpg) | old plaster, on the town's houses (Poly Haven cracked_concrete_wall) | 1.4 MB |
| [game/art/third_party/polyhaven/ground/plaster_diff.jpg](../../game/art/third_party/polyhaven/ground/plaster_diff.jpg) | smooth plaster (Poly Haven white_plaster_02) | 1.5 MB |
| [game/art/third_party/polyhaven/ground/plaster_nh.jpg](../../game/art/third_party/polyhaven/ground/plaster_nh.jpg) | smooth plaster (Poly Haven white_plaster_02) | 1.7 MB |
| [game/art/third_party/polyhaven/ground/rubble_diff.jpg](../../game/art/third_party/polyhaven/ground/rubble_diff.jpg) | rubble (Poly Haven concrete_debris) | 1.0 MB |
| [game/art/third_party/polyhaven/ground/rubble_nh.jpg](../../game/art/third_party/polyhaven/ground/rubble_nh.jpg) | rubble (Poly Haven concrete_debris) | 2.7 MB |
| [game/art/third_party/polyhaven/ground/shells_diff.jpg](../../game/art/third_party/polyhaven/ground/shells_diff.jpg) | sand with shells, on the roofs (Poly Haven shell_floor_01) | 1.6 MB |
| [game/art/third_party/polyhaven/ground/shells_nh.jpg](../../game/art/third_party/polyhaven/ground/shells_nh.jpg) | sand with shells, on the roofs (Poly Haven shell_floor_01) | 2.7 MB |
| [game/art/third_party/polyhaven/ground/slabs_diff.jpg](../../game/art/third_party/polyhaven/ground/slabs_diff.jpg) | large slabs (Poly Haven stone_pavers) | 265 kB |
| [game/art/third_party/polyhaven/ground/slabs_nh.jpg](../../game/art/third_party/polyhaven/ground/slabs_nh.jpg) | large slabs (Poly Haven stone_pavers) | 360 kB |
| [game/art/third_party/polyhaven/ground/stained_diff.jpg](../../game/art/third_party/polyhaven/ground/stained_diff.jpg) | stains and streaks (Poly Haven concrete_wall_003) | 1.1 MB |
| [game/art/third_party/polyhaven/ground/tile_a_diff.jpg](../../game/art/third_party/polyhaven/ground/tile_a_diff.jpg) | beige floor tiles (ambientCG) | 145 kB |
| [game/art/third_party/polyhaven/ground/tile_a_nh.jpg](../../game/art/third_party/polyhaven/ground/tile_a_nh.jpg) | beige floor tiles (ambientCG) | 307 kB |
| [game/art/third_party/polyhaven/ground/tile_b_diff.jpg](../../game/art/third_party/polyhaven/ground/tile_b_diff.jpg) | cream and ochre floor tiles, on the houses' floors (ambientCG) | 228 kB |
| [game/art/third_party/polyhaven/ground/tile_b_nh.jpg](../../game/art/third_party/polyhaven/ground/tile_b_nh.jpg) | cream and ochre floor tiles, on the houses' floors (ambientCG) | 164 kB |
| [game/art/third_party/polyhaven/ground/tile_c_diff.jpg](../../game/art/third_party/polyhaven/ground/tile_c_diff.jpg) | black and white floor tiles, on the houses' floors (ambientCG) | 151 kB |
| [game/art/third_party/polyhaven/ground/tile_c_nh.jpg](../../game/art/third_party/polyhaven/ground/tile_c_nh.jpg) | black and white floor tiles, on the houses' floors (ambientCG) | 111 kB |
| [game/art/third_party/polyhaven/ground/turf_diff.jpg](../../game/art/third_party/polyhaven/ground/turf_diff.jpg) | dry lawn (Poly Haven withered_grass) | 470 kB |
| [game/art/third_party/polyhaven/ground/turf_nh.jpg](../../game/art/third_party/polyhaven/ground/turf_nh.jpg) | dry lawn (Poly Haven withered_grass) | 729 kB |
| [game/art/third_party/polyhaven/tex/bougain_diff.png](../../game/art/third_party/polyhaven/tex/bougain_diff.png) | bougainvillea cards, drawn by garden.py | 200 kB |
| [game/art/third_party/polyhaven/tex/fan_palm_diff.png](../../game/art/third_party/polyhaven/tex/fan_palm_diff.png) | fan palm fronds, drawn by garden.py | 183 kB |
| [game/art/third_party/polyhaven/tex/h_linen_diff.jpg](../../game/art/third_party/polyhaven/tex/h_linen_diff.jpg) | cloth of cushions and towels (Poly Haven rough_linen) | 49 kB |
| [game/art/third_party/polyhaven/tex/h_linen_nor.jpg](../../game/art/third_party/polyhaven/tex/h_linen_nor.jpg) | cloth of cushions and towels (Poly Haven rough_linen) | 50 kB |
| [game/art/third_party/polyhaven/tex/leaf_pale_diff.png](../../game/art/third_party/polyhaven/tex/leaf_pale_diff.png) | shrub leaves, drawn by garden.py | 260 kB |
| [game/art/third_party/polyhaven/tex/m_canvas_diff.jpg](../../game/art/third_party/polyhaven/tex/m_canvas_diff.jpg) | canvas of the parasols (Poly Haven hessian_230) | 53 kB |
| [game/art/third_party/polyhaven/tex/m_canvas_nor.jpg](../../game/art/third_party/polyhaven/tex/m_canvas_nor.jpg) | canvas of the parasols (Poly Haven hessian_230) | 39 kB |
| [game/art/third_party/polyhaven/tex/m_planks_diff.jpg](../../game/art/third_party/polyhaven/tex/m_planks_diff.jpg) | wood of loungers and tables (Poly Haven weathered_planks) | 239 kB |
| [game/art/third_party/polyhaven/tex/m_planks_nor.jpg](../../game/art/third_party/polyhaven/tex/m_planks_nor.jpg) | wood of loungers and tables (Poly Haven weathered_planks) | 182 kB |
| [game/art/third_party/polyhaven/tex/m_rust_diff.jpg](../../game/art/third_party/polyhaven/tex/m_rust_diff.jpg) | metal (Poly Haven rust_coarse_01) | 58 kB |
| [game/art/third_party/polyhaven/tex/m_rust_nor.jpg](../../game/art/third_party/polyhaven/tex/m_rust_nor.jpg) | metal (Poly Haven rust_coarse_01) | 32 kB |
| [game/art/third_party/polyhaven/tex/palm_trunk_diff.jpg](../../game/art/third_party/polyhaven/tex/palm_trunk_diff.jpg) | palm bark (Poly Haven palm_tree_bark) | 106 kB |
| [game/art/third_party/polyhaven/tex/palm_trunk_nor.jpg](../../game/art/third_party/polyhaven/tex/palm_trunk_nor.jpg) | palm bark (Poly Haven palm_tree_bark) | 37 kB |
| [game/shooter/town/fronts/roughcast.webp](../../game/shooter/town/fronts/roughcast.webp) | relief of the terracotta houses' rough coat (made by tools/town/fronts.py) | 134 kB |

## Its place in the town

The town's own files that know of the hotel. The blocks of houses on its land were emptied (`block_1_4`, `1_5`, `2_3`, `2_4`, `2_5`) or cut back (`1_3`, `1_6`, `1_7`, `2_2`, `2_6`, `3_3` to `3_6`).

| File | What it is | Size |
|---|---|---:|
| [game/shooter/ruins/last_city.gd](../../game/shooter/ruins/last_city.gd) | What is left of Nouakchott | 14 kB |
| [game/shooter/ruins/city_paths.gd](../../game/shooter/ruins/city_paths.gd) | Where the dead can walk in the ruined city, doors, stairs and all | 8 kB |
| [game/shooter/ruins/room_light.gd](../../game/shooter/ruins/room_light.gd) | The light in the rooms, for what moves | 11 kB |
| [game/shooter/walk_map.gd](../../game/shooter/walk_map.gd) | Where one can walk near the fight | 3 kB |
| [game/shooter/ruins/city/city.json](../../game/shooter/ruins/city/city.json) | the town's list; `plots` holds the hotel's name and the outline of its land | 66 kB |
| [game/shooter/ruins/city/relief.bin](../../game/shooter/ruins/city/relief.bin) | the town's heights, lowered under the hotel's land and joined to its edge | 1.5 MB |
| [game/shooter/ruins/city/ground.png](../../game/shooter/ruins/city/ground.png) | what lies on the town's ground, cleared on the plot | 2.4 MB |
| [game/shooter/ruins/city/marsh.png](../../game/shooter/ruins/city/marsh.png) | the marsh, kept off the plot | 136 kB |
| [export_presets.cfg](../../export_presets.cfg) | takes `*.ruin` and `*.lod` into the Android build, which Godot would leave out | 6 kB |

## What makes it

Run `python3 tools/town/sheraton.py` and all files of the first table are written again, in 50 seconds (most of it goes into the lamps' light).

| File | What it is | Size |
|---|---|---:|
| [tools/town/sheraton.py](../../tools/town/sheraton.py) | The Sheraton of Nouakchott (opened in November 2025), drawn from photographs | 61 kB |
| [tools/ruins/hides.py](../../tools/ruins/hides.py) | The faces of the ruins that hide what stands behind them | 3 kB |
| [tools/town/garden.py](../../tools/town/garden.py) | What stands in a hotel's grounds, light to draw | 30 kB |
| [tools/town/ground_textures.py](../../tools/town/ground_textures.py) | Packs the ground textures of the landmarks (Poly Haven, CC0) | 1 kB |
| [tools/town/cut.py](../../tools/town/cut.py) | the map from open data to the game's metres; `place(lon, lat)` | 5 kB |
| [tools/ruins/plots.py](../../tools/ruins/plots.py) | Makes room in the baked town (city.py) for a building that brings its own land | 10 kB |
| [tools/ruins/lods.py](../../tools/ruins/lods.py) | reads `.ruin` files (`read`), and writes how the town's houses look from farther off | 10 kB |
| [tools/zeina/imports.py](../../tools/zeina/imports.py) | Import settings of the district's CC0 textures | 2 kB |
| [tools/town/sheraton_grounds.py](../../tools/town/sheraton_grounds.py) | the land round the Sheraton: drives, lawns, kerbs, terraces, stairs, the pool, walls and gates, what grows and what stands in the garden | 71 kB |
| [tools/town/sheraton_hall.py](../../tools/town/sheraton_hall.py) | The Sheraton's conference centre | 15 kB |
| [tools/town/sheraton_plan.py](../../tools/town/sheraton_plan.py) | What all parts of the Sheraton share | 18 kB |
| [tools/ruins/blocks.py](../../tools/ruins/blocks.py) | writes a `.ruin` file | 4 kB |
| [tools/town/sheraton_night.py](../../tools/town/sheraton_night.py) | The Sheraton at night | 11 kB |
| [tools/zeina/kit.py](../../tools/zeina/kit.py) | A small modelling kit in numpy | 11 kB |
| [tools/town/sheraton_site.py](../../tools/town/sheraton_site.py) | The Sheraton's grounds in plan | 20 kB |
| [tools/ruins/shape.py](../../tools/ruins/shape.py) | From drawings to solids | 13 kB |
| [tools/town/parts.py](../../tools/town/parts.py) | The parts a big Moorish front is put together from | 40 kB |
| [tools/town/night.py](../../tools/town/night.py) | A landmark's lamps at night, worked out beforehand | 23 kB |
| [tools/town/map.json](../../tools/town/map.json) | the quarter's streets, houses and names (c) OpenStreetMap contributors, ODbL; the hotel's place comes from it | 2.3 MB |

## What checks it and takes pictures of it

| File | What it is | Size |
|---|---|---:|
| [tools/town/shell_check.py](../../tools/town/shell_check.py) | finds places where one could look into a wall or through a roof | 9 kB |
| [game/shooter/district_survey.gd](../../game/shooter/district_survey.gd) | flying round the map without a figure; key `H` jumps to the hotel | 4 kB |
| [tests/ruins_test.gd](../../tests/ruins_test.gd) | the town's checks; `_sheraton()` is the hotel's: its parts stand, its land joins the town's, ten places can be reached on foot from the road | 28 kB |
| [tests/ruins_test.tscn](../../tests/ruins_test.tscn) | the scene that runs ruins_test.gd | 1 kB |
| [tools/town/look_landmark.gd](../../tools/town/look_landmark.gd) | pictures of the hotel alone, in the game's own materials | 4 kB |
| [tools/town/look.gd](../../tools/town/look.gd) | the light of look_landmark.gd's pictures | 3 kB |
| [tools/town/compare.py](../../tools/town/compare.py) | Cameras for looking at a landmark | 2 kB |
| [tools/zeina/look.gd](../../tools/zeina/look.gd) | pictures of the whole game map from any place | 4 kB |
| [tools/zeina/look.tscn](../../tools/zeina/look.tscn) | the scene that runs look.gd | 1 kB |
| [tools/town/landmark_files.py](../../tools/town/landmark_files.py) | Every file of the Sheraton | 20 kB |
| [tools/town/landmark_files.gd](../../tools/town/landmark_files.gd) | Which files a landmark uses when it stands in the game, asked of the game itself | 2 kB |

## The standalone file

| File | What it is | Size |
|---|---|---:|
| [standalone/sheraton/Sheraton_Nouakchott.glb](../../standalone/sheraton/Sheraton_Nouakchott.glb) | the whole hotel in one file, pictures inside | 23.8 MB |
| [standalone/sheraton/contents.json](../../standalone/sheraton/contents.json) | what is in it, counted when it is made | 6 kB |
| [standalone/sheraton/README.md](../../standalone/sheraton/README.md) | how to open and use it | 4 kB |
| [tools/town/standalone.py](../../tools/town/standalone.py) | The whole Sheraton as ONE file that needs nothing else | 34 kB |
| [tools/town/standalone_pictures.py](../../tools/town/standalone_pictures.py) | Pictures of the standalone Sheraton, taken in Blender (Cycles) from the .glb alone | 6 kB |
| [tools/town/standalone_drawings.py](../../tools/town/standalone_drawings.py) | the plan, the heights and the colour chart of this documentation | 8 kB |
| [tools/town/standalone_textures.py](../../tools/town/standalone_textures.py) | The pictures of the standalone Sheraton (standalone.py) | 25 kB |
| [game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr](../../game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr) | the sky of the pictures (Poly Haven qwantani_late_afternoon_puresky) | 4.4 MB |

## Documentation

| File | What it is | Size |
|---|---|---:|
| [docs/sheraton/README.md](../../docs/sheraton/README.md) | the hotel's documentation | 10 kB |
| [docs/sheraton/TECHNICAL.md](../../docs/sheraton/TECHNICAL.md) | file formats, materials, how it is built and how to build another one | 26 kB |
| [docs/sheraton/FILES.md](../../docs/sheraton/FILES.md) | this list |  |
| [docs/TOWN.md](../../docs/TOWN.md) | the bigger town it stands in | 3 kB |
| [docs/TEVRAGH_ZEINA.md](../../docs/TEVRAGH_ZEINA.md) | the game's map of Tevragh Zeina, how to start it | 14 kB |
| [LICENSES.md](../../LICENSES.md) | licences of everything not made for the game | 5 kB |
| [game/art/third_party/polyhaven/CREDITS.md](../../game/art/third_party/polyhaven/CREDITS.md) | where the pictures and models come from | 5 kB |
| [game/art/third_party/pbr/CREDITS.md](../../game/art/third_party/pbr/CREDITS.md) | where the sand comes from | 2 kB |
| [docs/sheraton/air.jpg](../../docs/sheraton/air.jpg) | all of it from the south-west | 213 kB |
| [docs/sheraton/air_garden.jpg](../../docs/sheraton/air_garden.jpg) | all of it from the garden's side | 212 kB |
| [docs/sheraton/arcade.jpg](../../docs/sheraton/arcade.jpg) | the arcades and the stair to the garden | 347 kB |
| [docs/sheraton/colours.png](../../docs/sheraton/colours.png) | the building's paints | 41 kB |
| [docs/sheraton/conference.jpg](../../docs/sheraton/conference.jpg) | the conference centre | 266 kB |
| [docs/sheraton/front.jpg](../../docs/sheraton/front.jpg) | the hotel from its car park | 241 kB |
| [docs/sheraton/front_east.jpg](../../docs/sheraton/front_east.jpg) | the front from the east | 263 kB |
| [docs/sheraton/front_heights.jpg](../../docs/sheraton/front_heights.jpg) | heights of the front | 159 kB |
| [docs/sheraton/night.jpg](../../docs/sheraton/night.jpg) | at night, from the street in the west | 142 kB |
| [docs/sheraton/night_front.jpg](../../docs/sheraton/night_front.jpg) | the front at night | 244 kB |
| [docs/sheraton/night_pool.jpg](../../docs/sheraton/night_pool.jpg) | the pool garden at night | 249 kB |
| [docs/sheraton/plan.jpg](../../docs/sheraton/plan.jpg) | the plan with numbers | 402 kB |
| [docs/sheraton/pool.jpg](../../docs/sheraton/pool.jpg) | the pool and the garden front | 256 kB |
| [docs/sheraton/portico.jpg](../../docs/sheraton/portico.jpg) | the portico and the terraces | 323 kB |
| [docs/sheraton/signs.jpg](../../docs/sheraton/signs.jpg) | emblem and letters on the great tower | 174 kB |
| [docs/sheraton/street_heights.jpg](../../docs/sheraton/street_heights.jpg) | heights of the street side | 176 kB |
