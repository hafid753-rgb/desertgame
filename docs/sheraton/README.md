# The Sheraton of Nouakchott

![The hotel from its car park](front.jpg)

The real hotel, built at its true size from photographs and put on its real place in the game's town: the main
building with two wings and four towers, the conference centre, the forecourt with its car parks, the garden with the
pool. The whole outside is there, by day and at night. The rooms are not built yet ([what is missing](#not-built-yet)).

| You want to | Go to |
|---|---|
| see it in the game | [In the game](#in-the-game) |
| open it in Blender, a browser or another engine | [`standalone/sheraton/`](../../standalone/sheraton/README.md): the whole hotel in one file, 23.8 MB |
| change it, or build another real building the same way | [TECHNICAL.md](TECHNICAL.md) |
| see every file it is made of, and check that none is missing | [FILES.md](FILES.md) |

## The real hotel

- It opened in November 2025: ground floor and six storeys, 164 rooms, 34 suites and 2 presidential suites, two outdoor
  pools, two tennis courts, a hall for about 900 people with four meeting rooms, 200 parking places.
- It belongs to the Grands Hôtels de Mauritanie, a company of the mining group SNIM, and was designed by Dar.
- Its main door is at 18.10944 N, 15.98782 W, in Tevragh Zeina, 470 m west of the FASQ hotel where the game begins.

## What is built

![Plan with numbers](plan.jpg)

| No. | What | File in the game |
|---:|---|---|
| 1 | Main entrance under the portico, with the great keyhole arch | `near_f` |
| 2 | Wing A, the main front: windows behind lattice, balconies, box bays with clay roofs | `near_a` |
| 3 | Great tower with the emblem, the name in Latin and Arabic letters and the three white arches | `near_a` |
| 4 | West stair tower | `near_a` |
| 5 | Slim tower with the emblem, corridor windows beside it | `near_a` |
| 6 | Café entrance: a flight of steps up to a wide arch | `near_f` |
| 7 | Wing B along the street | `near_b` |
| 8 | Wing B's stair tower | `near_b` |
| 9 | The inner corner of the garden: keyhole portal, wide stair, niche under the roof | `near_b`, `near_g` |
| 10 | Arcades before the restaurants, first-floor terraces with pergolas on top | `near_g` |
| 11 | Garden bar: raised terrace, white pergola, ramp | `both_ground`, `near_e` |
| 12 | Pool with its round basin, loungers and parasols | `both_ground` |
| 13 | Garden: beds, palms, paths, lamps, benches | `both_ground` |
| 14 | Porch of the conference centre, three pointed arches | `near_c` |
| 15 | Lobby of the conference centre under a white dome | `near_c` |
| 16 | Great hall | `near_c` |
| 17 | Service yard | `both_ground` |
| 18, 19 | The two oval lawns with the drives round them | `both_ground` |
| 20 | Square between hotel and conference centre | `both_ground` |
| 21 | Car parks | `both_ground` |
| 22 | Blue shade sails, half of them torn | `near_d` |
| 23 | The way in from the ring road, palms on the middle strip | `both_ground` |
| 24 | Palm square before the café | `both_ground` |
| 25 | Wall towards the street in the west, with its fence, kerb and street lamps | `both_ground` |

![Heights of the front](front_heights.jpg)

![Heights of the street side](street_heights.jpg)

| In numbers | |
|---|---|
| Main building | 75.1 m along the front, 70.3 m along the street, 42.97 m from the ground floor to the highest point |
| Land | 235 × 144 m walled ground and forecourt, 256 × 232 m with the car parks |
| Drawn near by | 91,635 triangles for the buildings, 40,030 for the land |
| Drawn from afar | 13,931 triangles for all buildings |
| Garden | 1,785 plants, pieces of furniture, lamps and heaps, of 38 kinds |
| Lamps at night | 176, and 1,479 m of light strips |
| On disk | 4.2 MB for the hotel's own fifteen files, 2.0 of them its light at night |

## How close it is to the real one

No plan of the hotel is published. It was measured instead:

1. **Four of the hotel's own pictures** (the entrance, the whole compound, the pool, the garden) were used as measuring
   pictures. Where each camera had stood and what it had seen was worked out for all four together, on 400 corners and
   60 long edges of the building. The finished measures miss those points by a third of a pixel on average.
2. **The turn of the house and its size** come from the driveways on OpenStreetMap and from the satellite picture.
3. **Storeys, windows, arches, balconies, crests and letters** were then placed one by one at their measured spots, and
   colours taken from the parts of the pictures that lie in even light.
4. **A check from outside:** a photograph that had played no part in the measuring, taken at night from 140 m to the
   south-west, was laid over the finished model. The edges of the building lie within one to three pixels of it, on a
   picture 2,000 pixels wide.

Made up, because no picture shows it: the back of the house and the service yard, the far sides of the great hall, the
corridors and stairs behind the windows. The state it is in is the game's, too: the hotel has been left to itself in a
ruined town, so the lawns are dry, sand has blown in, some panes are broken, the pool holds a green rest of its water.

The photographs themselves are not in this repository; they belong to the hotel. They can be seen at the
[sources](#sources).

## At night

![The hotel at night, from the street in the west](night.jpg)

The lamps follow a photograph the game's owner took from the street: strips of light along the crests, the balconies and
the sills, warm lamps under the towers' eaves, beams up the towers, lit porches, bollards along the drives, the town's
brown haze behind. The wall with its white posts, the red-and-white kerb and the double street lamps before the car park
(25 on the plan) were built after the same photograph.

The light on the walls is worked out beforehand and lies in one picture, so all these lamps cost the game next to nothing.
How: [TECHNICAL.md](TECHNICAL.md#9-the-lamps-at-night).

So far the game's normal hour stays the late afternoon. The night is there to look at and to play with one word more on
the start command:

```
godot --path . res://game/shooter/zeina.tscn -- at=-410,-160 night
```

| | |
|---|---|
| ![The front at night](night_front.jpg) | ![The pool garden at night](night_pool.jpg) |

## In the game

It stands on its real place in the playable town. From the FASQ hotel walk about 470 m west; the towers show over the
roofs.

- **Start right there:** `godot --path . res://game/shooter/zeina.tscn -- at=-410,-160`
- **Fly round it** (works without the private character models): `godot --path . res://game/shooter/zeina.tscn -- survey`,
  then key `H`. Right mouse button to look, `W` `A` `S` `D` to fly, `Q` `E` down and up, `Shift` faster, `F` to walk.

What works there:

- One can walk everywhere outside: drives, terraces, stairs and ramps, the arcades, the garden, the empty round basin,
  the bar, the car parks. Walls, stairs, furniture walls and heaps stop people and bullets. The dead find their way
  there as well.
- Within 62 m a part of the building is drawn in full, from farther off by a light version of the same shape.
- The main door, the café, the restaurant and the conference centre stand open, but behind each is only a small lobby
  with shut doors.

Not there yet: things to take, places where the dead wait, parked cars.

## Colours

![The colours](colours.png)

The building's paints as they were read off the photographs; the game's light, dust and rain streaks come on top.

## More pictures

The pictures by day were taken in Blender from the [standalone file](../../standalone/sheraton/README.md) alone, those at
night in Godot with the game's own materials and light.

| | |
|---|---|
| ![From the air](air.jpg) | ![The pool garden from the air](air_garden.jpg) |
| ![Portico and terraces](portico.jpg) | ![The pool](pool.jpg) |
| ![Arcades and the stair to the garden](arcade.jpg) | ![The conference centre](conference.jpg) |
| ![The front from the east](front_east.jpg) | ![Emblem and letters on the great tower](signs.jpg) |

## Not built yet

- The inside: lobby, restaurants, corridors, rooms, conference hall. Behind the windows the game draws rooms that are
  not really there.
- The tennis courts, the children's pool and the playground west of the garden.
- At night: the town's other houses have no lamps yet, the hero has no torch, and the hour cannot be chosen in the game's
  menu.
- How many pictures a second it reaches on a real phone or graphics card has not been measured.

## Rights

- **Model, code, drawings and pictures here:** made for this project.
- **Textures and sky:** Poly Haven and ambientCG, free of rights (CC0), and our own. Every name is in
  [CREDITS.md](../../game/art/third_party/polyhaven/CREDITS.md) and in [LICENSES.md](../../LICENSES.md).
- **Map:** © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, ODbL.
- **Name and emblem:** "Sheraton" and the S in its wreath are trade marks of their owner, and this project has no
  connection to the hotel. Before the game is sold or widely published, ask for permission or change them: the letters
  and emblems are drawn in `tools/town/parts.py` (`word`, `emblem`, `shiratun`) and placed in `tools/town/sheraton.py`.

## Sources

- The hotel's pictures: <https://www.marriott.com/en-us/hotels/nkcsi-sheraton-nouakchott-hotel/photos/>
- The owner: <https://snim.com/en/node/430>
- The designer: <https://www.dar.com/work/project/designing-sheraton-nouakchott> and
  <https://worldarchitecture.org/architecture-projects/nccz/snim-hotel-project-pages.html>
- Its opening: <https://www.afrik.com/sheraton-nouakchott-derriere-la-facade-cinq-etoiles-le-poids-de-la-dette-de-la-snim>
