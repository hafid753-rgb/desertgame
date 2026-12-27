# Shooter PoC — handoff (2026-12-10, updated)

**Agents continuing this work: read [AGENT_HANDOFF.md](AGENT_HANDOFF.md) first.**

Branch: `shooter-realism` on hafid753-rgb/desertgame. Engine: Godot 4.7.2.
Details of every system (and the full controls) are in [SHOOTER.md](SHOOTER.md); this page is where
things stand and what to do next.

## Where it is

- **It is to be an online game** (owner, 2026-12-26): docs/ONLINE.md, a study; nothing built yet.
- **On the iPhone since 2026-12-26** (iPhone 12 or newer; an Xcode project made by `tools/phone/build.py`): AGENT_HANDOFF.md, "On the iPhone: Saragiphone".
- **The map is the ruined square of Nouakchott since 2026-12-24** (houses to enter, loot drawn anew every game, dunes,
  marsh, the dead at large): [TEVRAGH_ZEINA.md](TEVRAGH_ZEINA.md), "What is left of Nouakchott".

- Third-person cover shooter on the Hafid desert: a Mauritanian man in a
  T-shirt (AglsMan: CC0 Vitruvian body morphed with CharMorph's CC0 morphs)
  with AGLS's AK-47; 7 raiders (the same man, dark clothes) with cover AI.
- **Walk, run and idle are AGLS motion matching** (2026-12-10): AGLS's own
  player databases (starts, loops, stops, pivots, turns, gait transitions)
  and its schema features, searched in GDScript (`AglsMotionMatching`).
  See AGENT_HANDOFF.md §4a; `tools/loco_probe.tscn` shows it.
- AGLS animation only: walk, run, idle, sprint, jumps, falls and landings
  come from the new `agls_loco` set; cover, rifle, climbing, traversal,
  rolls, reactions and deaths come from the other AGLS sets.
- IK correction layer (`AglsContactIK`), the last modifier on the skeleton:
  feet on the ground with no sliding (stance changes become small steps),
  hands on the ledge edge while hanging, braced feet set on the wall, limbs
  pushed out of walls. Figures are in SHOOTER.md.
- The rifle overlay is AGLS's own layer blend (the `LayerBlending` graph of
  AGLS_PlayerAnimBP, corrected 2026-12-23), ported. The locomotion is an additive against ALS_N_Pose, laid over
  AGLS's AK-47 poses region by region using that clip's Layering_* curves
  (now exported as <set>_curves.json). The hands follow AGLS's IK
  retargeter, and the left hand goes on the gun after inertialization. The
  earlier hand-made aim (torso twist, cheek drop, shoulder pocket) is gone.
- Realistic look by default: Sky3D sky, PBR sand (Poly Haven), PBR
  cloth/skin on the characters (`game/shooter/character_realism.gd`).
- AGLS ledge climbing (grab, hang, shimmy, corners, jump up/back, climb up,
  drop to ledge, let go), traversal (hurdle, vault, mantle) and rolls,
  ported from AGLS's C++/Blueprint logic (`game/shooter/agls_*.gd`).
- Transitions polished: pose pops measured by `tools/anim_audit.tscn`,
  566 cm -> 256 cm summed over 15 transitions.
- AGLS extractor fix (ea8d82e): clips keying UpperArm_L/Thigh_R/Pelvis/Head
  lost those tracks (case-sensitive match), so 48 clips (climb-up, vaults,
  2 m mantle, hit reactions, injured set) had T-pose arms and legs. Rebuild
  the AGLS assets with `tools/agls/build.py` to get the fix.

Controls: WASD move, Shift sprint, mouse look, RMB aim, LMB fire, R reload, E cover,
Space jump/climb/vault (crouched: stand up), Left Alt tap crouch / stand
(also drops onto a ledge at an edge, lets go while hanging), Left Alt hold
0.5 s crawl / get up, double-tap a direction to roll, Left Ctrl walk.
**1** rifle, **2** M9, **3** Desert Eagle (the same key again: one hand or two). At a pickup's door **E** gets in
and out; driving: WASD, Space handbrake, Shift all gears, F lights. **V** a blow with the rifle's butt.

New on 2026-12-23 (details in AGENT_HANDOFF.md, last chapter): the avenue rebuilt, two pistols from AGLS, a
pickup he can drive, AGLS's zombies (`zombies=<n>`), `tests/zombie_test.tscn`, `tests/pickup_test.tscn`.

