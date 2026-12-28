# The bigger town: Tevragh Zeina and Le Ksar on real map data

The aim: the FASQ kilometre (`docs/TEVRAGH_ZEINA.md`) grows into the real quarters, piece by piece, on OpenStreetMap's
footprints and streets, with the real buildings recognisable and most houses open. What stands so far:

| What | Where | How it is made |
|---|---|---|
| The old town round FASQ (1 km), baked | `game/shooter/ruins/city/` | `tools/ruins/city.py` |
| The Sheraton, on its real place in it ([its documentation](sheraton/README.md)) | `game/shooter/town/landmarks/sheraton/` | `tools/town/sheraton.py` |
| Pieces of the bigger town, 256 m each (one is done: `2_0`) | `game/shooter/town/pieces/` (not in git) | `tools/town/piece.py 2 0` |
| What its houses wear: colours, doors, windows from photographs ([the study](HOUSES.md)) | `game/shooter/town/fronts/` | `tools/town/study.py`, `fronts.py`, `facade.py` |

World: FASQ (18.1083432, -15.983465) is 0,0; +X runs to the east-north-east, -Z to the north-north-west, 1 unit = 1 m.
`tools/town/cut.py` has `place(lon, lat)` and `back(X, Z)`. Map data © OpenStreetMap contributors (ODbL).

## Landmarks: real buildings with land of their own

- **In the game:** `Landmark` (`game/shooter/town/landmark.gd`), made by `LastCity` from `city.json`'s `plots`. `far_*.ruin` stands
  there all the time (14 k triangles for the Sheraton, seen over the roofs), `near_*.ruin` takes its place part by part within
  62 m, `both_ground.ruin` is the land, `night.bin` its lamps (loaded with `-- night` only). Collision, ways of the dead, room light and loot go through the same `RuinBlock` as the houses.
- **On a phone** its parts and its land come and go with the player, as the town's blocks do (`CityStream`).
- **Room for it:** `tools/ruins/plots.py` takes the plot out of the baked town: relief under the building's land, marsh and dunes kept
  outside, old houses, cars, poles and trees on it gone. Only the blocks it touches change. It needs the town as it was *before*.
- **How things look from afar:** `tools/ruins/lods.py` writes a `.lod` beside each block; Godot picks by pixel error. A view over the
  whole town went from 3.4 to 1.5 million triangles with the same picture. Run it after every bake (city.py does).
- **After a change to the town or a landmark:** `python3 tools/ruins/hides.py` (what the walls hide) and
  `godot --headless --path . res://tools/ruins/far.tscn` (the far shapes on the phone; else houses that are gone still show there).

- **At night** (`-- night`): `Look.night`, and `tools/town/night.py` for the lamps' light. Only landmarks have lamps so far; the
  town's houses are dark, and there is no torch.

## The Sheraton

The first of them: ground floor and six storeys, conference centre, forecourt, pool garden, at its true size on its real
place, 470 m west of FASQ, by day and at night. The inside is still to come.

- What it is, plan, heights, pictures: [sheraton/README.md](sheraton/README.md)
- How it is made and how to build the next one: [sheraton/TECHNICAL.md](sheraton/TECHNICAL.md)
- Every file: [sheraton/FILES.md](sheraton/FILES.md)
- The whole hotel as one `.glb` for Blender, browsers and other engines:
  [standalone/sheraton/](../standalone/sheraton/README.md)
