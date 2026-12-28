# The Sheraton of Nouakchott in one file

![The hotel from the air](../../docs/sheraton/air.jpg)

`Sheraton_Nouakchott.glb` holds the whole hotel as it stands in the game: buildings, land, garden, furniture, and every
picture on them. Nothing else is needed, not this game either.

| | |
|---|---|
| Format | glTF 2.0, binary (`.glb`), no extensions |
| Size | 23.8 MB, of that 11.9 MB pictures |
| Drawn | 663,205 triangles in 1,805 nodes, 48 meshes |
| Look | 96 ordinary PBR materials with names, 65 pictures inside |
| Unit | 1 = 1 metre, true size |
| Axes | +Y up, +X along the main front to the east, −Z from the front into the garden |
| Origin | west end of the main front, at the ground floor's level |

[`contents.json`](contents.json) lists every material, picture and thing in it by name.

## Opening it

- **Blender** (tried with 5.3): *File → Import → glTF 2.0*.
- **In a browser:** drop the file on <https://gltf-viewer.donmccurdy.com/> or any other glTF viewer. Tried with three.js.
- **Godot** (tried with 4.7, all three renderers): copy the file into a project, wait for the import, drag it into a
  scene. Godot puts the 65 pictures beside it. If the project uses the *Mobile* renderer and the computer has four
  processor threads or fewer, first set *Project Settings → Threading → Worker Pool → Max Threads* to 8: with four,
  Godot 4.7 stood still while it loaded the file for the first time, with six and more it never did.
- **Unity, Unreal and others** read the same format (Unity through its glTFast package). Not tried.
- **On a phone:** any app that shows `.glb`.

There is no light and no sky in it: put a sun and a sky into the scene.

## What is in it

```
Sheraton Nouakchott
├─ Building
│  ├─ Wing A, main front, three towers
│  ├─ Wing B, street side and stair tower
│  ├─ Low front: portico, terraces, gate
│  ├─ Garden side: arcades and terraces
│  └─ Conference centre
├─ Grounds
│  ├─ Forecourt: railings, signs, shade sails
│  ├─ Pool garden: glass balustrades, bar
│  ├─ Street wall in the west, kerb, lamps
│  ├─ Drifted sand
│  └─ Land
└─ Garden
   ├─ Palms and trees
   ├─ Shrubs and grasses
   ├─ Bougainvillea
   ├─ Pool furniture
   ├─ Lamps and signs
   └─ Pots and rubble
```

- Hide `Drifted sand` and the hotel is swept clean.
- Hide `Garden` and only stone and paving are left: 167,000 triangles instead of 663,000.
- Hide `Street wall in the west, kerb, lamps` if the car park is to lie open towards the street.
- Every plant, lounger and lamp is a node of its own that can be moved or deleted. Things of one kind share one mesh.
- The materials are named after what they are (`Ochre plaster`, `Windows`, `Lattice, front, dark taupe`, `Stamped stone`),
  so a colour is changed in one place.

## Good to know

- **The inside is not in it.** Rooms behind the windows are painted on the panes. Behind the open doors lies a small lobby.
- **By day only.** The light of its lamps at night is a matter of the game's own shaders and not in here.
- **One drawing only**, without lighter versions for far away. The game's own files have those
  ([docs/sheraton/](../../docs/sheraton/README.md)).
- **Nothing in it stops a player.** In an engine let it make collision from the meshes of `Building` and `Land`; that is
  enough to walk on.
- Lattices, water and glass are see-through (blended) materials; leaves and drifted sand are cut out by a mask.
- **To put it on its place in this game's world:** turn it by 7.9° about +Y and move it to (−456.4, 3.0, −199.4).
- In reality: the west end of the front is at 18.10935 N, 15.98807 W, and −Z points 19.2° west of north.

## Making it again

From the game's files, in 18 seconds:

```
python3 tools/town/standalone.py
```

What the script needs and how it works: [TECHNICAL.md](../../docs/sheraton/TECHNICAL.md#9-the-standalone-file).

## Rights

- Model: made for this project. Textures: Poly Haven and ambientCG, free of rights (CC0), and our own.
- Outlines of the drives and the land: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, ODbL.
- "Sheraton" and the S in its wreath are trade marks of their owner. This project has no connection to the hotel. Ask for
  permission, or take the letters and emblems away, before the file is used in something that is sold.
