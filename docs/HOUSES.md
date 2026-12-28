# The town's houses: colours, doors, windows

What the houses of Tevragh Zeina and Le Ksar wear, taken from photographs of Nouakchott and drawn by script. The owner:
"Colors doors, overall study of how things are, it needs to be accurate and esthetically pleasing and lightweight".

![Ten families of houses](houses/families.jpg)

## The study

`tools/town/study.py` holds it as data: ten families of houses, and for each what belongs together: paints, trims, doors,
gates, windows, grilles, shutters, pierced blocks, tops of walls, porches, and how often each comes.

| Family | What it is | Seen on (Wikimedia Commons, looked at for study only, not in the repository) |
|---|---|---|
| ochre | white with ochre pilasters and lintels, arched windows, pale steel gate, checkers at the foot | *Haute Autorité de la presse*, *Nkttparking* |
| lace | long white villa, cream bands of pierced blocks, stepped crest | *Nouakchott,Villas1* |
| yellow | cream-yellow, brown surrounds, tiled gate roofs, stone foot | *Boys playing football in capital*, *Nouakchott olympStadion* |
| sand | sand-coloured, hoods over the windows, balcony | *Nkttparking*, *Boys playing football in capital* |
| terracotta | rough coat, grey and blue louvred shutters, pale green vents, waterspouts, raised corners | *Maison d'inspiration traditionnelle*, *Nouakchott-Chèvres* |
| cement | bare render, sheet-metal door, board shutters | *Nouakchott-Khaïma* |
| blue | white and blue, arcade, star tiles | *Nouakchott-UNICEF* |
| rose | rose-ochre with pale or brown bands, arcade, star gate | *Nkttbuild* |
| lattice | painted lattice on the upper floor, grey hoods | *Nouakchott-Standing* |
| blocks | never plastered, steel rods on the roof | *Nouakchott,SebkhaW* |

- **How often** each family comes is an estimate from the street views among the photographs and the master plan's words on the
  quarters, not a count. Le Ksar has more terracotta and cement, Tevragh Zeina more villas. Of 1,000 houses 866 look different.
- **Colours** are the paint itself: measured on a photograph against the white wall or the sand in the same light.
  `tools/town/tone.py` then finds which paint a wall in the game needs to look the same in the game's evening light (measured on
  125 sample paints, `tone.json`; mean error 9 % of white).

![The paints](houses/paints.png)

## The sheet

Doors, gates, windows, grilles, shutters, vents, tiles, spikes and railings are 40 things on **one** picture that all houses share,
drawn as reliefs and weathered by `tools/town/fronts.py` (nothing on it comes from a photograph). A house only stores which thing
hangs where and its paint, so a grille is two triangles instead of several hundred.

![The sheet](houses/sheet.jpg)

`game/shooter/town/fronts/`: `fronts_col.webp` colour and shape, `fronts_nor.webp` relief, gloss and where the house's paint goes,
`fronts.json` what lies where, `roughcast.webp` the terracotta houses' coat. Materials (`RuinBlock.material`): `Front` for what is
solid, `Grille` for what one looks through (drawn twice near by: once blended, once solid for depth and shadow), `Glass` for a whole
window in one piece with a painted room behind it (houses that stay shut, and everything far off).

## The houses

- `tools/town/facade.py` dresses a house (`class Facade(House)`): arched and paired windows, surrounds, hoods, mouldings, pilasters, porch,
  arcade, balcony, shop fronts with roller shutters and awnings, crest, tiled eaves, yard wall with its gates, hedges, blown sand.
- `tools/town/villa.py` gives it a plan: `Villa` from the plans of `plans.py`, `Fitted` for any outline of the map.
- Every house exists in four states: `open` (furnished, can be entered), `shut`, `ruin` (in ruins from the start) and `far` (its shape for the distance).
- Street doors are leaves off the sheet too (`RuinDoor`, `thing` and `paint` in the block's door list).

![Streets of piece 2_0, on the real footprints](houses/streets.jpg)

**What it costs**, piece `2_0` (256 m square, 113 mapped buildings), before and with the new fronts:

| | before | now |
|---|---:|---:|
| near, all rooms and furniture walls | 850,797 triangles, 12.5 MB | 397,615 triangles, 9.4 MB |
| of it ironwork | 179,364 | 18,392 + 7,662 for all grilles and windows |
| far | 154,321 triangles, 1.6 MB | 78,388 triangles, 0.9 MB |

## Making them

```
python3 tools/town/study.py [paints.png]                      # what a street of 1000 houses gets
python3 tools/town/fronts.py [sheet.png]                      # the sheet (10 s), then godot --headless --path . --import
python3 tools/town/row.py <folder> [open|shut|ruin|far|mix]   # a trial row, one house of each family (10 s)
godot --path . -s tools/town/row.gd -- <pictures> <folder> f0,f4   # its pictures
python3 tools/town/piece.py 2 0 4 48                          # a piece of the map (2 minutes)
godot --path . -s tools/town/look.gd -- <out> 2_0 views.json  # its pictures
```

Needs numpy, shapely, opencv, embreex and zstandard. Real buildings that everybody knows are not made this way: they are
[landmarks](TOWN.md#landmarks-real-buildings-with-land-of-their-own), like [the Sheraton](sheraton/README.md).

Not there yet: house numbers stencilled on the walls, signs in Arabic and French, shops with their own kits (pharmacy, bakery, telecom).