On the branch `shooterrealismzombies` (same day; first chapter of AGENT_HANDOFF.md): **the breakdown**,
`game/shooter/breakdown.tscn`: hold the street with two others while the mechanic mends the pickup, then keep it from
the four who come for it. Eight people in Mauritanian and field dress, zombies in daraa and haouli whose limbs come
off, `tools/breakdown/` which films it, `tests/breakdown_test.tscn`.

## Setup on a new machine

The AGLS assets are Jakub W's (Patreon; used with his permission) and are
**not in git** (`.gitignore`). Rebuild them from the private fork:

```
git clone https://github.com/hafid753-rgb/AGLS && (cd AGLS && git lfs pull)
python3 tools/agls/build.py /path/to/AGLS
python3 tools/agls/mm_build.py /path/to/AGLS     # motion matching set + index
godot --headless --path . --import
```
Both scripts also write the sets' `.glb.import` files with the BoneMap
(gitignored with the sets; without them nothing is retargeted).

Without them the shooter scene has no rifle, cover or climbing clips.
The `agls_loco` set needs these files pulled from LFS as well:
`AnimationExamples/Base/{Locomotion,InAir}/ALS_N_*`,
`AnimsMM/Normal{Idle,Walk,Run}/MM_Neutral_*_Loop*`.

The man is committed (CC0/MIT) under `game/art/third_party/vitruvian/`.
To rebuild him, clone ibrews/VitruvianGodot and Upliner/CharMorph-Vitruvian,
then run `tools/vitruvian/build_man.py` (numpy, scipy, opencv, OpenEXR) and
`tools/vitruvian/build_hair.py` (needs `pip install bpy`).

## Checks (all passing with motion matching, 2026-12-10)

```
godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn   # 30/30
godot --headless --path . --fixed-fps 30 res://tests/climb_test.tscn     # 27/27
godot --headless --path . --fixed-fps 30 res://tools/anim_audit.tscn     # body-sum 290 cm with matching (268 with -- mm=off)
godot --headless --path . --fixed-fps 30 res://tools/loco_probe.tscn     # every motion-matching pick, logged
```

Videos/stills need a display (xvfb-run), Movie Maker at about 0.6 fps:
`tools/climb_reel.tscn` (video), `tools/climb_probe.tscn` (stills to /tmp).

## AGLS study (2026-12-10)

What AGLS's AnimBP, rifle overlay and IK layer actually do (decoded node
settings) is in AGENT_HANDOFF.md §4b. Applied:
- the rifle's running/sprinting arm cycles, synced to the feet;
- the secondary (breathing) motion;
- Orientation Warping with AGLS's settings;
- foot locking from the clips' foot-speed curves;
- AGLS's motion-matching constants.

## AGLS rewrite for Godot (university project, 2026-12-10)

The plan is `docs/AGLS_GODOT_REWRITE_SPEC.md`; progress is in AGENT_HANDOFF §4a-bis.
- Phase 1 (data) is done.
- Phase 2 (movement) is done. The hero now moves and turns with AGLS's movement
  component and UE's CMC equations: run 3.75, sprint 5.0, aimed run 3.6 m/s.
- Phases 3-5 are done (2026-12-11): the hero's walking and running are now
  AGLS's motion matching end to end — trajectory, predicates, database
  chooser, UE pose search, blend stack, offset root, steering, orientation
  warping. Planted-foot slide on the scripted run: 284 cm (old) -> 109 cm.
- Owner on the hands and rifle hold (2026-12-21): "Pretty good now".
- Owner confirmed walking/running (2026-12-11, "about 95% right").
- Phase 6 done: AGLS rifle state machine, AGLS right-hand gun rig (owner
  chose it over the chest anchor), layering per the C++.
- Phase 7 done: AGLS FootPlacement (AglsFootPlacement).
- Phase 8 done (2026-12-12, 142f618): crouch and crawl (AGLS input, presets,
  capsules, crawl rotation, chooser stance/state, stance transitions,
  interrupt mode), the rifle overlay's crouch and crawl pose sets, foot IK
  off while crawling, the AGLS roll (direction states, roll chooser,
  branch-in motion matching, rotation warp, blend-out) and AGLS's climbing
  move durations, and the aimed turn in place standing, crouched and prone
  (AGLS's prone is its crawl). Details: AGENT_HANDOFF §4a-bis, phase 8. Waiting on the
  owner's review of the video.
- Crawl IK (2026-12-13): AGLS's own crawl IK layer (ALS_IK_Control_Crawl,
  the ALS_CrawlingFullBodyIK Control Rig) replaces the invented contact
  layer while crawling: feet, hands and chest traced to the ground, sprung,
  tilted to its slope, one Full Body IK. AglsPBIK is now a rigid-body
  solver. Details: AGENT_HANDOFF §4-pre.

