# Shooter PoC — handoff (2026-12-10, updated)

**Agents continuing this work: read [AGENT_HANDOFF.md](AGENT_HANDOFF.md) first.**

Branch: `shooter-realism` on hafid753-rgb/desertgame. Engine: Godot 4.7.2.
Details of every system (and the full controls) are in [SHOOTER.md](SHOOTER.md); this page is where
things stand and what to do next.

## Where it is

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
- The rifle overlay is AGLS's own layer blend (FJWAN_LayerBlendingLogic),
  ported. The locomotion is an additive against ALS_N_Pose, laid over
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
0.5 s crawl / get up, double-tap a direction to roll.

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

## Checks (all passing, 2026-12-20)

```
godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn   # 35/35
godot --headless --path . --fixed-fps 30 res://tests/climb_test.tscn     # 34/34
godot --headless --path . --fixed-fps 30 res://tools/anim_audit.tscn     # body-sum 199-205 cm (the mantle/hurdle draw), hands in walls 0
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

## Animation fixes (2026-12-19, "it's still bad animations")

Details and numbers: AGENT_HANDOFF.md, Pass 3.
- **Aimed walk:** upright now, instead of a crouched lunge. Knee bend went from 137° to 52°, trunk lean from 43° to 26°.
  - He walks while aiming (AGLS's walk databases, not run starts).
  - AGLS's Step pose atlas is sampled as Step.
  - The legs are AGLS's own walk and run while moving.
- **Aim stance:** the feet no longer float 9 cm.
- **Stopping:** the planted foot no longer snaps 21 cm when a stop's root motion dies (stride warp eased instead of cut).
- **Leaving a roll:** no foot skating out of a roll.
- **Left as AGLS authored them:**
  - the run's forward lean;
  - ~~the bent-knee ready stance~~ (fixed 2026-12-20, below);
  - the shoulder-hold sprint. The one-hand sprint needs the owner's Cascadeur clip.

## Animation fixes (2026-12-20, pass 4)

Details and numbers: AGENT_HANDOFF.md, Pass 4.
- **Standing:** upright, no squat. He stands on AGLS's own idle legs under the rifle's upper body. Aimed, knee bend went from 70° to 35° and the hips are 11 cm higher.
  - The rifle overlay's leg stance applies only through rolls, where AGLS needs it.
  - The raiders get the same.
- **Slow walk (stick under 0.5, and the reel's aimed walk):** no longer crouched. When stride warping shortens his steps, it lifts the hips back to the clip's leg length, so the knees stop folding to make up the length.
- **Climbs:** they keep AGLS's own legs on both sides, so landings from a let-go and the climb-up slide less.

## Hands (2026-12-20, pass 5)

Details and numbers: AGENT_HANDOFF.md, Pass 5. The owner linked github.com/kevintngo/handcraft (MIT).
- **Fingers:** every AGLS clip's fingers now go through Handcraft's hand retarget (`HandcraftFingers`, before the contact layer). Before, his support fingers lay flat on the handguard, his right hand clawed beside the grip, and his fingers splayed on ledges. Now the left hand wraps the receiver, the right index lies along the frame at ready and on the trigger aimed, and hanging fingers drape over the edge.
- **Palms:** his palm sits where the mannequin's was (`AglsRifleLayer.palm_fix`), on both hand targets and the gun socket. His palm is a fifth smaller and turned 19–20° in the hand bone, so AGLS's targets held the gun 2.5 cm off his palm. The gun itself does not move.
- **Not used:** Handcraft's own takes (rod, case handle, climbing jug). On the AK they lost the trigger finger and closed the support fingers on air; on a flat ledge they curled into the stone.

## Hanging hands (2026-12-20, pass 6)

Details and numbers: AGENT_HANDOFF.md, Pass 6. In the pass-5 hands reel his hanging hands floated (fingertips 8-9.5 cm over the ledge, his face above it): the port aimed his wrists at invented points.
- **Palms:** now where AGLS's hang holds the mannequin's, measured from AGLS's own placement and clips (`tools/agls/study/hang_palms.py`): palms 3.4 cm over the edge, wrists 7 cm under it (AGLS's `HandsConstOffsetZ`).
- **Fingers:** rest on the top, not in it (AGLS's mannequin has them 1.8 cm in the stone).
- **No hand in the stone:** hands in walls 15 → 0 frames.
- **Mesh:** a needle off the right ring finger (one mis-skinned vertex in `man_body.glb`) is fixed, by `tools/vitruvian/fix_weights.py`.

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

## Godot 4.7 gotchas found here

- The modified skeleton pose is only readable inside `skeleton_updated`;
  elsewhere bones read as the raw clip.
- A partial `SkeletonModifier3D.influence` blends against the pose before ALL
  modifiers: fading a late layer strips earlier ones. Use `PoseFade`.
- A finished non-looping clip leaves nothing playing (rest pose for a
  frame): `BoyModel._play` holds the last frame.
- Run `--import` after adding a `class_name` script; headless tests need
  `--fixed-fps 30`.
