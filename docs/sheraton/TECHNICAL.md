# How the Sheraton is made

For whoever wants to change the hotel, use it elsewhere, or build the next real building the same way. What it is and
how to see it: [README.md](README.md). Every file: [FILES.md](FILES.md).

1. [The way from the photographs to the game](#1-the-way-from-the-photographs-to-the-game)
2. [Places and measures](#2-places-and-measures)
3. [The generators](#3-the-generators)
4. [Changing something](#4-changing-something)
5. [How the game stands it up](#5-how-the-game-stands-it-up)
6. [Its room in the town](#6-its-room-in-the-town)
7. [The file formats `.ruin` and `.lod`](#7-the-file-formats-ruin-and-lod)
8. [Surfaces, and what the shaders are told](#8-surfaces-and-what-the-shaders-are-told)
9. [The lamps at night](#9-the-lamps-at-night)
10. [The standalone file](#10-the-standalone-file)
11. [Checks](#11-checks)
12. [Building another landmark](#12-building-another-landmark)
13. [Traps](#13-traps)

## 1. The way from the photographs to the game

Nothing is modelled by hand. Python scripts hold the measures and draw the building from them; the game reads the files
they write.

| Step | Made by | Result |
|---|---|---|
| Measures of the house and its land | `sheraton_plan.py`, `sheraton_site.py`, `sheraton_hall.py` | numbers in the scripts |
| Building, land and lamps | `python3 tools/town/sheraton.py` (50 s, 42 of them for the lamps' light) | 13 `.ruin` files, `hides.bin` and `night.bin` in `game/shooter/town/landmarks/sheraton/` |
| Plants and garden furniture | `python3 tools/town/garden.py` | `game/art/third_party/polyhaven/garden.glb` and three pictures |
| Room for it in the town | `tools/ruins/plots.py`, called at the end of `tools/ruins/city.py` | the town's blocks, heights and masks |
| The one file for everybody | `python3 tools/town/standalone.py` (15 s) | `standalone/sheraton/Sheraton_Nouakchott.glb` |
| Pictures, drawings, list of files | `standalone_pictures.py`, `standalone_drawings.py`, `landmark_files.py` | `docs/sheraton/` |

What they need:

- Python 3.13 with `numpy`, `shapely` (2.1 or newer), `scipy`, `opencv-python-headless`, `pillow`, `zstandard`;
  `embreex` for the lamps, the standalone file and the shell check, `meshoptimizer` for `lods.py`, `bpy` 5.3 for the pictures.
- The fonts FreeSerif Bold and Inter for the letters (Debian and Ubuntu: `fonts-freefont-ttf`, `fonts-inter`).
- Godot 4.7.2.

The same input gives the same files, byte for byte.

## 2. Places and measures

All of it is told in **the hotel's own plan**, metres:

- `U` runs along the main front from west to east, `V` from the front into the house, `h` up from the ground floor.
- `U = V = h = 0` is the west end of wing A's front at the ground floor's level.

`SITE` in `sheraton_plan.py` takes the plan into the game's world: turned by 7.9°, moved to (−456.4, 3.0, −199.4).

```python
from sheraton_plan import SITE
SITE.at((28.3, 0), 0)       # the main door in the world: (-428.37, 3.0, -203.29)
SITE.back(points)           # world -> (U, V)
SITE.way((1, 0))            # a direction
SITE.yaw((0, -1))           # how to turn a thing so that its front looks that way
```

In the world 1 unit is 1 metre, +Y is up, the FASQ hotel stands at 0, 0, +X runs east-north-east and −Z
north-north-west. `tools/town/cut.py` changes between the world and real coordinates: `place(lon, lat)`, `back(X, Z)`.
North lies 19.2° to the right of the plan's `V`; the main front looks south-south-east.

| Constant (`sheraton_plan.py`) | Metres | What it is |
|---|---|---|
| `L` | 0, 8.76, 12.76, 16.76, 20.76, 24.75, 28.75 | the floors, ground floor to sixth |
| `ROOF`, `BAND` | 33.40, 34.75 | the main roof, the foot of the white crest round it |
| `LOW`, `BACK`, `TOP` | 30.05, 35.10, 41.75 | foot of the crest on the low ends, over the west end, on the great tower |
| `APEX` | (32.30, 22.35) | where the two garden fronts would meet |
| `DEEP` | 22.35 | how deep both wings are |
| `HIGH`, `END` | 36.85, 46.20 | from `APEX` along a wing: its high part, all of it |
| `OUT` | 5.90 | how deep the arcades and the terraces on them are |
| `EAST` | 54.65 | wing B's street front |

Three helpers give places by wing: `G(w, d, t)` is `d` metres from `APEX` along wing `'a'` or `'b'` and `t` metres out of
its garden front, `B(d, n)` the same on wing B's street side, `K(v, d)` a place on the slanting bay in the inner corner.
The land's heights stand in a table in `sheraton_site.py`; `H(points)` gives them smoothed.

## 3. The generators

| File in `tools/town/` | What it holds |
|---|---|
| `sheraton.py` | class `House`: the two wings, towers, inner corner, portico, café, arcades, terraces; writes the files |
| `sheraton_plan.py` | the measures and paints; class `Base` with the pieces that come again and again |
| `sheraton_hall.py` | class `Centre`: passage, five arched windows, porch, dome, great hall |
| `sheraton_site.py` | outlines and heights of the land: drives, lawns, beds, pool, palms, lamps |
| `sheraton_grounds.py` | class `Grounds`: land, kerbs, stairs, ramps, pool, walls, the wall towards the street, drifts, plants, furniture |
| `sheraton_night.py` | which of the lamps burn, and where their light is kept |
| `night.py` | the light of a landmark's lamps, worked out beforehand ([9](#9-the-lamps-at-night)); for any building |
| `parts.py` | a kit for any large building: walls, windows, arches, balconies, crests, letters, lamps |
| `garden.py` | plants and garden furniture as models |

`House` takes over from `Centre`, that from `Grounds`, that from `Base`. `House.build()` calls the parts one after the
other. Each part has a near and a far drawing; `self.use('a')` chooses which part the next walls belong to.

**A wall** is a `Side`: two points of the plan, a lower and an upper end. Its outside is on the right hand when one goes
from the first point to the second. Openings are shapely outlines in metres along and up the wall:

```python
f = self.side((0, 0), (43.0, 0), 0, ROOF)      # a wall from U 0 to 43, looking to the front
self.window(f, o, 7.72, 2)                     # the hotel's window, 7.72 m along, second floor
f.cut.append(rect(20, 23, 0, 3))               # a plain opening
f.draw(o, self.far)                            # draws it with everything cut out of it
```

| From `parts.py` | |
|---|---|
| Walls | `Side`: `.cut` openings, `.through` openings one sees through, `.inner` where its other side shows, `.over(decks)` its back above a roof |
| Openings | `window`, `joined` (two storeys in one frame), `door`, `pane`, `arch`, `horseshoe`, `reveal` (the inside of an opening) |
| On the wall | `hood`, `boxbay`, `balcony`, `rail`, `bracket`, `pergola`, `tiles`, `cornice`, `crest`, `dome` |
| Letters | `word`, `lettered` (each letter where the photograph has it), `shiratun` (Arabic), `emblem`, `sign` |
| Lamps | `led` (a strip along a wall), `lamp` (a single one), `burn` (what was drawn last is lit from within), `lamps` (rooms with the light on) |
| Plain shapes | `quad`, `plate`, `slab`, `prism` |

| From `Base` | |
|---|---|
| Rooms seen from outside | `nook` (a small room behind an opening), `loggia` |
| Flat things | `floor`, `ceiling`, `yard` (a plain wall), `crest` |
| Openings | `low_window`, `arched`, `strip` (corridor glass over all storeys), `leaf` (a door leaf) |
| Rails | `glassrail` |

`self.sides` and `self.decks` remember every wall and every roof. At the end of `build()` each wall that rises over a
roof or terrace behind it gets its other side there by itself.

## 4. Changing something

1. Change the number or the drawing in the script, for instance the paint `OCHRE` in `sheraton_plan.py`.
2. `python3 tools/town/sheraton.py` writes the hotel again.
3. `python3 tools/town/shell_check.py` tells whether one can now look into a wall somewhere.
4. Look at it. All of it alone:

   ```
   mkdir -p /tmp/out
   python3 tools/town/compare.py /tmp/views.json
   godot --path . --rendering-method mobile -s tools/town/look_landmark.gd -- \
       /tmp/out game/shooter/town/landmarks/sheraton /tmp/views.json E,P near
   ```

   `compare.py` holds the cameras of the four photographs (`E` entrance, `C` compound, `P` pool, `G` garden); others are
   one line each. `far` in place of `near` shows the light drawing, `night` after it the lamps. In the town:

   ```
   godot --path . res://tools/zeina/look.tscn -- survey map=zeina all out=/tmp/z "cam=x,y,z,tx,ty,tz,fov"
   ```

5. `python3 tools/town/standalone.py` writes the single file again.
6. If the land's outline or heights changed, the town has to make room anew ([6](#6-its-room-in-the-town)).
7. Run the [checks](#11-checks), then `python3 tools/town/landmark_files.py`.

Common wishes:

| | |
|---|---|
| Another name on the tower | `sign(...)` with `lettered` or `word` in `sheraton.py` (`tower`, `portico`), `sheraton_hall.py` (`porch`) |
| No emblem | let `House.wreath` in `sheraton.py` return at once |
| A clean, inhabited hotel | sand: the last number of each layer in `Grounds.surface`, the drifts in `blown_in` and `dunes`; broken panes: `Base.broken`; dry plants: the kinds in `plants` |
| Other colours | the constants at the top of `parts.py` and `sheraton_plan.py` |
| Letters on the great tower lit at night | `NAME_LIT` in `sheraton_plan.py`: 0 dark (as on the owner's photograph), 1 bright |
| Lamps brighter, warmer, fewer | the tables `LINES` and `SPOTS` at the top of `night.py`; which plants and posts have one: `sources` in `sheraton_night.py` |
| No wall towards the street | take `self.street()` out of `Grounds.ground` |

## 5. How the game stands it up

`LastCity` (the town) finds the hotel's name and outline in `city.json` under `plots` and opens a `Landmark`:

```gdscript
var m := Landmark.open("sheraton", ring)      # the folder in game/shooter/town/landmarks/, the outline [[x, z], ...]
add_child(m)                                  # far_*.ruin stands at once
while not m.up():
	m.raise(seed)                             # one more file: first the land, then part after part
```

**In another Godot project** the hotel stands as well, with nothing but its own 162 files (tried in an empty one, by day and
by night):

```
python3 tools/town/landmark_files.py --copy <folder of the project>
godot --headless --path <folder of the project> --import
```

Then use the lines above, with an outline round the hotel, for instance
`[[-560, -330], [-300, -330], [-300, -90], [-560, -90]]`; sun and sky are the project's own. `--copy` also writes what its
shaders ask of the whole project into that project's `project.godot`, under `[shader_globals]`: `eye_open` (how far an eye
has got used to a dark room, 0 outdoors), `night` (1: rooms behind the panes get no daylight) and the three numbers of the
lamps' light in the open air, which `Lamps` fills. For the night set `Lamps.lit = true` before `Landmark.open` (or start
with `-- night`), `night` to 1, and give the project a dark sky.

- `far_*.ruin`: five light drawings, always there, seen over the roofs.
- `near_*.ruin`: seven parts. A part is shown in full when the camera is within 62 m of it and simply again from 70 m
  on, and its far drawing goes meanwhile.
- `both_ground.ruin`: the land and everything that stands on it, always there.
- **What stops people** is there as soon as a part is up, whichever drawing shows: all of `Wall`, `Floor` and `Rubble`, the
  extra triangles in the file (`solid`: stairs, furniture, rails), and `sand`, which sounds and shows prints like sand.
- **The dead** find their way over the same triangles (`CityPaths`, `WalkMap` ask `Landmark.reaching`).
- While the game runs, the town's blocks rise one per picture, then the hotel's files one per picture; close to the start
  they are there at once.
- **On a phone** (`Phone.on`) its files come and go like the town's blocks (`CityStream`): one is put together on a second
  thread when the player is within 138 m of it, what one walks on is laid down square by square, and from 162 m on it goes
  again (85 and 105 m on a weak phone, `-- phone lite`). The light drawings stay all the time, and doors stay as they were
  left. The steps are `Landmark.next`, `arrive` and `let_go`; `raise` does them in one go.
- **What hides what:** `hides.bin` holds the walls' own large faces (3,980 triangles, `tools/ruins/hides.py`). The game draws
  their depth small, on the processor, and leaves out everything that lies wholly behind them (occlusion culling, switched on
  in the project's settings; without that nothing is missing, it only costs more). `sheraton.py` writes it with the rest.
- **Small shadows:** where the town looks after them (`SmallShade`) what is small throws a shadow only within 26 m.
- Plants and furniture of one kind are drawn together in squares of 32 m and vanish at a distance that fits their size
  (`RuinBlock.REACH`); palms change their model with the distance.

## 6. Its room in the town

The old town was baked without the hotel. `plots.py` clears the plot: heights go to 30 cm under the hotel's land and meet
it at the edge, the marsh and the dunes stay outside, houses, cars, poles, trees and places for the dead on it are taken
away. Only the blocks it touches change. What it has to know comes from `room()` in `sheraton_grounds.py`.

`tools/ruins/city.py` does this at its end. It cannot be done twice on the same files: for another outline take the town
as it was before and make room again.

```
git worktree add /tmp/before d264ece
python3 tools/ruins/plots.py /tmp/before/game/shooter/ruins/city game/shooter/ruins/city
python3 tools/ruins/lods.py game/shooter/ruins/city
```

## 7. The file formats `.ruin` and `.lod`

Written by `tools/ruins/blocks.py`, read by `RuinBlock.read` (Godot) and `lods.read` (Python). Little-endian.

| Bytes | |
|---|---|
| 0–3 | `RUIN` |
| 4–7 | length of the header |
| 8–11 | length of the data, unpacked |
| 12–15 | length of the data as it lies in the file |
| then | the header: JSON in UTF-8, filled up with spaces to a multiple of 4 |
| then | the data, packed with zstd |

Every `[offset, bytes]` in the header points into the unpacked data.

| Header | |
|---|---|
| `surfaces` | a list: `name`, `nv` corners, `nt` triangles, and the arrays below |
| `solid`, `sand` | triangles that only stop people, nine 32-bit floats each |
| `light` | optional: `[width, height, [offset, bytes]]`, baked light, RGBA with 8 bits |
| `props` | `[name, [x, y, z], yaw, size or [sx, sy, sz], [r, g, b, a], pitch, roll]`; the name is a mesh in `garden.glb`, `inside.glb` or `props.glb` |
| `doors`, `loot`, `rooms`, `flights` | used by the houses, empty for the hotel so far |

| Array | Kind | |
|---|---|---|
| `P` | 3 × float | place in the world |
| `N` | 3 × float | normal |
| `G` | 4 × float | tangent, and which hand |
| `UV` | 2 × float | metres on the surface |
| `U2` | 2 × float | place in the baked light, 0 to 1, −1: none. For the hotel: its place on the lamps' sheet ([9](#9-the-lamps-at-night)) |
| `C` | 4 × float | paint, linear, and one number more |
| `M` | 4 × byte | marks for the shader |
| `T` | 3 × int32 | triangles, the front is where they run **clockwise** |

A `.lod` beside a `.ruin` holds coarser triangles for the same surfaces: `{"Wall": {"at": [[error in metres, offset,
bytes], ...], "P": ..., ...}}`; its corners are added to those of the `.ruin`. Godot takes the coarsest drawing whose
error is smaller than a pixel or two. The town's blocks have them. The hotel has none: its far drawing is made for it.

A landmark's lamps lie in `night.bin` beside its `.ruin` files (written by `night.py`, read by `Lamps`): `NITE`, then the
three lengths (header, data unpacked, data as it lies there), the header, the data, packed with zstd.

| Header of `night.bin` | |
|---|---|
| `sheet`, `sheet_size` | the lamps' light on all surfaces, RGBA with 8 bits, 1024 wide. Colour: √(light / `most`). Alpha: how open the place is to the light from all around (up to `open`); of a pane: how bright the room behind it is |
| `air`, `air_size`, `air_box` | the same in the open air: a box of cells; `air_box` is its corner and a cell's side in metres |
| `glow_at`, `glow_way`, `glow_uv`, `glow_long`, `glow_col`, `glow_tri` | the lamps as one sees them: four corners each |
| `light` | the lamps that shine on people: place, how far, colour, strength, eight 32-bit floats each |

In Python:

```python
import sys; sys.path.insert(0, 'tools/ruins')
from lods import read
head, data = read('game/shooter/town/landmarks/sheraton/near_a.ruin')
print([(s['name'], s['nt']) for s in head['surfaces']])
```

## 8. Surfaces, and what the shaders are told

| Surface | Shader (`game/shooter/`) | `UV` | `C` | `M` |
|---|---|---|---|---|
| `Wall` | `ruins/ruin_wall` | along and up from the wall's foot | paint; a = the wall's top / 40 m | 24 = large, looked-after building; number; 40 or 80 covered place; damp |
| `Floor` | `ruins/ruin_floor` | plan | a = sand | 0 beige tiles, 200 roof; number |
| `Trim` | `town/trim` | – | paint; a = how rough, over 0.985: cloth | – |
| `Lattice` | `town/lattice` | metres | paint | – |
| `Tile` | `town/tiles` | along the eave, up the slope | clay | – |
| `Vitre` | `town/vitre` | from the pane's lower left | curtain; a = how much is broken | panes across × 16 + up; number; width / 16 m; height / 16 m |
| `Facade` | `town/facade` | from the lower left | lattice paint | what it is + 8 × how many across; number; width; height |
| `Pane` | clear glass | – | – | – |
| `Grounds` | `town/grounds` | plan | tint; a = sand | kind × 20 (below) |
| `Basin` | `town/basin` | plan | a = how deep the water | – |

- **`Vitre`** draws a room that is not there: from the glass the shader follows the look to walls, floor, bed and curtain.
- **`Facade`** paints windows, lattices and wooden bays of the far drawing on flat pieces.
- **`Lattice`** closes when its bars get thinner than a pixel, so it does not glitter from afar.
- **`Grounds`** kinds: 0 stamped stone, 1 large slabs, 2 asphalt, 3 dry lawn, 4 earth, 5 pale stone, 6 pool mosaic, 7 road
  paint, 8 cement, 9 sand, 10 terrace tiles.
- Colours are ordinary (sRGB) in the scripts and linear in the files.

## 9. The lamps at night

`-- night` after the start command plays at night. The hotel has 176 lamps and 1,479 m of light strips there; the game draws
their light on the walls from a picture that has been worked out beforehand, so they cost one look into that picture and
no lights at all.

**Which lamps burn** was read off a photograph the game's owner took from the street, and off the hotel's own two pictures
taken at night: thin white strips at the foot of the crests, along the balconies and under the sills, warm lamps under the
towers' wide eaves, narrow beams up the towers, porches and arcades lit from within, bollards along the drives. The great
tower's letters are dark on the lit wall there, the portico's are lit.

**How the light is worked out** (`night.py`, 42 s on four processor cores):

1. The scripts say where the lamps are while they draw: `led(out, 'crest', frame, s0, s1, y, d, way)` for a strip,
   `lamp(out, 'porch', place, way)` for one lamp, `burn` for letters lit from within. The lamps of plants and posts follow
   from their places (`sheraton_night.sources`).
2. Every wall, moulding, floor and piece of land gets its own small rectangle on one sheet, 1024 × 1280 places for the whole
   hotel: a place every 32 to 60 cm.
3. For each place every lamp near by is looked for, with what stands in between (Embree). Then 40 looks from each place
   gather what the lit walls throw on.
4. The far drawings take their light from the near walls behind them.
5. The same is done for a box of cells in the open air, 1.5 m each: plants, furniture and people's surroundings are lit from
   that.

**What the game does with it** (`lamps.gd`, `lamps.gdshaderinc`, `lamp_air.gdshaderinc`, `glow.gdshader`):

- The hotel's materials get the sheet and add its light to what the moon gives.
- The lamps themselves are 736 triangles in one piece: ribbons and round spots that turn to the eye and never get thinner
  than the picture's points, so they do not flicker from afar.
- Behind some panes the light is on. The far drawing has the same ones lit.
- People and the dead are lit by 108 small real lamps on a layer of their own, near by only. Nothing else sees them.
- `Look.night` makes the sky brown with the town's haze, the moon weak and the exposure longer. In rooms 3 % of the daylight
  is left.
- By day none of it is loaded.

By day the pictures are the same as before the lamps were there (measured on nine views).

## 10. The standalone file

`tools/town/standalone.py` reads the same `.ruin` files as the game and writes one glTF 2.0 file (`.glb`) with ordinary
materials. How to open it: [standalone/sheraton/README.md](../../standalone/sheraton/README.md).

- What the game's shaders work out while it runs is painted into pictures that repeat without a seam
  (`standalone_textures.py`): weathered plaster, streaks, paving, water, sand.
- The windows share one picture with 324 different panes, each as seen from straight before it, with curtain, room and
  broken glass.
- Blown sand is a sheet of its own one centimetre over the land (`Drifted sand`): hide it and the hotel is swept clean.
- Trees, plants and furniture share 38 meshes, each thing is a node with its place, turn and size.
- Leaves have two faces a millimetre apart, each with its own normal: many viewers light the back of a two-sided face
  wrongly.

It holds no lamps' light: that is a matter of the game's own shaders.

Compared with the game without any light, from the same four places, the colours differ by 0.010 to 0.019 on a scale from
0 to 1. The Khronos glTF validator finds no error and no warning.

## 11. Checks

| Command | What it tells | Last result |
|---|---|---|
| `python3 tools/town/shell_check.py` | wrong-way-round faces, holes in roofs, places where one looks into a wall (12 s) | none, none, 65 of a million looks |
| `godot --headless --fixed-fps 60 --path . res://tests/ruins_test.tscn` | the town with the hotel: all parts stand, its land meets the town's (nine of ten places within 34 cm), ten places can be reached on foot from the road. At night: no lamp burns by day, every corner of every surface has its place on the lamps' sheet, one sees the lamps and they shine on people | 48 passed, 0 failed |
| `godot --headless --fixed-fps 60 --path . res://tests/phone_test.tscn -- phone` | the phone's game: the hotel's parts come near by, one stands on its ground, they go again, and nothing comes and goes without end (also with `-- phone lite`) | 27 passed, 0 failed |
| `python3 tools/town/landmark_files.py --check origin/<branch>` | is every file in the repository, byte for byte | see [FILES.md](FILES.md) |
| drop the file on <https://github.khronos.org/glTF-Validator/> | is the single file sound | 0 errors, 0 warnings |

The other suites that load the town (`shooter`, `zombie`, `town`, `tevragh`) pass with it as well. Not measured: pictures
a second on a real phone or graphics card.

## 12. Building another landmark

1. **Pictures.** At least three that overlap and show whole edges. Find out where each camera stood from corners seen in
   several of them, then measure on them. Take the turn and the size from the map.
2. **Plan.** A `<name>_plan.py` with its own `Site(turn, x, z, floor)` and its measures. `cut.place(lon, lat)` gives
   the place.
3. **Drawing.** A class that uses `Side` and the pieces from `parts.py`, a near and a far drawing for each part, no part
   much larger than 60 m, so that near and far change one by one.
4. **Files.** `blocks.write(path, out, {...})` into `game/shooter/town/landmarks/<name>/`: `near_<k>.ruin`,
   `far_<k>.ruin`, `both_ground.ruin`.
5. **Room.** A `room(Room)` like the one in `sheraton_grounds.py`, added to `rooms()` in `plots.py`; then make room.
6. **Lamps**, if it is to be lit at night: `led`, `lamp`, `burn` while drawing, then a `bake` like the one in
   `sheraton_night.py` before the files are written. Without a `night.bin` a landmark simply stays dark.
7. **Checks.** Give `shell_check.py` its places to stand, add a test like `_sheraton()` in `tests/ruins_test.gd`.

`Landmark` needs no change: it takes whatever files lie in the folder.

## 13. Traps

- **The game does not draw backs of faces; Blender does.** A missing inner side looks fine in Blender and is a hole in the
  game. Use `shell_check.py`.
- `rim` draws the edges of an outline looking **out** of it. For the inside of an opening use `reveal`.
- `prism` wants its profile walked with the outside on the left.
- A name like `walls` can be both a list and a method of the grounds: the list of walls is called `sides`.
- A place on the lamps' sheet that lies in the plane of a wall meets that wall itself: places are lifted 3 cm off it. Cloth is lit
  from both sides, or a shade sail is black from below.
- Whoever draws at night in a tool must set `Lamps.lit` (or give `night` after `--`) before the hotel is opened: its materials
  are chosen then.
- The export to Android leaves `.ruin` and `.lod` out unless `export_presets.cfg` names them; it does.
- After new pictures: `python3 tools/zeina/imports.py ship`, then `godot --headless --path . --import`.
- In the standalone file every surface with a picture needs corner colours (`EVEN` in `standalone.py`), even if they say
  nothing: without them Godot's Mobile renderer draws it as if no sun fell on it.
- Godot 4.7's Mobile renderer can stand still for ever when it loads many new materials at once with four worker threads or
  fewer (all of them wait for one lock). It happened with the standalone file, never with the game. The cure is in the
  [file's own page](../../standalone/sheraton/README.md#opening-it).