- Climbing feet (2026-12-19): AGLS's FootsIK_ClimbingMode ported
  (AglsClimbFeetIK): wall traces per foot from the clip's Enable_FootIK
  curves, feet set 19.5 cm off the face, two-bone legs. Also fixed: IK
  layers vanished on scrubbed (climbing) clips because the zero-delta
  re-evaluation skipped them (AglsPassCache). Details: AGENT_HANDOFF §4-pre.
- Climb over the top (2026-12-20): AGLS v2.0.2's own path,
  CheckAndTryStartMantle -> CheckMantle -> MantleStart (MAM_Neutral_Mantle_2m
  from a hang, motion matched, warped, blended out on input). The owner's
  reference video is AGLS v1.7.0, whose climb up is quicker; which to match
  is his call. Motion-matching export: AGLS's Blueprint feature channels
  (ledge position/heading from the InteractionTransform), DataPreprocessor
  None, per-database normalization, PSD_TraversalAction. Details:
  AGENT_HANDOFF §4-pre (2026-12-20 notes).
- Jumps between holds (2026-12-20): AGLS's JumpNextLedge, the blend of its
  jump blend spaces by SmoothJumpDirection / JumpLength / free-hang alpha,
  the capsule moved by the blended Extract_Root curves
  (ExtractedTransformsInterpolation). Details: AGENT_HANDOFF §4-pre.
- Hang pose (2026-12-20): the Idle state's HandDirection reach (the hang
  leans and reaches toward the held direction, AGLS's DirectionBlend blend
  spaces and Reach additives) and the jump-back preparation pose.
- Climbing layer (2026-12-20): the feet IK now runs in the hang and jumps
  (it never did: BasePose_CMC_Climbing), AGLS's hand IK onto the ledge
  (AglsClimbHandsIK), the head correction additive, the jump-end additive's
  slot alpha; the shimmy as AGLS's ShortMove (the capsule chases the ledge
  18 cm ahead at a speed that follows the hands' steps, the move-cycle blend
  spaces played at its rate).
- Corners, jump back, air grab, drop to ledge (2026-12-20): AGLS's
  StartCorner / StartJumpBack and ChooseInterpolationMethod's branches
  (corner curves, the jump back's 180 turn, the Action-None grab: the
  clips' Extract_Root curves with RotationBlendingCurvesP2).
- Rolls (2026-12-20): AGLS's OverlayOverride during every roll (the rifle
  overlay switches to its in-air pose frame, arms in component space, right
  arm FK) and the hand-back as UE's Montage_Stop (a 0.25 s crossfade with
  the roll still playing; it was an inertialization that left him kneeling
  ~0.75 s). An aimed roll keeps the aim camera (AGLS picks camera rigs by
  rotation mode, which a roll keeps). Details: AGENT_HANDOFF §4 Roll.
- Planted feet (2026-12-20): the old contact layer stopped pinning feet
  under AGLS's FootPlacement, and the leg IK keeps the foot's animated
  rotation (UE LegIK). Planted-ball drift: crouched aim turn 46.5 -> 5.9 cm,
  run start 28.8 -> 7.2 cm, standing aim turn 18.3 -> 3.1 cm. Prone turns
  unchanged (AGLS has foot IK off while crawling; the crawl IK has them).
- Aimed stance (2026-12-21): planted feet are on the ground while aiming
  (they floated 15-50 cm in aimed movement and sank ~25 cm crouched), and he
  no longer sits 28 cm too low. Causes and audits in AGENT_HANDOFF ("Aimed
  feet"). Low cover and the grounded parts of rolls have AGLS's foot
  placement too. The rifle, crawl and hang pose sheets now play stepped, as in AGLS.
- The private repo's `godot-export` branch was updated (2026-12-20,
  dc79cc7) with that day's data (mm/, traversal database, montage warps,
  blend spaces, curve_assets.json); its older agls_mm_curves.json /
  agls_mm_index.json and .import files were kept.

