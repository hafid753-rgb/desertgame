# Shooter proof of concept

A third-person cover shooter in the journey's desert, built on AGLS (Jakub
W's Adventure Game Locomotion System for Unreal), used with his permission.
The desert is the journey's: the baked dunes and sand shader, sky, haze, the
empty ksar and the fortress on its mesa. The player is a Mauritanian man in
a T-shirt (AglsMan, below) carrying AGLS's AK-47; the raiders are the same
man in dark clothes. He plays AGLS animation only.

Run it: play `res://game/shooter/shooter.tscn` in Godot 4.7.2. Options after
`--`: `demo` (scripted fight), `quit` (exit when it ends), `enemies=<n>`
(default 7), `zombies=<n>` (0 to 6, default 2 in the Nouakchott street),
`time=<0..1>`, `seed=<n>`.

| Key | Action |
| --- | --- |
| WASD / mouse | move / look |
| Right mouse | aim |
| Left mouse | fire (600 rounds/min, 30-round magazine) |
| Space | jump; at an obstacle: hurdle / vault / mantle / climb (AGLS traversal); at a high wall: grab its ledge |
| E | take / leave cover (the wall you run at or look at) |
| Double-tap W/A/S/D | roll that way (aiming: rolls while still facing the aim) |
| Hanging: A / D | shimmy along the ledge, round its corners |
| Hanging: Space + W/A/S/D | jump to the next ledge that way; Space + W with nothing above climbs up; Space + S, camera turned away, leaps to a ledge behind |
| Left Alt | hanging: let go; on a top at its edge: drop down to hang from it |
| R | reload |
| Shift | sprint |
| Left Ctrl | walk |
| Left Alt | tap: crouch / stand; held half a second: lie down / get up |
| 1 / 2 / 3 | rifle / M9 / Desert Eagle; the same pistol key again: one hand or two |
| Tab | swap shoulder |
| E at a pickup's door | get in, get out |
| E at a shut door, a wardrobe, a trunk | open it |
| E at something worth taking | take it |
| Driving | WASD, Space handbrake, Shift all gears, F lights |

## What comes from AGLS

Read out of the Unreal assets by `tools/agls/` (a reader for UE 5.7 editor
packages, no Unreal needed; `python3 tools/agls/build.py /path/to/AGLS`):

- **Animations** (288 clips): cover (crouched and standing idles and walks
  left and right, cover aiming, transitions), rifle overlay poses and aim
  sweeps, AK-47 reload and shot recoil, equips, hit reactions, deaths,
  rolls, idles; ledge climbing (hangs, move cycles, short and long
  shimmies, leaps, corners, jump back, climb to standing, drop to a ledge,
  ground / jump / fall to a ledge hold); traversal (ALS vaults and mantles,
  GASP hurdles, vaults, mantles and climbs). They are retargeted to the
  boy's humanoid rig on import.
- **Data**: the traversal states (`TraversalStatesGrounded` / `InAir`: which
  action for which obstacle height, depth and floor behind).
- **The AK-47** with its material's colours, and the skeleton's sockets
  (the weapon rides `hand_RifleSocket`).

Ported from AGLS's C++ to GDScript:

| AGLS | Here | What it does |
| --- | --- | --- |
| `UCpp_CoverSystemV2` | `game/shooter/agls_cover.gd` | Taking cover (box probes), holding the wall (`MoveCharToWall`, facing it as AGLS does), smoothed wall normal, sliding along it and stopping at its ends (`CheckCanStartMove`) |
| `UpdateAimingValues` (ALS v4) | `game/shooter/agls_rifle_layer.gd` | Aim sweep time from the pitch, spine rotation = aim yaw / 4 |
| ALS Rifle overlay + hand IK | `game/shooter/agls_rifle_layer.gd` | Upper body from the rifle pose / aim sweep clips; both hands IK'd onto the clips' own `ik_hand_r` / `ik_hand_l` bones |
| `AAGLS_HumanAI_CharacterBase::FindCoverFast` | `game/shooter/cover_points.gd` | Validates an AI cover spot: wall ahead, its height, its width |
| `UCpp_DynamicClimbingComponent` (default ledge solver) + `UHelpfulFunctionsBPLibrary` ledge helpers | `game/shooter/agls_ledges.gd` | Ledge detection (`FindLedgePointStructure`, `TryFindLedgeLine`, both validations), hanging capsule placement, per-frame ledge tracking, corners, jump back, drop to a ledge, catching a ledge in a fall, braced or free hang |
| `UCpp_TraversalActionComponent` | `game/shooter/agls_traversal.gd` | Measures the obstacle (front ledge, back ledge, floor behind, height, depth) and picks the action from AGLS's state data |

