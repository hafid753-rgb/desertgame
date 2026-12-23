# The two zombies

A hotel worker and a guard, made on the scavenger's pipeline (`tools/scavenger`): the same base mesh (Reom, CC-BY),
the same skeleton, his shirt and trousers torn. Only the code is in the repo: the bodies carry AGLS's joint positions and
stay local in `game/art/zombie/` (see .gitignore). Without them, and without AGLS's zombie data, the level has no zombies.

`<man>` is the folder where the scavenger was built (its `work/` is read and written). In this order:

| script | makes |
| --- | --- |
| `shape.py <man>` | the two bodies: starved, one with his jaw hanging |
| `dress.py <man>` | their clothes, draped, torn (`tatter.py` says where) and opened flat |
| `colour.py <man>` | skin, wounds, cloth and dried blood, painted at 4K |
| `assemble.py <man> <blend with the AGLS skeleton> <armature>` | bones, weights, `Zombie_worker.glb`, `Zombie_guard.glb` |
| `export_game.py <man> [plain] [jpg] [to=folder]` | all of it into `game/art/zombie/`; `plain` leaves the pictures uncompressed for a machine without a graphics card, `jpg` is for the zip the owner gets |

Each takes `worker` or `guard` to do one of them.

How they move is AGLS's: `tools/agls/mm_data.py`, `mm_runtime.py` (both with `--set=zombie`) and `ragdoll.py` write that
data, `game/shooter/zombie*.gd` and `game/agls/anim/agls_zombie_core.gd` play it (docs/AGENT_HANDOFF.md, "The dead").

To look at them: `godot --path . res://tools/zombie/look.tscn` films one action on a plain floor (options at the top of
`look.gd`), `res://tests/zombie_test.tscn` runs the checks.
