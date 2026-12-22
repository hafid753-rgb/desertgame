# The scavenger

The player character, made from nothing in Blender's Python. Only the code is in the repo: his mesh, rig and
textures carry AGLS's joint positions and stay local (see .gitignore).

Needs `res/cmdb` (CharMorph-db: the "Reom" male, mesh by ComplexAce, morphs and textures by Hope, CC-BY) and
`work/rig.npy` (bone heads and tails read from the private AGLS rig). Run in this order, each writes to `work/`:

| script | makes |
| --- | --- |
| `face.py`, `skin.py` | his face, and its skin painted at 4K |
| `fit.py` | his body on AGLS's joints |
| `wear.py pants`, `shirt`, `coat` | loose clothes cut open and draped with Blender's cloth |
| `boots.py`, `gear1.py`, `gear2.py`, `gear3.py`, `pack.py`, `scarf.py` | everything he wears and carries |
| `hair.py` | hair, beard, brows as cards |
| `low.py`, `uvs.py` | the game mesh, hidden faces dropped, unfolded along the seams |
| `bake.py coat`, `cloth`, `gear`; `skintex.py`; `weave.py`, `pores.py` | the painted 4K textures (`paint.py` holds a recipe per material), a tile of canvas and one of skin for close range |
| `rig.py <blend with the AGLS skeleton> <armature>` | bones, weights, `Scavenger.glb` |
| `export_game.py [work] [plain] [jpg] [to=folder]` | all of it into `game/art/survivor/`, with import settings: BC7 for the game, `plain` (uncompressed) for a machine that renders without a graphics card, `jpg` for the owner's zip |
| `blend_out.py <out.blend> <texture folder>` | a Blender file to open and work on: rig, meshes, materials, light, camera (private too) |

`look.py head|full|back` renders the detailed parts, `asm.py` the game mesh with its textures, both in Cycles.
`film.tscn` shows him in the game, moved by his own controls. `street.tscn -- out=/tmp/st shots=0,2` photographs him in the
Tevragh Zeina level, `film=run,vault` films him there (one jpg a frame, `--fixed-fps 30`). `../north/booth.tscn -- glb=res://game/art/survivor/Scavenger.glb views=5,16 parts=1` shows each mesh in a flat
colour of its own: the quickest way to see which layer comes through another.