AGLS's AI picks cover with EQS assets (Unreal data, not code); the
equivalent here (`cover_points.gd`) generates points along every wall and
scores them against the threat.

AGLS drives climbing from Blueprints (`BP_DynamicClimbingComponent_v2`, the
`DLC_V3_Climbing` anim graph) that can't be read as code; `agls_climbing.gd`
rebuilds that flow around the ported C++ and AGLS's own clips. Each move plays
its clip's root travel, warped to land on the ledge found (AGLS warps its
montages onto the ledge the same way); hanging, the hands are fitted to the
ledge by the body's height (AGLS's `CMC_HandsIK_Global` does it per hand).
Rolls play the GASP roll clips' own root motion, cut to the roll itself (the
clips carry a run in and out for motion matching).

## What is the project's own

- The desert and ruins (Hafid).
- The ground layer (foot planting, leg IK) and the IK correction layer.
- Shooting (hitscan from the muzzle to the crosshair, spread), the camera,
  the HUD, the raiders' state machine, the demo, effects and the
  synthesised gun sound.

## Tests

`godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn`:
29 checks (arena and cover generation, the AGLS stance and hand IK, cover
entry/hold/slide/edge/leave, damage and AGLS reactions, AI cover, the
scripted fight).

`godot --headless --path . --fixed-fps 30 res://tests/climb_test.tscn`:
27 checks on a course of boxes (traversal choice and moves, grabbing,
hanging, shimmying, corners, climbing up, dropping to a ledge, letting go,
jumping between ledges, catching a ledge in the air, rolls).

## Animation transitions

