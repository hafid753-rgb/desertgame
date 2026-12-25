# Hafid: North

A boy wakes at the foot of a dune with an oversized takouba. His village is to
the north. By day he reads the dunes, surfs the slip faces on the sword and
crosses an empty ksar and the Adrar escarpment. At dusk the jinn announce
themselves; at night they hunt. He has to reach the lantern at the oasis well
and rest until dawn. Godot 4.7.2.

## Start here: where things are

| What | Where |
| --- | --- |
| **The latest game** | `main`. Pull request #1 (everything after v3.5.4: the rebuilt boy, combat, body systems) was merged on 2026-12-01. |
| New work | arrives on a branch and a pull request, then merges into `main`. |
| Android build | `releases/hafid-the-room-3.5.4.apk` (old). CI builds a fresh APK for every push: GitHub, *Actions*, latest run, *Artifacts*. |
| **The teaser film** | `media/videos/hafid-teaser.mp4` (26 seconds, with sound; contains strobing light). Made in Blender by script: [tools/teaser](tools/teaser/README.md). |
| **The game in the film's look** | `game/film/play.tscn`, the scene the game starts with on a computer: the whole journey under the teaser's night sky. How it is made: [tools/film_engine](tools/film_engine/README.md). |
| Videos | `media/videos/`. Only a few older clips are tracked; new reels are made locally and sent separately. |

Your three repositories:

| Repository | What it is |
| --- | --- |
| **desertgame** (this one) | the game: the journey North, the boy, the jinn, combat |
| **desert-drive** | the top-down desert driving prototype, split out of this repo |
| **desert-game** | empty (a README from "Initial commit"); nothing uses it |

## Run it

- **PC:** open this folder in Godot **4.7.2** and press F5. The main scene is
  `res://game/film/play.tscn`: the journey in the teaser's look. It needs a
  graphics card that runs Forward+; the screen stays black for a minute or two
  the first time.
- **The painted look from before:** `res://game/journey/journey.tscn` (F6).
  Phones start with it, and computers that cannot draw the other. Options after
  `--`: `time=0.72` (time of day), `spawn=ksar|escarpment|north|oasis`,
  `daylen=300`, `nojinn`.
- **Phone:** install the APK (Android 7+, allow "install unknown apps").
- **Controls:** WASD / left stick to move, right mouse / right stick for the
  camera. J / X attack (hold for heavy), K / B dodge (hold to block; start the
  block just before a hit to parry), Tab / LB lock-on, Shift / RB surf on the
  sword, Space / A jump, E / Y interact at a well. The full table is in
  [docs/THE_ROOM.md](docs/THE_ROOM.md).

## The boy

Built from the owner's drawings and reference photos and rebuilt in Blender by
script, so nothing is hand-edited:

- `python tools/blender/build_boy2.py` builds `game/art/boy/boy2.glb`: body,
  painted face (eyes over the litham), hawli, daraa, baldric and sandals.
- `python tools/blender/build_takouba.py` builds the sword and scabbard.
- In the game (`game/actors/boy/`), the clips are layered with:
  - inertialized transitions (no blends that float);
  - feet planted, pinned and flat on the sand, with the pelvis dropping to keep them in reach;
  - directional gaits (side steps, walking backward) that turn the legs while the chest stays on the target;
  - the body's weight and lean, and a gaze that brings the torso into wide turns;
  - two hands on the grip;
  - the sand stopping the blade.

  Research notes are in [docs/COMBAT_STUDY.md](docs/COMBAT_STUDY.md) and [docs/RESEARCH.md](docs/RESEARCH.md).
- Animations: the souls-like library (CC0) and Quaternius' Universal Animation
  Library 2 (CC0). Licences for everything are in [LICENSES.md](LICENSES.md).

## Tests

Each suite runs headless and exits with 0 when it passes. Use a display
(`xvfb-run`) when running them locally; under a slow headless run a few
timing checks can fail.

```
godot --path . --fixed-fps 60 res://tests/<name>_test.tscn
```

| Suite | Checks | Covers |
| --- | --- | --- |
| combat | 132 | rules, hitstop, parry, guard counter |
| journey | 149 | terrain, surf, day/night, footprints, blade on walls and sand, how he stands at the start, a jinn's claws reach him and stop on a raised blade |
| blade | 47 | grip, swing plane, two hands, one continuous blow, ground stops the blade |
| locomotion | 24 | foot locking, cadence, posture, flat soles, lean |
| village / town / crawler / light / jinn_ai | 29 / 16 / 17 / 16 / 10 | world and enemies |
| body | 81 | the five pillars: skeleton, locomotion, upper body, feet, weapon; scarf and blade light sit on him |
| camera | 39 | the player's hand first, both fighters in the picture, never in sand or walls, no jerk |
| graphics | 39 | the setting Graphics and the resolution that keeps the pace |

CI (`.github/workflows/build.yml`) runs every suite, then builds the APK.

## Status

The body audit (`tests/body_test.gd`) still has three open items:

- The left hand slips off the grip in two of the souls-like attacks.
- In the first attack the blade passes into his head (about 6 cm).
- On a slope only one sole tilts with the ground.

## Folders

```
game/        the game: actors (boy, jinn, player), journey, combat, shaders, world
tools/       builders (Blender, terrain bake) and capture scenes (reels, portraits)
tests/       the suites above
docs/        research, plans, ADRs; docs/THE_ROOM.md for the first prototype
media/       stills and videos
releases/    APKs
addons/      third-party Godot add-ons
```