## Owner's latest ask (2026-12-10)

"Still weird and clunky: study how AGLS does it and replicate it" for the AK
hold, walking and running, climbing and vaulting, and transitions. Done: the
AK hold, through the layering port. Next, in this order:
1. Motion matching: **done and tuned once** (AGENT_HANDOFF §4a, §5.1 for
   the audit before/after). Next: the side-roll and mantle exits, spins and
   lands databases.
2. BasePose_N / BasePose_CLF weighting, so the overlay's legs can stay on
   while moving. They are off while moving now (legs_weight in
   AglsRifleLayer), because the legs went into a lunge.
3. Climbing and traversal: read each montage's notifies (EarlyBlendOut,
   MovementAction) and play rates, as already done for the climb-up.

## Open decisions / next steps

1. **Done (as a civilian in a T-shirt): a Mauritanian man.** The original
   request was a soldier. The kid does
   not fit. Proposed: grab3d.com's CC0 rigged soldier
   (https://grab3d.com/dl/soldier-rigged/soldier-rigged.glb, 13 MB), retargeted
   to the humanoid profile, camo recoloured to desert sand/brown, a tan chech
   from the existing scarf code, a Mauritanian flag shoulder patch (the patch
   is new work: get the owner's OK). Blocked: grab3d.com is not reachable
   from the cloud sandbox; allow it in claude.ai Settings > Capabilities or
   attach the file. Keep the file local/gitignored like AGLS. The raiders
   use the same kid body and need the same swap.
2. (Old) **Daraa removal** was tried and reverted: the shirt and trousers are part
   of the same `cloth` surface of boy2.glb's Clothes mesh, so removing it
   leaves the bare base body. Solved by the soldier model, not by stripping.
3. Remaining transition hotspots (anim_audit): stand > grab > hang 41 cm
   (the clip's own fast reach), aimed side roll 32, run > roll > run 27,
   hurdle exit 22.
4. AGLS clips are authored for an adult mannequin; on the kid's proportions
   the climbing reads stiff. The adult soldier should look more natural.
5. Before shipping anything: AGLS includes Epic/ALS content licensed for
   Unreal only (see game/art/third_party/agls/CREDITS.md).

## Rules the owner set for this project

- Use existing repos and open-source assets; don't build anything from
  scratch without asking first.
- Commit to this branch; AGLS files never committed (ported GDScript is OK
  to push publicly).

## The scavenger (2026-12-22)

The player is a new man made from nothing in Blender (`tools/scavenger/`): desert scavenger, new face, on AGLS's skeleton. He loads when `game/art/survivor/Scavenger.glb` and `Scavenger_tex/` are there (private zip), else North, else the plain man. The zip unzips over the project folder; the first opening in the editor imports him for a few minutes. `-- man=north` brings North back. Awaiting the owner's verdict. Details: AGENT_HANDOFF.md, last section.

## North's overhaul (2026-12-22)

New clothes, rucksack with bedroll, scarf and hair on the same rig and likeness; built by `tools/north/overhaul/`, awaiting the owner's verdict. Details: AGENT_HANDOFF.md, last section.

## Traversal (2026-12-22)

Hurdles, vaults, high vaults, 1 m mantles and 2 / 2.5 m climbs now run AGLS's own chooser, motion-matched start and warp windows, with the rifle in the right hand. Details, exporter fixes and known limits: AGENT_HANDOFF.md, "Traversal". Waiting for the owner's verdict.

New character (North) in the game, AGLS elbow rule for the rifle hands, head motion restored in every clip: AGENT_HANDOFF.md, "North in the game". Waiting for the owner's verdict.

## Godot 4.7 gotchas found here

- The modified skeleton pose is only readable inside `skeleton_updated`;
  elsewhere bones read as the raw clip.
- A partial `SkeletonModifier3D.influence` blends against the pose before ALL
  modifiers: fading a late layer strips earlier ones. Use `PoseFade`.
- A finished non-looping clip leaves nothing playing (rest pose for a
  frame): `BoyModel._play` holds the last frame.
- Run `--import` after adding a `class_name` script; headless tests need
  `--fixed-fps 30`.
- `get_rest_info` finds nothing when a swept shape stops exactly touching a
  surface: look a millimetre further along the motion (`AglsTrace._sweep`).