`godot --headless --path . --fixed-fps 30 res://tools/anim_audit.tscn` runs
every move on a course of boxes and reports pose pops per transition (the
largest second difference of the hands, feet, hips, head and rifle, in the
body's frame and the world). Run on the commit before the polish and after:
total 566 cm -> 265 cm; climb up 73 -> 13, landing 76 -> 20, let go 77 -> 20,
hurdle 66 -> 22, mantle 44 -> 10, roll 53 -> 27, aimed side roll 52 -> 32; the
rifle 40-55 -> 9-17 (running and aiming unchanged: 17 / 21).

What changed:

- **No `influence` fades.** In Godot 4.7 a partial `SkeletonModifier3D.influence`
  blends against the pose from before ALL modifiers, so fading a late layer
  strips the earlier ones (BoyInertia's offsets) while it is partial and they
  pop back when it is switched off. `PoseFade` (game/actors/boy/pose_fade.gd)
  brackets a group instead: a snapshot before it, a blend after it.
  The rifle layers fade out over 0.22 s (the AK onto the back) and back in
  over 0.35 s; the grounded leg layers ease back in over 0.35 s after a move
  or a landing.
- **A second BoyInertia at the end of the stack** inertializes the whole pose
  when a state switches layers on or off (a move starting or ending, take-off,
  landing).
- **One-shot clips hold their last frame** (BoyModel._play): asked for again
  after running out they restarted (a landing played twice), and the frame in
  between had nothing playing, so the mixer showed the rest pose.
- **The slung rifle is placed from the drawn pose.** Godot exposes the
  modified pose only during `skeleton_updated`; read anywhere else the bones
  are the raw clip, which jumps at every clip change.
- **Climbing**: the hand fit is measured once a hang settles and kept per hang
  type (braced, free), moves ease to the next hang's fit; the shimmy eases in
  and out with the move cycle's rate following the speed; raising the aim
  waits on the rifle coming back after a climb or a roll.

## The man (AglsMan)

`game/shooter/agls_man.gd`, built from open-source parts by
`tools/vitruvian/` (credits in `game/art/third_party/vitruvian/CREDITS.md`):

- **Body, T-shirt, trousers, head:** VitruvianGodot's CC0 "Vitruvian"
  character, morphed (no Blender) with CharMorph-Vitruvian's CC0 morphs: male,
  half Middle-Eastern half African, lean and fit. The joints are refit to the
  new shape with CharMorph's own joint data.
- **Skin:** CharMorph's 4K light/dark skin maps blended to a dark brown.
- **Hair:** a short crop carded from CharMorph's guide strands with
  VitruvianGodot's hair-card code (needs the `bpy` module to rebuild).
- **Rig:** retargeted to Godot's humanoid profile on import, so every AGLS
  clip plays on him. VitruvianGodot's Mixamo clips are not used.
- **Animation, AGLS only:** `agls_loco` (tools/agls/build.py): AGLS's
  motion-matching walk and run loops in 8 directions (the nearest one to
  the travel direction, played at the rate that matches the ground speed),
  its stand idle, ALS V4's sprint, jumps, fall loops and landings. Cover,
  rifle, climbing, traversal, rolls, reactions and deaths as before. None of
  the boy's clips or procedural body layers are used.

Rebuild: `python3 tools/vitruvian/build_man.py <VitruvianGodot> <CharMorph-Vitruvian>`
then `python3 tools/vitruvian/build_hair.py <VitruvianGodot> <CharMorph-Vitruvian>`.
Stills: `godot --path . --resolution 1280x720 res://tools/man_probe.tscn`.

## IK correction layer

`AglsContactIK` (`game/shooter/agls_contact_ik.gd`) is the last modifier on
the man's skeleton, after every animation layer, inertialization included.
It doesn't pose him. It checks the finished pose against the world and
corrects a hand or foot only where it's wrong; on every other frame the
animation is left exactly as it is.

- **Feet on the ground:** a sole under the ground is lifted onto it, and a
  still sole hovering under 3 cm is set down. A still foot in contact is
  pinned so it can't slide, and the pin lets go when the clip lifts it. When
  a clip slides a foot along the ground to change stance (an aim stance, a
  turn on the spot), the foot takes a small 6 cm step instead. In plain
  locomotion the ground layer (BoyFootPlant) still sets the soles on the
  sand and now locks the feet while he moves too.
- **Hands on a ledge (hanging):** each wrist goes to the ledge edge. The
  depth is always corrected. The height is corrected only near contact, so
  a hand the clip lifts to shimmy keeps its lift, and a hand clearly off the
  ledge is left alone. `AglsClimbing.fit_hands` also brings the body toward
  the wall, but only until his face or braced feet would meet it.
- **Braced feet:** a foot near the wall is set on it.
- **Inside a wall:** a hand or foot inside a solid is pushed out to its
  surface, quickly.
- **Solve:** analytic two-bone IK in the limb's own bend plane, so knees and
  elbows keep the animation's bend direction. Reach is capped at 98.5 % of
  the limb, so it never stretches or locks straight. Hands and feet keep
  their animated orientation, and a planted foot tilts half way to a slope.
  Each correction is capped in size, spring-smoothed and faded in and out.

`tools/anim_audit.tscn` measures contact quality per move: foot travel during
a stance, how deep a sole goes under the ground, the hand-to-ledge-edge gap
while hanging, and frames with a limb inside a wall. With `off=AglsContactIK`
it gives the same figures without the layer.

| Move | Layer off: slide / gap / in-wall frames | Layer on |
| --- | --- | --- |
| run | 12.7 cm / - / 0 | 0.5 cm / - / 0 |
| aim in/out | 52.9 cm (stance slid) / - / 0 | 0 / - / 0 |
| jump > land | 20.0 cm / - / 2 | 5.9 cm / - / 1 |
| stand > grab > hang | 13.4 cm / 25.9 cm / 34 | 3.5 cm / 22.7 cm / 0 |
| hang > shimmy | - / 45.2 cm / 0 | - / 14.6 cm / 0 |
| shimmy > corner | - / 46.7 cm / 15 | - / 14.6 cm / 12 |
| hang > climb up | 26.6 cm / - / 79 | 1.0 cm / - / 20 |
| walk > mantle | 69.1 cm / - / 10 | 46.3 cm / - / 9 |
| run > hurdle | 23.5 cm / - / 0 | 13.9 cm / - / 0 |
| all moves (in-wall frames) | 178 | 69 |

Each correction is faded in and out, but switching them on and off still
raises the audit's pose-pop sum: 229 cm → 258 cm. The largest single spike is
22 cm, on a hand during the drop to a ledge.

## Holding the AK (AGLS layering, ported)

The rifle overlay is AGLS's own layer blend, ported from the player's
`LayerBlending` graph (`docs/agls_graphs/LayerBlending.txt`):

1. **Neutral reference.** The base layer (AGLS's locomotion loops) is turned
   into an additive by comparing it with ALS's neutral stance
   (`ALS_N_Pose`), once in body space and once in each bone's local space.
2. **Overlay pose.** AGLS's AK-47 poses, the set that
   `RifleDefinition_AK47` assigns:
   - frames: stand relaxed 0, ready 2, aim 4; crouched relaxed 6, ready 7,
     aim 8 (read from the clip's pelvis height and its curves);
   - while aiming, the aim sweep sampled by pitch.
3. **Layering per region.** The overlay plus the locomotion additive, mixed
   region by region with the curves AGLS stores in that same clip:
   - legs, pelvis, spine and head: additive added in body space
     (`Layering_Spine_Add`, `Layering_Head_Add`);
   - arms: additive added in local space (`Layering_Arm_R_Add` = 0.4, so the
     firing arm swings a little with the walk), then laid on in body space
     (aiming: the gun stays on target while the body moves) or in local space
     (relaxed and ready: the arms lean and turn with the trunk), by
     `Layering_Arm_X_LS`;
   - fingers: from the overlay (`Layering_Hand_R`);
   - each region is then blended over the base by its `Layering_*` curve.
4. **ALS spine rotation.** A quarter of the aim yaw on each of four bones,
   only while the pose's `Enable_SpineRotation` is on.
5. **Hands.**
   - Both hands go where the source mannequin's are, as AGLS's IK retargeter
     does (`Retarget_Hand_X_BlendToSource`).
   - The AK rides the right hand (`hand_RifleSocket`).
   - After inertialization, the GRIP phase puts the left hand on the gun,
     using `ik_hand_l` relative to `ik_hand_gun` from the same pose frames,
     whenever the pose's `Enable_HandIK_L` is on.

`tools/agls/` now also exports each clip's curves (the Control Rig's
`*_CURVE_CONTROL` channels) to `<set>_curves.json` beside the glb.
`AglsLibrary.curves()` / `curve_at()` read them.

Not AGLS (see Known gaps): the overlay's legs and pelvis take full effect
only while he stands. Over the motion-matching loops, the leg additive
against `ALS_N_Pose` doubled the ready crouch into a lunge.

Checked by shooter_test: the AK on the socket, and the support wrist on its
AK grip (within 5 cm; the arm can't always reach it exactly). Close-up
stills: `res://tools/grip_probe.tscn`.

## Known gaps

- **Not yet ported from AGLS (next):**
  - Motion matching (`UpdateMotionMatching`, PoseSearch databases with
    trajectories, `AGLS_Player_AnimInstanceCore`): starts, stops, pivots
    and turn-in-place. The `NormalWalk` / `NormalRun` folders have the clips.
  - Its `BasePose_N` / `BasePose_CLF` weighting, so the overlay's legs can
    run during locomotion as AGLS does.
  - The climbing and traversal montages' notify timings beyond the climb-up
    (EarlyBlendOut, MovementAction): read them with /tmp/ue4tags.py-style
    tag parsing.

- The base locomotion plays AGLS's motion-matching loops by direction and
  speed, not AGLS's PoseSearch matching itself (its databases are Unreal
  data): no starts, stops or pivots yet.
- The hands on a ledge still end ~15 cm short of the edge on some hangs: the
  man's arms are shorter for his size than the mannequin AGLS was animated
  on, and the body may come only so close before his face or feet meet the
  wall.
- Raiders walk in straight lines (no navmesh), and don't climb.
- Not ported from AGLS climbing: rope swinging, ziplines, pickaxe climbing,
  ladders, narrow-floor walking, aiming while hanging.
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
- **Characters:** the man (AglsMan) has PBR materials of his own: baked skin
  maps with subsurface scattering, and a fabric weave on the shirt and
  trousers. `CharacterRealism` is only for the boy now, and the shooter
  doesn't use him.
- **AGLS assets are not in git.** Rebuild `game/art/third_party/agls/` from an
  AGLS checkout with `python3 tools/agls/build.py <AGLS path>` before running.
