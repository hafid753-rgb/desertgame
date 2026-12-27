# Tevragh Zeina · FASQ

Open game/shooter/tevragh_zeina.tscn with Godot 4.7.2 and press F6. The original ksar scene remains available. With the complete local AGLS export, the map uses the existing hero, camera, ledge queries, raiders and cover system. Without agls_cover.glb the scene opens in free flight. Use -- survey to force free flight. Use -- survey capture to save twelve PNGs in user://.

In free flight, hold right mouse to look, use WASD to move and Q/E for altitude. Shift increases speed. Keys 1–4 jump to the street, entry, rear scaffold and lobby. Keys 5–8 show the district, roof terrace, avenue and sports grounds. H jumps to the Sheraton's forecourt (`docs/sheraton/`); F walks on from there.

Climb from the valet kiosk to the canopy and terrace. Behind the hotel, start at the low end of the scaffold and climb toward the rooftop. Alternate landings meet the galleries. Press F in survey mode to walk from outside reception, or F again to return to free flight. Hold the right mouse button to look. Facing reception, turn left to find the stairs. The first flight pair reaches the restaurant and five guest floors follow, with nine open rooms per floor. The last pair leads onto the roof. Keys 9 and 0 jump to the corridor and a bedroom in free flight.

The lobby trim, pendant lighting, circular vanity mirrors and blue bed runners draw on the official gallery. The switchback stair, guest room arrangement, debris, fire damage and roof access are fictional. Smooth collision ramps under the stair treads avoid snagging a capsule. The test checks support and clearance along the staircase, five corridors and 45 doorways.

Run godot --headless tests/tevragh_test.tscn to check 16 grab locations and standing clearance with the actual AglsLedges solver and check four terrain samples and count street cover points. The test does not play character montages or verify full movement.

## Look, pass 2 (2026-12-22)

- Judge it in Forward+, the renderer the game ships with. Without a graphics card: install `mesa-vulkan-drivers`, set `VK_ICD_FILENAMES` to `lvp_icd.json`, pass `--rendering-method forward_plus`. OpenGL shows different colours.
- `zeina_window.gdshader` (batch key `Window`): interior mapping, a room 4.6 m wide behind every pane, with drapes, a headboard and a lamp in about a quarter of the rooms. No geometry. Panes facing a real room stay `Rail` (clear).
- `zeina_weather.gdshader`: rain runs under slab edges only, sand at the foot of walls and on what faces up, formwork joints in ceilings, plaster relief.
- `_shopfront` (jambs, transom, kick plate) and `_planting` (its own random stream) are drawn only: no new collision. tevragh_test: 16 ledges, 98 cover points, 45 suites, 0 failures.
- The survey view had no lights of its own and drew every shaded surface black: it calls `_zeina_light` now.

## Look, pass 3 (2026-12-23): the street rebuilt

- The owner: "focus on improving environment". The avenue between the hotel and the shops was rebuilt from photoscanned CC0 sets (Poly Haven, one from ambientCG; names in `game/art/third_party/polyhaven/CREDITS.md`) and models of our own.
- `tools/zeina/`: `slim.py` decimates Poly Haven's models into one `props.glb`; `trees.py` makes the street tree, bushes and date palms, each with a far mesh; `made.py` (on the small modelling kit `kit.py`) the street's own pieces: kerbs, blocks, sandbags, stalls, the khaima, windows, doors, balconies; `cars.py` a saloon and a pickup of no make; `plan.py` writes `game/shooter/zeina/plan.json`, what stands where; `ground.py` bakes road, sand and dirt into two masks and packs the ground layers.
- `zeina_dress.gd` places the plan (only what it calls solid gets collision), `zeina_props.gd` puts meshes and materials together and draws many of a kind in one call, `zeina_houses.gd` draws the houses on the mapped footprints; `tevragh_zeina.gd` keeps their collision. Shaders: `zeina_ground`, `zeina_wall`, `zeina_prop`, `zeina_car`, `zeina_carglass`, `zeina_leaf`, `zeina_paint`, `zeina_flag`.
- The flags before the hotel are Mauritania's (crescent and star), drawn by `flag.py`, cloth in the wind by `zeina_flag.gdshader`.
- Light: late afternoon, sun 18 degrees up, `qwantani_late_afternoon_puresky` for the sky and the shade, dust haze (`shooter.gd` `_zeina_light`).
- `ship` or `plain` textures: `tools/zeina/imports.py`. Committed as `ship` (compressed), about 85 MB.
- Known: a few hotel panes flash white, one shop sign is hidden by its awning, dark gaps round the pickup's doors. Frame rate on the owner's PC was never measured.

