# Agent handoff: Hafid shooter animation (for the next Claude agent)

Written 2026-12-10 by the agent that did the work so far. Read all of it
before changing anything. The owner, Mohamed, judged the current result
**"still weird and clunky… you didn't do a good job"**. Treat everything below
as a starting point to improve, not as finished work.


## The game is to be ONLINE: read docs/ONLINE.md first (26 December, 10:05)
He: "The game should be an online game, that's the point of it". Today it is for one player, and AGLS has no online part. The study says what to use and in which
order; nothing of it is built, and he has not yet said whether people play together or against each other.

## The bigger town, the Sheraton, Android (27 December): read docs/TOWN.md and docs/sheraton/TECHNICAL.md
The real Sheraton stands 470 m west of FASQ (`Landmark`, `game/shooter/town/landmarks/sheraton/`, written by `tools/town/sheraton.py`; the outside
only so far), FASQ has new furniture, and the smoke over the windows is gone: he asked for that, leave it out.
- **Both phones share one version:** `Phone.on` is the iPhone's way of playing; the Android presets "Android zombies" and "... lite" use the same
  controls and streaming. `PhoneLite` (`-- phone lite`, feature `lite`) takes away more for weak phones: 30 steps a second, no shadows, 85 m of town.
- **`Landmark` streams like the blocks** (`next`, `arrive`, `let_go`); `tests/phone_test.tscn` walks to the hotel and back.
- **`hides.bin` lies beside the `.ruin` files it belongs to**, one for the town and one for each landmark. `RuinBlock` no longer names `LastCity`, so that a
  landmark stands in an empty project too (`tools/town/landmark_files.py --copy`).
- **The light is in `Look.light()`** (afternoon or night), so that the picture tools have the game's own; the survey of the map (`-- survey`) has a `Look` as well.
- **Night** (`-- night`, after his own photograph of the hotel from the street, 27 December): `Look.night`, `Lamps`, `tools/town/night.py`. He has not yet said
  whether the game is to be played at night; the afternoon stays the normal hour. The hotel's wall towards the street is from the same photograph.
  The photograph itself is his and not in the repository.
- **iPhone:** `tools/phone/props_seen.gd` adds the pictures of new things to `props_seen.txt` (77 for the furniture and the hotel). Run it after adding any.
  What they and the hotel cost in memory there has not been measured.

## Broken walls: read docs/BROKEN_WALLS.md (26 December)
He does not like how the town's walls break. The study, one sample house and what it costs are there; the town itself is not rebuilt yet.

