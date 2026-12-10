# Agent handoff: Hafid shooter animation (for the next Claude agent)

Written 2026-12-10 by the agent that did the work so far. Read all of it
before changing anything. The owner, Mohamed, judged the current result
**"still weird and clunky… you didn't do a good job"**. Treat everything below
as a starting point to improve, not as finished work.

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
  early exit. About 2 ms mean, 12 ms worst per search (`tools/loco_probe`).
- Trajectory prediction: Holden's critically damped spring
  (`_predict`); the hero passes `want_vel` / `want_yaw` / `aiming` in its
  animate info. Raiders pass only `vel`, so they never take stop clips.
- Root yaw: AGLS Offset Root Bone style. The visual root keeps its yaw while
  the capsule turns, the clip's root rotation turns it, and it springs back
  to the capsule (half-life 0.25 s, cap 135 deg); applied as `AglsMan.rotation.y`.
- Root translation is not used: the capsule moves the man, and loops play at
  speed/clip-speed clamped to 0.8-1.2 (the hero runs 4.2 m/s, AGLS run
  loops 5 m/s).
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

- **OVERLAY** is the port of AGLS's layer-blend node (`FJWAN_LayerBlendingLogic`,
  in `Plugins/JakubAnimNodes/.../JWAN_LayerBlendingLogic.cpp` in the AGLS
  repo):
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
  - ALS spine rotation: a quarter of the aim yaw on each of four bones,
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

## 5. What is still bad (be honest with the owner about these)

1. **Locomotion: motion matching is in (§4a), and not yet tuned by eye.**
   - The 180 deg exit costs are high (a poor match right after the pivot).
   - Aimed starts sometimes pick a reface (body-turning) start.
   - "Tap back then settle" doesn't produce a turn in place.
   - Sprint isn't matched.
   - Raiders don't get stops.
   - The anim_audit numbers weren't re-run after the port.
2. **Rifle carry and aim** are the layering port only, and none of its
   details are verified against AGLS's AnimBP:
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

1. **(Done 2026-12-10, §4a) Port AGLS motion matching.** Next for it: watch
   the loco reel with the owner; tune `CONTINUE_BIAS`, the pivot tolerance and
   the root spring; add the Spins/Lands DBs and a sprint DB; pass the raiders'
   nav goal as `want_vel`; re-run anim_audit. The original plan:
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
| (this) | AGLS motion matching port; build scripts write the BoneMap imports |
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
