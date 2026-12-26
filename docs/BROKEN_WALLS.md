# Broken walls: a study (26 December, 09:32)

He: "I want you to do a study i don't like how broken walls look also what should one do, check how battlefield 1 does that look".
Nothing in the game has changed: this is the study, with one sample house ("We're just studying what to do", 09:56).

**Decided (26 December, 10:00): walls only look broken; nothing breaks while one plays.** He: "Realistically destruction is a bad idea for online games".
It fits this game offline too: the light in the rooms (`light.py`), the walls that hide what is behind them (`hides.py`) are made in
advance for walls that stand, and the ways of the dead (`city_paths.gd`) would have to be made again, a second or so for a block. And holes made in advance are the same for everybody, with nothing to send.
(The shooter has no online part today.) Still only a study: he has not asked for the town to be rebuilt.

## What is wrong with ours
1. A break only ever follows whole blocks (`fallen_blocks`): a staircase of perfect blocks, and upright edges like a zip.
2. The blocks are solid and clean. Real ones here are hollow cement blocks.
3. There is no concrete frame: corners vanish and the floors above hang in the air.
4. The plaster stops on the blocks' joints and has no thickness.
5. Bald patches lie evenly over sound walls, brown underneath, while the breaks beside them are grey.
6. The rubble is a smooth mound with a few brown lumps, not the wall that fell.
7. Found on the way: the band at every floor is sand-coloured on two sides of each house. The slab's edge gets its texture place from 0 up,
   so the shader takes it for the foot of the wall.

## How DICE does it
- Three steps: take a piece of the building out; put separate broken pieces round the hole; paint a mask over the wall round it.
  (Robert Kihl, "Destruction Masking in Frostbite 2 using Volume Distance Fields", SIGGRAPH 2010, 
  https://advances.realtimerendering.com/s2010/Kihl-Destruction%20in%20Frostbite(SIGGRAPH%202010%20Advanced%20RealTime%20Rendering%20Course).pdf )
- The mask is the distance to the hole plus a fine pattern, so its edge is ragged. The same talk: https://www.slideshare.net/DICEStudio/siggraph10-arrdestruction-maskinginfrostbite2
- A DICE artist on later games: sculpted bricks used again as separate pieces and placed by hand; a wall material that mixes damage, dirt, plaster and
  moss by masks. https://80.lv/articles/001agt-dice-behind-the-art-of-battlefield-and-battlefront
- Battlefield 1's houses were sets of parts with their damage made by artists: https://www.artstation.com/artwork/a6ywk (its desert towns),
  https://www.artstation.com/artwork/qbDqy (Amiens).
- Not found: an official page on Battlefield 1's own walls. The talk is about Frostbite 2; Battlefield 1 runs on Frostbite 3.

## How such walls break
A concrete frame filled with blocks: the filling slides along a joint, cracks on the diagonal through blocks and mortar, or is crushed at a corner,
as long as the frame is strong enough (https://bulletin.nzsee.org.nz/index.php/bnzsee/article/download/1181/1148). So the frame stays, the filling goes, and blocks break through.

## What to do, in this order
1. **Frame first.** Posts in the corners and where walls meet, a beam at every floor. Only the filling falls out. Where the top is gone, the posts end in bent steel.
2. **Break through the blocks.** Of the blocks on the edge about half are broken, some are missing, the rest are whole. Nothing hangs without a block under it.
   Broken blocks show their hollows.
3. **Plaster farther back than the blocks,** torn off in plates (Voronoi cells within a wandering distance of the hole), 2 cm thick with a sloping edge, and
   cracks that start at that edge.
4. **One material under the plaster:** the same grey blocks everywhere. Fewer bald patches on sound walls, most of them low down where the damp is.
5. **Rubble of the same wall:** hollow blocks, lumps and plates with the house's own paint on one side.
6. The garden walls (`shell.py`) the same way: they are the broken walls one sees most.

## Cost, measured on the same house (12 x 10 m, two floors, heavy damage; walls, steel, heaps and loose pieces)
| | triangles | file |
|---|---|---|
| today | 17,429 | 164 KB |
| sample, near | 51,113 | 644 KB |
| sample, light, from about 40 m | 15,108 | 217 KB |

From 40 m the two samples look alike but for the loose pieces round the heaps. Still to do in the game: the loose pieces as shared pieces drawn together (they are part
of the wall's mesh in the sample), and a count on the iPhone itself. The Mobile renderer draws it like the PC's.

## For houses built elsewhere (villa 3a and the 36 plans)
Keep posts, beams, block filling and plaster as separate parts of the plan. A wall that is one box can only be cut like a cake.

## The sample
`python3 tools/ruins/trial/broken.py /tmp/a.ruin 12 10 2 11 0.8 0.3`, then `res://tools/ruins/trial/look.tscn -- new ruin=/tmp/a.ruin out=/tmp/a cam=16.5,1.65,15.5,10.5,2.6,9.9,55`.
It overrides the breaks of `tools/ruins/house.py` and has its own copies of the wall's and the heap's shaders. When the town is rebuilt this goes into `house.py` and
`shell.py`, and the trial's folder goes.
