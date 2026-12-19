# Tevragh Zeina · FASQ

Open game/shooter/tevragh_zeina.tscn with Godot 4.7.2 and press F6. The original ksar scene remains available. With the complete local AGLS export, the map uses the existing hero, camera, ledge queries, raiders and cover system. Without agls_cover.glb the scene opens in free flight. Use -- survey to force free flight. Use -- survey capture to save fifteen PNGs in user://.

In free flight, hold right mouse to look, use WASD to move and Q/E for altitude. Shift increases speed. Keys 1–4 jump to the street, entry, rear galleries and lobby. Keys 5–8 show the district, roof terrace, avenue and sports grounds.

Climb from the valet kiosk to the canopy and terrace. Behind the hotel, start at the service yard and climb the cooling cabinets or awnings to the galleries. Press F in survey mode to walk from outside reception, or F again to return to free flight. Hold the right mouse button to look. Facing reception, turn left to find the stairs. The first flight pair reaches the restaurant and five guest floors follow, with nine open rooms per floor. The last pair leads onto the roof. Keys 9 and 0 jump to the corridor and a bedroom in free flight.

The lobby trim, pendant lighting, circular vanity mirrors and blue bed runners draw on the official gallery. The switchback stair, guest room arrangement, debris, fire damage and roof access are fictional. Smooth collision ramps under the stair treads avoid snagging a capsule. The test checks support and clearance along the staircase, five corridors and 45 doorways.

Run godot --headless tests/tevragh_test.tscn to check 86 grab locations across 30 ledges and standing clearance with the actual AglsLedges solver and check four terrain samples and count street cover points. The test does not play character montages or verify full movement.

## References and scope

The curved frontage, bronze screens, porte cochère and lobby draw on photographs from [FASQ Hotel](https://www.fasqhotel.com/) and its [gallery](https://www.fasqhotel.com/galerie/). No photographs are distributed. The address and [OpenStreetMap](https://www.openstreetmap.org/node/14065985846) place the hotel by Avenue Moktar Ould Daddah. Map reference © OpenStreetMap contributors, ODbL. Their pins differ. The dimensions, rear elevation, surrounding compounds, damage, service balconies and playable layout are artistic estimates. This is a hotel district scene, not a survey of the whole commune. Material credits are in game/art/third_party/pbr/CREDITS.md.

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

## Climb to the roof

Press **G** in survey mode to start on foot by the west cooling cabinet. Walk up to its side with **W**, then press **Space**. Turn left toward the hotel with the right mouse button, walk into the recessed doors and press **Space** again to pull onto the gallery. Follow the gallery to the next projecting service balcony. Approach the low side of the equipment, climb it, turn toward the hotel and repeat. Cross at any level to try the opposite wing. The seven levels lead to the 27.2 m roof. **G** resets you to the yard, **F** returns to flight and **3** shows the rear elevation.

The standalone walkthrough uses a first-person mantle with AGLS ledge queries. It checks the capsule path and landing before moving. In the full shooter, use the normal character climb controls. The architecture supplies physical edges without scripted snap points.

## Poly Haven assets

In survey mode, use **L** for the lounge, **T** for the dining tables and **C** for the checkpoint. The imported furniture, pendants, plants, generator, barrels and rubbish bags use shared glTF scenes. Simple collision shapes keep the traversal geometry independent of visual detail. The district shader uses four additional texture sets for damaged plaster, worn asphalt, marble tiles and oxidized steel.

The nine models and four texture sets are included for offline use under CC0. See [asset links and creators](game/art/third_party/polyhaven/CREDITS.md). The map data retains its own license. Allow Godot to finish its first import before opening the scene.

## Lighting and cameras

F7 switches between late afternoon and dusk. You can also start with `-- dusk` or `-- survey dusk`. The lamps on intact poles and under the canopy come on in the evening. In survey mode the wheel changes the field of view between 32° and 80°. Select a numbered view to reset it. Minus shows the dining floor and equals shows the stairs.

Forward+ enables temporal antialiasing, screen-space reflections, ambient occlusion, indirect lighting and volumetric haze. Reflections can disappear near screen edges. If performance is low, run with `--rendering-method gl_compatibility` before the scene path. That renderer keeps the baked contact shading and material detail but limits dynamic lights per mesh. Lighting differs between renderers.

In the shooter the camera retracts immediately against obstructions and eases back out. Running widens the field of view by up to four degrees. Full aim retains the 44° field of view. These camera changes also affect other scenes using ShooterCamera.

### Rebuilding contact shading

The supplied PNG stores 128 horizontal slices of the static hotel in a 16 × 8 atlas. No external bake is needed to play. After structural edits, import the project, then from the repository root run the following with Python, NumPy, SciPy and Pillow installed.

```
godot --headless -s tools/terrain/fasq_occlusion.gd -- fasq.raw
python tools/terrain/fasq_occlusion.py fasq.raw
```

Remove fasq.raw after baking. Reimport the PNG with mipmaps disabled to avoid blending across slices.