## What is left of Nouakchott (2026-12-24): the ruined square

The owner: "Make the map a square and the rest dunes like this is all that's left of nouakchott everything should be broken and apocalyptic with houses here and there enterable, dunes, swamps... loop randomizer". He gave two Google Maps links as the corners; they cannot be opened from here, so the square is 896 m round the hotel until he sends the two places as numbers. ("Loop" was read as "loot".)

- **What it is.** `LastCity` (`game/shooter/ruins/last_city.gd`) stands the town up from files that `tools/ruins/city.py` bakes: `game/shooter/ruins/city/` holds the relief (2 m grid, 2 km), the ground's masks, `city.json` (houses, rooms, wrecks, trees, places for the dead) and one `.ruin` file per 64 m block (meshes, collision, baked light, props, doors, loot places). Without that folder the old district opens; `-- old_district` forces it.
- **What stands there.** 57 houses can be entered (rooms, stairs, upper floors, furniture), about 430 others are roofless shells, fallen in, or shut; plot walls broken along their own blocks, leaning poles, wrecks, barricades, camps under a khaima, containers. Dunes over the two windward sides, 30 strays in the streets, dunes to the horizon. The low ground towards the sea is a salt marsh with beds of reeds (the stadium stands in it).
- **The right way round.** The first map's x runs to the west-southwest, which mirrors the town (the stadium lay south-east of the hotel). The hotel and the dressed street (x -96..96, z -62..34) keep it; everything else is turned, x -> -x (`city.py` "the right way round", `LastCity.turned` for what the game still takes from the old map).
- **Entering and taking** (`AglsLooting`, `agls_looting.gd`; clips `agls_loot`, local). E at a shut door, a wardrobe, a trunk, or something worth taking: AGLS's own ability, its left-hand set for a man with a gun in his right, three heights mixed by the thing's height, the hand led there by its CCDIK and arm IK, the item in his hand at 0.55 s and his at 1.168 s. He walks to a free place first.
- **Every game another** (`CityLoot`). 2,800 places marked by the generator; which hold something, and what, is drawn from the game's seed (kinds by room), as are the doors and which of the 634 posts have one of the dead. A played game draws a new seed; `seed=<n>` repeats one. `dead=<n>` is how many of them are near him at a time (12), `at=x,z` where he starts.
- **The dead** (`CityDead`, `CityPaths`) are AGLS's zombies as before; their walkable mesh is baked block by block off the main thread (cells of 12.5 cm), through the doors, and up the stairs by a `NavigationLink3D` per flight (written down by `house.py`, `flights`; a flight is too narrow for the mesh wherever the house does not lie along its grid). They push shut doors open.
- **Doors** turn into the rooms and give way to whoever walks into a leaf (`RuinDoor.lean`); from the inside they open the other way. The stairs have only their doorway. Doorways are kept free of deep sand (`house.py`, `_sand`), else a house at the dunes' foot could not be entered.
- **What is heard.** `Footfalls` is AGLS's `Footstep_AnimNotify` read out of its blueprint: the ground under the foot chooses the cue (sand, concrete, water), the gait the volume, and the step is reported to the dead (loudness by gait and ground, range 2, 6 and 13 m, crouched nearly nothing): sand is silent to them, a house's floor is not. `TownAir` is AGLS's wind outside and inside. Doors, wardrobes, trunks and taking have AGLS's sounds. All of them come from `tools/agls/sounds.py` and stay local like the rest of its data. AGLS has sand twenty decibels under concrete; here it is raised by twelve, or it is never heard.
- **The marsh's water** (`city_water.gdshader`) is nearly still, with patches the wind ruffles and rags of weed. What stands on its shore is mirrored in it: the relief tells how far the shore is along the mirrored ray, and the picture shown at that place is taken (no depth texture: Godot's copy of it is empty under lavapipe, so nothing that needs it can be judged here).
- **Light indoors.** Walls and things carry baked light (Embree: the sky each place sees, two bounces of sun). `RoomLight` gives people and guns each room's share, the window's side light, and an eye that gets used to the dark. The sun has no size (`light_angular_distance` 0): with one, Godot's contact-hardening shadows let it shine through the houses' walls. The rooms' light is a `ReflectionProbe` each; Godot counts a probe only once it has been drawn (one at a time, eight pictures each, and only while a camera sees it), so a very small camera draws all nine at the start (`_first_look`). Judge people's light only after that: a still taken too early shows them in full daylight. Clothes and skin keep 42 % of the room's light in their baked hollows (`ao_least`), or they turn black in the shade.
- **UE's step-up** (`AglsStepUp`): 45 cm, for the hero and the dead. The camera sweeps a ball from the shoulder as ALS does, and comes nearer under a roof.
- Tests: `tests/ruins_test.tscn` (houses, every room reached from the street, loot, doors, steps, ways, the dead). Pictures: `tools/zeina/look.tscn -- survey map=zeina all cam=...`; films: `tools/ruins/film.tscn` (shots in `reel.gd`), joined with their sound by `tools/ruins/cut.py`.
- **Rebuilding**: `python3 tools/ruins/city.py rays=60 jobs=2` (six minutes on two cores; numpy, shapely, embreex, opencv, zstandard), then a Godot import. `stop=relief` only draws the plan, `out=<folder> only=x0,z0,x1,z1` a part. The furniture: `tools/zeina/slim.py <cc0> house`, `tools/ruins/inside.py`, `cloth.py`, `grow.py`.
- Open: his two corners (new OSM data if they lie outside the present 1 km: see "Rebuilding the data"); the frame rate on a real graphics card was never measured (3 to 5 million triangles in the widest views).

