# Tevragh Zeina · FASQ

Open game/shooter/tevragh_zeina.tscn with Godot 4.7.2 and press F6. The original ksar scene remains available. With the complete local AGLS export, the map uses the existing hero, camera, ledge queries, raiders and cover system. Without agls_cover.glb the scene opens in free flight. Use -- survey to force free flight. Use -- survey capture to save twelve PNGs in user://.

In free flight, hold right mouse to look, use WASD to move and Q/E for altitude. Shift increases speed. Keys 1–4 jump to the street, entry, rear scaffold and lobby. Keys 5–8 show the district, roof terrace, avenue and sports grounds.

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
