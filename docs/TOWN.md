# The bigger town: Tevragh Zeina and Le Ksar on real map data

The aim: the FASQ kilometre (`docs/TEVRAGH_ZEINA.md`) grows into the real quarters, piece by piece, on OpenStreetMap's
footprints and streets, with the real buildings recognisable and most houses open. What stands so far:

| What | Where | How it is made |
|---|---|---|
| The old town round FASQ (1 km), baked | `game/shooter/ruins/city/` | `tools/ruins/city.py` |
| The Sheraton, on its real place in it | `game/shooter/town/landmarks/sheraton/` | `tools/town/sheraton.py` |
| Pieces of the bigger town, 256 m each (one is done: `2_0`) | `game/shooter/town/pieces/` (not in git) | `tools/town/piece.py 2 0` |

World: FASQ (18.1083432, -15.983465) is 0,0; +X runs to the east-north-east, -Z to the north-north-west, 1 unit = 1 m.
`tools/town/cut.py` has `place(lon, lat)` and `back(X, Z)`. Map data © OpenStreetMap contributors (ODbL).

## Landmarks: real buildings with land of their own

- **In the game:** `Landmark` (`game/shooter/town/landmark.gd`), made by `LastCity` from `city.json`'s `plots`. `far_*.ruin` stands
  there all the time (14 k triangles for the Sheraton, seen over the roofs), `near_*.ruin` takes its place part by part within
  62 m, `both_ground.ruin` is the land. Collision, ways of the dead, room light and loot go through the same `RuinBlock` as the houses.
- **Room for it:** `tools/ruins/plots.py` takes the plot out of the baked town: relief under the building's land, marsh and dunes kept
  outside, old houses, cars, poles and trees on it gone. Only the blocks it touches change. It needs the town as it was *before*.
- **How things look from afar:** `tools/ruins/lods.py` writes a `.lod` beside each block; Godot picks by pixel error. A view over the
  whole town went from 3.4 to 1.5 million triangles with the same picture. Run it after every bake (city.py does).

## The Sheraton

Built after the hotel's own photographs, the designer's and the owner's pages and the satellite picture; opened in November 2025,
ground floor and six storeys, 200 rooms, two pools, a conference centre.

- `sheraton_plan.py` the two wings' measures and the helpers, `sheraton.py` the building, `sheraton_site.py` outlines of the land read
  off the pictures, `sheraton_grounds.py` the land, `garden.py` its plants and furniture (`game/art/zeina/garden.glb`),
  `parts.py` windows, doors, arches, balconies for any large building.
- Plan metres: U along the front from west to east, V into the house; `SITE.at((u, v), h)` gives the world.
- Build: `python3 tools/town/sheraton.py` (8 s). Look at it alone: `tools/town/look_landmark.gd`; in the town:
  `res://tools/zeina/look.tscn -- survey map=zeina all out=/tmp/z "cam=x,y,z,tx,ty,tz,fov"`.
- Test: `tests/ruins_test.tscn` (its land meets the town's, one can walk from the road to all of it).

Sources studied (pictures are for study only and are not in this repository):
<https://www.marriott.com/en-us/hotels/nkcsi-sheraton-nouakchott-hotel/photos/>, <https://snim.com/en/node/430>,
<https://www.dar.com/work/project/designing-sheraton-nouakchott>,
<https://worldarchitecture.org/architecture-projects/nccz/snim-hotel-project-pages.html>.

The name and the emblem are the hotel's trade marks: for a game that is sold or widely published, ask for leave or change them.