## References and scope

The curved frontage, bronze screens, porte cochère and lobby draw on photographs from [FASQ Hotel](https://www.fasqhotel.com/) and its [gallery](https://www.fasqhotel.com/galerie/). No photographs are distributed. The address and [OpenStreetMap](https://www.openstreetmap.org/node/14065985846) place the hotel by Avenue Moktar Ould Daddah. Map reference © OpenStreetMap contributors, ODbL. Their pins differ. The dimensions, rear elevation, surrounding compounds, damage, scaffold and playable layout are artistic estimates. This is a hotel district scene, not a survey of the whole commune. Material credits are in game/art/third_party/pbr/CREDITS.md.

## Geography

The scene covers 1,024 × 1,024 m. The hotel uses the OSM pin (18.1083432, −15.983465), about 274 m east of the hotel website pin. The road layout and nearby parking informed this choice. Esri World Imagery provided neighborhood context but did not resolve the hotel position. The rooftop seating and pergolas follow hotel photography. The surroundings use 150 road segments, 512 OSM building footprints plus 95 Microsoft detections, four parking areas and six pitches. Road widths, missing heights, props and façade details are estimates. Map coverage varies near the edges.

Local X points west-southwest and Z south-southeast. Copernicus GLO-30 is a surface model with roughly 30 m spacing. Smoothing reduces building artifacts. The collision mesh samples the filtered surface every 16 m, yielding about 3.5 m of elevation change. Terrain stays level within 60 m of FASQ and blends into the district by 140 m to preserve climb and cover alignment. Small road grades and individual curbs cannot be inferred from this data.

The derived game/shooter/zeina_map.json is available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/) with data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) and [Microsoft Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints). Includes modified Copernicus DEM data (2021). © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH 2014–2018 provided under COPERNICUS by the European Union and ESA. All rights reserved.

### Rebuilding the data in the shooter repository

The committed JSON works offline. To refresh it, put these inputs in one directory. New source releases can change counts.

1. Save the [OSM extract](https://api.openstreetmap.org/api/0.6/map?bbox=-15.989,18.103,-15.978,18.114) as city.xml.
2. Download the Mauritania row for quadkey 033301203 from the [Microsoft index](https://minedbuildings.z5.web.core.windows.net/global-buildings/dataset-links.csv) as ms.gz.
3. Download the [GLO-30 tile](https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N18_00_W016_00_DEM/Copernicus_DSM_COG_10_N18_00_W016_00_DEM.tif) as dem.tif and run `gdal_translate -q -of XYZ -projwin -15.991 18.115 -15.976 18.101 dem.tif dem.xyz`.
4. From the repository root, with NumPy, SciPy and Shapely 2.1+ installed, run `python tools/terrain/bake_zeina.py /path/to/inputs`. Re-run the Godot test and inspect the survey views.