## On the iPhone: Saragiphone (26 December, 02:44: "Name it Saragiphone"; 01:06: "For now this is enough optimize it for an iphone 12/14 minimum and send file, i don't want a cheap low res version. I want actual optimization"; 01:29 "I'll use xcode"; 01:38 "Quickest as possible pls")
`python3 tools/phone/build.py copy import bake import export zip` makes `build/Saragiphone.zip`: an Xcode project from Godot's own iOS template
(`~/.local/share/godot/export_templates/4.7.2.stable/ios.zip`, out of the official export templates). It works on Linux; only compiling and signing need his Mac
(Xcode 26: the template's library was built with the iOS 26.1 SDK). **It runs on his iPhone when opened from its icon** (26 December, 09:32); started from Xcode it
stopped in the loading screen (05:10). Most likely Xcode's own checks of the graphics calls: `tidy()` now turns Metal API Validation and GPU Frame Capture off in the scheme
(no log was seen, so this is not proven). Everything below was checked here, on lavapipe and without a screen. He was asked for a screenshot of the line of numbers in the upper left corner (`Look._phone_cost`).

- **A project of its own.** `build/phone/` is a copy of what the shooter needs (never committed: AGLS's clips, the people), with its own `project.godot`
  (Mobile renderer on Metal, `hdr_2d` for smooth dark rooms), stand-ins for Sky3D and LimboAI, and only the props' pictures that stand in the town
  (`props_seen.txt`, from a trace of the files a whole game opens; `props_seen.gd` adds what is new). `Phone.on` is true there; on the PC `-- phone` plays the same way.
- **Memory** (an iPhone 12 gives an app about 2 GB), standing before the hotel at 2532 x 1170 with everybody: graphics **1.8 GB -> 0.7**, the rest **1.5 -> 0.64**.
  - Textures that lay uncompressed go into the chip's own formats (his colours ASTC 4x4, relief EAC, the rest ETC2), same size but for gloss maps.
  - AGLS's clips are pressed (`press.gd`, `Animation.compress`): 300 -> 50 MB, off by at most 0.08 degrees. **One page to a clip**: with several, Godot 4.7.2 loses the
    keys where a page ends (whole limbs stood still). Two keys half a turn apart get one in the middle first.
  - The town comes and goes with him (`ruins/city_stream.gd`, as Unreal's World Partition): blocks within 138 m stand, 24 of 208; put together on a worker
    thread, their ground laid square by square, one a picture. Farther off each block is one mesh (`tools/ruins/far.gd` -> `city/far.bin`, meshoptimizer, three
    levels, no normals: `far_house.gdshader`). Loot he took and doors he opened stay so (`CityLoot.clear`, `RuinBlock.leave`).
- **The picture:** `Look._phone`: the phone's own number of points, two samples (cheap in the chip's tiles), two shadow parts of 2048 to 62 m, the grade as on the PC. No SSAO, SSIL,
  volumetric fog, bloom or motion blur (the Mobile renderer has none, or they would part its one pass). Nothing reads the picture or its depth back:
  the marsh mirrors the sky only. If sixty pictures a second are not held, first the shadows' reach goes, then up to 14 % of the width, never more; in the end thirty, evenly.
  The relief is a 16-bit texture there: Apple's chips do not blend between 32-bit numbers.
- **Triangles before the hotel:** 9.5 million (the PC's best level) -> 3.3, measured with `mesh_lod_threshold` 3; it is 5 since, not counted again. `PhoneSlim` gives the raiders the coarser bodies they lacked; no shadows from hair, railings and blinds.
- **Controls:** `phone/touch.gd` fills the hero's `ctl`, as the keys do. `phone/start.gd` is the screen shown while it loads.
- **Checks:** `tests/phone_test.tscn -- phone` (21). `Run` in Xcode builds Release: the template's "Apple Distribution" would stop at "conflicting provisioning settings", so
  `tidy()` writes "Apple Development" and leaves the team empty. A file can be sent to him up to 400 MiB.
- **Known:** the release engine without a screen crashes when it *quits* (in the engine's own clean-up, with and without the streaming). Shaders cannot be translated for Metal
  ahead of time on Linux, so the first start on a phone takes long.
- **Next:** his numbers; then the ground's and walls' shaders (samples), the hotel's great meshes in pieces with levels, soft shade under feet in place of SSAO.

## The picture (25 December, 21:04, with a recording of "Terminal War" by Albatross Interactive: "Camera work color grading player model ambient light ambient occlusion and overall optimization methods should be applied")
What was taken from the recording are methods and measures, nothing of their game: they publish no technical details, it is Unreal Engine 5.
Measured there: he stands at 0.385 of the picture's width, 2 m before the camera, lens 80 degrees across; aiming 0.8 to 1 m and 1.6 to 1.7 times
nearer, in within 0.3 s, out in 0.9 s; a shot kicks 1.4 degrees; motion blur on every pixel; brightness L* 1-4 / 20 / 50 / 64 / 74 / 85 / 92 (percentiles
1, 5, 25, 50, 75, 95, 99); the shade neutral to cool, the light warm.

- **Camera: AGLS's own** (`game/agls/camera/agls_camera.gd`, `agls_camera_shake.gd`; `shooter_camera.gd` only wraps them). From
  `Blueprints/CameraSystem/GameplayCamera`: a pivot (middle of head and root), lag by axis, boom, rotation damping, shoulder swap, the push out of
  walls, one rig for each stance and gait, and its camera shakes (Unreal's oscillators and Perlin noise). `NEAR` and `LENS` set the framing of the recording;
  `-- cam=agls` shows AGLS's own.
- **Colour** (`game/shooter/look/`): `day.lut` is Unreal's film curve and `ColorCorrectAll` as one table, made by
  `python3 tools/look/lut.py` from `tools/look/grades.py`. Godot's tone mapper is Reinhard with white 16, which the table undoes: checked in the
  engine to one step of 255. `ue.lut` is Unreal's curve without a grade.
- **Light:** the sky photograph's own sun lit everything a second time, without shadows (70 % of the light on a sunny wall).
  `sky_photo.gdshader` takes it out of the light, not out of the picture. In rooms the walls and the people have a light of their own
  (`ruin_light.gdshaderinc` `room_sky()`, `RoomLight.SKY`), and the eye opens (`eye_open`).
- **Occlusion:** SSAO and SSIL; the houses' large shade stays baked.
- **`Look`** (`look.gd`) holds it together: four levels (F9 changes them, kept in `user://shooter.cfg`), F3 shows what a picture costs. The
  first time the game is played it measures the graphics card on itself and chooses. FSR 2 instead of multisampling at every level. `-- look=0..3|film`.
- **Motion blur:** `addons/godot-motion-blur` with `addons/easy-compositor` (sphynx-owner, both MIT).
- **The hero:** his coat is dyed in the desert's faded indigo (`scav_finish.gd` `DYES`), so that he does not melt into the sand he stands on; the rifle
  has wood and steel (`look/gun.gdshader`; AGLS's AK has four plain colours and no texture coordinates).

### What it costs
Nothing drawn, this workspace, hero and twelve of the dead: **39.2 ms a step before, 8.5 now**; the hero alone 4.6 before, 2.3 now.
- **The search** (`AglsMotionMatcher._search_db`): the k-d tree Unreal uses (`PoseSearchMode PCAKDTree`, leaves of 16, 200 neighbours) in place of
  comparing every row in GDScript, 2.1 -> 0.6 ms for the hero and 1.9 -> 0.28 for each of the dead. The four components are orthonormal, so their distance is
  never more than the full one, and what is already farther off than the best pose so far is left aside, branch by branch. Same choice as before: the
  hero's pose over 21 s is the same to the last digit (`-- mmsearch=flat` searches the old way, `=check` does both and warns).
- **AGLS's levels of detail for its dead** (`AglsDetail`, decompiled from `AGLS_ZombieCharacter_Base`): 15, 25 and 40 m from the camera, a long
  lens counted in: smaller databases, then one database without foot IK and without looking at the hero, then posed 30 times a second; the farther, the rarer he
  looks for him. Not in the picture he is not posed (its mesh has `OnlyTickPoseWhenRendered`), but near the hero one step in three, because his steps are
  heard. `-- lod=0..3` fixes the state; films switch it off (`AglsDetail.spare`).
- **The rifle layer** computes by bone number instead of by name, and each region only its own bones and those above them: 2.4 -> 0.3 ms, the pose the
  same to 0.02 mm over 48 s of runs, rolls, reloads and pistols.
- **Drawing:** walls hide what is behind them (`tools/ruins/hides.py` picks their large faces, `city/hides.bin`; occlusion culling in the project settings);
  pieces stand by themselves (`ZeinaProps.one`: Godot draws all of a kind together, and each is left out by its own distance), what there is much of
  (bricks, reeds) lies in squares of 16 or 32 m; what stands in a room is drawn to 48 m; small things and those in rooms throw shadows only round
  the eye (`SmallShade`). `-- pieces=whole` is the old way.
| level High, one picture | seen: objects / calls / triangles | shadows: objects / calls / triangles |
|---|---|---|
| on the square, before | 891 / 791 / 1.69 M | 1,751 / 1,564 / 3.21 M |
| now | 761 / 467 / 1.34 M | 1,332 / 1,046 / 2.55 M |
| in a corridor, before | 1,005 / 921 / 1.83 M | 2,350 / 2,152 / 4.20 M |
| now | 332 / 259 / 0.65 M | 3,231 / 1,971 / 3.35 M |


### For the next agent
- **lavapipe and multisampling:** with MSAA the depth picture is empty here, so neither SSAO nor any shader that reads the depth shows. Without it all works
  (`override.cfg`: `anti_aliasing/quality/msaa_3d=0`). Every film before 25 December was made without occlusion for that reason.
- `worker_pool/max_threads=10` in `override.cfg`: with 4 Godot locks up while it compiles a new shader.
- A drawing process of the town takes 11 GB here: `swapon /swapfile; swapon /swapfile2` after a restart, and never two at once.
- Watch the log of a drawing run: a script that does not parse leaves an empty scene running for ever.

## The ruined square (24 December, 04:12, his words: "Develop the map [...] Make the map a square and the rest dunes like this is all that's left of nouakchott everything should be broken and apocalyptic with houses here and there enterable, dunes, swamps... loop randomizer ...", 04:13: "Enterable houses ...")
On the same branch. Everything about it is in [TEVRAGH_ZEINA.md](TEVRAGH_ZEINA.md), "What is left of Nouakchott". In
short: `tools/ruins/city.py` bakes the town, `LastCity` stands it up, `CityLoot` puts another set of things in it every
game, `AglsLooting` opens and takes (AGLS's pickup ability, wardrobe, chest and door clips), `CityDead`/`CityPaths` keep
the dead in it, `RoomLight` lights people indoors, `AglsStepUp` is UE's StepUp.

- **Still wanted from him:** the two corners as numbers (18.1021, -15.9785) or as pictures; Google's short links are
  closed to us. If they lie outside the present 1 km the OSM data must be fetched anew: `api.openstreetmap.org` is not on
  this workspace's list of hosts, so he allows it or attaches the export.
- **Private as before:** `game/art/third_party/agls/agls_loot.glb` and `agls_loot_curves.json` (26 clips, built by
  `tools/agls/build.py`, set `agls_loot`). Without them things are taken without a movement; the town itself needs none.
- `game/shooter/ruins/city/` is 45 MB of baked files. Bake once, look, then commit: every new bake adds as much to the
  repository.
- The hero steps up 45 cm now and slides along walls at any angle (UE does both). `wall_min_slide_angle` is 0.
- `WalkMap.past`: on stairs a corner is walked out, or the dead cut across from one flight to the next.
- The ground's cells are parted from their second corner to their third, as Jolt has a Godot `HeightMapShape3D`:
  `LastCity.height_at`, the ground's mesh, `CityPaths.ground` and `city.py`'s `sample` all do so (they differed by up to
  29 cm on the dunes' crests before).
- Steps, doors and the wind have AGLS's sounds now, and the dead hear steps on a floor (`Footfalls`). The sounds are
  local files (`tools/agls/sounds.py <AGLS>` makes them; the packed ones are replaced by their neighbours).

- **The film of it** (51 s, sent to him on 24 December, 14:45; his verdict is open): `tools/ruins/reel.gd` holds the ten
  shots, `film.tscn -- shot=<name> out=<folder>/<name>` draws one, the same with `sound=1` and `--write-movie` records its
  sound, `cut.py <folder> <out.mp4>` joins them. About 3.3 s a picture without a graphics card. One such process takes 6 to
  8 GB here: never two at once, not even the sound beside the pictures. Look at each shot's first picture as soon as it
  is there. Rehearse a shot without drawing first (`--headless ... sound=1`): ten seconds, and it shows script errors.
- **Light on people indoors** was tuned on wrong pictures before that day: Godot ignores a reflection probe until it has
  been drawn once (`RoomLight._first_look`).
- **Depth textures are empty here (only with multisampling: see "The picture")** (lavapipe): nothing that reads `hint_depth_texture` can be judged in this workspace.
- Private zip for him: `Loot_and_sounds_for_the_game.zip` (the clips `agls_loot`, its curves, 80 sounds: steps, doors,
  chests, wind); it unzips over the project folder.

### The tip-toe run (24 December, 14:59: "Arround 13 and 14th second of the video there is an awkward animation it's like a "tip toe" animation it shouldn't exist analyze it")
- **What it was.** A bug of the port, in every gait and in the dead too, not a clip. `AglsMotionMatcher._continuing_raw` took
  the playing pose's features half way between two rows of the database. The clips have 30 rows a second, the game takes
  60 steps: every second step the playing clip missed its own query by up to 0.1, and another cycle of the same run, half a
  frame out of step (its cycle is 21.5 frames), was "better". So he jumped 20 to 30 times a second for as long as he ran.
  Each jump puts a player on the blend stack; with four at most, the one that carried nine tenths of the pose was thrown out
  each time and the cut inertialized over 0.12 s, again and again: a low-pass filter on the legs. At 30 pictures a second his
  feet travelled 22 cm instead of 77 (the tip-toe), at 60 up to 38 % too far.
- **The rule.** Unreal reads the continuing pose's values by a database and *pose index* pair (5.8 API, `FSearchContext`): one
  row. `EInputQueryPose` has no interpolated kind any more. Now he takes his own row and jumps 0 to 0.4 times a second.
  Audit: `-- mmquery=lerp` brings the old way back. Epic's forum knows the same effect in GASP ("BlendStack will never blend
  in an asset that is requested each frame").
- **A second cause, in the marsh:** water took his speed down to 38 % and left him the run clip, so Stride Warping cut its
  steps to a trot on the spot (70 % of the marsh is over his knees). A gait's clips belong to its speeds: now the water takes
  the sprint from his shins up and the run over his knees (`ShooterHero._deep`), as AGLS takes the sprint away on stairs
  (`AllowedGait`), and only 18 % of the speed.
- **Check: `tests/stride_test.tscn`** (34), with `--fixed-fps 60` *and* `30`: nine ways to move, two depths of water and one of
  the dead; hardly a jump while they go on, the feet travel as far as the playing clip's own, no run at a walk's pace. All films
  here are made at 30 pictures a second, the owner approved the run from films at 60: **look at movement at both.**
- When he really changes his way there are more jumps, as there should be: the camera swung round by 180 degrees at 900 a second
  while he runs, 8 jumps, about 10 a second; a quarter turn, 2 to 4 in all. Twenty and more a second is the old fault again,
  or a film script that lets the stick go and takes it up again (`way:` in `tools/ruins/film.gd` does, at sharp corners on stairs).
- Slide of planted feet before and after (`loco_probe`): strafes 150 -> 124 cm, aimed 142 -> 109 cm, stops the same or less.
- Not applied: where AGLS stores no `ContinuingPoseCostBias` / `LoopingCostBias`, `databases.json` has 0. The engine's class
  defaults are probably -0.01 and -0.005 (in 271 databases neither 0 nor -0.01 is ever stored for the first); the docs give no
  number, and the loops hold without them.
- The restarted workspace has no swap until `swapon /swapfile`; without it drawing is killed for lack of memory.

## Branch `shooterrealismzombies` (23 December, 15:16, his words: "Push to github, shooterrealismzombies")
`shooter-realism` plus the work for his request of 14:29: "Can zombies have dismemberment and wear mauritanian attire ?
Can we do a trailer 4 peoples fighting a wave of zombies while one of them is fixing a car as soon as he finishes the
car fix another 4 rush them and steal the car do it all in gameplay do varriations of the character make sure they are
wearing either military, Mauritanian wear or mix of both with the new visual style u created".

**What it is:** a mode, `game/shooter/breakdown.tscn` (class `Breakdown`), and the trailer is that mode running. The
pickup has stopped before Fasq; the mechanic mends it, the player and two others keep the dead off him, and when it runs
four others rush them, take it and drive off, if they are let. It ends `taken`, `kept`, `lost` (the mechanic dies) or
`killed`; Enter starts again. After `--`: `auto` (the game plays the player too, `breakdown_hands.gd`), `repair=<s>`
(85), `wave=<n>` (28), `seed=<n>`, `film` (nobody the story needs can die too soon: the robbers and the mechanic are
hard to kill there, not in play).

- **The others are the player's own class.** `Fighter extends ShooterHero`: a small mind fills the same `ctl` as hands do,
  `FighterEyes` stands in for the camera. So they walk, aim, reload, climb onto the bed and drive with AGLS's movement,
  overlay, traversal and vehicle code. Jobs: HOLD, WORK, GO, WHEEL, BED, WAIT. Blows are AGLS's `agls_melee` clips (the
  rifle's butt; the mechanic's hand and foot while the rifle is on his back); knocked down, he lies in the first frame of
  `ALS_CLF_GetUp_Front`, because `.._FallOnGround_01` ends with him on his feet again. They die by AGLS's physics asset.
- **The player has the blow too now: V.** `play()` / `_strike()` moved up into `ShooterHero`. `climbs = false` keeps the
  others from AGLS's mid-air ledge grabs (the mechanic hopped onto the bonnet).
- **The eight** (`tools/people/`: `cast.py` who wears what, `wardrobe.py` daraa, seroual and field dress cut on the
  scavenger's body and draped by `drape.c`, `haouli.py` the turbans, `gear.py` rig, belts, sandals, `under.py` cloth under
  straps and over boots, `shape.py` the heads): scavenger (the player), mechanic, sergeant, nomad; chief, gunner, driver,
  runner. `line.tscn` photographs them. No army's insignia.
- **The dead** (`tools/zombie/`): five in what they wore: worker, guard, elder, merchant, herder. Limbs come off by AGLS's
  rule (`zombie.gd` `take_hit` / `_break`: a body's 1.0 loses damage x 0.04 x 0.6..1): the shader hides what is past the
  cut (`zombie_cut.gdshaderinc`), a mesh of that limb alone (`Zombie_piece_1..5`) is thrown as a body, a cap closes the
  stump. A leg gone: he falls and crawls; the head, or both hands of a crawler: dead. Dark and dry, on purpose.
- **How they come:** `Breakdown.TIDE`: a few, a trickle, then most of them together in the last third of the repair.
- **Turn in place:** `mm_data.py` took a montage's name for its clip's. AGLS's 45 degree turns play `MM_.._045_L/R_Smooth`,
  which had never been exported; standing men did not step round on small turns.

**Filming it here** (no GPU): `tools/breakdown/film.tscn`, shots in `cuts.gd`. The run is the same every time for a seed, so
one pass without pictures gives the times and shots can be filmed in parts (`only=3,4`). Steps that are not drawn: set
`disable_3d` on the viewport; with the render loop stopped instead each costs 2 s. Two shots that overlap in time go
into separate runs (the fog blends with the frame before). 2 to 3 s a frame at 1280x720; one renderer at a time (memory).
`override.cfg` in the root (not committed) sets the thread count and MSAA for that machine.

**Local, never committed:** `game/art/people/`, `game/art/zombie/`, everything under `third_party/agls/`. Without them the scene
opens the street and says so.

**Checks:** `tests/breakdown_test.tscn` (24) beside the older ones (climb 89, shooter 51, locomotion 24, zombies 36,
pickup 18, tevragh; since 12-24 ruins 41 and stride 34), all passing on 12-24.

**What he has:** the trailer `Fasq_pickup_trailer.mp4` (54 s; frames and sound joined by `tools/breakdown/cut.py`) and the
private `Breakdown_for_the_game.zip`: the people, all five of the dead, and every file under `third_party/agls/` that differs from
the private repo's `godot-export` branch. It replaces the zip of 14:41, which had left out `mm/databases.json`,
`montages.json`, `schemas.json`, `curves.json` and three more: with old ones of those under new code the animation is wrong.
**Compare with that branch (its large files are LFS pointers: compare the sha256), not with the last zip.**

The first matcher's set, `agls_mm.glb` (100 MB, on no branch), is not in it: `AglsLibrary` loads it only where the newer data is missing.
Tried in a clean clone with his branch's data, his scavenger and this zip over it: imports, runs, tests pass.

**In play it costs** about 33 ms a tick on the two-core test machine with 15 of the dead and eight people; `Breakdown._spare()` poses
those beyond 11 m every second tick and beyond 30 m every third (Unreal's Update Rate Optimisation), 22 % less than without. Not in films.

**Known:** the clips' fingers are AGLS's, so the spanner lies across an open palm when his arm hangs. (Footsteps came on 24 December: `Footfalls`.)
How hard it is to keep the pickup: three full games by the automatic player at the normal settings (seeds 1 to 3) came through
the wave each time; twice it was taken, once he was killed. No person has played it yet.

## 1. The owner and his rules

- He is terse and wants results, not explanations. Give him one concrete
  recommendation, not options lists. He judges by video and stills, so send
  them.
- **Use AGLS (and existing open-source repos) as the reference for everything.
  Don't invent motion from scratch.** His words: "study how AGLS does it and
  replicate it in Godot", "AGLS should aid you". Ask before building anything
  that isn't ported from AGLS or an existing repo.
- **Animation must be AGLS only.** No clips of the old boy, no UAL2/Mixamo
  clips, no hand-made procedural motion standing in for animation. Procedural
  correction (IK, inertialization) is allowed. His last request was a
  correction layer that is subtle and only acts where needed.
- AGLS is Jakub W's paid Patreon project. Mohamed's friend Jakub approved its
  use. **Never commit AGLS assets.** They're gitignored under
  `game/art/third_party/agls/*`. GDScript ported from AGLS's code may be
  pushed, and has been.
- Work on branch `shooter-realism` of `hafid753-rgb/desertgame`. Commit and
  push there; the owner approved that. End commit messages with the
  attribution lines the session tells you to use.
- When you finish: update this file and `docs/SHOOTER_HANDOFF.md`, push, and
  send a video.

## 2. Environment setup

```
git clone https://github.com/hafid753-rgb/desertgame && cd desertgame && git checkout shooter-realism
# AGLS (private fork, Git LFS). Pull only what you need: the full LFS is huge
git clone https://github.com/hafid753-rgb/AGLS /path/AGLS
cd /path/AGLS && git lfs pull --include="Content/AdvancedLocomotionV4/CharacterAssets/**/<folders you need>"
```
- Godot 4.7.2 (it was at `/opt/godot/godot` here). GitHub release downloads
  work from the sandbox: `Godot_v4.7.2-stable_linux.x86_64.zip`.
- Headless runs need `--fixed-fps 30`. Run `--import` after adding a
  `class_name` script or new assets. Renders need a display
  (`xvfb-run -a -s "-screen 0 1280x720x24"`), and Movie Maker manages about
  0.6 fps, so a 26 s reel takes about 25 minutes. Don't run two xvfb jobs at
  once: a reel died that way.
- Rebuild the AGLS animation sets (into `game/art/third_party/agls/`, plus a
  `<set>_curves.json` sidecar per set):
  `python3 tools/agls/build.py /path/AGLS [set ...]`. The sets are
  agls_cover, agls_rifle, agls_react, agls_climb, agls_traversal and
  agls_loco. Files LFS hasn't pulled yet fail with "not a package". Pull them
  first; the sets' folders are in `tools/agls/build.py`.
- Motion matching set: `python3 tools/agls/mm_build.py /path/AGLS` writes
  `agls_mm.glb` (417 clips, ~100 MB) and `agls_mm_index.json`. LFS folders
  needed: `AnimsMM/Normal{Idle,Walk,Run,Jog,Turns}`,
  `MannequinSkeleton/MatchingData`, `Data/PoseSearch` (schemas).
- **The sets' `.glb.import` files carry the BoneMap and are gitignored with
  the sets.** Both build scripts now write them (`tools/agls/godot_import.py`,
  copied from UAL2's mannequin map). Without it nothing is retargeted
  (no `GeneralSkeleton`), and the rifle layer floods the log with
  `p_bone = -1` errors (a 21 GB log once).
- Pipe test output through `grep -v "couldn't resolve track"`: those warnings
  are per frame.
- The man's assets are committed (CC0/MIT). To rebuild them, clone
  `ibrews/VitruvianGodot` and `Upliner/CharMorph-Vitruvian` (1.2 GB), then run
  `tools/vitruvian/build_man.py` (needs numpy, scipy, opencv and the
  `OpenEXR` pip package; this OpenCV build can't read EXR) and
  `tools/vitruvian/build_hair.py` (needs `pip install bpy`).
- Network: only GitHub and the package registries were reachable. grab3d.com,
  opengameart.org and quaternius.com were blocked.

## 3. Checks and measuring tools (run these before and after each change)

| Command | What it checks |
| --- | --- |
| `godot --headless --path . --fixed-fps 30 res://tests/climb_test.tscn` | 27/27 now |
| `godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn` | 30/30 now |
| `godot --headless --path . --script res://tools/agls_movement_test.gd` | AGLS movement model vs closed-form UE equations, 28/28 |
| `godot --headless --path . --script res://tools/agls_trajectory_test.gd` | AGLS trajectory + predicates on the real movement model, 25/25 |
| `godot --headless --path . --script res://tools/agls_features_test.gd` | a database frame posed on the man gives back its exported feature row (trajectory exact, pose within retarget noise) |
| `godot --headless --path . --fixed-fps 30 res://tools/loco_probe.tscn` | scripted locomotion: every database/clip pick, predicates, search time, planted-foot slide from the final pose and before IK. Args `trace=a-b`, `steps=0,1`, `slidelog` |
| `godot --headless --path . --fixed-fps 30 res://tools/anim_audit.tscn` | per transition: pose pops (`body-sum`), foot slide per stance, sole under ground, hand-to-ledge gap, limbs in walls. Args: `off=<ClassName>` disables one modifier (A/B tests), `verbose=<segment first word>` |
| `godot --path . --resolution 1280x720 res://tools/man_probe.tscn` | stills to `/tmp/m_*.jpg`: face, idle, walk, run, sprint, strafe, back-pedal |
| `res://tools/grip_probe.tscn` | close-ups of the hands on the AK to `/tmp/g_*.jpg`; prints `GRIPERR` |
| `res://tools/climb_probe.tscn` / `res://tools/climb_reel.tscn` | climbing stills / video (`--write-movie`) |

Latest audit: body-sum 268 cm; contact slide 46 cm, sole under ground 11 cm,
hand-to-ledge gap 23 cm, limbs in walls 72 frames. Per-segment tables are in
`docs/SHOOTER.md`.

**Godot 4.7 traps (each one cost hours):**

- **Reading the pose.** The modified pose is only readable inside the
  skeleton's `skeleton_updated` signal. Read anywhere else (including
  `_process` or a probe), the bones are the raw clip, so the numbers mean
  nothing. The signal can fire twice a frame; keep the frame's last reading.
- **Fading a layer.** A partial `SkeletonModifier3D.influence` blends against
  the pose from before *all* modifiers, so it strips earlier layers. Use
  `PoseFade` (a snapshot before a group, a blend after it) instead.
- **One-shot clips.** A finished non-looping clip leaves nothing playing, and
  the rest pose shows for a frame. `BoyModel._play` holds the last frame.
- **Engine IK.** `TwoBoneIK3D` reads its targets a frame late. Use
  `BoyLimbIK._solve` (analytic, same pass).
- **Retargeted clips.** Bone names on the man are Godot humanoid profile
  names (`LeftUpperArm`…). The AGLS clips' root track is
  `%GeneralSkeleton:Root`, and the man's skeleton has no Root bone, which is
  fine. The rig is rotated 180°, so a clip's root (x, y, z) is body-local
  (-x, y, -z).

## 4-pre. Pipeline audit (2026-12-13): read this first

**Owner sign-off 2026-12-21:** "Pretty good now for the hands and rifle hold".
That covers the hands and the rifle hold only. Aimed turns/strafes, rolls,
prone turn/get-up and climbing still await his verdict.

**Owner sign-off 2026-12-13:** asked whether the crawl and crouch in
`AGLS_pipeline_before_after.mp4` look right, he answered "Yes, right". Rolls,
aimed turns and climbing are still unconfirmed.

The owner judged the whole pipeline "fundamentally wrong". The audit goes
through it stage by stage against AGLS and Godot's docs, with a number for
each stage.

1. **Retarget (root fault, fixed).** Godot's retargeting docs: with
   SkeletonProfileHumanoid, Fix Silhouette "should be enabled for A-pose
   models". The UE mannequin is A-pose. The man's import had it and the AGLS
   sets' imports didn't, so every clip played rotated by the A/T-pose
   difference.
   - `tools/audit/retarget_check.gd` (same frame on the AGLS skeleton and the
     man) measured arms 50°, shoulders 24°, feet 33°, spine 9-15°, mean 24°.
   - Now `tools/agls/godot_import.py` writes Fix Silhouette (threshold 1°)
     into every AGLS `.import`, and `man_body.glb.import` uses the same
     threshold. The mean is now 0.5° (neck 7.7°).
   - After changing imports, run `--import`, then
     `godot --headless --path . --script tools/agls/bone_frames.gd`.
2. **Unreal-rest data.** The rest fixer replaces the imported rests, so
   anything authored against Unreal's rest now uses
   `AglsLibrary.ue_rest(bone)`: the gun socket, the ik_hand fix, and the
   schema rest axes in `AglsPoseHistory`. It comes from `bone_frames.json`.
   - `tools/audit/raw_vs_import.gd` checks the import against the raw glTF:
     joints within 0.5 cm, and per-bone frame change constant (0.0° drift).
3. **Trajectory params.** The hero passed `{}` outside MOVE, so trajectory
   prediction raised a script error every frame (16,925 in one shooter
   test). It now always gets the CMC params, as UE's trajectory does.
4. **Modifier order.**
   - Before: Foot Placement ran before the rifle layering, and the ground
     fade bracket enclosed the overlay, so crawling (ground alpha 0)
     discarded the overlay.
   - Now `AglsMan.finish_stack()` sets AGLS's order in one place:
     blend stack → Orientation Warping → inertia → overlay → Foot Placement
     + leg IK → hand goals → post-inertia → VB grip → ContactIK.
     `tools/audit/stack_dump.tscn` prints it.
4b. **Crawl base pose was never in the data.** `MM_Crawling_BasePoses` was
   listed under the overlay folder's glob in `tools/agls/build.py`, but the
   file lives in `AnimsMM/Crawling/`. So crawling layered against the rest
   pose. The old order hid this, because the ground fade threw the overlay
   away while crawling.
   - Probe (`loco_probe -- script=stance layers posture`), while crawling,
     after the overlay: feet were 20 cm above the hips and the head 47 cm
     below. Now feet 0.3 cm and head +7 cm (blend stack alone: -0.2 / -0.4).
   - AGLS (`AGLS_PlayerAnimBP` BasePosesData): crawl base pose frame 0 by
     curve `UnmaskCrawlBasePose`, which the AK crawl poses carry at 1.
4c. **Anim curves were sampled at the wrong rate (fixed 2026-12-13).**
   Curve channels carry their own tick rate, often 240000/s while bones use
   30/s, and the exporter (`to_gltf.py`, `mm_data.py`) sampled every curve in
   the bone ticks. Most curves therefore read their first key all clip long.
   - After the rebuild, 1064 of 1096 MM clips changed: contact_l/r,
     enable_orientationwarping, phase, movedata_speed, weight_gait,
     disable_footik and weight_inair.
   - In the loose sets: the rifle Layering_Arm_R_Add, the climbing
     Enable_HandIK, FootLock, CMC-MovingOffsetScale and Extract_Root, and
     the traversal Retarget_Hand_*.
   - Bone channels never mix tick rates (262 clips sampled), so poses were
     unaffected.
   - Tests still pass (30/30, 27/27). Probe slide total 221.5 cm, against
     221.1 cm with the old curves.
   - The probe's slide rose from 190.6 cm earlier: aimed strafe 51.7 cm
     after IK against 35.8 cm before IK, aimed back-pedal 25.0 against 10.2.
     The rise came with the layer reorder (overlay now before Foot
     Placement, as in AGLS) and/or the BoyFootKeep removal. Look into it
     with the Foot Placement port.
   - Checked: the order is not the cause. With `-- audit_ik_first` (old
     order) the total is 238.3 cm.
   - `-- slidelog` shows the left foot "locked" (lock_l true, offset 6 cm)
     while standing idle (MM_Neutral_Stand_Idle_Loop, v = 0) after a stop,
     yet it drifts 25 cm in the world.
   - **Correction:** `AglsFootPlacement` already keeps `_ball_lock` in
     world space, so a component-space lock is not the cause.
   - During that idle the foot offset stays about 6 cm. So the lock target
     itself follows the foot: it is re-taken, or the mesh (offset root /
     steering catching up to the capsule) moves while the LegIK result
     never reaches the lock.
   - Measured (`-- slidelog`): during that idle the locked ball sits within
     1 cm of `_ball_lock`, so the lock holds. The probe measured the ankle,
     which swings about the ball by design (LockType PivotAroundBall).
   - The probe now measures the ball (toes bone). Total 216.5 cm.
   - The remaining big one is aimed strafe left, 66.6 cm. There the clip is
     MM_Relaxed_Run_Start at 2.1 m/s with contact = 1, but the foot's world
     speed is over the plant threshold, so Foot Placement rightly doesn't
     lock. The clip's planted foot moves against the capsule.
   - AGLS corrects that before Foot Placement with **Stride Warping**, which
     is in its graph (`AnimGraphNode_StrideWarping_*`, settings in
     `docs/agls_graphs`). The port doesn't have Stride Warping yet: it is
     the next node to port.
   - Stride Warping spec, decoded from AGLS_PlayerAnimBP: the node sits
     inside the MotionMatching node's blend stack graph, so it runs per
     blend-stack player.
     - Mode Graph; LocomotionSpeed bound to `SpeedC`.
     - StrideScaleModifier: clamp at the defaults (0..1), interp up 8,
       down 10.
     - AlphaScaleBiasClamp: interp 6 / 12.
     - Alpha = `Get_BlendStackStrideAlpha`: when
       CanUseStrideWarpingInBlendStack (true) and Grounded, it is
       1 - clamp(Disable_FootIK_L + Disable_FootIK_R, 0, 1).
     - Pelvis bone pelvis, IK foot root ik_foot_root; feet
       ik_foot_l/foot_l/thigh_l and ik_foot_r/foot_r/thigh_r.
     - Every other setting is at UE's defaults, including the pelvis
       pull-down solver (FIKFootPelvisPullDownSolver). Those defaults are
       not in the asset. Read them from Epic's Python API page for
       IKFootPelvisPullDownSolver; that fetch needs the owner's approval.
   - **Ported 2026-12-13: `AglsStrideWarp`** (game/agls/anim), placed after
     the blend stack and before Orientation Warping, as in AGLS's graph.
     - Feet move along the root-motion direction by (scale - 1) × their
       offset along it from the component origin.
     - Each leg is re-solved two-bone, knee kept in the FK plane, foot
       rotation kept.
     - Scale is clamped to ≤ 1, so strides only shorten and the pelvis
       pull-down has nothing to do. That is why it is not ported, and the
       solver defaults are not needed.
     - Runs once on the blended pose; UE runs it per blend-stack player.
     - bCompensateIKUsingFKThighRotation is not ported.
     - Probe slide total 216.5 → 164.8 cm (stop 24.8 → 5.8, tap back
       26.7 → 5.6, stop aimed 32.8 → 23.6). Tests 30/30, 27/27.
     - Aimed strafe left stays at 67 cm. There the capsule is faster than
       the clip (MM_Relaxed_Run_Start), and AGLS's clamp doesn't lengthen
       strides.
5. **BoyFootKeep removed** from the man. It flattened soles to the mesh bind,
   which patched (1); Foot Placement owns planted feet in AGLS.
6. **Still not AGLS (next):**
   - **Overlay graph, now decoded** (`tools/agls/study/pins.py` reads the
     EdGraph pins, `node_settings.py` reads each node's settings; the output
     is in `docs/agls_graphs/`). Port it node for node. The remaining
     overlay work is **Rifle Ready**:
     - Outer blend: crawl (curve `BasePose_Crawl`) between B and A below.
     - B (crawl): a blend by curve `MoveData_Speed` between the crawl poses
       at frame 2 (still) and frame 3 (moving).
     - A (stand and crouch): MultiWayBlend(BasePoseN, BasePoseCLF), plus
       `ALS_N_SecondaryMotion` × `SecondaryMotionMaskC`.
       - N: a blend by curve `Weight_Gait` between @0.08 s (walk) and
         @0.11 s (run). Cover variants are frames 19/20.
       - CLF: @0.24 s.
     - **Rifle Relaxed**: the outer crawl blend is the same.
       - Crawl: a blend by curve `MoveData_Speed` between t0 and @0.04 s.
       - Not crawling: a blend by `Weight_InAir` between the part below
         and @0.31 s (in air).
       - Below that: a blend by `GetBasePoseCLF` between the gait part and
         @0.21 s (crouch).
       - Gait part, by `Weight_Gait`:
         - 0 → t0 (cover → f16 + cover-idle additive; flashlight → f21)
         - 1 → @0.04 s (flashlight f22)
         - 2 → f9 + `Run_F_Arms` mesh-space additive × VelocityBlend.F (to 0.4)
         - 3 → f10 + sprint arms × 0.22
     - **Rifle Aiming** (ported 2026-12-13): the aim poses are 0.14/0.18 s
       by Weight_Gait, CLF 0.28 s, crawl 0.15/0.18 s.
       - The aim sweeps are **mesh-space rotation additives** against their
         own frame 15 (asset: AAT_RotationOffsetMeshSpace,
         ABPT_LocalAnimFrame 15). They are added over that pose with
         `_aim_additive` / `_apply_ms_additive`.
       - The old port played the sweep as the whole pose.
       - Still skipped: AiRecoilSlot, recoil and secondary-motion additives,
         and the wall-clipping additive (ClippingFrameTime).
       - The hand IK targets while aiming still come from the sweep's own
         ik bones. That matches the additive result when the base pose is
         the sweep's centre.
     - **Sniper Aim Crawl**: decoded, not ported.
     - **Ported 2026-12-13.** `AglsRifleLayer._slot_srcs` (RELAXED and READY)
       is these graphs node for node.
       - Each blend's FInputScaleBiasClamp is in `tick_alphas`.
       - The curves come from the blend stack (`AglsMan.base_pose_curves`).
       - Not ported yet: cover and flashlight variants, the arm additives
         inside Relaxed (the arm cycles stand in), and Ready's
         SecondaryMotion additive.
       - In AIR, Weight_InAir is set to 1: the man plays ALS jump clips,
         while AGLS plays its InAir MM databases.
   - **Overlay pose frames (old).** `F_RELAXED 0 / READY 2 / AIM 4 / crouched 6-8`
     are guesses. The overlay graph (`ALS_OverlayState_Rifle`, states Rifle
     Relaxed / Ready / Aiming) samples explicit frames 0, 9, 10, 13, 16, 17,
     19, 20, 21 and 22 of the 26-frame poses clip. Which node feeds which
     stance needs the graph pin wiring decoded.
   - **Decoded and waiting to be ported** (files in `docs/agls_graphs/`):
     - `AGLS_PlayerDefaultIK_Layer`: Foot Placement with the PlantSettings
       Select (DefaultSimple / Stops / WhenGroundMoving), LegIK,
       SlopeWarping, StrideWarping, the foot Control Rig, hand TwoBoneIK
       and LookAt.
     - `ALS_IK_Control_Crawl`: a Control Rig (`ALS_CrawlingFullBodyIK`),
       2 TwoBoneIK and CopyBone. Control Rig assets are RigVM; decoding them
       is the next study job.
     - `DLC_V3_Climbing`: AGLS climbing is a linked layer with its own state
       machines: 54 blend-space evaluators, 36 sequence evaluators,
       22 layered blends and 8 TwoBoneIK. The port plays montage clips
       through `clip_override` instead, which is a large structural
       deviation.
   - **Climbing port plan.** Not started; it waits for the owner.
     - `DLC_V3_Climbing`'s normal climbing state machine has these states:
       - Idle (AimAboveLedge sub-states)
       - MoveLeft/Right (BlendSpacePlayer)
       - JumpNextLedge1/2 (12 BlendSpaceEvaluators each, by direction)
       - CornerOuter / CornerInner (BlendSpaceEvaluator)
       - JumpBack
       - Turn180
       - SwingingIdle, plus a FreeHangBeam sub-machine
       - JumpWhenSwinging
       - NarrowFloorLocomotion
       - NF_DropToHandFrom
       - JumpToPickaxeClimb
     - Zipline and Pickaxe are separate machines.
     - The C++ component (already ported) drives the states and their
       evaluator times. The current port instead picks one clip per move
       (`clip_override` / `clip_time`), where AGLS blends a blend space by
       direction.
     - Steps:
       1. Decode the BlendSpace assets: sample points, clips, axes. **Done**:
          `docs/agls_graphs/climbing_blendspaces.txt` (31 blend spaces), from
          `tools/agls/study/blendspace.py`, which reads both asset formats.
          For example, Shimmy_Long_LUD is Stride (-1..0) × Down/Up (-1..1)
          over LH_D/LD/L/U/UL and Stride_30Frames. UE evaluates by grid
          (`bInterpolateUsingGrid`, GridSamples), so a Godot evaluator must
          reproduce that grid, not a nearest-clip pick.
       1b. **Runtime weights: done.**
          - `tools/agls/blendspaces.py /path/AGLS` exports axes, samples and
            UE's editor grid to `blendspaces.json` (gitignored).
          - `AglsBlendSpace.weights(x, y)` interpolates that grid
            bilinearly, as UE does with `bInterpolateUsingGrid`.
          - Grid order: UE5-format assets are Y-major and legacy ones are
            X-major. The exporter checks each asset's order against its
            samples.
          - `tools/audit/blend_space_check.gd`: 99 of 99 samples get their
            own clip at their own position.
          - Not done yet: the Stride clips that `tools/agls/build.py`
            excludes from agls_climb must be exported, and a pose writer must
            play weighted clips in place of `clip_override`.
       2. Decode each state's evaluator inputs (pins.py, node_settings.py).
          Started with MoveLeft/Right:
          - Blend-space players: X = ±|MoveDirectionWithStride_X| (minus
            for the left player); play rate NormalizedAnimPlayTime
            (defaults 1.1 / 1.4).
          - A BlendListByEnum on MovingDirection (0.2 s blends) picks left
            or right.
          - A TwoWayBlend whose alpha is a function of
            MoveDirectionWithStride_X mixes the idle sequence with
            left/right sequence players.
          - A BlendListByBool (0.3 / 0.22 s) picks between those two paths.
          - Inputs, from the AGLS climbing component Blueprint
            (`BP_DynamicClimbingComponent_v2::StartMoveLeft/Right`):
            MovementDirectionWithStride, AnimNormalizedFrameTime, and the
            capsule's TInterpTo speed (input axis, curve
            `CMC-MovingOffsetScale`, narrow-floor factor). Decompiled with
            kismet.py into `docs/agls_graphs/climb_StartMoveLeftRight.txt`.
            Port that function as written, in place of the current
            `shimmy_v` easing.
          - **First attempt reverted (2026-12-13).** A direct port of the
            formulas gives a braced right shimmy of about 0.32 m/s:
            - The target is ConstMovementL/R-Offset = 18 cm ahead of the
              capsule (`ChooseLedgeFindingTransformC(false)` = actor
              location).
            - The interp speed is InterpolatedMovementSpeed 6 × 0.3: the
              curve `CMC-MovingOffsetScale` is a constant 0.8 in
              MoveCycle_RH_R, which maps to 0.3.
            - But the move cycle at X = 1 and rate 1.2 travels its root
              0.9 m/s, so the hands would slide.
            - The cycles also carry `Extract_Root-Loc_X/Y/Z` curves. AGLS
              reads those through `HelpfulFunctionsBPLibrary` (line ~1974)
              and `Cpp_MatchedMontageComponent`, so part of the capsule
              motion is probably curve-driven.
            - Checked: `BP_DynamicClimbingComponent_v2` reads Extract_Root
              only in ChooseInterpolationMethod / ChooseInterpolationCurve
              (the action warps: jumps, corners, rope) and a few Start*
              functions. **Not in the shimmy.**
            - So in AGLS the braced right shimmy does move the capsule at
              about 0.32 m/s.
            - **Correction:** `CMC_HandsIK_Global` is NOT used in the shimmy.
              Its links are decoded: it caches Hand_L and hand_r, then a
              Branch on UseEffectorForHand_R runs one PBIK. That PBIK pulls
              one hand to "Hand L/R Effector" (hand rotation kept from the
              cache) and pins Pelvis, the other hand and Foot_L where the
              animation has them.
            - DLC_V3_Climbing feeds it TransitionHandIK_L/R in the
              JumpNextLedge states only (the hand that reaches for the next
              ledge).
            - So what keeps the shimmy hands from sliding (capsule
              0.32 m/s against 0.9 m/s of cycle travel) is still unexplained.
              Root lock or a misread curve are possible.
            - **This needs AGLS running in Unreal to settle.**
          - **Control Rig decode works.** `tools/agls/study/rigvm.py` reads
            the uncooked RigVM model: unit nodes, pins with defaults, links.
            Outputs are in `docs/agls_graphs/rig_*.txt`.
            - CMC_HandsIK_Global: 27 nodes; the core is 2 × "Full Body IK"
              (UE PBIK, root Pelvis).
            - ALS_CrawlingFullBodyIK: 148 nodes (curves, aim math, spring
              interp, a Full Body IK).
            - ALS_ControlRig_FootsIK: 381 nodes.
            - Still to do: link source/target pin paths (they print `?`;
              the property names differ) and sub-pin defaults (effector
              arrays).
            - **Owner decision (2026-12-13): port Epic's Full Body IK solver**
              (PBIK), fed with AGLS's rig settings. Do not use Godot's own IK
              modifiers for these rigs.
            - CMC_HandsIK_Global's two Full Body IK nodes (decoded sub-pins):
              - effectors Hand_L, Pelvis, hand_r and Foot_L (the second node
                orders them hand_r, Pelvis, Hand_L, Foot_L);
              - every effector: alpha 1, PinRotation 1, PullChainAlpha 1,
                ChainDepth 0;
              - Settings: Iterations 10, SubIterations 0, MaxAngle 30,
                OverRelaxation 1.3, MassMultiplier 1, GlobalPullChainAlpha 1,
                PrePullRoot all 1;
              - Root Pelvis; no BoneSettings, no ExcludedBones.
            - The effector targets come from the rig's Get Transform nodes
              via links. Decode the link paths next.
            - **Solver built: `AglsPBIK`** (game/agls/anim/agls_pbik.gd).
              - An algorithm port of PBIK's structure, not Epic's code:
                bodies per bone from root to effectors, mass from bone
                length, root pre-pull by the mean effector delta, effector
                pins, joint constraints as mass-weighted position-based
                distance constraints with OverRelaxation, rotations as the
                swing onto the solved direction, effector goal rotation.
              - `tools/audit/pbik_check.gd`, on the man with the
                CMC_HandsIK_Global set-up (right hand 15 cm away; Hips, left
                hand and left foot pinned; 10 iterations): reach 0.00 cm,
                pins 0.00 cm, worst bone-length change 0.54 cm (not fully
                converged in 10 iterations).
              - Not used yet. It is fed by TransitionHandIK_L/R in the
                climbing JumpNextLedge states.
              - Their computation is decoded (DLC_V3_Climbing EventGraph,
                UpdateHandsIK). For each side, TransitionHandIK_X =
                ConvertToComponentSpace(ConvertLedgeTransformToHandIK(
                LocalToWorld(TargetTransitionHandsIK_X,
                TargetTransitionHandsIK_Component), UpOffset =
                HandsConstOffsetZ, ForwardOffset = -4 (L) or
                HandRightOffsetF (R, -3))).
                - The targets are the next ledge's hand points, set by the
                  climbing component.
                - The rotation also drives ModifyBone nodes.
              - Decoded:
                - ConvertLedgeTransformToHandIK = location −
                  up × (UpOffset + RootOffset_Z) + forward × ForwardOffset +
                  right × RightOffsetVER, with the point's rotation.
                - UpdateHandsIK locals: HandsConstOffsetZ 7,
                  HandRightOffsetF −7.
                - ControlRig_0 / _1: AlphaInputType Curve `CMC-Hands_IK`,
                  AlphaScaleBiasClamp ClampMax 0.9. UseEffectorForHand_R
                  false / true by MovingDirection.
                - Only inside TransitionForShortDistance / PlayAnimWithIK
                  (the Short_Leap / Shimmy_Short clips, which carry the
                  curve).
              - **Wired in: `AglsHandsIK`** (game/agls/anim), placed after
                the blend stack / clip mix.
                - AglsClimbing sets the target ledge, the hand (the jump's
                  side) and alpha (the clip's CMC-Hands_IK) on every
                  `_jump_to` action.
                - RootOffset_Z is taken as 0.
              - Check (`tools/audit/hands_ik_check.tscn`, goal 12 cm off,
                alpha 0.9): hand ends 1.55 cm from the goal (ideal 1.2).
                Left hand moves 0.73 cm, left foot 0.08 cm, Hips 0.
              - `pbik_check` at full alpha: reach 1.26 cm, pinned left
                hand 1.20 cm, bone lengths exact.
                - The solver reconstructs FK-consistent rotations, so the
                  residual is PBD non-convergence at AGLS's 10 iterations.
              - The climb test's jumps pick Shimmy_Long clips (the long
                jump: no hand IK in AGLS), so it never fires there.
              - **Short/long/huge choice ported** from
                StartJumpNextLedge (decompiled) into `AglsClimbing._jump_to`.
                - JumpDirection = (map(relY, ±40 → ±1), map(relZ, ±65 → ±1)).
                - JumpLength = map(|relY, relZ| / 10, 0..12 → 0..1).
                - Short (JumpType) when: 0.2 < length < 0.8,
                  −20 < relZ < 70 cm, braced now and next,
                  |dir.x| > 0.2, and not near-vertical.
                - Huge when: (relZ < −80 and |relY| > 110), or (distance
                  over 148..152 cm, or over 140 cm one time in four, with
                  |dir.x| > 0.75 and |dir.y| < 0.35).
                - The clip pool is Short_Leap / Huge_Jump / Shimmy_Long to
                  match; the sequence time is × 0.9 when short.
              - The climb test now has wall C: two strips with a 0.5 m gap.
                From x 23.45 the leap right is short (JumpLength 0.6) and
                plays CMC_Climb_Short_Leap_Move_R.
                - The hand IK runs (alpha to 0.9).
                - The right hand starts 17-18 cm from AGLS's target; with the
                  IK it ends 1.7-2.8 cm away (`-- handsik_log`).
                - Climb tests 31/31.
          - Built and kept (inactive until a state sets sources):
            `AglsClipMix`, a weighted clip pose after the blend stack in
            `AglsMan.finish_stack`.
       3. Replace the per-move clip pick with the blend-space sample, state
          by state, each checked with climb_test and a still.
   - **Crawl IK: ported (2026-12-13).** `AglsCrawlIK`
     (game/agls/anim/agls_crawl_ik.gd) is AGLS's `ALS_IK_Control_Crawl`
     layer, the Control Rig `ALS_CrawlingFullBodyIK` node for node.
     - Decoded with `tools/agls/study/rigdump.py` (every RigVM graph, nested
       pins, links): docs/agls_graphs/rig_ALS_CrawlingFullBodyIK.txt. The
       virtual bones come from ALS_Mannequin_Skeleton's VirtualBones
       (e.g. VB ik_hand_r_ground = root -> hand_r, VB ik_hand_l_ground =
       root -> ik_hand_l, VB ik_foot_X_Offset = ik_foot_X).
     - Linking: AGLS_PlayerAnimBP `LinkSkeletalControlGraph` (Kismet)
       links ALS_IK_Control_Crawl while BasePose_Crawl > 0.5, else
       AGLS_PlayerDefaultIK_Layer. Instant swap; the springs restart.
     - Per limb (feet, hands, spine_03): TryFindBestBoneOffset (sphere
       trace from bone + up x OffsetUp to bone - up x OffsetDown; offset =
       signed |bone - hit| - BoneHeight - Clamp(|(bone - up x BoneHeight)
       to the root plane|, 0, 70)), ApplyInterpolationToIK (Spring
       Interpolate 3 Hz offset, 8 Hz normal, damping 1), then
       ProcessRelativeOffset (move down the root's up, tilt to the normal,
       weighted). Then one Full Body IK (root pelvis, 15 iterations,
       2 sub-iterations; feet chain depth 4).
     - Weights: feet 1 - Disable_FootIK_X; hands from Layering_Arm_X
       (Remap 0..0.25 -> 1..0) x (1 - DisableCrawlHandIK_X): with the
       rifle overlay the hands are 0 (Layering_Arm 1), so only feet and
       spine move; spine (FootAlpha_L + _R) / 2.
     - Stand-ins: ik_foot_X -> the foot (0.3-2.5 cm apart in all 33
       crawling clips), ik_hand_l -> LeftHand (1-4 cm);
       tools/audit/crawl_ik_bones.gd.
     - The UE graph uses the unsigned "Distance Between" for the plane
       term, so a bone lower than BoneHeight is lifted by twice the
       shortfall. Ported as decoded. It shows in the first frames of
       crawl-to-crouch (feet lifted 25-35 cm before the layer unlinks).
     - ContactIK stands down under it (`crawl_weight`).
     - Checks: shooter test (crawl IK linked, contact layer off, feet and
       spine on their goals within 0.1 cm, unlinked when up) 34/34;
       `loco_probe -- script=stance crawlik` prints per-step ground offsets
       and IK reach.
   - **AglsPBIK rebuilt as rigid bodies (2026-12-13).** The old solver was
     positional only; big pulls (crawl-to-crouch) folded the chest 85-90
     deg. Now each bone is a body with position and rotation, ball joints
     and effector pins solved as XPBD positional constraints (Müller et al.
     2020, the paper PBIK's source cites), pre-pull root, pull chain
     (ChainDepth), StrengthAlpha scales a pin, MaxAngle caps each turn.
     pbik_check: reach 2.3 cm, pins <= 1.1 cm, no stretch; climbing hand
     IK 18 cm -> 1.8 cm at alpha 0.9 (climb 31/31). Crawl-to-crouch now
     bends knees and hips (chest <= 7 deg) instead of the chest.
   - **Ledge grab from the ground: AGLS's traversal path (2026-12-18).**
     PrepareAndStartLedgeClimbing -> TryActivateTraversalForClimb (FrontLedge
     = the capsule target) -> TryActivateTraversalAction: the LedgeHold
     chooser row by speed, then MotionMatch over the montage
     (PSD_ClimbLedgeAction, built into mm/ by mm_data.py: its montages are
     MM_MA_* traversal montages) picks the start time inside the
     PoseSearchBranchIn window, and the montage plays with UE Motion
     Warping: tools/agls/montage_warps.py exports every montage's
     AnimNotifyState_MotionWarping windows (RootMotionModifier SkewWarp to
     FrontLedge, warp point bone `attach`) and DisableCollision windows to
     montage_warps.json (AGLS data, gitignored).
     - `_warped_step`: raw root motion outside the windows; inside, the step
       goes through the linear map taking the window's remaining root motion
       onto the vector to the target (scaled and skewed along it, the rest
       kept: UE's SkewWarp). In the ledge grabs `attach` ends on the
       root (0 at the window's end, checked 2026-12-22 on the full export), so
       the root itself lands on the target; the clip's root is still after
       its last window, so target = the hang transform. The traversals'
       `attach` does not (see "Traversal" 2026-12-22).
     - The capsule sweeps and slides (MOVE_Flying) except inside the
       DisableCollision window.
     - Applies to every clip with a montage (the mantles too).
       `motionwarp=off` gives the old scaled path for comparison.
     - Result (climb test, run-up grab from 0.7 m): starts at 0.37 s of
       Mid_Run, the capsule stops at the wall, lands exactly on the hang
       (0.000 m); hips/chest/head stay out (head 19 cm off); the feet step
       16 cm into the wall face (the old scaled path: 6 cm). Cause: the
       pose-matched start leaves ~1.1 m of run-in, the wall stops the
       capsule, and the skew keeps the forward part of the climb-up. AGLS
       triggers the grab within 60 cm too (TryCreateLedgeStructureC reach
       60), so UE should do the same; not verified in UE.
     - Checked: AGLS reads the clips' Distance_From_Ledge curve only for
       the BackLedge / BackFloor warp targets of vaults and hurdles
       (TryActivateTraversalAction), never for the start time: the start
       is the motion match alone, as ported. The montages also carry
       Enable_FootIK_L/R curves (not ported).
   - **Climbing feet: ported 2026-12-19 (AglsClimbFeetIK,
     game/agls/anim/agls_climb_feet_ik.gd, last modifier).**
     - Inputs: the playing climbing clip's curves (Enable_FootIK_L/R,
       BasePose_CMC_Climbing, CMC-NarrowFloorAlpha, CMC-CornerAlpha,
       BasePose_Ladder), read by AglsMan._climb_feet_inputs. Clips without
       Enable_FootIK + BasePose_CMC_Climbing leave it off.
     - Ported: ClimbingFootIK (C++; the floor-step branch never returns in
       AGLS because HitResult3Floor is never filled, so it is skipped),
       Climbing Foot IKTrace's reach clamp, SetFootOffsetsInClimbing
       (VInterpTo 15 down / 10), ManualProcessFootsIK_ForClimbing and
       FindOnlyIKPointInClimbing (ClimbFootsIK_Alpha), GetClimbingFootsIK_
       RigAlpha into the TwoWayBlend (FInterpTo 8 / 4), SetClimbProcessAlpha
       (clamp(BasePose_CMC_Climbing x (1 - NarrowFloor))), then a two-bone
       IK per leg onto foot + offset x Enable_FootIK_X.
     - Not ported: the rotation offsets (RInterpTo 30, ~0 on a vertical
       wall), the knee-target nudges and the rig's Full Body IK pass.
     - ContactIK's feet stand down by its weight (climb_feet_weight).
     - Result (climb_test walking grab): in the hang both ankles sit 19.5 cm
       off the face, as AGLS's target puts them (impact + normal x 19.5 cm).
       The -0.15 m in "the feet step to" is the run-in step before
       BasePose_CMC_Climbing rises (frames 2-6), so not this layer.
     - Debug: `-- climbfeet_log` prints CLIMBFEET lines.
   - **Zero-delta re-evaluation (found 2026-12-19, fixed).** The climbing
     clips are scrubbed (BoyModel._scrub -> AnimationPlayer.seek(t, true)),
     which re-evaluates the skeleton with delta 0, and that pass is the one
     shown. ContactIK, CrawlIK and the new climbing feet returned early on
     delta 0, so their output vanished from the final pose whenever a clip
     was scrubbed (all climbing). They now replay the frame's result
     (AglsPassCache). No other modifier in game/agls or game/shooter returns early on delta 0.
   - **Owner review 2026-12-20: climbing "ALL OF IT" wrong; rolls (rifle,
     getting up, distance/direction) and aimed turns (crouched, prone, feet
     sliding) wrong.** Work since:
     - AGLS demo ledge wall copied into the arena (`shooter.gd`
       LEDGE_WALL / LEDGE_HOLDS, south face) and filmed from AGLS's camera
       angle: `climb_reel -- only=wall` (`grabonly` for a hang still,
       `walldbg` for the ledge-finding steps). Side-by-side:
       AGLS_wall_side_by_side_v1.mp4.
     - DLC_V3_Climbing (NORMAL) Locomotion Idle decoded (pins.py with the
       state path as filter): braced = CMC_Climb_Hanging_Idle_Poses at 0.00
       s + CMC_Climb_Additive_Hang (AAT_RotationOffsetMeshSpace vs its frame
       0, alpha 0.8: bound to the ladder pose alpha, 0 -> 0.8); free hang =
       Poses at 0.53 s + Additive_FreeHang (rate 0.84). HandDirection blends
       (DirectionBlend_LH/RH + Reach additives) not ported yet. Ported:
       `AglsClipMix.ms_additives` + `AglsClimbing._idle_layer`
       (`climbidle=old` for the old loop). Visually close to the old loop.
     - JumpNextLedge1 decoded in part: the evaluators blend the Shimmy_Long /
       Short blend spaces at SmoothJumpDirection and NormalizedAnimPlayTime,
       with the Stride pose on the root by 0.2-0.3 x (1 - JumpLength). A
       straight-up jump samples CMC_Shimmy_Long_LH_U alone (what we play).
     - The slung rifle now rides UpperChest (set against its rest pose), so
       it follows the chest on the wall instead of hanging off the capsule.
     - `tools/agls/study/seq_settings.py`: an AnimSequence's additive type,
       ref pose and length.
     - Hand fit: our man's hands land 17.5 cm below AGLS's ledge in the hang
       pose; `fit_hands` lifts the body (AGLS IKs the hands instead:
       IdleHandIK_L/R ModifyBone + CMC_HandsIK_Global). Candidate fix.
     - North.glb (the owner's local hero) is not in this workspace;
       AglsMan.build now falls back to the original body when it won't load.
     - **Rolls (2026-12-20):** the roll's root step is now taken in the
       clip root's own frame (UE ExtractRootMotion: Inverse(Prev) * Curr),
       then turned by the actor. Run_B turns 180 deg mid-roll; it used to
       walk its path back on itself (0.75 m sideways), now 3.9 m back.
       `loco_probe -- script=roll rolllog` prints ROLL start/end lines.
     - **Aimed turns (2026-12-20):** TurnInPlaceWhenAiming decoded with
       kismet.py: the condition is |RotationAmount| / clamp(Grounded Slot
       montage weight, 0.05, 1) < 0.5 and not IsTurnInPlaceAimingC, which the
       TurnInPlaceRetrigger timer clears 0.6 / rate s after a trigger. The
       port waited for the whole montage to end (1.2 s), so during a camera
       turn the body lagged and the rifle dropped (aim past the layer's
       limits). Now a new turn can start over the last one's tail.
       `loco_probe -- script=aimturn` (steady 120 deg/s camera turns, camera
       above; `aimturnlog` prints AIMTURN lines).
     - **Aimed-turn root (2026-12-20):** a Grounded Slot montage's root turn
       is now weighted by its blend weight (the stack's root_dyaw), as UE
       blends montage root motion; the full turn during the 0.25 s blend-in
       swung the still-idle feet round. `montageroot=full` restores the old
       way. Probe DRIFT lines (summed frame-to-frame motion of planted balls;
       `driftlog` per frame): stand turn 56 -> 18 cm; crouch/crawl about the
       same. `topcam` renders the probe from a fixed camera above.
     - Owner 2026-12-20 (v2 videos): climbing hang, jumps and grab/climb-over
       still wrong; rolls rifle / getting up / back-roll camera wrong; aimed
       turns: standing right, crouched and prone feet still slide.
     - **Free-hang grab (2026-12-20, evening):** AGLS's
       PrepareAndStartLedgeClimbing passes HasBackLedge = the ledge's free
       hang to BP_TraversalActionsComponent.TryActivateTraversalForClimb,
       whose ObstacleDepth is then 1.1 (else -1 within 20 cm of the floor,
       0 in the air, 2.1 swimming). ALS_TraversalAnims' LedgeHold rows at
       depth 1..2 are the four FreeHangHold montages (Fall/JumpToLedgeHold
       _01 at Speed 0..0, _02 at 0..80), motion matched together in
       PSD_ClimbLedgeAction. The port's ground grab took the floor rows
       (FromGroundToLedge, a braced grab, knees to a wall that isn't there)
       for every ledge; now `_match_best` over the FreeHangHold rows
       (`fhgrab=old` = the old way). Air grabs too: PrepareAndStartLedgeClimbing
       tries the traversal component first (CanStartUsingTraversalComp: true,
       BlockLedgeHoldStartUsingMM is off in the CDO); the chooser's Speed is
       VSizeXY (cm/s), so a free hang caught at <= 80 cm/s takes the
       FreeHangHold rows and a braced ledge caught with no horizontal speed
       the SafeLand rows (0..0); anything else the component's own
       Fall_To_Climb clips as before (`airgrab=old`). Climb test: beam F (free hang, shimmy,
       let go) and the jump back across D-E. `tools/jumpback_reel.tscn`
       (`freehang` for the beam).
     - **Planted feet (2026-12-20, evening):** two layers were moving the
       feet after AGLS's FootPlacement + leg IK. (1) AglsContactIK (the old,
       invented correction layer) still pinned and stepped the feet while
       FootPlacement had them (`feet_on` only gated its height fixes): a
       crouched aim turn's planted ankle ended 3-12 cm off FootPlacement's
       target. It now leaves the feet alone then (`contactpin=on` = old).
       (2) UE's LegIK sets the foot to the IK foot transform, whose rotation
       FootPlacement leaves at the animated one; BoyLimbIK let the foot ride
       the shin, so the PivotAroundBall-pinned ball swung round the ankle.
       `BoyLimbIK.keep_end_rotation` (on for the man; `footrot=shin` = old).
       loco_probe DRIFT (planted balls, cm), old -> new: run start 28.8 ->
       7.2, stop 19.7 -> 7.2, turn in place 21.0 -> 5.7, aim turn stand 18.3
       -> 3.1, aim turn crouch 46.5 -> 5.9, settle crouch 43.9 -> 0.1;
       crawl turns unchanged (51: the crawl IK has the feet). anim_audit's
       "slide" measures the ankle, which PivotAroundBall swings by design
       (run baseline 4.0 -> 6.8 there).
     - **Climb over the top = AGLS's mantle (2026-12-20).** AGLS v2.0.2 has
       no Blueprint that plays CMC_Climb_To_Standing (nor
       MAM_M_Climb_LedgeHoldToStand). Space + W at a top runs
       BP_DynamicClimbingComponent_v2.CheckAndTryStartMantle:
       - ALS_Base_CharacterBP.PBPI_RunMantleCheck = CheckMantle (C++, ported
         as `AglsTraversal.check_mantle`) with the component's
         MantleTraceSettings (240/100/70/30/30 cm, 3 iterations), along the
         actor's forward. MantleHeight = top - feet: 1.5 m from a hang, so
         HighMantle (> 1.25 m; MOVE_None while climbing, never FallingCatch).
       - Then the top must be < 1.8 m above the feet; PBPI_RunMantleStart
         passes the capsule transform lowered by its half height (the top
         point, MakeRotFromX(into the face)) to MantleStart.
       - MantleStart: ALS_MantleAssetChooser row 1 -> MantleAsset_Falling
         -> MAM_Neutral_Mantle_2m (Default overlay: climbing switches the
         rifle overlay to Default). MotionMatch in its branch-in database
         PSD_TraversalAction, clamped to 0.1..0.45 s; play rate 1 clamped to
         1.2..1.35; SkewWarp (attach -> FrontLedge, two windows); the capsule
         ignores the top's collider while it plays; blend in 0.25 s; blend
         out in BP_NotifyState_MontageBlendOut 2.11..2.67 s "With Movement
         Input" (decoded), else 0.25 s before the end. The match reads the
         InteractionTransform the last traversal action left (MantleStart
         sets its own after matching), so it lands at 0.45 s.
       - `climbup=old` = the CMC_Climb_To_Standing port; `climblog` prints
         CLIMBLOG mantle lines.
       - **The owner's footage is AGLS v1.7.0** (title in his recording:
         "UNREAL ENGINE 5.7 - AGLS V1.7.0 | Retarget To UE5_Manny..."). There
         the climb up pops him onto the top in about 0.2 s and he walks off;
         v2.0.2's 2 m mantle pulls up as fast but then gets up from a crouch
         (stands about 1.4 s after the press). Video:
         AGLS_climb_over_top_v3.mp4. The private agls repo only has v2.0.2
         (one commit), so v1.7's quick climb cannot be read or ported.
         `climbup=old` is not it: filmed 2026-12-21 (jumpback_reel
         `climbover`), it is slower and his legs pass through the wall.
         v2.0.2 stays unless the owner gets the v1.7 files.
     - **Motion-matching export fixes (2026-12-20, `tools/agls/mm_data.py`).**
       - AGLS Blueprint feature channels were dropped: PSC_Traversal_Pos /
         _Head (ALS_PSS_Traversal, ALS_PSS_TraversalWithLedgeClimb, weights
         15/10 and 10/8) and PSC_PredictableJumpPosition (ALS_PSS_PredictedJump,
         the rolls). Their BP_GetWorldPosition / BP_GetWorldRotation return
         the anim instance's InteractionTransform (UE sets
         bUseBlueprintQueryOverride when a BP implements them). Exported now
         with `query: interaction`; the matcher builds them from
         ctx.interaction (`AglsAnimCore.interaction`, set by
         `AglsClimbing._set_interaction`: the ledge grab sets FrontLedge 90 cm
         down with MakeRotFromZ(forward) before matching, as
         TryActivateTraversalAction does). The grab and roll clips keep
         'attach' constant, so their start times do not move; the mantle's
         attach is animated.
       - Position channels honour ComponentStripping (cardinality 1/2/3).
       - A schema with DataPreprocessor None (ALS_PSS_PredictedJump: the
         rolls) is not normalized (weights only).
       - A database without a NormalizationSet is normalized alone (was:
         all such databases together).
       - Any montage in a database is searched as its sequence
         (`is_montage`); montages.json records `branch_db`, blend in/out and
         the blend-out condition. PSD_TraversalAction added.
       - `montage_warps.py`: MAM_* montages too, entries by montage name as
         well as by sequence, plus blend in/out and the blend-out window.
       - Rebuild order: montage_warps.py, mm_data.py, mm_runtime.py,
         `--import`. The private repo's `godot-export` branch (Codex setup)
         has it since 2026-12-20 (dc79cc7).
     - **PlayAdditiveJumpEnding (2026-12-20):** when a ledge jump's
       CMC_SoundsFX curve drops below -0.8 (the hands hit the ledge),
       CMC_Climb_JumpEndAdditive_R / _L (by the reaching hand) or _D (a jump
       back, or a jump mostly down) plays once as a mesh-space additive from
       0.1 s, fading in over 0.2 s and out over its last 0.25 s
       (`AglsClimbing._check_end_additive` / `_end_additive`; `jumpend=off`
       for the audit). `climbfeet=off` turns the climbing feet IK off.
     - `_start` showed the clip's first frame for one frame before a matched
       start time (clip_time 0); fixed. `AglsMan.clip_blend`: the blend
       into a scrubbed move (the mantle uses its montage's 0.25 s).
     - **Jumps between holds = AGLS's JumpNextLedge (2026-12-20).** Was one
       clip (the JUMPS entry whose root travel was nearest) scaled onto the
       target. Now `AglsClimbing._jump_to` / `_jnl_mix` / `_tick_jnl` port
       BP_DynamicClimbingComponent_v2.StartJumpNextLedge and the
       DLC_V3_Climbing JumpNextLedge1/2 states:
       - JumpDirection = (MapRangeClamped(rel Y, -40..40 cm), (rel Z,
         -65..65)); for JumpType (the short leap) X =
         MapRangeClamped(|rel Y|, 20..65 -> 0.3..1) x side. JumpLength =
         JumpLengthNotRound x (0.75 at 0.5 or less). MovementDirection by
         the sign of rel Y (random within 0.8 cm). PlayHugeJumps' 1-in-4 is
         RandomInteger(4) == 1 (was 1 in 5). SmoothJumpDirection =
         Vector2DInterpTo(.., JumpDirection, 12) every climbing tick; both
         persist between jumps (`jump_dir`, `smooth_jdir`).
       - Pose (AglsClipMix sources, every blend space at SmoothJumpDirection
         and NormalizedAnimPlayTime, samples phase-locked): TwoWayBlend by
         FreeHangBlendingAlpha (BlendingWithFreeHang 0/X/1-X/1 of
         CMC_BlendingWithFreeHangCurve, flat to 0.4, cubic step to 1 at 0.6,
         clamped 0.04..0.98) of A braced = short leap (Leap_Short_L/R) or
         LayeredBoneBlend(TwoWay by JumpLength of Shimmy_Short_*UD and
         Shimmy_Long_*UD / HugeJump_*UD, Stride_30Frames_NoCurves at 0 s
         weight 0.2..0) and B free hang = the same over Short and
         Long_FH, Stride_40Frames_FH 0.3..0. Curves blend with the bones,
         the stride layers add none (UseBasePose / no curves).
       - Capsule (ChooseInterpolationMethod b5 -> ExtractedTransformsInterpolation):
         blended Extract_Root-Loc X/Y/Z x MapRangeClamped(t, 0..0.05);
         forward by Y, right by X, up by Z in the start's frame; lerp to the
         target over 0.85..1; rotation Ease(EaseInOut 2) over 0.2..0.6.
       - Short leap hand IK only on the leap path: CMC-Hands_IK of the leap
         samples x the PlayAnimWithIK state's 0.15 s CubicInOut blend-in
         (the old code ran it on every jump clip with the curve).
       - The end additive reads the blended CMC_SoundsFX and
         SmoothJumpDirection. AglsClipMix leaves the Root bone alone (it is
         the player's root motion track). Audit: `climbjump=old`.
       - Data: blendspaces.json now also exports CMC_Climb_HugeJump_LUD/RUD
         (set at run time by SetJumpBlendSpaceLH/RH). The state machine:
         Conduit -> JumpNextLedge 0.1 s HermiteCubic in, 0.2 s out.
       - Video: AGLS_climb_jumps_v4.mp4 (AGLS v1.7 footage 153-175 s left).
     - **Hang pose: the Idle state's HandDirection (2026-12-20).** The hang
       now reaches where the player holds (W up, at a ledge end A/D):
       BP_DynamicClimbingComponent_v2 UpdateWhenClimbing eases HandDirection
       towards (Right, Forward) of the input at VInterpTo 6 (0 in an action
       or without input); DLC_V3_Climbing Idle blends by
       HandDirectionBlending (Ease EaseInOut 2 of |HandDirection|) from the
       Hanging_Idle_Poses frame to CMC_Climb_DirectionBlend_RH / _LH at
       HandDirection (BlendListByBool X > 0, 0.1 s) under
       CMC_Climb_Additive_Hang_Reach_RH / _LH (mesh space, 0.3, rate 0.9);
       free hang: a normalized MultiWayBlend of the Idle_Poses frames 0.53 /
       0.58 / 0.62-0.64 s by HandDirection. The jump-back preparation
       (UCpp_DynamicClimbingComponent::CheckCanJumpBackC's JumpBackPoseAlphaC,
       camera turned away + forward/back held + a wall behind, Vector2DInterpTo
       8): CMC_Climb_PrepareJumpBack_Poses at 0.24 s under Reach_RH 0.08, and
       Additive_Hang's alpha MapRange(X, 0.8..0.1). Branches with their own
       additives: `AglsClipMix.groups`. Audit: `climbhand=off`.
       Not ported: AimAboveLedgeStates (aiming while hanging), the
       DynamicClimbingSlot montages. climb_reel `hold`: the direction held
       0.8 s before each Space, as the AGLS video's player does.
     - **NormalClimbing's own layer (2026-12-20).** The climbing state
       (ClimbingLocomotion > NormalClimbing) wraps the (NORMAL) Locomotion
       machine in: ClimbAddtiveLayer slot (the jump-end additive) as a
       mesh-space additive at AddtiveAnimSlotAlpha (free hang 0; no action or
       past 0.65 of one: MapRangeClamped(HandIKAlpha_L + _R, 0..1 -> 0.1..0.8);
       ShortMove 0.6; else 0; FInterpTo 8), Inertialization,
       CMC_Climb_HeadPoseCorrect at 0.1 s (mesh-space additive, alpha 1),
       ModifyCurve BasePose_CMC_Climbing = 1, then the hand IK. Ported in
       `AglsClimbing._normal_climbing_post` (`climbpost=off` audit).
       - The climbing feet IK never ran in the hang: it needs
         BasePose_CMC_Climbing, which no hang/shimmy/jump clip carries (only
         the grab montages). Now `AglsMan.climb_curves` feeds it: base pose 1,
         Enable_FootIK_L/R 1 in Idle and MoveLeft/Right (their ModifyCurve),
         the jump's blended curves, a move clip's own.
       - Hand IK (`AglsClimbHandsIK`, after inertia): ModifyBone ik_hand_X
         to IdleHandIK_X and TwoBoneIK per arm (elbow keeps its plane, no
         stretch, the hand keeps its rotation), alpha HandIKAlpha_X = the
         pose's Enable_HandIK_X (0 in MoveLeft/Right and in the short leap's
         PlayAnimWithIK) while the goals' middle is within 80 cm of the
         capsule centre, FInterpTo 10. IdleHandIK_X (UpdateHandsIK) = the IK
         ledge's X point - HandsConstOffsetZ (Lerp(7, 10,
         FreeHangSmoothBlend) cm) + its forward x (-4 cm left, Lerp(-7, -3)
         right). IK ledge (TryCreateLedgeForHandsIK): the ledge held, in a
         move TLerp towards the new ledge from 0.15 to 0.3 of its time, then
         TInterpTo 6. Out of reach the goals are the hands themselves.
         `climbhandik=off` audit, `climbhands_log` prints goal errors.
       - `fit_hands` now lifts the body only to where the IK puts the hands
         (the IK goals' height, read from the hands before the IK:
         `AglsClimbHandsIK.pre_ik`), not 2 cm over the ledge: fit 0.15 ->
         0.06 m on the 3 m wall. `climbfit=old` restores it.
     - **Shimmy = AGLS's ShortMove (2026-12-20).** Was the MoveCycle clip at
       a play rate tied to an eased input speed, the body moved at that
       speed. AGLS v2.0.2 (`AglsClimbing._shimmy`, `climbshimmy=old` audit):
       every hang tick CheckLedgeWhenClimibing finds the ledge again 18 cm
       (ConstMovementL/R-Offset) along the right axis (UpdateLedgePerFrameC,
       slope scale (1, 0.4)); CheckCanMovingLeftOrRight (|right| > 0.5,
       |forward| < 0.4, a 12 cm capsule sweep that way clear);
       StartMoveLeft/Right TInterpTo's the capsule onto that target at 6 x
       clamp(|AxisValuesInterp.Y| x 1.2, 0.25, 1) x MapRangeClamped(the
       pose's CMC-MovingOffsetScale, 0.8..1 -> 0.3..1) (so the body moves
       with the hands' steps), and sets MovementDirectionWithStride and
       AnimNormalizedFrameTime (the cycle's play rate: 2 -> 1.2 as the input
       eases in; AxisValuesInterp = FInterpTo 12). The MoveLeft/Right state:
       braced, blend space players CMC_Climb_Short_MoveCycle_L / _R at
       (-|X| / |X|, Y) of MovementDirectionWithStride (the stride pose at X
       0), at that rate; free hang, Stride_40Frames_FH against
       MoveCycle_FH_LH_L / FH_RH_R by |X|. Corners: checked when holding
       sideways and not moving (the ledge ahead gone or the way blocked).
     - **Corners and the jump back = AGLS's (2026-12-20).** Were one clip
       each, travel-scaled with a turn fraction. Now (`_start_corner` /
       `_tick_corner`, `_start_jump_back` / `_tick_jump_back`; audits
       `climbcorner=old`, `climbjumpback=old`): the capsule by
       ChooseInterpolationMethod's branches through
       ExtractedTransformsInterpolation: outer corner with
       CMC_CornerOuterCurve (X, Y, Z) and CMC_RotationBlendingCurvesP2.Y,
       TLerp'd by FreeHangAlpha (FInterpTo 8) to the free-hang version
       (CMC_CornerOuterFH_Curve Y, X, Z, rotation X); inner corner
       CMC_CornerInnerCurve (Y, X, Z), rotation P2.X, location alpha P2.Z;
       jump back with the pose's Extract_Root curves, Rot_Yaw for the turn
       (through the target's yaw +90, the 180 variant) and a location alpha
       of time^8. Poses: CornerOuter / CornerInner sample
       CMC_Corner_Animations at (+-0.7, -1 / +1) (70 % the corner clip, 30 %
       the stride pose; free hang CMC_Corner_FH_Animations at (+-1, -1));
       JumpBack samples CMC_Climb_Jump_Back at 0 / 0.75 / 0.5 / 0.25 by
       JumpBackType (free now / next). StartJumpBack's JumpBackDuration
       (1.1, 1.7, 2.5, 2.54) replaces the clip length. Curve assets:
       `tools/agls/curve_assets.py` -> curve_assets.json (gitignored),
       `AglsCurveAsset` evaluates them as FRichCurve (linear, constant,
       cubic Bezier). The jump back has no test (no facing walls in the
       arena).
     - The probe's SLIDE metric over-counts (it keeps the first contact
       point across lock changes); judge turns by video.
     - The shooter test's scripted fight is flaky (died once, cleared twice
       on the same code).
   - **Rolls and the rifle (decoded 2026-12-19, not changed).** The roll
     montages (MMAM_Neutral_Roll_*) play in slot BaseLayer-LowerPriority,
     which AGLS_PlayerAnimBP has in BaseLayerGroup, before LayerBlending
     (slots Pelvis/Curves/Arm R/Head/Arm L/Spine/Legs) and the overlay. The
     roll clips carry no Layering_* curves (only Disable_FootIK_L/R). So in
     AGLS the rifle overlay stays layered over the roll and the rifle stays
     in his hands. Ours slings the rifle and fades the rifle layers out for
     ROLL (shooter_hero `acting`), an invention from 10 Dec. **Reverted
     2026-12-19:** only CLIMB slings the rifle now (`slung`); a roll keeps
     the rifle layers. Test: shooter_test `_roll` (rifle on the hand socket
     through the roll). Reel: `loco_probe -- script=roll`. Slot list: tools/agls/study/slots.py <AnimBP.uasset> (AnimGraphNode_Slot
     Node.SlotName via read_tags).
   - **Climbing feet (decoding notes, kept):** FootsIK_ClimbingMode, the
     linked layer in AGLS_PlayerDefaultIK_Layer.Locomotion_ControlIK. It
     runs the Control Rig ALS_ControlRig_FootsIK (alpha 1 - BasePose_Ladder;
     Foot_L/R_Curve Enable_FootIK_L/R, which the ledge-grab montages carry)
     after ModifyBone nodes on VB ik_foot_X_Offset (additive, world space,
     weight Enable_FootIK_X) and VB ik_knee_target_X (±20, ±30 cm, bone
     space), blended in by ClimbFootsIK_Alpha (FInterpTo toward a bool from
     wall traces per foot: ik_foot_X, root, TraceRightOffsetScale ∓6, Trace Up
     Offset 2; interp 8 up / 4 down). Decoded rig:
     docs/agls_graphs/rig_ALS_ControlRig_FootsIK.txt. Its
     ProcessClimbFootsIK function is empty (Entry/Return only): the wall
     placement comes from the layer's ModifyBone offsets fed by the event
     graph's traces, then the rig's ProcessDefaultFootsIK / two-bone IK /
     Full Body IK. Porting this would replace ContactIK's braced feet and
     should keep the feet out of the wall in the run-up grab.
     - Decoded chain (Kismet: docs/agls_graphs/climb_feet_layer_kismet.txt,
       climb_foot_iktrace_kismet.txt):
       - ManualProcessFootsIK_ForClimbing runs while BasePose_CMC_Climbing
         >= 0.4 and CMC-NarrowFloorAlpha <= 0.8. Per foot it calls
         SetFootOffsetsInClimbing(Enable_FootIK_X, ik_foot_X, root,
         TraceRightOffsetScale 6 / -6, Trace Up Offset 6 / 2).
       - When Enable_FootIK_X > 0 the trace origin is (foot x, foot y,
         root z + 35 - Trace Up Offset).
       - Functions_Library_01 "Climbing Foot IKTrace" (radius 18,
         TraceLength (8, 46), or (-10, 55) on a rope swing; foot ground
         offset 15 for the right foot, 24 for the left) calls the C++
         UHelpfulFunctionsBPLibrary::ClimbingFootIK. Its source is in the
         AGLS repo, Plugins/HelpfulFunctions/.../HelpfulFunctionsBPLibrary.cpp:
         a sphere trace, then line traces either side of the impact; it
         accepts a wall (normal . dir < -0.65) or a floor step. Then
         K2_TwoBoneIK (thigh, calf, foot; joint target = foot + normal x 20;
         no stretch) gives the reachable end.
       - Target offset = (impact + normal x 6 + normal x 13.5 + up(normal)
         x 13.5) - (origin + Z x 13.5). It is approached by VInterpTo, 15 up
         and 10 down; the rotation offset comes from the normal, by
         RInterpTo 30.
       - ClimbFootsIK_Alpha = FInterpTo_Constant(toward both feet detected,
         Lerp(10, 0.2, CMC-CornerAlpha)) while Enable_FootIK_L + _R > 0.6.
         The rig alpha is Lerp(it, 0, BasePose_Ladder).
       - Anim graph: ModifyBone additive world offset on VB
         ik_foot_X_Offset, knee targets ±(20, 30) cm. Then
         ALS_ControlRig_FootsIK: two-bone IK per leg onto the VBs and a
         Full Body IK. Then the TwoWayBlend with the no-IK pose (interp
         8 up / 4 down).
   - **Review reels (2026-12-18/19), all against the owner's recording of
     Jakub's AGLS v1.7 video:** AGLS_crawl_IK_side_by_side.mp4,
     AGLS_climbing_side_by_side.mp4 (loco: `climb_reel -- only=climb
     behind`), AGLS_aim_turns_rolls_side_by_side.mp4 (`loco_probe --
     script=aim`). Awaiting the owner's verdict on climbing, aimed turns
     and rolls.
   - **ContactIK.** Invented, still used outside the crawl. AGLS's
     climbing layer `DLC_V3_Climbing` does that job when hanging.
   - **PostInertia and PoseFade.** Invented. UE requests inertialization on
     its blend nodes.
   - **RifleHands.** Re-measured after (1). The FK hands are a mean of
     8.8 cm (right) and 12.7 cm (left) from the hand goals.
     - Source: `loco_probe -- script=stance` prints a `HANDGOALS` line.
     - So the layer still does real work. It plays the part of UE's IK
       Retargeter hand goals (`Retarget_Hand_X_BlendToSource`), for the
       man's different arm proportions.
     - Its goal frame (UpperChest-relative, scaled by arm length), the
       walk-sway term and the pole vectors are my choices, not AGLS's.
       Check them against UE's IK Retargeter docs (goal scaling by height
       ratio, relative to root).
   - **Per-layer pose change.** `tools/loco_probe.tscn -- script=stance
     layers` prints each modifier's pose change.

## 4. Architecture (what exists)

**Character: `game/shooter/agls_man.gd` (`AglsMan extends BoyModel`).**
It keeps BoyModel's interface (`clip_override`, `clip_time`, `_play`,
`_scrub`, `_plant`, `foot_keep`), so the hero, raiders, climbing and rifle
code drive it unchanged.

- **Rig and parts.** The body is `game/art/third_party/vitruvian/man_body.glb`,
  retargeted to the humanoid profile via the BoneMap in its `.import`. The
  head and hair ride the Head bone using the skin's bind pose.
- **Locomotion: AGLS motion matching (`AglsMotionMatching`,
  `game/shooter/agls_motion_matching.gd`, driven by `AglsMan._matched`).**
  Standing idle, walk and run. Details in §4a. `_locomote` (below) is now
  only the fallback when `agls_mm` isn't built, and sprint still uses
  `ALS_N_Sprint_F`.
- **Old locomotion (`_locomote`).** Picks the AGLS motion-matching loop
  (`agls_loco/MM_Neutral_{Walk,Run}_Loop_{F,FL,FR,LL,RR,B,BL,BR}`) nearest the
  travel direction, with hysteresis. Each loop's direction and speed are
  measured from its root track, and the loop plays at the rate that matches
  ground speed.
- **Other states.** Idle is `MM_Neutral_Stand_Idle_Loop`. Sprint is
  `ALS_N_Sprint_F`. Jump, fall and land are `ALS_N_Jump*`, `FallLoop` and
  `Land_*`. Clip changes are smoothed with `inertia.transition()`.

**§4a Motion matching (the port, 2026-12-10).**

- Databases: the ones the AGLS player collects (`PSAMC_PlayerLocomotion` ->
  `PSDC_Player_Standing_NormalWalk/_NormalRun`, `NoMovement/`), read from
  each `PSD_*`'s imports by `tools/agls/mm_build.py`, grouped: idle, turn,
  {walk,run}_{start,loop,stop,pivot,gait}. Spins, lands and
  from-traversal DBs are not used yet.
- Features: AGLS's schemas decoded from `Data/PoseSearch/ALS_PSS_*`:
  trajectory at -0.05/0/0.35/0.7/1.0 s (position + facing), foot_l rel.
  foot_r, both feet's velocity (w 0.3), pelvis heading (w 0.1; Stop 0.3).
  Stop schema weights the trajectory 5x. Normalized per channel over all
  DBs. The trajectory sample *flags* weren't decoded (assumed position +
  facing).
- Database choice: `AGLS_Player_AnimInstanceCore`'s predicates and
  thresholds (GetIsStarting/Stoping/Pivoting, turn in place >= 50 deg).
  A playing start/pivot may continue after its predicate lets go (UE's
  continuing pose, bias 0.85); a stop keeps its gait; gait-transition clips
  only within 0.5 s of a gait change.
- Search every 0.1 s, every other frame then the best's neighbours, with
  early exit. About 2 ms mean, 17 ms worst per search (`tools/loco_probe`).
  A stop or turn in place plays out (no search) until the player moves again.
- Aiming leaves out the clips that turn the whole body (`Reface`, `_Turn_`).
- Trajectory prediction: the owner's own movement simulated (velocity moved
  to `want_vel` at `accel`, as UE's CharacterTrajectory simulates the CMC).
  The hero and raiders pass `want_vel`, `want_yaw`, `aiming` and `accel` in
  their animate info. Holden's spring is the fallback (`accel` 0). AGLS's
  stop clips run at 5 m/s, then brake to 0 in ~0.3 s (about 17 m/s^2), which
  matches the hero's 18 m/s^2 braking; the spring predicted a 1.6 m glide
  and picked stops out of step with the feet.
- `_want_yaw`: the hero's desired facing is the input direction (aiming: the
  camera). It used to be overwritten with the current velocity, which kept
  the 180 deg reversal on a no-turn strafe pivot (Pivot_F_B) instead of
  Run_Turn_180.
- Offset Root Bone, both halves:
  - Rotation: the visual root keeps its yaw while the capsule turns, the
    clip's root rotation turns it, and it springs back to the capsule
    (half-life 0.1 s, AGLS; cap 135 deg). Applied as `AglsMan.rotation.y`.
    On a ~180 deg reversal the hero's capsule turns the way the playing
    clip turns (`upcoming_yaw`), else the body ended 90 deg off.
  - Translation: the clip's root motion moves the body, springing back to
    the capsule (half-life 0.3 s moving / 0.1 s stopped, AGLS; cap 0.45 m,
    0.15 m while aiming).
    `_clamp_offset` stops it a body's width short of walls (it went into
    the cover wall and lost the scripted fight). It's exposed as `mm_offset`,
    and the owner adds it to model.position: the man must not write its own
    position, because climbing reads `model.position` back (that broke the
    hang IK: 440 frames in walls).
- Play rate: loops, gait transitions and pivots play at capsule speed /
  the clip's root speed at that moment, clamped to 0.85-1.15 (AGLS).
- Orientation Warping (`AglsOrientationWarp`, right after BoyInertia):
  AGLS's settings (§4b). The model feeds it the clip's root direction
  against the capsule's velocity; `-- warp=off` disables it.
- Foot locking: while matching, `BoyFootPlant.contact_curve` comes from the
  clip's FootSpeed_L/R curves (planted under 60 cm/s, released over 90:
  AGLS FootPlacement's threshold), else from foot height. (A first version
  used contact_l/r, which are 0 in the loops: locking was off there.)
- Debug: `tools/loco_probe.tscn -- trace=a-b` (per frame), `-- explain`
  (best candidates per clip, trajectory and pose costs apart).
  `anim_audit -- mm=off` audits without matching; `-- mmpos=off` audits
  without the translation offset.
- Godot strips a trailing `_Loop` from imported clip names:
  `AglsMotionMatching.anim_key()`.
- `tools/loco_probe.tscn` drives the hero through idle, start, run, 90 deg,
  180 deg, stop, turn, aimed strafe and stop, and logs every pick; with
  `--write-movie` it renders the video.

**Modifier stack on `skel` (order matters).** The final order is set in
`ShooterHero._ready`: rifle equip, then PostInertia, then
`model.finish_stack()`.

1. `BoyInertia` (clip-change inertialization)
2. `AglsRifleLayer` OVERLAY (inserted before the ground layer)
3. `BoyFootPlant` + `BoyLimbIK` (legs) + `BoyFootKeep`: the ground layer,
   bracketed by `PoseFade` (`_fade_ground`)
4. `AglsRifleLayer` HANDS (bracketed by `_fade_hands`)
5. `PostInertia` (a `BoyInertia` triggered when move, air or dead toggles)
6. `AglsRifleLayer` GRIP (named `RifleGrip`)
7. `AglsContactIK` (`ContactIK`, always last)

**`game/shooter/agls_rifle_layer.gd`, three phases.**

- **OVERLAY** is the port of AGLS's layer blending. (Corrected 2026-12-23: the
  source is the `LayerBlending` graph in AGLS_PlayerAnimBP,
  `docs/agls_graphs/LayerBlending.txt`. The C++ node `FJWAN_LayerBlendingLogic`
  it was first ported from is used by no player asset and differs in the arms.)
  - The base pose is turned into an additive against `agls_loco/ALS_N_Pose`,
    in body space and in local space.
  - That additive is laid over the AK overlay pose (`ALS_Props_Rifle_AK-47_Poses`)
    per region, with the clip's `Layering_*` curves from
    `agls_rifle_curves.json` via `AglsLibrary.curve_at`.
  - Frames: stand relaxed 0, ready 2, aim 4; crouched 6, 7, 8. This was
    inferred from pelvis height and the `Enable_SpineRotation` curve; it is
    **not** verified against AGLS's overlay AnimBP.
  - Aiming samples the generic `ALS_Props_Rifle_Aim_Sweep` by pitch, which
    is what AGLS's `UpdateAimingValues` computes the sweep time for.
  - ALS spine rotation (WRONG, fixed 2026-12-22, see "Arms follow the aim"): a quarter of the aim yaw on each of four bones,
    multiplied by `Enable_SpineRotation`.
  - **Hack, not AGLS:** `legs_weight` turns the overlay's legs and pelvis off
    while moving. Over the motion-matching loops they doubled the ready
    crouch into a lunge. AGLS weights the base pose with `BasePose_N` /
    `BasePose_CLF` from curves (see `UpdateLayeringValues` in
    `AGLS_Player_AnimInstanceCore.cpp`); port that, then remove the hack.
- **HANDS** works like AGLS's IK retargeter (`Retarget_Hand_X_BlendToSource`).
  Both hands are solved to the clip's `ik_hand_r` / `ik_hand_l`, taken
  relative to UpperChest and scaled to the man's arms. The AK rides the right
  hand on `hand_RifleSocket`.
- **GRIP** runs after inertialization. It re-seats the AK on the final right
  hand and solves the left wrist to `ik_hand_l` relative to `ik_hand_gun`
  from the same AK frames, weighted by `Enable_HandIK_L` and
  `ShooterHero.hands.left_ik`.

**`game/shooter/agls_contact_ik.gd`: the IK correction layer.** Its feet
handling:
- lifts soles out of the ground and sets hovering soles down;
- pins a still foot so it can't slide;
- turns a clip's foot slide into a 6 cm step;
- sets braced feet on the wall.

Its hands handling:
- puts the wrists on the ledge edge while hanging (depth always, height only
  near contact);
- pushes any limb out of solids.

Each limb is solved by two-bone IK in its own bend plane, capped at 98.5 % of
its reach, spring-smoothed and faded. Its inputs are set each frame by
`AglsMan.contact_frame(body, hang_ledge, braced)`.

**Climbing, traversal and cover** (`agls_climbing.gd`, `agls_ledges.gd`,
`agls_traversal.gd`, `agls_cover.gd`, `agls_trace.gd`) are ports of AGLS's
C++ (`Cpp_DynamicClimbingComponent`, `AGLS_AdvancedLedgesFinder`, traversal
and cover).
- Moves warp the clip's root motion to the ledge (`_start`, `_tick_action`).
- `fit_hands` raises the body so the hands meet the ledge, and brings it
  toward the wall (capped by face and braced-feet clearance).
- Only the climb-up uses its montage's real play rate (1.2x) and notify
  times. Read the others with `python3 tools/agls/ue4tags.py <montage.uasset>`.

**Extractor (`tools/agls/`).** `upkg.py` reads Unreal packages: the Control
Rig FK channels become bone tracks, and the scalar `*_CURVE_CONTROL`
channels become anim curves. `to_gltf.py` writes the `.glb` plus
`_curves.json`. `ue4tags.py` dumps tags from legacy-format assets such as
montages. Bone names match case-insensitively; a past bug dropped
`UpperArm_L`-style tracks and left 48 clips in T-pose.

## 4a-bis. Rewrite spec (study, 2026-12-10, supersedes parts of 4b)

**Read `docs/AGLS_GODOT_REWRITE_SPEC.md` first.** The owner wants AGLS rewritten
for Godot (university project). That doc holds:
- the full study: C++ plugin source, decoded chooser tables, Blueprint bytecode
  via `tools/agls/study/kismet.py`, schemas, presets, curves;
- the ranked list of mistakes in the current port;
- a UE→Godot mapping;
- a phased build plan.

Key corrections to 4b and to the port:
- the player preset is **Relaxed** (run 375 cm/s on the RelaxedRun databases);
- database selection is **AllResults** (union of matching rows);
- root rotation offset is **Accumulate + Steering**, and translation radius is **0**;
- MM blend time is **0.5 s** (player);
- the CMC friction model must be replicated.

Study tools live in `tools/agls/study/`.

**Rewrite progress (spec §6).**

*Phase 1, data: done 2026-12-10.*
- Command: `python3 tools/agls/mm_data.py /path/AGLS` (about 2.5 min), then `--import`.
- Inputs: all of `AnimsMM/` LFS-pulled, including RelaxedRun/Walk, InAir,
  OnStairs, Crouch and Crawling.
- Writes to gitignored `game/art/third_party/agls/mm/`:
  - `chooser.json`: 22 tables; every row's cells, AllResults.
  - `databases.json`: 124 databases with schema, tags, biases, normalization
    set and entries.
  - `schemas.json`: 14 schemas as sub-channels with offset, dims, weight and
    normalization key.
  - `features.bin` + `index.json`: 168k rows, already scaled by
    √weight / deviation, so cost = Σ(q − row)² + biases. Deviations are UE's
    NormalizationSet: per channel across every schema of the set
    (CanBeNormalizedWith: same class, cardinality and group or settings).
  - `pca.bin` + `runtime.json` (`python3 tools/agls/mm_runtime.py /path/AGLS`,
    1 s): 4-component PCA per database (UE's default PCAKDTree search), clip
    -> glb family, UE pelvis rest axes.
  - `curves.json`: lower-case curve names.
- Also writes `agls_mmdb_<family>.glb` (14 sets, 1,079 clips). The `ik_*` bone
  tracks survive the BoneMap retarget.
- Feature space: Godot body space of the clip root, metres, −Z forward.
  Velocities are central differences over ±1/60 s. Bone velocities are
  character space (root motion removed).
- Check: loop speeds read from the features equal the preset speeds exactly
  (walk 2.0/1.8/1.5, RelaxedRun 3.75, Run 5.0/3.5/3.0).
- Not yet used at runtime: the old `agls_mm_index.json` matcher still drives
  the animation until phase 4.

*Phase 2, movement: done 2026-12-10.*
- `game/agls/movement/agls_movement.gd` (`AglsMovement`) is a 1:1 port of:
  - MovementParamsControlComponent: gait, smoothed gait map, dynamic sprint,
    strafe speed map, orientation intent, direction state;
  - UE CMC `CalcVelocity` / `ApplyVelocityBraking` (friction turn,
    friction × 2 + constant braking, substeps, 10 cm/s snap,
    MinAnalogWalkSpeed 25);
  - orient-to-movement (constant RotationRate);
  - the BP grounded rotation: rate curve pairs by acceleration / aim yaw rate,
    looking/aiming two-stage interp, `LimitRotation(−100, 100, 20)`,
    `RotationAmount` turn in place.
- Test: `godot --headless --path . --script res://tools/agls_movement_test.gd`.
  28 checks pass against closed-form UE equations: run start 0.63 s, stop
  0.27 s / 0.37 m, 180° reversal 0.88 s, preset speeds, rotation rates,
  direction states.
- Wired into the hero (velocity and rotation) and the raiders (velocity only;
  their rotation waits for the AGLS AI port).
- The old matcher now predicts with `AglsMovement.step` (`sim_params`) and
  takes the movement gait (`gait_state`).
- (`turn_hint`, the temporary 180° hack, was removed in phase 5.)
- Gameplay change: AGLS speeds are run 3.75 (was 4.2), sprint 5.0 (was 6.2),
  and the aimed run is 3.6 m/s (was a 2.1 walk).
- Audit after phase 2:
  - body-sum 304.6 (290.2 before). The run baseline is 20 vs 15, because the
    old matcher still plays 2.0/5.0 m/s clips for a 3.75 m/s run; phase 4's
    RelaxedRun databases fix that.
  - Mantle 36 → 17, let-go 18 → 13.
  - shooter 30/30, climb 27/27.

*Phase 3, trajectory + predicates: done 2026-12-11.*
- `game/agls/anim/agls_trajectory.gd` (`AglsTrajectory`): the C++ generator
  (30-frame history, 25 x 0.05 s CMC ground prediction, 10-sample facing lerp
  from the capsule yaw), derived values and every BP/C++ predicate.
- Test `tools/agls_trajectory_test.gd`, 25/25.

*Phase 4, chooser + matcher + blend stack: done 2026-12-11.*
- `agls_mm_data.gd` (loads `mm/`), `agls_chooser.gd` (AllResults),
  `agls_motion_matcher.gd` (UE UpdateMotionMatchingState),
  `agls_blend_stack.gd` (SkeletonModifier3D, first in the stack),
  `agls_pose_history.gd`, `agls_anim_core.gd` (the AnimBP's MM path).
- Engine behaviour that mattered (each confirmed in UE docs):
  - pose channels use `InputQueryPose = UseContinuingPose` (the continuing
    pose's own row) — without it the blended pose made the matcher churn
    every 2-3 frames;
  - search mode PCAKDTree: 4 components, 200 neighbours, re-ranked by the
    full cost; about 1.2 ms per search, 4 ms worst;
  - normalization across schemas (see phase 1) — per-schema deviations made
    idle cost 2800 against 33 for a start, so idle never won.
- The hero sets `AglsMan.mm_v2 = true`; raiders keep the old matcher until
  the AI port. `-- mm2=off` falls back to the old matcher.
- Godot strips a trailing `_Loop` from imported names: `AglsBlendStack.anim_of`.

*Phase 5, offset root + steering + warping: done 2026-12-11.*
- `agls_offset_root.gd`: OffsetRootBone rotation Accumulate (radius 0) and
  both Steering nodes, all values from the AnimBP class defaults and
  bindings (spec §4.7, §7). `AglsMan` turns the model by the offset.
- Orientation warping (existing `AglsOrientationWarp`) now gets AGLS's alpha
  (`Enable_OrientationWarping` of the playing clip).
- Not ported: stride warping (needs IK foot targets; AGLS clamps its scale
  to ≤ 1); the foot plant covers planted feet.
- A target about 180° away is ambiguous for steering; it takes the way the
  playing clip turns (UE settles it by float rounding).

**Locomotion numbers (loco_probe, planted-foot slide, final pose):**
old matcher 284 cm (before-IK pose), phase 4 194 cm, phase 5 109 cm
(before IK 254 cm). Biggest left: start 29, aimed strafe 16, stop 18,
tap back 18. **The metric's floor is 9-17 cm per clip** (`tools/agls_slide_floor.gd`:
each clip played with the body moved by its own root motion, measured the
same way — the FootSpeed < 60 cm/s flag includes heel roll and lift-off), so
per-step values near 15-20 cm are not matching errors. Real excess at the
start: about 6 cm. Offset-root translation radius is 0 in the player AnimBP
(`MaxOffsetRootBoneTranslation` saved as 0 over the C++ 20; only read). anim_audit body-sum 255.5 (304.6 after phase 2). shooter 30/30,
climb 27/27.

**Owner confirmed walking/running 2026-12-11: "about 95% right", minor
things left (not listed yet).**

*Phase 6, layering + rifle overlay + hand IK: done 2026-12-11.*
- Rifle overlay state machine in `shooter_hero.gd` (`_rifle_overlay_state`),
  decoded from `ALS_OverlayState_Rifle`: Relaxed -> Aiming (rotation mode
  Aiming); Aiming -> Ready; Ready -> Relaxed after 3 s once Enable_Transition
  is 1 or speed > 10 cm/s, or at once when sprinting / in air. 0.2 s blends.
  The old "lunge" was Ready (knees bent ~30° from ALS_N_Pose) held while
  moving.
- `AglsRifleLayer`: both arm passes blend in mesh space (the C++ passes
  UseMeshSpaceRotation for the MS and LS masks alike). **WRONG, found
  2026-12-23**: that C++ node is not what the player uses; see "The arms" in the
  last chapter.
- Gun hold = AGLS's rig, owner's choice: the gun on the final right hand's
  hand_RifleSocket, the left hand IK'd onto the gun; the chest anchor and the
  6° chest straighten are gone. The right-hand target carries the layered
  hand's locomotion sway (AGLS retargets onto the layered source pose).
- **Temporary, not AGLS:** `legs_weight` fades the overlay's legs out with
  speed (aim stance knees ~35° from N; without FootPlacement's pelvis offset
  the planted feet slide). Remove in phase 7.
- Probe: hands on the gun (left off ≤ 10 cm briefly in the stop); slide 144 cm
  — the extra over phase 5 is the overlay stance changing under planted feet
  (relaxed -> aim at the strafe start 53 cm, ready -> relaxed while stopped
  27 cm). AGLS covers both with its transition anims and FootPlacement.

*Phase 7, FootPlacement: done 2026-12-12.*
- `game/agls/anim/agls_foot_placement.gd` (`AglsFootPlacement`, a
  `BoyFootPlant` subclass so leg IK / foot-keep / footsteps still work):
  UE FootPlacement with every value from `AGLS_PlayerDefaultIK_Layer` (plant
  60 / unalign 200 cm/s on footspeed curves, PivotAroundBall, unplant 20 cm or
  60°, replant x0.2, unplant spring 250; pelvis AllLegs, extension 0.5 / 0.2,
  horizontal cap 16 cm, heel lift 0.5, rebalancing 0.5, spring 200, max 250 cm).
  Semantics from Epic's FootPlacement settings docs; UE source not available,
  so the per-leg pelvis range is my reading of them.
- Only the hero uses it (`AglsMan` swaps it in when `mm_v2`).
- The temporary `legs_weight` fade is gone: the overlay's legs are AGLS's.
- Probe: slide 186 cm (144 with the fade). The extra is the overlay stance
  changing under planted feet — ready -> relaxed while standing (~28 cm, the
  foot unplants and springs to the new stance, as UE does) — and the aimed
  start (52 cm), which is the base layer: four start clips blending with
  the mesh 30° off the capsule, the averaged FootSpeed says planted while the
  foot travels (55 cm before IK already).
- Not ported: LegIK's own solver (BoyLimbIK still solves), SlopeWarping,
  floor/separation springs, the rifle's ToAiming transition anims.

*Next:* owner review of `AGLS_footplacement_phase7.mp4`; an Unreal reference
recording on the owner's laptop (needs the desktop app connected).

*Phase 8, crouch / crawl / roll / climb timing: done 2026-12-12 (142f618).*
Same process as walking: AGLS assets decoded (anim BP, character BPs,
choosers, montages), values ported, probe, tests, video.
- **Input** (IMC_GDCMotionMatching): Left Alt tap (released < 0.4 s) =
  IA_Crouch, hold 0.5 s = IA_Crawling. A press at a ledge's edge still drops
  onto it first. Jump while crouched stands up (ALS JumpAction). No roll,
  jump, cover or ledges from the crawl. The input handlers themselves sit in
  ALS_Base_CharacterBP's ubergraph, which `kismet.py` cannot decode (op ff):
  tap/hold behaviour is from the input mapping, the rest from the functions.
- **Crouch**: `movement.stance` CROUCH (presets already ported), capsule
  CrouchedHalfHeight 60 cm at once; uncrouch only if the standing capsule
  fits. Chooser context `CurrentStance` 1 -> PSD_Crouch_* databases.
- **Crawl** (MovementState 5): `AglsMovement.set_crawling` swaps in
  MovementPreset_Crawl (75 cm/s, aiming 20; MovementCurve_Crawling),
  rotation `update_crawl_rotation` (UpdateCrawlRotation: target -> last
  velocity yaw at 100 deg/s, actor RInterpTo 12; still + aiming:
  LimitRotation), capsule FInterpTo 40 cm at speed 4. CheckCanEndCrawl:
  if the standing or the crouched trace capsule fits, the crawl ends in
  **Crouching** (Stance = b1; AGLS only has crawl -> crouch get-up clips).
- **AnimBP** (`AglsAnimCore`): `MovementStateC`, `CurrentStance`,
  `LastMovementStateC` (the state just left, same frame), `bStanceTransition`
  (set on stance change or crawl enter/leave, cleared by a 0.2 s timer), and
  the whole Get_MMInterruptMode (crawl change, stance change,
  MovementGroundState = IsMovingC change, MovementState change, gait change
  unless Stops).
- **MM data**: older databases keep `AnimationAssets[].Sequence`
  (PSD_Crawl_Idle had 0 rows); PSD_Dense_Rolls added (montages searched as
  their MM_ sequence, one entry per clip); `mm/montages.json` holds each
  montage's notify windows (branch-in, warping, blend-out).
- **Rifle overlay**: no more frame-index lerps (0 -> 6 passed through other
  frames); every slot mixes weighted sources: stand / crouch AK frames by
  BasePose_CLF (GetBasePoseCLF: the curve, or the stance when no clip has
  it) and the AK crawl set (RifleDefinition_AK47 OverlayPosesPart02,
  `ALS_Crawl_Props_Rifle_AK-47_Poses`, same frame layout) + crawl aim sweep
  by BasePose_Crawl. Layering base pose ALS_N_Pose / ALS_CLF_Pose by
  BasePose_CLF (UpdateLayeringValues with MakeBasePoseAlphaFromState false;
  UnmaskCrawlBasePose = 1 keeps N/CLF while crawling).
- **Foot IK** off while crawling: GroundFootsAlpha (IK layer) =
  Lerp(clamp((1 - Disable_FootIK_L) + (1 - Disable_FootIK_R)), 0,
  BasePose_Ladder + BasePose_Crawl), on the plant's PoseFade.
- **Roll** (ALS_AnimMan_CharacterBP.GetRollAnimation ->
  AGLS_Player_RollMontagesResult -> TryPlayRollMontage): Velocity mode =
  forward roll; Looking / Aiming = the move axes against 9 vectors
  (tolerance 0.2) -> F FR FL R L B BR BL -> montages (L has LL and LR).
  Start clip and time by motion matching PSD_Dense_Rolls inside each
  montage's PoseSearchBranchIn window (`AglsMotionMatcher.branch_in`, no
  continuing pose). RootMotionModifier_SkewWarp is rotation only
  (bWarpTranslation false): the clip's travel (root 0.1 -> 0.3 s) turned
  onto the camera-relative input within the MotionWarping window. Hands back
  at BP_NotifyState_MontageBlendOut (1.08 s for the 2 s rolls) with 0.25 s.
  That notify (Content/Blueprints/AnimNotifies) switches on
  E_TraversalBlendOutCondition: the rolls leave it at 0 = Force Blend Out
  (1 with input, 2 falling, 3 no input, 4 accel > 20, 5 ALS move axes), so
  Montage_Stop(0.25) runs at the window's start whatever the input. The
  montages' BlendModeOut is the default Standard, BlendOut Linear (Stand_Idle
  Sinusoidal): a 0.25 s crossfade with the roll still playing under the
  returning locomotion. The port used to inertialize instead (halflife 0.25:
  the kneel lingered ~0.75 s); now `AglsMan.blend_out_montage` crossfades
  through the ClipMix groups (`montageout=inertia` = the old way).
  Overlay during the roll (2026-12-20): every MMAM_Neutral_Roll_* montage
  carries OverlayOverride_NotifyState (OverlayOverrideState 2 over
  [0.331, 1.167] s; Run_B [0.666, 1.503]). BPI_SetOverlayOverrideState sets
  the anim instance's OverlayOverrideStateC; ALS_OverlayState_Rifle's Loop
  state has a BlendListByInt on it (0.3 s blends: the pins and the compiled
  class default hold 0.3, 0.3, 0.3, 0; the graph node's own struct a stale
  0.1 x4): pose 2 is
  ALS_Props_Rifle_Poses at 0.31 s through a ModifyCurve that zeroes
  Layering_Arm_L_Add / _R_Add. With no arm additive (and Layering_Arm_X_LS 1)
  the arms hold the rifle to the chest and go round with it, and the pose has no
  Enable_HandIK_R (right arm FK, left hand on the gun). (Until 2026-12-23 this
  was read as arms held in component space.) Port: `AglsRifleLayer.override_state` / `_ovr_w` (AK-47 set's same
  frame), the hero sets it from the montage window; `rolloverride=off`.
  anim_audit `rolls_only`: run > roll > run body pops 33.7 -> 19.0 cm once
  the right arm was FK (the IK pole flipped upside down).
  Camera: AGLS's camera director (ST_CameraDirectorStates) picks rigs by
  RotationMode / Stance / Gait, never MovementAction, and a roll does not
  change the rotation mode: an aimed roll keeps GCR_Aiming_*. The port's
  camera pulled out to the normal view for the roll and back in after;
  it now stays on the aim view while aim is held (`rollcam=out`). AGLS's
  pivot (BCN_PivotInitialPosition) is the average of the mesh's head and
  root sockets (TLerp 0.75 to the actor when climbing), per-axis
  FInterpTo lag in the camera's yaw frame (BCN_PivotLagControl); the port's
  pivot is the capsule plus a stance height (not ported).
  Deviation: AGLS's back-left vector is a copy of back-right (-1, 1), so
  back-left would roll forward; corrected to (-1, -1).
- **Aimed feet, 2026-12-21** (three port bugs in the rifle overlay, found
  with a per-modifier dump of the planted ball during an aimed strafe):
  1. *IK feet.* UE's layer blending works on the whole pose, `ik_foot_l/_r`
     included: they come out at overlay + (base - ALS base pose) and stay on
     the ground, while the FK feet swing with the legs' mesh-space
     additives. Leg IK pulls the feet to the IK bones. The port has no
     ik_foot bones and took the FK feet: planted feet were 15-50 cm in the
     air in aimed movement, ~25 cm under the sand crouched.
     `AglsRifleLayer.ik_feet` now carries them, `AglsFootPlacement` reads
     them (UE's FInputPoseData keeps a separate FK transform; that the node's
     input foot is the IK bone is inferred from that and from AGLS's result,
     the engine source was not readable). Audit `feetik=fk`.
  2. *Hips.* `_overlay_pose` left the aim slot and the action out of the
     hips' position (9 cm too high for the aim legs). Audit `aimhips=old`.
  3. *Step sequences.* AGLS's pose sheets have Interpolation = Step and
     Constant curve keys: 0.18 s is frame 5, not 60/40 of frames 5 and 6
     (6 is the crouch pose: aimed movement sat 28 cm too low). All pose
     sheets the port uses go through `AglsLibrary.pose_time`
     (`STEP_CLIPS`); 88 AGLS sequences are Step, add any new one there.
     Audit `posestep=off`.
  4. *Cover.* The importer strips `_Loop` from clip names, so
     `AglsLibrary.curves` returned nothing for the cover loops: the low
     cover pose was layered against the standing base pose and Foot
     Placement was off (feet 11-23 cm up). The lookup now falls back to
     `<name>_Loop`; `AglsMan._cover_curves` gives the overlay and Foot
     Placement the cover clip's curves (raiders: the overlay only). Audit
     `coverfeet=off`. Not ported: the overlay's cover pose variants.
  5. *Rolls.* AGLS's foot IK runs in a roll wherever the clip's
     Disable_FootIK curves allow it (off from the take-off to the landing);
     the port had it off for the whole roll, so an aimed roll started with
     the feet 13-28 cm off AGLS's targets. `AglsMan.roll_seq` + the same
     clip-curve path as cover; the overlay also reads the roll's BasePose_N /
     Weight_Gait. The roll blends in over the montage's BlendIn (0.25 s, was
     0.1). Knee poles stay at the animated knees in a roll. Audit
     `rollfeet=off`.
  6. *Undrawn evaluations.* Scrubbing a clip (`anim.seek(t, true)` in a
     physics tick) makes Godot run the modifier stack there too with
     delta 0; `BoyInertia` stands aside then, so the pose lacks its offset.
     Stateful modifiers must ignore delta 0 (`AglsFootPlacement` locked a
     foot ~20 cm off there), and so must anything on `skeleton_updated`:
     the slung rifle's place was read from such a pass (`BoyInertia.last_dt`
     tells), a 67 cm one-frame rifle jump at the end of a climb up. The
     rifle on its way to the back now follows the chest being drawn
     (`rifle_to_rel`): anim_audit rifle, climb up 67 -> 10, drop to ledge
     15 -> 8, hurdle 16 -> 8 cm.
  - loco_probe script=aim, planted-ball drift: strafe left 52.9 -> 8.0,
    right 43.8 -> 29.6, back-pedal 49.4 -> 10.6 cm, crouch aim idle
    23.0 -> 0. New `LIFT` lines give the planted balls' height over the
    ground; shooter_test checks it (43 checks). Unaimed movement measures
    the same. `sidecam` renders the feet from the side.
  - The default script's "aimed strafe left" (153 cm) is mostly the
    ~167 deg turn into the aim it starts with, not the strafe.
- **Reversal foot twitch, 2026-12-21** (`AglsStrideWarp`). At the turnaround
  of a reversal the clip's root motion passes through 0. The port computed
  StrideScaleModifier's eased scale and then returned without warping under
  MinRootMotionSpeedThreshold (10 cm/s), so both feet jumped 10-16 cm out
  and back in one frame; the landing foot of a stop jumped 19 cm once. Now
  only the *target* goes to 1 there and the 8 / 10 interpolation eases it
  (Epic's API page recommends that interpolation with a threshold over 0;
  the source itself was not read). The direction is held under the
  threshold: the port's choice. Audit `stridesnap=old`. Probe:
  `loco_probe -- script=strafe` (each strafe from standing, both
  reversals), `ta= tb=` (per-frame feet; with `layers`, per modifier).
  - Drift, reversal left to right 42.3 -> 28.5 cm, right to left 26.7 both.
    From standing the two strafes drift about the same (24 / 27 cm): the
    earlier "right 29.6 vs left 8.0" compared a reversal with a start.
  - Known trade: a tap back right after a stop drifts 2 -> 13 cm, the
    planted foot letting go over five frames (it had snapped 19 cm before).
  - *Crawl.* Stopping a crawl drew the feet in under the body (hip to toe
    down to 17 cm) and, with the cut-off, threw them back 74-82 cm in one
    frame. The real cause: Get_BlendStackStrideAlpha is 0 unless Grounded
    (MovementState 1), and the port warped the crawl (5) too. Fixed in
    `AglsMan._matched_v2`; drift at the stop 201 -> 22 cm, feet stay 52+ cm
    out. Audit `crawlstride=on`; shooter_test "stopping a crawl leaves the
    feet out behind him". Found by looking at the frames, not the numbers.
  - *Getting up from the crawl* the right foot dropped 34 cm in one frame
    when the crawl IK layer unlinked. AGLS doesn't swap it instantly, as noted
    here before: both layers' GraphBlendOptions (Locomotion_ControlIK) say
    BlendInTime / BlendOutTime 0.2 s, and the DeadBlending node sits right
    after the layer. `AglsMan._crawl_inputs` now asks PostInertia for it
    (half-life 0.1 s). Largest step 34 -> 14 cm (the leg's swing). Audit
    `ikswap=cut`; shooter_test "getting up, no foot drops...": 19 -> 4 cm.
  - shooter_test `_reversal_feet` (47 checks now): spike 10.4 -> 4.8 cm at 30 fps.
- **Back roll, left foot, 2026-12-22.** `AglsFootPlacement` took
  Disable_FootIK_R (DisableLegCurveName) as a switch at 0.5; the clips ramp
  it over 4-6 frames, so it is an alpha. A foot held 30 cm off the clip
  jumped onto it in one frame (26 cm). Now the leg targets and the pelvis
  offset blend out by it. Audit `legdisable=switch`.
  - How to look for these: `loco_probe -- script=X drawn` prints one line per
    drawn frame. Use only passes with time elapsed (`inertia.last_dt > 0`):
    a scrubbed clip's physics-tick passes look like 10-25 cm judder and are
    never on screen. Scanned this way, 2026-12-22: rolls, aimed movement,
    crouch, crawl and running have no other one-frame body jump. The head
    moves ~25 cm in a frame when the test camera itself snaps 90 deg.
- **1 m mantle with the rifle in hand, 2026-12-22.** The port slung the
  rifle for every CLIMB; the left hand, IK'd to the gun, was dragged 20-36 cm
  in a frame as it swung to the back. In AGLS only BP_DynamicClimbingComponent_v2
  (PrepareAndStartLedgeClimbing, StartDropToLedge, pickaxe, zipline, beam)
  sets the overlay to Default; BP_TraversalActionsComponent never does. Its
  GetMatchedMantleAsset takes the montage by OverlayState: Rifle (5) ->
  MantleAssetData.RightHand = AGLS_N_Mantle_1m_RH (the left hand plants, the
  right carries the gun; it was a coin toss here).
  - The clip's Layering_* curves (0 .. -1) are added to the overlay's
    (`AglsRifleLayer.clip_curves`), and the hand IK stands down with
    Layering_Arm_X (`_arm_kept`). `ShooterHero._carry`. Audit `mantlesling=on`.
  - Pose curves blend with the pose (`AglsMan._blend_curves`): UE's
    DeadBlending / Inertialization do it for all but the filtered BasePose_*;
    Weight_Gait / MoveData_Speed cut when a stack player was dropped, a
    12 cm rifle hop after landing. Audit `curvecut=on`.
  - anim_audit, mantle: 20.6-36 -> 7.6 cm. climb_test +2 (47).
    Reel: `jumpback_reel -- mantle`.
  - *Not yet AGLS's:* the hurdle, vault and 2 m wall. They play ALSv2 clips
    whose montages nothing in v2.0.2 references; AGLS motion-matches the
    MM_Neutral_Traversal_Hurdle / Vault / Mantle clips (already in
    agls_traversal.glb, with Layering_* curves) through
    TryActivateTraversalAction. Still slung meanwhile. Next step.
- The owner's supervisor cleared AGLS for this educational project
  (2026-12-21). The public repo still gets no AGLS assets.
- **Catching a ledge in the air / letting go (2026-12-21).** AGLS searches
  for a ledge along the fall only while AxisValuesC != 0 (a direction held),
  so letting go just drops him. ExitLedgeClimbingFunction: the component's
  tick on OptimalizedTickDelta (0.06 s) and BlockLedgeHoldStartUsingMM for
  0.25 s (no traversal LedgeHold rows). The port caught ledges with no key
  held and hid that behind a 0.9 s block; both replaced. Audit
  `airgrab=free`. Climb test: no key falls past, the SafeLand rows, the
  drop. Still the port's own: no catch while rising over 1.5 m/s or in the
  first 0.12 s in the air (AGLS: any falling-mode velocity > 6 cm/s).
- **Climbing timing** (BP_DynamicClimbingComponent_v2, now LFS-pulled):
  moves play on normalized time over SequencePlayTime. Jump to next ledge
  1.05 x MapRange(extent across the wall cm/10 /12, 0.2..1 -> 0.65..1.15);
  corner 1.0 (inner x 0.8-0.9 random); drop to ledge 1.0; jump back clip x
  MapRange(dist/10, 5..18 -> 0.85..1.03) x 0.92. Air grab
  (PrepareAndStartLedgeClimbing, decoded after the kismet fixes):
  PrepareAnimType -> AnimsDurationList {0: 1.2, 1: 0.5, 2: 1.6, 3: 2.3,
  4: 0.8}; PlayHardLand = MapRange(|v|, 100..600 -> 0..1) > 0.75; HitWall =
  20 cm sphere trace 35 cm forward from the capsule target +10 cm; braced:
  hard 0 else 1; free hang: no wall 2, wall: hard 3 else 4. Type -> clip by
  length (Fall_To_Climb_01 1.17, _02 0.67, _04 1.67, _05 2.33, _03 0.8).
  Ground grab: TryActivateTraversalForClimb -> TryActivateTraversalAction
  (action 5) -> ALS_TraversalAnims LedgeHold rows; on the floor (depth -1)
  by speed 0-60 Stand, 60-250 Walk, 250+ Run cm/s (the motion-match among
  them is not ported: one clip per band). Not done: JumpType x 0.9.
- **kismet.py fixes**: the script locator took a false header (a zero run
  reading 'mem 0, ser 65536') in big functions, so every ubergraph failed
  ('op ff'); it now takes the real one. EX_SetSet / SetMap / SetConst /
  MapConst (0x39-0x40) added. ALS_Base_CharacterBP's ubergraph now decodes:
  the crouch handler is Standing -> Crouch(), Crouching -> UnCrouch() (as
  ported); ending the crawl also sets RotationMode Looking (not ported: the
  game picks the rotation mode from aiming every frame).
- **Lying on the back is unreachable in AGLS's player**: AGLS_PlayerAnimBP's
  BPI_StartLayingOnGround / BPI_StartLayingBackOnGround jump to empty code,
  EnableCrawlLayOnBack is never written, and nothing calls
  ALS_Base_CharacterBP.StartLayingBack. Nothing to port.
- **Phase 7 fix — plant settings**: the IK layer binds GetFootsPlantSettings:
  Stops {20 cm/s, PivotAroundBall, unplant 40 cm, replant x0.75, 60°, x0.2}
  while the database tags hold Pivots or Stops (SetCurrentlyUsePivotsDatabase),
  else DefaultSimple {60, PivotAroundBall, 25 cm, x0.25, 60°, x0.25}
  (WhenGroundMoving only on moving floors). Phase 7 had used the unused
  Default set. Standing probe 190.6 cm (187.5 before): stops better, turns
  hold a little longer before unplanting.
- **Prone** = AGLS's crawl. ALS_MovementState's value 6 "Prone" is declared
  but unused by the player (no chooser rows, no clips; the zombie C++ case is
  an empty break); value 5 (NewEnumerator6) is Crawl. Prone extras ported:
  **aimed turn in place** (AGLS_PlayerAnimBP.TurnInPlaceWhenAiming, run when
  not ShouldMoveC, not in cover): aiming with the aim > 42° off the visual
  root and |RotationAmount| < 0.5 -> ALS_TurnsInPlaceData by side,
  DeltaAngle |delta| + 30, stance / MovementState (stand 045/090/135 at
  80/145/180, crouch 045/090 at 75/180, crawl 045/090 at 70/180), rate
  MapRange(|aim yaw rate|, 150..500 -> 1.2..2.4). Played as a Grounded Slot
  montage in `AglsAnimCore` (`play_montage`: the stack runs it alone, its
  root yaw turns the capsule, matching resumes with the 0.25 s blend-out;
  EarlyBlendOut window + input stops it). Not ported: lying on the back
  (EnableCrawlLayOnBack / StartLayingBack: set from the undecodable
  ubergraphs; clips MM_Crawling_TurnOnBackWhenAim_* exist) — since decoded:
  unreachable in AGLS's player (see the kismet fixes below).
- Probe `loco_probe.tscn -- script=stance`: every database pick is AGLS's
  (crouch idle / starts / loops / turns / stops / TIP, crawl in / idle /
  loops / pivots / stops, crawl -> crouch out, crouch -> stand). Standing
  probe unchanged (187.5 cm total). Tests: shooter 30/30, climb 27/27.
- **Get-up from the crawl (fixed 2026-12-21).** LastMovementStateC was set a
  frame late. AGLS sets it in the same update: C++ UpdateMainStatesValues'
  last line, and the BP's UpdateMainStates too (its block at the top of the
  listing runs LAST: the push/goto sequence; an earlier note here misread
  it). Late, the first search out of the crawl had only PSD_Crouch_Idle,
  jumped to a crouch (cost 108) and entered the get-up clip 1.33 s in: feet
  26 cm under the sand. Now it plays from 0 (feet 1..12 cm over the sand,
  drift 136 -> 18 cm).
- Known: getting up *while moving* takes PSD_Crouch_Walk_Starts (cost 2.7
  against 9.3 for the moving get-up clips: that database's schema has no
  pelvis height), AGLS's own data; crawl "slide" numbers
  are the feet dragging by design.

## 4b. What AGLS actually does (study, 2026-12-10)

Read straight out of the AGLS assets with `tools/agls/upkg.py` (node
properties decoded from the AnimGraphNode exports; a helper like
`scratch/nodes.py` is a dozen lines over `read_tags`). Use this before
guessing.

**Where the logic is.**
- `Plugins/HelpfulFunctions/.../AGLS_AI_AnimInstanceBase.cpp` is the
  player AnimBP's logic rewritten in C++ for the AI. It's the most
  readable source for overlay poses, layering, foot IK, root offset,
  motion-matching blend/interrupt, steering, orientation-warping input.
- `CharacterAssets/MannequinSkeleton/AGLS_PlayerAnimBP.uasset` (main
  graph), `SeparatedGraphs/States/ALS_OverlayState_Rifle.uasset` (rifle
  overlay), `SeparatedGraphs/SkeletalControl/AGLS_PlayerDefaultIK_Layer.uasset`
  (hands/feet IK).
- `Blueprints/WeaponsSystem/GunsDefinition/RifleDefinition_AK47.uasset`
  (per-gun data: OverlayPosesPart01 = ALS_Props_Rifle_AK-47_Poses).

**Locomotion (player AnimBP).**
- MotionMatching node: HermiteCubic blend, PlayRate 0.85-1.15.
  Blend time 0.45 s (AI core Get_MMBlendTime). Interrupt only on
  moving/state/gait/stance change.
- OffsetRootBone: RotationHalfLife 0.1. Translation: interpolate,
  half-life 0.3 moving / 0.1 stopped (AI core).
- OrientationWarping: Graph mode, MaxRootMotionDeltaToCompensate 60 deg,
  LocomotionAngleDeltaThreshold 135, RotationInterpSpeed 8, spine
  bones spine_01..03. Input: lerp(last velocity, near-future velocity)
  by angular speed. Clips carry an Enable_OrientationWarping curve (1).
- Steering (x3), StrideWarping (x2, marked experimental), DeadBlending
  (ExtrapolationHalfLife 0.5), FootPlacement (plant speed threshold
  20-60 cm/s, unplant radius 20-40 cm, PivotAroundBall/LockRotation).
- Foot curves in the MM clips: FootSpeed_L/R (cm/s; some clips name
  them footspeed_l/r) are reliable. contact_l/r are not (all 0 in the
  loops, all 1 in some stops). FootLock_L/R are 0.

**Rifle (overlay + IK layer).**
- Poses: the gun's OverlayPosesPart01 (AK: ALS_Props_Rifle_AK-47_Poses).
  Frames: 0 relaxed, 2 ready, 4 aim (Enable_SpineRotation=1), 6/7/8
  crouched, 11 one-handed (Enable_HandIK_L=0).
  Layering_Arm_R_Add 0.4 (AK) / 0.5 (generic): the right arm keeps
  40-50 % of the locomotion's arm motion. Layering_Arm_*_LS 0 when
  aiming (mesh-space arms).
- Moving: ALS_Props_Rifle_Run_F_Arms (0.8 s) / Sprint_F_Arms (0.6 s) are
  played in the Locomotion sync group (AlwaysFollower). They are
  AAT_RotationOffsetMeshSpace additives (ref frame 0) with Left/Right
  sync markers (run 0.036/0.433, sprint 0.054/0.354). ik_hand_gun moves
  ~10 cm (run) / ~31 cm (sprint) through the cycle.
- ALS_N_SecondaryMotion (2.6 s, local-space additive, SecondaryMotion
  group), alphas 0.22-0.5. Breathing and shoulder sway: clavicles and
  upper arms up to 12 deg, spine_02 7, head 6.
- IK layer: CopyBone ik_hand_gun -> VB RHS_ik_hand_gun / VB LHS_ik_hand_gun
  (curve Set_VB_ToSource). TwoBoneIK hand_l -> VB RHS_ik_hand_l and
  hand_r -> VB LHS_ik_hand_r (bone space, rotation from effector, alphas
  SetAlphaHandIK_L/R). So in AGLS the gun rides the right hand, and each
  hand holds the other's relative placement from the pose. A FABRIK
  spine_01 -> hand_l ("Retargeting to UE5, better hands position").
- The owner asked for the stock anchored on the chest with the front
  steered by the hands (2026-12-10). That's what `_shouldered` does: the
  AGLS motion above (arm cycles, arm sway) drives the front, and the
  stock stays on the chest.

## 5. What is still bad (be honest with the owner about these)

0. **Phase 8 review (2026-12-13): the owner said the first stances/climb video
   was "bad".** Three real bugs were found frame by frame and fixed (bc29e39,
   9244604):
   - The crawl body was twisted onto its side. The rifle overlay was layered
     against the N/CLF base pose while crawling. AGLS uses
     `MM_Crawling_BasePoses` there (`AglsRifleLayer.BASE_POSE_CRAWL`, mixed by
     the `crawl` base-pose curve). Proven with an overlay-off render.
   - The camera snapped when aimed rolls started and ended. `_cam_aim` now
     eases (smoothstep, 4/s) and is 0 during CLIMB/ROLL.
   - **The earlier climb videos (`AGLS_climb_roll_phase8.mp4`,
     `AGLS_climb_grabs_v2.mp4`) showed no climbing.** `tools/climb_reel.gd`
     sent camera-relative input with the camera turned 31°, so he stopped
     2.6 m from the wall. `_run_to_wall` now steers along a world direction
     until a forward ray hits.
   - Current video: `AGLS_Godot_all_fixed.mp4` (crouch, crawl, rolls, aimed
     turns, climbing). **Not yet confirmed by the owner.**
   - Not verifiable here: the Unreal side-by-side. The owner's laptop was never
     reachable, and his Windows PC (desktop-lpq9ao2) has neither Unreal nor
     Godot installed.
   - Not ported: lying on the back while crawling (AGLS's player never reaches
     it; `EnableCrawlLayOnBack` is never set). Crawl-to-stand while moving
     follows AGLS's logic (crouch start) and has not been checked by eye.

1. **Locomotion: motion matching is in (§4a), tuned once against the audit.**
   anim_audit (`mm=off` -> on): body-sum 268.8 -> 290.2 cm (2026-12-10,
   after §4b's changes; run segment 19.5 -> 14.7, better than the loops).
   - Better with matching: cover in/out (pop 15.6 -> 2.3), aim in/out slide
     (14.2 -> 1.3).
   - Worse: run start pop (19.5 -> 29.1: real start clips instead of a loop),
     aimed side roll (22.3 -> 38.7: the roll ends into a sideways stop), and
     the mantle exit (slide 11 -> 46; mostly the stop clip's last step, whose
     lifted foot stays inside the audit's 1.2 cm "touching" band).
   - The aimed start's first 0.3 s picks a run start and a jog-to-walk
     transition (cost ~165) while `aim_w` ramps the speed down.
   - "Tap back then settle" doesn't produce a turn in place.
   - Sprint: AGLS has no sprint matching database; its sprint is the ALS
     sprint clip, which the man keeps.
2. **Rifle carry and aim** are the layering port only, and none of its
   details are verified against AGLS's AnimBP.
   - Fixed 2026-12-10, the "stabilized gimbal" look: aimed hand targets were
     all in component space, so the gun stood still (0.1 cm bob) while the
     chest bobbed 2.7 cm. Now the orientation stays in component space (ALS
     mesh-space arms) and the position rides the chest (`_want`). The probe
     prints `GUN` lines (chest bob vs gun bob per step).
   - Rifle held the owner's way (2026-12-10, `AglsRifleLayer._shouldered`):
     - The stock's end (`BUTT`) sits on the chest where AGLS's pose blend
       puts it (relative to UpperChest).
     - The front follows the animated support hand (`FRONT_SWAY` 0.6, the
       pre-IK left hand recorded in HANDS), or the aim point when aiming.
     - Both hands are then IK'd onto the gun. If the left can't reach, the
       gun comes back toward that shoulder; if the right can't, the gun
       slides to it.
     - Result: wrists on the gun 0.0 cm in every probe step (probe `HANDS`
       lines). Before, the gun hung off the right hand and swung with it.
     - The demo fight clears in 20.6 s, 26 shots (was 37.6 s, 46 shots).
   - Gun motion (2026-12-10, from §4b): running/sprinting, AGLS's
     Run_F_Arms / Sprint_F_Arms cycle moves the gun's front (`_arm_motion`,
     phase snapped to the feet at each plant by the sync markers: foot
     speed < 60 cm/s marks a plant). Walking, the right arm's overlay sway
     (`_walk_sway`, around its 0.45 s average). ALS_N_SecondaryMotion at
     0.35 over the torso (`_secondary`). The right hand lets go of the gun
     by the sling weight (it used to be yanked to the back on every roll).
   - `chest_straighten` (6 deg over Spine/Chest/UpperChest, HANDS phase): the
     owner asked for a straighter chest. Not aiming, the gun keeps AGLS's
     angle (the ready test needs > 20 deg off the line; it's 20.6).
   Unverified:
   - the frame map;
   - which base pose is used;
   - the arm local-space/body-space switch;
   - the `legs_weight` hack.

   The ready stance (knees bent, leaning) comes from frame 2. Confirm it
   matches AGLS in motion. The sprint shows a one-handed pose (frames where
   `Enable_HandIK_L` is 0).
3. **Climbing.** The hands still stop about 15 cm short of the ledge edge on
   some hangs (AGLS animated a mannequin with longer arms for its size). The
   grab-from-ground reach still pops (41 cm in the audit). Montage timing is
   ported only for the climb-up.
4. **IK correction layer.** It raised the audit's pop sum from 229 to
   268 cm; corrections switching on and off show up as pops. The mantle and
   the rolls still slide feet (the audit's slide metric counts rolling feet
   too).
5. **Character.** The Vitruvian base reads slightly feminine even after the
   male morph, and the face is shiny. The skin uses Godot's
   StandardMaterial3D, not VitruvianGodot's skin shader. The hair cards cost
   about 240k vertices per man, times 8 men.
6. **Raiders** share all of the above.

## 6. Next steps, in order

1. **(Done 2026-12-10, §4a) Port AGLS motion matching.** Next for it: the
   side-roll exit and mantle exit (§5.1); the Spins and Lands databases; the
   trajectory sample flags in `ALS_PSS_*` (assumed position + facing). The
   original plan:
   - Source: `Plugins/IWALS_AbilitySystem/.../AGLS_Player_AnimInstanceCore.{h,cpp}`,
     with `GenerateTrajectory`, `UpdateMotionMatching` and
     `Get_TrajectoryFacingDelta`, plus `GetIsStarting`, `GetIsStoping`,
     `GetIsPivoting` and `GetShouldTurnInPlace`.
   - Database: the clips under `CharacterAssets/AnimsMM/{NormalIdle,NormalWalk,NormalRun,NormalJog}`
     (StartStop, Pivot, Reface and Loop clips). Pull them from LFS and add a
     set in `tools/agls/build.py`.
   - Build a small pose search in GDScript. Features are the root
     trajectory (past and future positions and facings at -0.3, 0.3, 0.6 and
     1.0 s) plus foot positions and velocities. Search a few times a second
     and on input changes, and inertialize each switch (the Holden-style
     `BoyInertia` already exists). Drive the root from the clip and blend it
     with the capsule (AGLS: `MaxOffsetRootBoneTranslation`).
   - The PoseSearch databases are Unreal data: rebuild the feature index in
     Python at extract time into a JSON sidecar.
2. **Port `UpdateLayeringValues` and the BasePose weighting**, then remove
   `legs_weight`. Verify the AK frame map. The AnimBP is binary; look for the overlay pose frame
   indices in `Content/AdvancedLocomotionV4/CharacterAssets/MannequinSkeleton/AGLS_PlayerAnimBP.uasset`
   and the overlay layer graphs under `MannequinSkeleton/SeparatedGraphs/`
   (start with `ALS_OverlayStates.uasset`)
   (`IWALS_OverlayLayerInterface`), with `strings` and
   `tools/agls/ue4tags.py`.
3. **Climbing and traversal timing.** For each montage, read
   `EarlyBlendOut` / `MovementAction` notify times and play rates (for
   example `CMC_Climb_*_Montage`) and apply them in `AglsClimbing._start` /
   `_tick_action` the way the climb-up does.
4. **Reconsider the IK layer's effect on pops.** Fade the hand-on-ledge
   correction with the clip's own contact curves (AGLS clips carry curves:
   check `agls_climb_curves.json` for `Enable_HandIK_*` or `IK_*` curves).
5. Render `tools/climb_reel.tscn` plus walk and aim clips and send them to
   the owner.

## 7. Files and history

The commits on `shooter-realism`, newest first:

| Commit | What it did |
| --- | --- |
| 36b4fef | Aimed turn in place (stand / crouch / prone) |
| 1a2f0c0 | Plant settings by context |
| 142f618 | Phase 8: crouch, crawl, AGLS roll, climb move timings |
| 345a7a2 | AGLS study applied: rifle arm cycles + secondary motion, orientation warping, foot-speed locking, AGLS MM constants |
| (this) | Motion matching tuning: real facing goal, simulated trajectory, Offset Root Bone translation (wall-clamped), clip contact curves for foot locking, raider goals |
| 4f683b1 | AGLS motion matching port; build scripts write the BoneMap imports |
| 47de4da | AGLS layering port |
| 079c197 | Handoff update |
| 3152535 | AK grip and shouldered aim; that aim was removed again in 47de4da |
| aa2191d | IK correction layer |
| be23e85 | The man and AGLS-only locomotion |
| ea8d82e | Extractor case fix |
| 28c5377 | Braced corner hang |
| 1b51980 | Transition polish |
| c4a7ff2 | Climbing, traversal, rolls |
| 503b5f0 | Shooter proof of concept |

Details for each system are in `docs/SHOOTER.md`; the human-facing summary
is in `docs/SHOOTER_HANDOFF.md`.

## Tevragh Zeina map (FASQ hotel district), 2026-12-19

- Owner's standalone map (`FASQ-Walkthrough.zip`) brought into the shooter:
  - `game/shooter/tevragh_zeina.gd` and `zeina_weather.gdshader`, unchanged;
  - `tools/district_survey.gd` is the free-flight camera.
- How to run it: `map=zeina` after `--`, or open `game/shooter/zeina.tscn` (shooter.gd with `map = "zeina"`).
- What changes in `zeina` mode:
  - flat ground (WorldBoundary) and the district replace the dunes and the ksar;
  - Sky3D and the realism materials are the same as the ksar's;
  - `_ground()` returns y = 0;
  - cover points are scanned from the district's `StreetCover` and `HotelAndDistrict` bodies;
  - raiders spawn on the forecourt (`ZEINA_RAIDERS`), the hero across the avenue (`ZEINA_START`).
- Climb routes are checked headless by `tools/zeina_reel.tscn` (`-- step=0` runs the whole scaffold):
  - kiosk (2.2 m) → canopy (4.4 m) → terrace: AGLS traversal `Climb_Start_2_5`;
  - rear scaffold, 14 landings to the roof (27.2 m): traversal, then `ALS_N_Mantle_2m`.
- The same script renders the reel; `-- stills` saves four frames.

## Animation overhaul pass 1 (2026-12-19): continuity

Root causes confirmed, with fixes:

1. **AglsBlendStack.push rewound blends in progress.**
   - `PlayerDepthBlendInTimeMultiplier` scaled `total` but not `t`, so a weight dropped from 0.500 to 0.432 with no time passing.
   - Fix: scale both. `tools/agls_blend_stack_test.gd` fails 2/8 on the old code and passes 8/8 now.
2. **Warp and steering read the newest clip's curves.**
   - Affected: orientation-warp alpha, SteeringTargetTime and RotationAmount. Root motion came from the weighted stack, so a correction could lead its pose.
   - Fix: they now read `AglsBlendStack.curve`. The Steering node's future root yaw stays on the dominant clip.
3. **`core.reset()` on every hand-off into and out of matching.**
   - It wiped the trajectory, pose history, offset root and mesh yaw.
   - The model also kept its last offset-root yaw (seen at 45°) through rolls, climbs and mantles, then snapped to the capsule on re-entry. The first search after re-entry used a pose history left over from the last matched frame.
   - Fix:
     - `release()` drops only the continuing pose, the stack and any montage;
     - `observe()` keeps the trajectory and pose history fed while another system plays;
     - the offset root releases (`rotation.y *= exp(-8 dt)`, as v1 did);
     - `resume(drawn yaw)` restarts matching from the drawn yaw.

4. **MaxActiveBlends dropped the oldest player whatever its weight.**
   - Seen at 0.80 at a mantle exit: the pose snapped.
   - Fix: the stack records `dropped_weight`, and AglsMan inertializes the cut (0.12 s).
   - Mantle exit: 49.5 → 11.6 cm.

**AGLS data must be rebuilt after 86d4c4d.** Run `tools/agls/montage_warps.py <AGLS>/Content`, then `mm_data.py` and `mm_runtime.py`. With stale data the ledge grab holds the T-pose (rest pose). Never point a git worktree's AGLS folder at this checkout's: its `--import` rewrites the shared `.import` files.

Measured on rebuilt data, same code paths. Before = 7a736dc, after = this pass.

| Measure | Before | After |
|---|---|---|
| body-sum | 234.3 cm | 209.1 cm |
| drop to ledge (body) | 31.9 cm | 14.9 cm |
| let-go rifle | 28.2 cm | 12.3 cm |
| run > roll > run | 23.1 cm | 19.9 cm |
| wall frames | 24 | 21 |
| planted slide (loco_probe) | 164.8 cm | 151.7 cm |

Regressed, open:
- run > hurdle > run stance slide: 5.1 → 16.1 cm (left foot, about 4 frames after the landing).
- drop-to-ledge sole penetration: 0 → 13.3 cm.

Tests: climb 34/34, shooter 35/35.

Investigated, not defects (or not fixed yet):

- **"aim > side roll" 36 cm** (`MM_Neutral_Roll_Run_RL`): the authored dive roll. The feet go 1.1 m overhead at 0.25 m per 30 fps frame. It is fast motion the second-difference metric cannot tell apart from a pop. The roll's root velocity is piecewise constant (3.62 → 5.26 → 4.36 m/s steps): `climbing.root_at` samples a sparse root track. Worth smoothing.
- **loco_probe "aimed strafe left" 62 cm slide** is not foot IK sliding. The probe starts the aimed strafe facing about 150° from the camera. No database pose fits that query (cost about 165, against about 3 normally). The matcher alternates `Start_FL_Lfoot` and `Start_FL_Rfoot` every search for 0.15 s, and the blended opposite-foot phases lift the foot 30 cm. The blended FootSpeed curve still reads "planted", so the probe counts it as slide. FootPlacement correctly refuses to lock. The real issue is matcher behaviour on out-of-distribution queries (UE has the same structure). Next step: compare with UE's chooser for an aim start while turning, or add an aim-turn montage first, as AGLS's TurnInPlaceWhenAiming does.

Next: the run → roll → run exit (23 cm at the MOVE re-entry; inertia offset 1.77 at the roll's end), the hand-ledge gap on the ground grab (18.4 cm), and the corner foot pop (21.8 cm).

### Pass 2 (2026-12-19)

- **First-grab hand fit predicted.** `AglsClimbing._predict_fit` runs forward kinematics on the hang idle clip's first frame at the hang transform. Hands now arrive 4–6 cm from the edge and settle to 1–2 cm. Before, they arrived 18 cm short and slid up the wall.
  - audit grab gap: 18.4 → 6.6 cm
  - prediction 0.147 m vs 0.175 m learned
  - `-- nofitpredict` gives the old behaviour for A/B.
- **Frame-rate dependence found, not fixed.**
  - loco_probe idle planted-foot slide: 0.5 cm at 60 fps, 12.8 cm at 120 fps. The raw stack pose stays at 0.2 cm.
  - `nomod=@<inertia>` removes it, so BoyInertia (the hero's main inertialization) causes it. After the spawn V2-entry transition, its offset is 0.11 rad at 120 fps and 0 at 30.
  - Tried and reverted:
    - `Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS`: frame-rate independent (identical slide at 30/60/120), but it broke code that reads bones outside the tick. shooter fight test 33/35 (hero died), audit jump > land 80 cm.
    - Velocity sampled between input changes in BoyInertia: no effect.
  - Next: log BoyInertia's transition source/destination poses at 30 vs 120 for the first V2 entry.
- **Rifle grip (loco_probe HANDS):** right wrist 0.0 cm; left mean ≤ 0.6 cm, max 4.0 cm at stops and aimed strafe. ContactIK and ClimbFeetIK do not move the hands off the gun: `nomod` gives the same numbers.
- **Probe options:**
  - `nomod=<name>` disables a modifier;
  - `listmods` lists modifiers with their scripts;
  - `slidelog slidemin=<cm>`;
  - anim_audit `pendbg=<segment>` prints sole-penetration frames.
- **Climbing turn:** the capsule turns with the clip's Root rotation track (`turn_fraction`) instead of a fixed smoothstep.
  - corner: 22.2 → 11.2 cm
  - wall frames: 20 → 14
- **Rifle (owner's Cascadeur reference, 2026-12-19):**
  - What it shows: an upright aimed walk; a high-ready run, rifle forward at the chest; a sprint holding the rifle muzzle-up in one hand.
  - Changes:
    - The right arm keeps the overlay's FK pose where AGLS's `Enable_HandIK_R` is 0, so the old chest-relative IK no longer tips the muzzle to the hip.
    - Combat carry: Ready while walking or running. **Removed 2026-12-23** (he ran hunched): AGLS's own timing is the only one.
    - `tools/rifle_reel.tscn` films it from the side.
  - Still off against the reference:
    - The aimed walk reads as a deep lunge: the overlay leg additive over the matching loops; see `legs_weight`.
    - The run holds low-ready; the reference holds high-ready.
    - The sprint is AGLS's shoulder hold, not the reference's one-hand muzzle-up. That needs the owner's Cascadeur clip, which is not in AGLS.

### Tevragh Zeina v2: the owner's MAP.patch, 2026-12-19

These notes replace the first Zeina notes above.

- **What it is:** a 1 km OSM district on GLO-30 terrain, with a hotel interior (stairs, 45 suites) and roof access. Details are in `docs/TEVRAGH_ZEINA.md`. The data comes from `game/shooter/zeina_map.json` (ODbL) and is rebuilt by `tools/terrain/bake_zeina.py`.
- **How it was merged:** MAP.patch targets 9093141, so it was merged by hand.
  - Its blend-stack rewind fix and blended warp curve were already in place (7198a88, 2a8b13d).
  - Its North `build()` change was already in place (02420e2).
  - Its shooter.gd behaviour is folded into the `map=zeina` path, which `tevragh_zeina.tscn` also selects with `tevragh_zeina = true`:
    - the district's own terrain and `height_at`;
    - the owner's light grade instead of Sky3D;
    - covers scanned from StreetCover only;
    - the owner's raider spots;
    - a survey fallback when the AGLS export is missing.
  - `district_survey.gd` moved to `game/shooter/`.
- **Checks:**
  - `tests/tevragh_test.tscn`: 16 ledges, 98 covers, 0 failures. `tests/shooter_blend_test.tscn` passes.
  - zeina_reel `-- step=0`: kiosk, canopy, terrace and all 14 scaffold landings to the roof.

### AGLS as a submodule (2026-12-19)

- `vendor/AGLS` is the owner's private repo `hafid753-rgb/agls`, added as a git submodule. The public repo holds only a pointer, so AGLS's paid Patreon assets are not published. Collaborators with access to the private repo get the full project.
- Fetch it with:
  ```
  git submodule update --init --depth 1 vendor/AGLS
  cd vendor/AGLS
  git lfs pull
  ```
  The LFS pull is about 5 GB.
- Godot does not scan it: `vendor/.gdignore` keeps it out of the project.
- To rebuild the Godot export, pass the submodule as the AGLS root:
  - `python3 tools/agls/build.py vendor/AGLS`
  - then `mm_build.py`, `mm_data.py` and `mm_runtime.py` with the same root;
  - and `montage_warps.py vendor/AGLS/Content`.
- The generated `game/art/third_party/agls/` stays gitignored.

### Traversal: AGLS's own hurdles, vaults, mantles and wall climbs (2026-12-22)

`BP_TraversalActionsComponent.TryActivateTraversalAction`, ported. Before, one ALSv2 / AGLS_N clip per action was stretched onto the obstacle.

- **Which clip:** `AglsTraversal.ANIMS` holds the rows of the chooser ALS_TraversalAnims (ground, not in cover), by action, obstacle height or depth, and speed. `_match_best` then motion-matches among the rows (PSD_TraversalAction, PoseSearchBranchIn window) for the clip and its start time.
- **Where it goes:** `AglsClimbing.start_traversal` sets the warp targets FrontLedge, BackLedge and BackFloor. `_warped_step` lands the window's bone (`attach`) on its target, not the root.
- **End:** the montage's own blend-out window. `core.traversed_t` drives `JustTraversed`, which picks the PSD_*_FromTraversal databases.
- **Rifle:** stays in the right hand (`_carry`), as AGLS leaves the overlay alone. The clip's Layering_* curves are weighted by the montage's blend in / out (`_montage`).
- **Detection:** `AglsTraversal.SETTINGS` are the Blueprint's values (reach 1.6 m, max height 2.5 m, 4 steps), not the C++ defaults used before. `_to_center` is NormalizeLedgeToObjectCenter.

Exporter bugs found on the way (rebuild: `montage_warps.py`, `build.py ... agls_traversal agls_climb agls_cover`, `mm_data.py`, `mm_runtime.py`, `--import`):

1. `montage_warps.py` looked warp modifiers up by name, but each notify's modifier has the same name. Every hurdle, vault and high vault had its last window's target in all windows. Now found by the notify that owns it. The ledge moves were not affected.
2. `upkg.read_clip` missed bone edits keyed on top of a clip (LegacyCurveData.TransformCurves). 57 clips have one, all on `attach`; no body bone. The matcher's interaction features used it as 0.
3. Montage curves (`MovingTraversal`, `Modify_Deceleration`, ...) are exported in montage_warps.json `curves`. `Modify_Deceleration` is added to the braking while the montage blends out, by its weight (`ShooterHero._montage_braking`, audit `traversebrake=off`): let go after a running hurdle he stops in 0.42 m, 0.54 before.

Also fixed: `AglsTrace._sweep` returned a miss when a sweep ended exactly touching a surface (he could not climb from exactly 1.0 m). All ledge traces use it.

- **Frame over a window's end:** warped up to the end, the clip's own motion after. Epic's source was not at hand to check this against.
- **Known, as in AGLS:** the capsule ignores the obstacle from the first frame (`IgnoreComponentWhenMoving` in PlayTraversalAnimAction). Pressed late (about 1.1 m at a run), the clip still wants its run-up and the body goes into the wall before the warp brings it back. The rifle goes through the block where the right hand plants.
- **Constant in the match cost:** PSC_Traversal_Head adds 11374 to every candidate (our X axis is opposite to the clips'). It cannot change the pick.
- **Audit flags:** `traversal=old`, `travsettings=old`, `montagecurves=hard`, `exitdb=off`, `warpend=over`, `pathlog`.
- **Checks:** climb_test 64, including every row at stand / walk / run speed (ledge missed by 0.0 cm). Film: jumpback_reel `-- traverse`.
- **Not signed off by the owner.**

### Aimed feet rechecked (2026-12-22)

- New shot: jumpback_reel `-- feet`: aimed strafes, reversals, and turns in place standing / crouched / prone on a 25 cm grid.
- **Turns in place** (loco_probe script=aimturn, planted foot): standing 3.2 cm, crouched 1.6 cm. Prone 11.9 cm, close to the clip's own 13.6 cm: the legs sweep over the ground.
- **Stop from an aimed strafe:** up to 31 cm, still visible. The foot plants, the pose blends from the stop clip to Stand_Idle_Loop under it, and past UnplantRadius (25 cm) it springs to the idle's spot in about 0.2 s.
  - Checked against AGLS: braking curves (3.6 m/s to 0 in 0.25 s), chooser speed bands (idles below 20 cm/s), interrupt rule, plant settings. All are the port's values. The stop clips carry no Modify_Deceleration.
  - Removing it means something AGLS does not have. Ask the owner first.
- Ledge grab and climb-over pick the same clips and start times after the `attach` rebuild.

### Rolls and prone rechecked on the grid (2026-12-22)

- New shot: jumpback_reel `-- ground` (five rolls, lie down, crawl, stop, get up).
- Body and feet: nothing new seen in the rolls or getting up.
- **Lying down from standing:** the muzzle goes 21 cm into the ground for about 0.2 s. MM_Crawling_Transition_Stand_Idle's BasePose_Crawl curve only rises at 0.53..0.8 s, when he is almost flat, so the standing rifle pose is still on. Our layer follows the curve as authored. A ground limit for the muzzle would be ours, not AGLS's: ask the owner first.
- Measure the muzzle node, not the rifle's bounding box: the box's corners read 10-20 cm too low.

### Arms follow the aim (2026-12-22, found by the owner: "Shouldn't the arms in a sense follow the head?")

- **Fault:** turning while aiming, head and chest followed the aim, the rifle and right hand stayed on the hips' heading (up to 117 deg off).
- **AGLS** (docs/agls_graphs/ALS_AimingAndOffset.txt): state "Def" turns spine_01, spine_02 and spine_03 by SpineRotationC each. AGLS_PlayerAnimBP calls `UpdateAimingValues(10, NumOfSpineBones 3, ...)`, so each is a third of the aim yaw and everything on the chest gets all of it. SpineRotationC is rate-limited (RInterpTo_Constant). The hand IK targets are virtual bones on the hands and turn with them.
- **Port was wrong twice:** a quarter on four bones with the neck as the fourth, and the aiming hand target oriented by the skeleton's root (`_want`, component space) without the spine rotation.
- **Fix:** `AglsRifleLayer.SPINE_ROT`, `_spine_c`, `spine_yaw`. Audit `spinerot=old`. The gun is now within 9 deg of the aim (shooter_test). The pelvis chain in that graph is for the "interrogate" pose only.
- **The scripted fight** (shooter_demo) lost after this. His shooting is right: whenever the crosshair is on a raider the bullet hits. The bot fired with the crosshair 0.5..1 m beside its target and the hip-locked muzzle hid it. It now fires with the crosshair on the target and picks targets the gun can reach. `seed=N`, `bot=old`. Seeds 3, 4 and 4242 clear the camp at full health; 2 and 5 were not run to the end.
- **The gun's constant offset from the aim** (about 7.5 deg sideways, 8 down) is AGLS's: hand_r of ALS_Props_Rifle_Aim_Sweep frame 15 (level aim) times hand_RifleSocket points 8.0 sideways, 9.9 down, while its ik_hand_gun is straight. RifleDefinition_AK47 has no attachment offset; AGLS_IntertactionAimingControl is for loot, ammo and melee only. Straightening it would be ours: ask first.
- Skeleton poses can only be read inside `skeleton_updated`: read outside, head, chest and hand all showed the same number.

### The hands on the ledge (2026-12-22, the owner: "hand placement")

- **Fault:** in every obstacle climb the wrists came 8..20 cm low and ~8 cm short of the ledge, on the wall's face. His arms and hands are smaller than the mannequin's and played on its joint angles.
- **AGLS:** the traversal clips carry `Retarget_Hand_L / _R_BlendToSource`: its IK retargeter puts the hands where the source mannequin's are, while they hold on. The port used the curve for the rifle only.
- **Port:** `tools/agls/source_hands.py` exports the mannequin's wrists from the `attach` bone (the ledge) to `source_hands.json` (gitignored). `AglsClimbing.source_hands` sets the goals and weights, a second `AglsClimbHandsIK` (`source_only`, after PostInertia, before the rifle's grip) solves them. Audit `srchands=off`.
  - Measured from `attach`, not the root: Godot's retarget scales root and attach by 1.034 (his height), which put root-relative goals 5..7 cm low.
  - Last in the stack: our `chest_straighten` in the rifle's HANDS pass moved hands solved before it by 3 cm.
- **Rebuild order:** source_hands.py after build.py and montage_warps.py.
- **Ours, not AGLS's** (procedural):
  - `source_lift`: the body rises up to 15 cm for as long as his arms cannot reach the goals.
  - `_hand_size`: the hang's wrists 2..3 cm further in and up, for a hand 12.4 cm to the second finger joint against 16.8. Audit `handsize=off`.
  - `_held`: up from the hang the hands go from the hang's hold to the clip's without letting go (anim_audit "hang > climb up" 4.3 cm; 10.8 without).
  - Grabs from the ground have no such curve: weighted by how near the mannequin's hand is to its hold.
- **Two old mistakes found on the way:**
  - `_hang_goals`: a ledge point's normal is already its forward (Cpp_DynamicClimbingComponent.cpp:2316); it was turned a second time, wrists 4..7 cm inside the wall.
  - `AglsContactIK` still pulled the hands after AGLS's IK and hid that. It gives way now (`climb_hands_weight`, audit `oldhands`).
- Tests: climb_test, the drawn wrists within 2 cm of the goals on 15 traversals and in the hang.

### The rifle drawn behind the hands, and the jerk out of the roll back (2026-12-22)

- **Seen on film only.** Coming up from an aimed roll back the rifle left both hands for two frames while every number said grip error 0.
- **Drawing:** the rifle was `top_level` with physics interpolation inherited (project setting on), so its own transform, already placed from the drawn pose, was smoothed again and trailed the hands (40 deg at that spin; unnoticeable walking). `AglsMan.ride(node)`: child of the model, interpolation mode Off. The head and hair (BoneAttachment3D) had the same double smoothing. Heroes and raiders. Audit `ride=old`. `force_update_transform()` was tried: byte-identical film, not needed.
- Anything new that hangs on the drawn pose goes through `AglsMan.ride`.
- **Jerk:** a turn-in-place montage dropped the offset root in one frame (34 deg there). AGLS runs OffsetRootBone in Release while a montage slot is active: the offset stays with the component and blends out by RotationHalfLife 0.1. Ported in `agls_anim_core.gd`. Audit `montageoffset=snap`. At most 9.2 deg a step now.
- Tests: shooter_test `_aimed_roll_back`. Film: jumpback_reel `-- ground`.
- **Left as AGLS:** while he spins round, the aim angle passes 180 deg and SpineRotationC has to unwind from +59 to the other side, so chest and gun trail the hips for about 0.2 s.

### Obstacles in mid-air (2026-12-22)

- ALS_Base_CharacterBP's tick, in the air with movement input: `ChooseAndRunInAirTraversalActionMode` -> `AglsClimbing.try_traversal_in_air`. Floor within 4 cm: the ground check. Else CheckAndStartMantle(InAirTraceSettings): a top 0.75..1.9 m over his feet, 1 m reach.
- Clip by vertical speed (`FALL_MANTLES`): MAM_Neutral_Mantle_2m above -1.5 m/s, MM_MantleFromFall_01 to -4, MM_MantleFromHighFall_01 below.
- Space in the air: CheckAndStartTraversalAction(InAirTraceSettings), in `_jump`.
- So a ledge he falls past with a direction held is now mantled from 0.75 m, before the hang could catch it. As AGLS.
- Audit `airtraversal=off`. Film: jumpback_reel `-- air` (its third drop misses the block).
- Not signed off by the owner.

### North on AGLS's skeleton (2026-12-22, new character, step 1: the rig)

- The owner wants the character overhauled, structure first, in Blender. `pip install bpy` (5.3) is enough; Workbench renders under xvfb.
- `tools/north/build_rig.py <AGLS Content> <North.glb> <out.blend>`: the 70 bones of ALS_Mannequin_Skeleton with their names, parents and joint places, read from the local checkout, plus 96 added bones and 15 controls. **Added bones are only ever hung on AGLS's, never put between them**, so clips play with no retarget.
- `check_rig.py`: rest pose, IK on AGLS's `ik_foot_*` / `ik_hand_*`, 11 AGLS clips within 0.014 mm. `film_rig.py`: stills and films. `agls_clip.py`: a clip onto the rig.
- **Never commit** the .blend or North.glb: AGLS data and the owner's likeness.
- North's old mesh is only a stand-in on it. Face, muscle, metacarpal and most kit bones have no weights yet.
- **Before he goes in the game:** the twist and half-way joints are Blender constraints; Godot needs them as a SkeletonModifier3D. Import with the humanoid BoneMap as the AGLS clips are. His hip height is the mannequin's, so the retarget's 1.034 scale goes to 1.

### North in the game, the elbow and the head (2026-12-22)

- `tools/north/export_game.py <rig.blend>` writes `game/art/survivor/NorthRig.glb` and its import (gitignored, private). `AglsMan` uses it when present; audits `north=old`, `classic_hero`.
- `NorthJoints` (last modifier) drives his half-way and twist joints. Audit `northjoints=off`.
- **Elbow:** AGLS's hand TwoBoneIK nodes (`_1`, `_4`) take the joint target from the hand's parent bone with no offset: the elbow where the pose has it. `AglsRifleLayer` aimed it at a fixed point under the shoulder, at zero IK weight too, and it flipped in one frame while dropping to a ledge. Audit `elbow=old`. "top > drop to ledge" 29.4 -> 8.1 cm, body-sum 124.4 -> 103.1.
- **Head:** the clip import mapped `Head`, the clips' bone is `head`, so all 23 sets had lost their head motion. Fixed in `tools/agls/godot_import.py`; re-import the sets. **It changes the signed-off walk too** (the head now moves as AGLS's).
- `anim_audit -- stages=<first>-<last>` prints the right arm after every modifier: use it to find the stage a jump comes from.
- Tests: shooter_test 51/51, climb_test 85/85.

### Forward+ showed other colours than our films (2026-12-22)

- All films so far were OpenGL (no graphics card here). In Forward+, which the game uses, North's shirt was pale mint. Two causes, fixed in `game/art/survivor/finish.gd`: his vertex colours are sRGB but were flagged linear; and greyscale textures (shirt, gloves) are not sRGB-decoded in Vulkan, so they are converted to RGB.
- Check looks in Forward+ (see TEVRAGH_ZEINA.md, "Look, pass 2").
- North's target proportions: NORTH_PROPORTIONS.md.

### The rifle drawn from his back after a ledge (2026-12-22)

- **Seen on film:** up from a ledge the slung rifle was swept from the back to the hands in a straight line, through his chest (7 cm from the spine). Ours, never AGLS's.
- **AGLS:** a ledge climb sets the overlay to Default. Back on Rifle, `ALS_OverlayState_Rifle` runs its Start state (`ALSv2_Equip_Rifle_Stand` / `_Crouch`), then crossfades to Loop in 0.35 s. `ALS_AttachPropToHand` at 0.4261 s snaps the rifle from the back to the hand.
- **Port:** `AglsRifleLayer.EQUIP_CLIPS`, `equip_on_back()`, and the clip's own layering curves in `layering()` (equip clips only; reload and recoil unchanged). No aiming, firing or reloading while he draws, as during a reload. Audit `equip=off`.
- **Where it hangs:** `back_rest()`: the angle from the clip at the notify (muzzle down, to the left). The clip holds it to a bare back, so with a pack it hung in the air behind him: `ON_PACK` lays it on the pack's back face (measured on North; **measure again when the pack is rebuilt**). `on_back()` carries the grip by Chest and the butt by UpperChest, as the pack's own weights: on one bone it stood off in a hang. The skeleton's `Rifle_Attachment` sockets cannot be used alone: AGLS turns each weapon by an offset we have not found. Audit `sling=old`.
- **Ours, not AGLS's:** the snap eased over 0.08 s; the crossfade starts 0.35 s before the clip's end (the transition's own rule was not decoded); the stow on a ledge grab, a 0.22 s swing round his right side.
- **Do not wire the unequip clip to ledges:** on a ledge AGLS zeroes it (`UnEquipModifyCurveAlpha`, the climbing tags), ends it early (`ShouldEarlyFinishUnEquip`) and snaps the rifle to the back. Tried on film: the rifle pops there while the hands still hold it, so the swing stays.
- Tests: climb_test 89/89 (the old way fails 2). Film: jumpback_reel `-- climbover draw`.
- **Not signed off by the owner.**
- **Corners checked, nothing changed:** anim_audit's "shimmy > corner" gap (22 cm) is AGLS's own motion. The free hand dips 25 cm in `CMC_Climb_Corner_Outer_R` (hand_l in `_L2`), 14 here; Enable_HandIK then takes it to within 1 cm. Film: jumpback_reel `-- corner`.

### Into a roll, and his height while walking (2026-12-22)

- **Seen in the audit:** at a roll's start a boot went 8 cm under the ground and dragged. Four causes:
  1. The roll was inertialized in. AGLS's roll montages have BlendIn 0.25 s Linear in Standard mode: a crossfade, the run playing on under it. `AglsMan.blend_in_montage`. Audit `montagein=inertia`.
  2. The montage's curves counted in full from frame one, so the roll's FootSpeed locked a foot still swinging. They now blend in with the pose (`_clip_curve`).
  3. The overlay's base stance was read after the locomotion had been released: defaults, feet 12 cm off for a frame. `_last_bp`. Audit `rollbase=old`.
  4. Nothing kept a boot out of the ground while AGLS's foot IK is off. `AglsContactIK.in_roll`: no ankle under 7 cm, the lowest in AGLS's roll clip. Ours. Audit `rollfloor=off`.
- **His height:** `AglsBlendStack` never multiplied `Skeleton3D.motion_scale` into the hips, so matched locomotion drew him 3 cm higher than AGLS's pose (stand 97.3 against 94.1 cm) and than his own rolls and climbs. Fixed; audit `hipscale=old`. **It changes the signed-off walk: 3 cm lower, boots meeting the ground. Owner to look again.**
- `anim_audit -- stages=<first>-<last> stagelegs` traces the legs.
- Tests: climb 89/89, shooter 51/51, locomotion 24/24. survivor_rig_test does not load: it preloads the private North.glb.

### North's overhaul: clothes, pack, hair (2026-12-22, awaiting the owner's verdict)

- The owner: "Character needs work. Overhaul." His likeness is kept (he has not said otherwise). Kept from the old mesh, with its weights: face, eyes, brows, forearms, watch, wrist wrap, gloves, boots, canteen, flag. Everything else is new.
- `tools/north/overhaul/`, in order (all need `pip install bpy`; the first three under xvfb):
  1. `body.py`: MakeHuman's CC0 body (data from the mpfb2 repo) on AGLS's joints. Only a form to cut and drape on; not in the game.
  2. `garments.py jacket|pants`: cut from that body's surface and draped with Blender's cloth. The pattern is longer than the man (`rest_shape_key`) and held at collar, belt and boot tops, so it folds. Self collision is off: with it a drape took over ten minutes.
  3. `kit.py`: pockets, seams, cuffs, belt, pouches, straps, rucksack (cloth under pressure), bedroll. `shapes.py` lays straps and panels on a surface. `scarf.py`: draped over the jacket and the pack straps (straps as bumps in the jacket, or it catches on them), against his own neck.
  4. `textures.py`, `build.py <rig.blend> ... <out.blend>`: weights, wear in the vertex colours (baked occlusion, rubbed edges, dust), about 14,000 fine hair strands grown from his old hair cards, one mesh. Then `export_game.py <out.blend>`.
- Weights are MakeHuman's with the spine shared out again at AGLS's joint heights, then spread to twist and half-way joints as in `build_rig.py`. Pack, lid and bedroll: `PACK` = 45 % the `pack` bone (UpperChest), 40 % Chest, 15 % Spine; `AglsRifleLayer.on_back` has the same shares, and `ON_PACK` was measured again. **Change them together.**
- `finish.gd` makes mipmaps: textures inside the .glb have none, and the weave shimmered.
- Tried and dropped: shell fur for hair and beard. It painted a mask over the beard in his skin's photo.
- `tools/north/booth.tscn`: stills and a turntable in Forward+ (`views=`, `turn=<frames>` , saved as frames).
- The old radio, carabiner and leather sling are gone. The scarf, pouch and hem bones have no motion of their own yet.
- **Outputs (.blend, .glb, .npy) carry his likeness and AGLS data: never commit.** Credits to keep are in North's own CREDITS.txt; add MakeHuman base mesh (CC0).


### Feet out of a mantle and onto a ledge drop (2026-12-22)

- `AglsContactIK.sole_floor`: the roll's rule (no ankle under 7 cm, AGLS's own lowest) also holds while standing or moving, and in `CMC_Climb_Drop_To_Ledge_01`. The lift fades (LIFT_HALF) when the foot clears the edge. Ours, a correction only. Audit `solefloor=off`.
- Audit: worst sole under ground 11.1 cm -> 1.5 cm (drop to ledge 11.1, mantle 4.3, roll 3.2 before); no new jumps. `hang > jump up` body reads 4.8 or 5.9 from run to run with or without it.
- New: audit option `walldbg` (which limb is in a wall), reel shot `ledgedrop`.
- The pack passes through the ground in a roll (AGLS's man carries none).

### All animations signed off; his build; the gun off the floor (2026-12-22)

- **The owner signed off climbing, rolls and prone ("Yes, right" to each).** With walking, crouch and the rifle hold, every AGLS set is now approved. Do not change them without asking.
- He then said "The character looks like slender man". Cause: 9.2 heads tall, and girths taken from a mesh with shorter limbs. `proportions.py <rig.blend> <out.blend> <neck.npy>` runs first now (before scarf.py and build.py): head to 7.5 heads and lower on its joint, neck, forearms and fingers thicker, the face's leaf bones moved with it. `body.py` has more muscle and `GIRTH`; the jacket's hem is 5 cm lower. No AGLS joint moved.
- `AglsRifleLayer._off_the_floor` (GRIP phase; the owner said yes): when he lies down the muzzle went 25 cm into the ground, and the magazine lay 4 to 16 cm in it while prone. The gun pitches up round the grip (28 degrees at most), then lifts by what is left; both hands stay on it. Only in MOVE (rolls and climbs as approved). Frames with the gun under the floor in the ground reel 279 -> 3, worst 2 cm. Audit `gunfloor=off`; reel option `gundbg`.

### The scavenger replaces North (2026-12-22, awaiting the owner's verdict)

- The owner: "No, overhaul. Start from scratch in blender". His answers on a card: desert scavenger, athletic build, a new face (not his likeness), realistic style. **Nothing is kept from North.** North still loads with `man=north`.
- `tools/scavenger/` makes him, code only; order and needs in its README. Base mesh: Reom, CC-BY (`game/art/survivor/CREDITS.md`, must stay credited).
- **Never commit** `Scavenger.glb`, `Scavenger_tex/`, the .blend or `work/*.npy`: AGLS joints are in them (gitignored). The owner gets them as a zip for `game/art/survivor/`. No AGLS number is typed into a script; they come from `work/rig.npy`.
- About 250,000 triangles, three 4K sheets for clothes and gear, 4K face. Godot makes the LODs. **Frame rate on his PC not measured.**
- How he is made: clothes are loose volumes cut open and draped with Blender's cloth; everything is baked and painted by position in millimetres (`paint.py`: one recipe per material); garments are unfolded along tailor's seams (`uvs.py`). Normals must be split at sharp edges (`normals.py`) or thin bands turn black.
- In the game: `scav_finish.gd` (materials by name), `scav_cloth.gdshader` (a 4 cm canvas tile over cloth up close), `scav_eye.gdshader`. `ON_PACK` there replaces North's for the slung rifle.
- **Ours, not AGLS's** (told to the owner): `ScavCoat` lets each thigh carry its coat panel, `ScavSwing` (Godot's SpringBoneSimulator3D) lets coat, scarf, pouches, canteen and knife lag. Last in the modifier order, no AGLS bone moved. Audits `coat=off`, `swing=off`. The blink is CreatureModel's.
- Two rules the layers need. **What lies against a garment is weighted like that garment** (`follow()` in `rig.py`: coat, shirt and straps under the scarf, shirt under the coat), or they come through each other as soon as an arm drops. **A coat panel swings in and out only** (rotation axis limit in `ScavSwing`), or it wraps round the leg.
- His skin is thinned under gloves and rags and dropped under the coat (`sink()` in `low.py`). `scav_skin.gdshader` adds pores from a 25 mm tile.
- `tools/scavenger/film.tscn` photographs or films him close by his own controls: `do=idle:1,run:2 az=30 out=/tmp/s every=15`. `tools/north/booth.tscn -- glb=res://game/art/survivor/Scavenger.glb` for still views in Forward+ (`parts=1`: each mesh in a flat colour). `tools/scavenger/street.tscn` photographs him in the level, or films him there (`film=arrive,run,vault,...`; the clips are listed in `street.gd`).
- The owner's zip is made with `export_game.py work jpg to=<ship>/game/art/survivor` and `blend_out.py <ship>/blender/Scavenger.blend <ship>/game/art/survivor/Scavenger_tex` (put a `.gdignore` beside the .blend). It unzips over the project folder.
- The colour and ORM sheets are imported as BC7 (S3TC made the chipped paint blocky). In a software renderer BC7 is ten times slower: use `export_game.py <work> plain` there.
- Sent to the owner on 2026-12-22: `Scavenger_film_send.mp4` (48 s in the level, all moves, ending with the two-stage climb kiosk, canopy) and `Scavenger_for_the_game.zip`. The zip was unpacked over a fresh clone, imported and run: no errors. **His verdict is open.**
- The level with uncompressed textures needs 6 GB: here 1280x720 is the largest that fits, and nothing heavy may run beside it.
- Tests with him: climb 89/89, shooter 51/51, locomotion 24/24, **run with `--fixed-fps 60`**: without it two checks that count drawn frames fail on a fast or busy machine, with North as well.

## 2026-12-23: the owner's "Animations look off, focus on improving environment and take different weapons from agls one hand handgun hold, and two hand ... vehicles and add a zombie or two"

(Awaiting his verdict. He was asked which movement looks off; no answer yet. Sent to him: `Street_weapons_pickup_zombies.mp4`, four pictures and the private `AGLS_and_zombies_for_the_game.zip`, which holds every file under `game/art/third_party/agls/` that the branch lacks or has older, and `game/art/zombie/`; the scavenger's own zip of 12-22 still counts.)

The street itself is in [TEVRAGH_ZEINA.md](TEVRAGH_ZEINA.md), "Look, pass 3".

### The arms (animations): the wrong layering graph since 2026-12-11

- **The root cause.** Our port blended the relaxed and ready arms in *mesh space*: they kept their direction in the world while the trunk leaned and turned under them. Running, the rifle rode up to his mouth; sprinting, in front of his face; and the left elbow, reaching for a rifle that moved against the body, **flipped over 25 to 45 cm in single frames** several times in a few seconds.
- **Why:** it was ported from the C++ node `FJWAN_LayerBlendingLogic`. No player asset uses that node. AGLS_PlayerAnimBP has its own graph, `LayerBlending` (11 LayeredBoneBlend nodes, now decoded in `docs/agls_graphs/LayerBlending.txt`), where each arm is laid on twice: in mesh space by `1 - floor(Layering_Arm_X_LS)` (`LayeredBoneBlend_15`, `_4`) and in **local space** by `Layering_Arm_X_LS` (`_16`, `_5`). The rifle's and pistols' relaxed and ready frames carry LS 1, aiming 0. The spine's mask also rises over spine_01..03 (BlendDepth 3). **Rule: before porting a node, check in the asset that the player uses it.**
- **Now** (`AglsRifleLayer._overlay`): the hands hang from the trunk. In the run they are 40 to 44 cm under the head bone instead of 31 to 34, in the sprint 35 to 38 instead of 14 to 21, as in the owner's recording of AGLS. Audit `arms=mesh` brings the old way back.
- It reaches everything with a weapon: walk, crouch, pistols, ready, rolls (the rifle is held to the chest and goes round with him), raiders. Aiming is unchanged (LS 0). He had signed off crouch and rolls with the old arms: **ask him to look at them again.**
- Followed from it: the roll's override pose stands in for aiming too (`ik_w`, `_want`); `_arm_turn` keeps the arm going one way round when trunk and mesh space are half a turn apart (UE's short way changes sides there; ours, a correction only).
- Take-off: gait 0 was read from the ALS jump clips (they carry no curves), which put the standing hold on him in one frame, 15 cm. The gait now stays and Weight_InAir comes in over the clip's blend.
- `anim_audit` watches the elbows now; they had flipped unseen. Body-sum 129.1 -> 103.4 with them, run (baseline) 25.2 -> 5.4 cm.
- `film.gd`: `aimroll`, `aimrollback`, `wall=<height>`, `trace` with the air weight.

### The carry

- **Our own "combat carry" of 2026-12-19 made it worse.** It kept the Ready pose while walking and running: knees bent, trunk forward, the butt beside his face. On top of the run's own lean the head was 15 to 20 cm too low and he ran hunched. It was never AGLS's. Removed, with its `relaxed_carry` switch: `_rifle_overlay_state` is now only `ALS_OverlayState_Rifle`: Relaxed (stand 0, walk 0.04, run frame 9, sprint frame 10), Ready for 3 s after aiming, then Relaxed again. Upright, rifle low at the walk and across the chest at the run. **Don't bring it back**; his own recording of AGLS shows the upright run too.
- The raiders were at Ready for ever once alerted. They now follow AGLS's rule for its AI (`CreateOverlayPosesModeState`): 3 s after aiming, half of it when they move.
- Also found and fixed: the left hand's grip blended with another gait than the rest of the overlay; the run and sprint arm swing (`Run_F_Arms`, `Sprint_F_Arms`, `Sprint_F_Impulse_Arms` as mesh-space additives, 0.4 and 0.22) was not played at all; walking had no key (Left Ctrl, AGLS's IA_Walk).
- `OverlayFade`: the rifle's state changes blend with the times of AGLS's `ALS_OverlayState_Rifle` (Ready to Aiming 0.3 or 0.35 s, Aiming to Ready 1.0, Relaxed to Ready 0.2, back after 3 s in 0.75) instead of one inertialization for all. Audit `fades=old`.
- Recoil is AGLS's additive (`kick`) on arms and spine, no longer the whole pose.

### Pistols

- `tools/agls/pistol_to_gltf.py`, set `agls_pistol` in `build.py`: M9 and Desert Eagle with AGLS's own slides, magazines and 32 clips. `tools/agls/sounds.py` exports AGLS's shots, reloads, engine and impacts (it can't read its zombie voices or doors).
- `AglsRifleLayer.set_hold("rifle" | "1h" | "2h")`: the pistol overlays use AGLS's one- and two-handed pose sheets, aim sweeps and layering. `pistol.gd` holds both guns' data. Keys: 1 rifle, 2 M9, 3 Desert Eagle, the same key again changes hands.
- The holster is ours (`tools/zeina/holster.py`).

### The pickup

- `driven_pickup.gd` (Jolt, raycast wheels), engine, gears and handling from AGLS's vehicle; `agls_vehicle.gd` plays AGLS's get-in and get-out montages with their motion warping; `drive_hands.gd` keeps his hands on the wheel. E in and out, Space handbrake, Shift all gears, F lights. It runs people over (`_run_over`).
- **The door:** the driver's side is -Z, so it opens with a *negative* turn about Y. It first swung into the cabin, through his legs, and its mirrored inside was drawn inside out; the film showed it, the numbers did not. `AglsVehicle._fit_door` (ours) keeps our 5 cm door with the drawn hand and fingertips, up to 20 degrees off the clip's curve, or they come through it. Check: `tests/pickup_test.tscn` (18).
- The body is ours (`tools/zeina/cars.py`; `crease` keeps its panel gaps straight, `lip` puts rubber behind the doors): **AGLS's own pickup mesh and all its textures are Oodle-compressed.** Building a decompressor (zao/ooz) was blocked by the session's permission rules. The owner was asked; don't work around it.
- Door sounds came on 24 December (`tools/agls/sounds.py`, `leaf_*`; AGLS's own cue uses two packed recordings, its neighbours stand in).

### The dead

- Data: `tools/agls/mm_data.py <AGLS> --set=zombie`, `mm_runtime.py <AGLS> --set=zombie`, `ragdoll.py <AGLS>` write the private `game/art/third_party/agls/mm_zombie/` (27 databases, 150 clips, the physics asset) and `agls_mmdb_zombie.glb`. `study/cdo_tree.py` prints a compiled AnimBP as formulas, `study/kismet.py` its functions.
- `AglsZombieCore` (his matching: the player's classes on his data and rules), `ZombieLayer` (attack loop and strikes, posture, small hits, LookAt), `ZombieModel`, `ZombieRagdoll` (bodies, masses, joint frames, limits and the speed-driven motors of `PS_Mannequin_Separated`), `Zombie` (sight, hearing, movement, attacks, damage by body, leg loss, death; AGLS's numbers are constants with comments). One number is ours: `DAMAGE` 12, AGLS's 25 kills in 1.5 s.
- Traps found: `get_bone_global_pose` outside a skeleton update is the *unmodified* pose, so `ZombieModel._drawn` records it on `skeleton_updated`, and `physical_bones_start_simulation()` must be called inside that signal or the body jumps to the rest pose. `x` is -1 for hits on his left in AGLS's hit blend space.
- `WalkMap`: Godot's navigation mesh baked from the static colliders at the start (0.1 s). Nothing else uses it yet; the raiders could.
- Bullets test the bodies of the drawn pose (`Zombie.first_on`), not the capsule; the camera's crosshair ray does too.
- The two bodies are ours: `tools/zombie/` (shape, tatter, dress, colour, assemble, export_game) from Reom's CC-BY mesh on the scavenger's pipeline. **Private like him** (`game/art/zombie/`, gitignored: AGLS joints inside). Voices: artisticdude, CC0, committed.
- `zombies=<n>` (default two in the street, 0 to 6). They come only when the private files are there (`ZombieModel.available()`).
- Checks: `tests/zombie_test.tscn` (36, in the level). `tools/zombie/look.tscn` films one action on a plain floor, `tools/audit/zombie_probe.tscn` writes down what they do in the level, `street.gd` films them (`film=zwalk,zface,zguard,zhunt,zleg,zclaw,zhit,zcar`).

### The owner's AGLS data was behind (found 2026-12-23)

- The private repo's `godot-export` branch is of 2026-12-20 (dc79cc7). Three commits of 12-22 needed rebuilt data that can't be in this repo: the traversal chooser (ca654f6), the hands on ledges (ec6508d, `source_hands.json`) and the head motion (0dda88e, every `.glb.import` and `bone_frames.json`). The zips he got that day held only the character. **So what he saw on his own machine may have been old animation under new code.**
- His zip of 12-23, 14:41 was meant to have all of it and did not (first chapter); `Breakdown_for_the_game.zip` of that night does.
- `tools/codex_setup.sh` would put the older branch back, so it now stops when newer data is there (`--force` overrides). Updating the branch is a push to his private repo: ask him first.

### This workspace

- **Filming the pickup:** one clip per process (`film=drive`, then `film=slide`): a clip does not put the car back, and the next one starts with him still tied to it.
- **Out of memory:** the level with textures and shaders needs about 6 GB here, more with raiders. Swap helps: `fallocate -l 8G /home/swapfile; mkswap; swapon`.
- **Hangs at a new shader:** with two processor cores Godot 4.7.2 can lock up while it compiles a shader it has not cached. An uncommitted `override.cfg` with `[threading] worker_pool/max_threads=10` cures it.
- Textures: `tools/zeina/imports.py plain` and `tools/zombie/export_game.py <man> plain` for a machine without a graphics card, `ship` (and no `plain`) for what the owner gets.

