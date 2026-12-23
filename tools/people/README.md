# The people round the scavenger

Seven of them (`cast.py`): four hold the street with him or come for the pickup, in Mauritanian clothes (daraa, haouli,
seroual, sandals cut from tyres), field dress without anyone's badges, or both. They have the scavenger's body (Reom, CC-BY)
with heads and skins of their own. Only the code is in the repo: the models carry AGLS's joint positions and stay local in
`game/art/people/` (see .gitignore). Without them there is no breakdown (`game/shooter/breakdown.tscn`).

`<man>` is the folder where the scavenger was built (its `work/` is read and written). In this order, each for one `<who>`:

| script | makes |
| --- | --- |
| `shape.py <man> <who>` | the head |
| `wardrobe.py`, `haouli.py`, `gear.py` | the garments the cast names, draped on the body (`drape.c`), wound, laid on; shared ones once |
| `dress.py <man> <who>` | all of it together, what is under straps and over boots put right (`under.py`), thinned, opened flat |
| `bake.sh <man> <who> 4096` | cloth, leather and dust painted (`colours.py`, `skins.py` for the skin) |
| `assemble.py <man> <blend with the AGLS skeleton> <armature> <who>` | bones, weights, what swings (`skirt.py`): `Person_<who>.glb` |
| `export_game.py <man> [who] [plain] [jpg] [size=] [to=folder]` | into `game/art/people/`; `jpg` is for the zip the owner gets |

`line.tscn` photographs them side by side (options at the top of `line.gd`).
