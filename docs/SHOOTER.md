# Shooter proof of concept

A third-person cover shooter in the journey's desert, built on AGLS (Jakub
W's Adventure Game Locomotion System for Unreal), used with his permission.
The desert is the journey's: the baked dunes and sand shader, sky, haze, the
empty ksar and the fortress on its mesa. The boy wears his daraa and hawli,
the takouba on his back (hilt over the left shoulder: the right is the
rifle's), and carries AGLS's AK-47.

Run it: play `res://game/shooter/shooter.tscn` in Godot 4.7.2. Options after
`--`: `demo` (scripted fight), `quit` (exit when it ends), `enemies=<n>`
(default 7), `time=<0..1>`, `seed=<n>`.

| Key | Action |
| --- | --- |
| WASD / mouse | move / look |
| Right mouse | aim |
| Left mouse | fire (600 rounds/min, 30-round magazine) |
| Space | take / leave cover (the wall you run at or look at) |
| R | reload |
| Shift | sprint |
| Tab | swap shoulder |

## What comes from AGLS

Read out of the Unreal assets by `tools/agls/` (a reader for UE 5.7 editor
packages, no Unreal needed; `python3 tools/agls/build.py /path/to/AGLS`):

- **Animations** (102 clips): cover (crouched and standing idles and walks
  left and right, cover aiming, transitions), rifle overlay poses and aim
  sweeps, AK-47 reload and shot recoil, equips, hit reactions, deaths,
  rolls, idles. They are retargeted to the boy's humanoid rig on import.
- **The AK-47** with its material's colours, and the skeleton's sockets
  (the weapon rides `hand_RifleSocket`).

Ported from AGLS's C++ to GDScript:

| AGLS | Here | What it does |
| --- | --- | --- |
| `UCpp_CoverSystemV2` | `game/shooter/agls_cover.gd` | Taking cover (box probes), holding the wall (`MoveCharToWall`, facing it as AGLS does), smoothed wall normal, sliding along it and stopping at its ends (`CheckCanStartMove`) |
| `UpdateAimingValues` (ALS v4) | `game/shooter/agls_rifle_layer.gd` | Aim sweep time from the pitch, spine rotation = aim yaw / 4 |
| ALS Rifle overlay + hand IK | `game/shooter/agls_rifle_layer.gd` | Upper body from the rifle pose / aim sweep clips; both hands IK'd onto the clips' own `ik_hand_r` / `ik_hand_l` bones |
| `AAGLS_HumanAI_CharacterBase::FindCoverFast` | `game/shooter/cover_points.gd` | Validates an AI cover spot: wall ahead, its height, its width |

AGLS's AI picks cover with EQS assets (Unreal data, not code); the
equivalent here (`cover_points.gd`) generates points along every wall and
scores them against the threat.

## What is the project's own

- The desert, ruins and the boy (Hafid).
- The base locomotion (the boy's walk, run and idle clips, foot planting).
- Shooting (hitscan from the muzzle to the crosshair, spread), the camera,
  the HUD, the raiders' state machine, the demo, effects and the
  synthesised gun sound.

## Tests

`godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn`:
29 checks (arena and cover generation, the AGLS stance and hand IK, cover
entry/hold/slide/edge/leave, damage and AGLS reactions, AI cover, the
scripted fight).

## Known gaps

- Raiders use the boy's rig and face (dark daraa); they need their own model.
- The base locomotion is not AGLS's motion matching (its PoseSearch
  databases are Unreal data); only cover, overlay, reactions are.
- Raiders walk in straight lines (no navmesh).
- Part of AGLS is ALS V4 and Epic content (Unreal-only licence): check each
  clip's origin before shipping.


## Realistic look (default)

The shooter now renders with photoscanned materials and a physical sky; run
with `painted` to get the journey's painted look back.

- **Sky:** Sky3D (`addons/sky_3d`, MIT) replaces DayNight, PaintClouds and the
  procedural sky. It uses the real solar position (latitude 20.5 N, Adrar), a
  dusty Sahel atmosphere and sparse cumulus. Time is frozen at `time=`. The
  journey's haze, volumetric fog, SSAO and SSIL are kept; tonemapping is AgX.
- **Materials:** `PbrMaterials` sets up Godot's StandardMaterial3D with
  world-space triplanar CC0 maps: Poly Haven sand on the terrain and the
  horizon ring, Poly Haven clay plaster on mud brick, ambientCG Rock023 on
  rock and masonry. Vertex colours still tint. Sources are listed in
  `game/art/third_party/pbr/CREDITS.md`.
- **Characters:** `CharacterRealism` replaces the boy's and the raiders' toon
  materials and ink outlines with StandardMaterial3D after `BoyModel.build()`.
  Models, AGLS animation, daraa folds and vertex colours stay. Cloth gets Poly
  Haven's CC0 rough-linen weave (object-space triplanar, since the meshes have
  no UVs), skin gets subsurface scattering, and the face keeps the owner's
  painting as its albedo. The toon hit-flash doesn't show on these materials.
- **AGLS assets are not in git.** Rebuild `game/art/third_party/agls/` from an
  AGLS checkout with `python3 tools/agls/build.py <AGLS path>` before running.
