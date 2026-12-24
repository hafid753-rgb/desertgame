# AGLS → Godot rewrite: study and specification

Study of Jakub W's **AGLS v2.0.2 (UE 5.8)** done for a from-scratch Godot 4 rewrite.
Nothing in the game was changed while writing this. Every number below was read
from AGLS itself. Each one is tagged with its source:

- **[C++]** = the plugin source shipped with AGLS (`Plugins/*/Source`, ~56k lines, readable).
- **[BP]** = Blueprint bytecode, read with the Kismet disassembler in `tools/agls/study/`.
- **[Asset]** = serialized asset data: chooser tables, schemas, databases, presets, curves, anim-node settings.
- **[UE]** = Unreal engine behaviour AGLS relies on. Written from knowledge of engine source,
  not from AGLS files. Verify these against UE 5.8 source before relying on the exact constant.

Units are UE units (cm, cm/s, cm/s², degrees) unless marked. Godot needs ÷100 for lengths.

---

## 0. What changed versus my previous audit

The previous audit (chat, 2026-12-10) worked only from binary assets. This study read the C++
source, the chooser tables and the Blueprint bytecode. That corrects several of its claims:

| Previous claim | Actual (source) |
|---|---|
| Run should use the **Jog** databases at 3.3 m/s | The player component's `DefaultMovementPreset` is **MovementPreset_Relaxed** [Asset]. Run = **3.75 m/s fwd** on the **RelaxedRun** databases. Jog/3.3 m/s is the *Default* preset, which no pulled asset ever selects. |
| MM blend time 0.45 s | 0.45 s is the **AI** value [C++]. The **player** uses **0.5 s**, or **0.3 s** on the frame after landing [BP `Get_MMBlendTime`]. |
| RotationRate curve keys are per speed | The keys come in **pairs per gait**: walk (1,2), run (3,4), sprint (5,6). The pair is blended by acceleration magnitude [BP `CalculateGroundedRotationRate`]. |
| FootPlacement not used by the player | It **is** used, in the linked IK layer `AGLS_PlayerDefaultIK_Layer` [Asset]. |
| Rifle poses: the port samples generic `ALS_Props_Rifle_Poses` (stand frames 0/9, crouch 2/4) | Not what AGLS samples. The rifle graph samples frames 9–22 of **per-rifle pose assets**: default `ALS_Props_Rifle_M4A1_Poses`, overridden by `RifleDefinitionData.OverlayPosesPart01` [BP `ChoosePosesForRifle`]. |

---

## 1. Mistakes in the current Godot port (ranked by impact)

1. **Database selection is wrong in kind.** AGLS evaluates a chooser tree in **AllResults** mode
   (`EvaluateObjectChooserBaseMultiSoft`, `EEvaluateChooserMode::AllResults`) [BP `UpdateMotionMatching`].
   Every row whose conditions pass contributes its database, and **one search runs over the union**.
   For example, while running, Loops are always in the set, Starts are added when `GetIsStarting`,
   Pivots/Turns when `GetIsPivoting`, and so on. The port picks a single "group" per frame instead.
2. **Wrong databases per gait.** Port: run → `Run/*` (AGLS's sprint set); sprint → ALS V4 clip.
   AGLS (Relaxed preset): walk → `Walk-DefaultWalk` table, run → `Run-RelaxedRun` table,
   sprint → `Sprint-DefaultRun` table, which is the `Run/*` databases [Asset chooser].
   The RelaxedRun animations (132 clips) are **not LFS-pulled yet**.
3. **Root offset model is wrong.** AGLS: rotation offset mode **Accumulate** during normal grounded
   locomotion. The **Steering** node turns the animation's root toward the predicted facing, and
   the translation offset radius is **0** (`MaxOffsetRootBoneTranslation = 0` in the player CDO; the
   BP never sets it) [BP/Asset]. The port interpolates rotation back with half-life 0.1 and allows
   **45 cm** of translation offset. That caused the wall-clipping and the `_clamp_offset` hack.
4. **No CMC-equivalent movement model.** UE's CharacterMovement turns velocity toward the input
   direction through **ground friction** and brakes with friction × 2 plus a constant deceleration.
   The trajectory predictor simulates exactly that model, so prediction and capsule agree [C++ trajectory sim, UE].
   The port uses accel 14 / brake 18 m/s² with exponential turning, roughly 2.5–4× AGLS's values.
5. **Trajectory features wrong.** AGLS schemas use velocity, velocity-direction and facing at
   specific times, with per-sample weights (§4.7). The port has position + facing only, with no velocity.
6. **Cost model wrong.** AGLS: features normalised over one shared set (`ALS_PSN_NormalizeAll`),
   plus additive **per-database** `BaseCostBias` and `ContinuingPoseCostBias` (§4.6).
   The port uses a single 0.85 continue multiplier.
7. **Blending wrong.** AGLS: blend stack, HermiteCubic, 0.5 s (player), blend profile `FastRootAndIK`,
   interrupt only on state changes (§4.7). The port uses 0.1–0.18 s inertialization.
8. **Rifle built by hand instead of ALS layering.** AGLS composes `Overlay + (Base − BasePose)`
   per body region: spine/head/legs/pelvis in mesh space, arms in local or mesh space by curve,
   hands from the overlay. Region weights come from `Layering_*` curves (§4.10). The rifle overlay
   holds the gun in the pose; the virtual-bone hand IK only corrects the off hand.
   The port anchors the stock to the chest and IKs both hands to scaled static targets.
9. **Rotation model wrong** (§4.2). AGLS velocity mode uses CMC orient-to-movement at a curve rate
   of 230–600°/s. Looking/aiming uses a two-stage interpolation. Idle turn-in-place is driven by the
   `RotationAmount` animation curve.
10. **Not ported:** Steering, StrideWarping (in the blend stack and in the IK layer), FootPlacement,
    SlopeWarping, LegIK, DeadBlending, spins, lands, FromTraversal, wall collide, circling pivots,
    stairs databases, crouch/crawl/cover locomotion.
11. **Earlier mistakes already fixed:** contact curves vs footspeed curves; right hand yanked to the sling;
    spring-predicted stop glide; want_yaw overwritten; missing BoneMap imports; the model writing its own position.

---

## 2. AGLS architecture (player)

```
Input ─► Character BP (ALS_Base_CharacterBP)
           ├─ MovementParamsControlComponent [C++]  speeds, accel/brake/friction from curves, gait, direction state
           ├─ CharacterMovementComponent [UE]        velocity integration (friction model), orient-to-movement
           └─ UpdateGroudedRotation [BP]             capsule yaw per rotation mode
                 │
AnimInstance (AGLS_PlayerAnimBP ← AGLS_Player_AnimInstanceCore [C++] ← IWALS_AnimInstanceCpp)
   UpdateEssentialValuesSafe ─► GenerateTrajectory ─► predicates (IsStarting/Pivoting/...)
   ─► Chooser (AllResults) ─► MotionMatching node ─► BlendStack (+OrientationWarping, StrideWarping per blend)
   ─► Steering ─► OffsetRootBone ─► Slots/montages ─► DeadBlending
   ─► LayerBlending linked layer: Base + Overlay(linked layer per OverlayState) + BasePoses
   ─► aim rotations ─► Locomotion_ControlIK linked layer (FootPlacement, LegIK, SlopeWarping,
      StrideWarping, VB hand IK, ControlRig feet) ─► hit reaction / recoil layers
```
The node order is inferred from node and layer names. Pin wiring was not decoded (§8).

---

## 3. UE → Godot mapping

| UE | Godot 4 rewrite |
|---|---|
| CharacterMovementComponent | `CharacterBody3D` + a GDScript port of `CalcVelocity` / `ApplyVelocityBraking` / `PhysicsRotation` (§4.1) |
| AnimInstance thread-safe update | one `AglsAnimCore` node ticked after physics; plain data, no engine graph |
| Chooser table | JSON exported offline (decoder exists), evaluated in GDScript, AllResults |
| PoseSearchDatabase/Schema/Normalization | offline builder → per-database feature matrices + one shared mean/σ per normalization set |
| MotionMatching + BlendStack | custom player: N active clips (max ≈4), HermiteCubic weights, `FastRootAndIK` profile approximated |
| OffsetRootBone / Steering / Orientation & Stride warping | `SkeletonModifier3D`s in this order, ported from UE AnimationWarping maths |
| Linked anim layers (overlays) | one `OverlayLayer` resource per OverlayState producing a pose + curves |
| ALS layering | a `SkeletonModifier3D` that does the §4.10 blend chain |
| FootPlacement / LegIK / TwoBoneIK / virtual bones | own modifiers; VB = runtime transforms computed from `ik_*` tracks |
| Anim curves | must be **exported per clip** (footspeed, Layering_*, BasePose_*, RotationAmount, SteeringTargetTime, Enable_OrientationWarping, Enable_Transition, Weight_Gait, MovingTraversal, Disable_FootIK/Lock, Modify_Deceleration/GroundFriction, AimingRotationOffset, YawOffset) |
| `ik_foot_*`, `ik_hand_*` bones | **must be kept** in the data pipeline. Godot's humanoid BoneMap drops them, so store them as side tracks |

---

## 4. Subsystem specification

### 4.1 Movement model

**Gait → curve time** [C++ `MovementParamsControlComponent`]
- Allowed gait: standing and not aiming → desired gait, but sprint becomes run on stairs (alpha > 0.5).
  Aiming or crouched → sprint becomes run.
- `CanSetSprintGaitWhenNoInputs = false` (Relaxed). Sprint drops to run unless there is input or speed > 20.
- Mapped gait value (`UseInterpModeToCalculateGaitMap = true`): `SmoothGait = FInterpTo_Constant(SmoothGait,
  {1,2,3}[gait], dt, 8 + 2·|Δ|)`.
- `MovementCurve(SmoothGait)` gives X = MaxAcceleration, Y = BrakingDecelerationWalking, Z = GroundFriction.
  Anim curves `Modify_Deceleration` and `Modify_GroundFriction` are **added** to Y and Z.
- `UseDynamicParamsForSprintGait = true`: at SmoothGait ≥ 3, X is read at `3 + MapRangeClamped(speed, 700, 300, 0, 1)`.
- Max speed = per-gait speed vector (fwd, side, back), picked by `Curve_StrafeSpeedMap(|velocity angle vs actor|)`.
  Curve keys: 0°→0, 30°→0, 80°→1, 100°→1, 150°→2, 180°→2. Below 1 it lerps fwd→side, above 1 side→back.

**Player presets** [Asset `PlayerPresets/*.uasset`] (fwd/side/back, cm/s)

| Preset (mode) | Walk | Run | Sprint | Run DBs | Sprint DBs | Curves |
|---|---|---|---|---|---|---|
| **Relaxed** (velocity) | 200/180/150 | **375/375/360** | 500/350/310 | RelaxedRun | NormalRun | Stand_Relaxed, Rot_Relaxed |
| Relaxed (looking) | 200/180/150 | 375/370/340 | 500/350/310 | RelaxedRun | NormalRun | same |
| Relaxed (aiming) | 200/180/150 | 360/360/340 | 500/350/310 | RelaxedRun | NormalRun | same |
| Relaxed stairs | 100 | 160 | 240 | RelaxedRun | NormalRun | |
| Crouch (all modes) | 200/180/150 | 200/180/150 | 250/180/150 | – | – | Crouch_Default, Rot_Crouch |
| Default (unused) | 200/180/150 | 330/300/280 (aim 310/280/260) | 500/350/310 | Jog | NormalRun | Stand_Default, Rot_Default |

**Curves** [Asset] (time = mapped gait 0 idle … 3 sprint, 4 = dynamic sprint)

| Curve | t0 | t1 | t2 | t3 | t4 |
|---|---|---|---|---|---|
| Stand_Relaxed accel | 550 | 550 | 600 | 800 | 600 |
| Stand_Relaxed brake | 500 | 500 | 500 | 500 | 500 |
| Stand_Relaxed friction | 3 | 3 | 3 | 5 | 3 |
| Crouch accel / brake / friction | 700/500/4 | 750/500/4 | 800/500/4 | 800/500/4 | 400/–/4 |

**CMC velocity integration** [UE, verify]. Godot must replicate this exactly:
```
if accel != 0:   # with input
    v = v - (v - accelDir*|v|) * min(dt*GroundFriction, 1)     # friction turns velocity toward input
    v = v + accel*dt ;  clamp |v| <= MaxSpeed
else:            # braking, substeps of <= 1/33 s
    f = GroundFriction * BrakingFrictionFactor(2.0)
    v = v + (-f*v - BrakingDecel*v̂) * dt ;  stop if v reverses or |v| < 10
accel = inputDir * MaxAcceleration
```
The trajectory predictor runs the same step (`StepCharacterMovementGroundPrediction`) [C++].

### 4.2 Capsule rotation [BP `UpdateGroudedRotation`, `CalculateGroundedRotationRate`, `OnRotationModeChanged`]
- **Velocity mode:** CMC `bOrientRotationToMovement = true`, `bUseControllerDesiredRotation = false`.
  Yaw turns toward the acceleration direction at a **constant** `RotationRate.Yaw` (100 when crawling).
- **Rate** per frame: `MapRangeClamped(|AccelerationC|, 200, 1000, curve(kA), curve(kB))` for velocity mode,
  or `MapRangeClamped(aim yaw rate, 80, 200, …)` for looking/aiming. Keys (kA,kB): walk (1,2), run (3,4), sprint (5,6).
  No input → 600. Crawl → 100. `AccelerationC` = physical acceleration (Δvelocity/dt).
  - Rot_Relaxed: 1:400 2:230 3:500 4:250 5:600 6:300 (deg/s). Rot_Crouch: 400/150 for every gait.
  - Example: steady run (low acceleration) turns at 500°/s; while accelerating hard, 250°/s.
- **Looking / aiming, moving:** `Target = RInterpTo_Constant(Target, ControlYaw + curve(YawOffset), dt, rate)`,
  then `Actor = RInterpTo(Actor, Target, dt, 20)`.
- **Idle, aiming:** `LimitRotation(-100, 100, 20)`: only turns when the aim is more than 100° off.
- **Idle, looking:** if `|curve RotationAmount| > 0.4`, add `RotationAmount·dt·30` of yaw, i.e. the
  turn-in-place animation drives the capsule.
- `CanUpdateMovingRotation(40)`: IsMoving or HasInput or speed > 40.

### 4.3 Movement direction state (strafe selection) [C++]
- Velocity mode → always **F**.
- Otherwise angle = delta(input direction, orientation intent = control yaw).
  Thresholds (x, y, z, w) = F/B: (−60, 60, −120, 120); LL/RL: (−40, 40, −140, 140) (hysteresis).
  F in [x, y]; LL in [z, x]; RL in [y, w]; else B. Near 180° the angle is clamped to stop flipping.
- Recent direction: `MovementDirection_Recent` updates after the direction has held for 0.1 s.

### 4.4 Trajectory [C++ `PoseSearchGenerateTransformTrajectoryExtend`, BP `GenerateTrajectory`]
- History: **30 samples, one recorded every frame** (interval −1). Prediction: **25 samples × 0.05 s = 1.25 s**.
  Verified call: `(…, -1, 30, 0.05, 25)`, `bSolveRootMotionAsMovement = false` (the AI passes true).
- Config: `TrajData_Idle` when speed ≤ 1 cm/s and not IsMoving, else `TrajData_MovingA`.
  - Idle: `RotateTowardsMovementSpeed = 0`, `MaxControllerYawRate = 2`.
  - MovingA: `RotateTowardsMovementSpeed = 0`, `MaxControllerYawRate = 0`.
  - Other fields are engine defaults (BendVelocityTowardsAcceleration etc.; verify UE defaults).
- Inputs: velocity = CMC velocity (stairs case uses root delta); acceleration = CMC current
  acceleration, or `lerp(physical, input, 0.5)` when colliding.
- Facing: start sample = actor yaw composed with the mesh relative rotation. It **lerps along the
  shortest path over 10 samples** (8 when crawling) toward the simulated facing. Simulated facing =
  controller yaw rotated by the clamped yaw rate (looking/aiming), or the mesh facing
  (orient-to-movement). Character focusing (lock-on) can override it.
- World collisions applied unless LocomotionMode ∈ {4, 7, 8, 10, 15}.
- Derived values:
  - `Trj_PastVelocity` = velocity over [−0.15, −0.05]; `NearFuture` = [0.1, 0.2]; `Future` = [0.4, 0.5].
  - `TurnAngle` = yaw(Future) − yaw(Velocity).
  - `FutureFacingDelta` = summed yaw deltas through facings at t = 0, 0.5, 0.75, 1.0, measured
    against the **offset-root (mesh) rotation**, not the capsule.
  - Angular velocity: past [−0.4, −0.3], current [0, 0.2].
  - Circling when past and current yaw rates are beyond thresholds (stand: past ±160, current ±20,
    angle 30; gamepad past ±120; crouch ±130 / ±10 / 25). Requires `CirclingTime > 0.1 s`.
    CirclingTime rises by dt, falls by dt, clamped 0–0.4.

### 4.5 Predicates (player) [BP]
- `GetIsMoving`: |input acceleration| > 2 and |FutureVelocity| > 10.
- `GetIsStarting`: not Pivots-tagged and IsMoving.
  - Cover: Future ≥ v + 8 and Past < 30.
  - Crouch: Future ≥ v + 20 and Past < 100.
  - Stand: speed ≤ 100 and Future ≥ v + 80 and Past < 100.
- `GetIsStopping` [C++]: not IsMoving, |future| < 10, v > 10, not Pivots.
- `GetIsPivoting`: stand |TurnAngle| > 50 and not circling; crawl > 20; else > 50.
  `SmallDelta`: > 30 / 33 / 33 (walk/run/sprint) and not circling.
- `GetShouldTurnInPlace` (velocity or looking mode only): |FutureFacingDelta| ≥ 50, speed < 50,
  physical acceleration ≠ 0, grounded, LocomotionMode 0, not looting, |aim yaw rate| < 100,
  curve `Enable_Transition` > 0.85.
- `GetShouldSpinTransition`: speed > 20, not Turns-tagged, |FutureFacingDelta| > (90 if focusing and
  not aiming and not sprinting, else 120).
- `JustLanded_Light/Heavy`: land velocity Z above/below −500. `JustTraversed`: curve `MovingTraversal` > 0,
  |TurnAngle| ≤ 50, BaseLayer slot inactive.

### 4.6 Database selection (player chooser `AGLS_Player_PoseSearchDatabases`) [Asset]
Root: InAir → InAir table, else Grounded → Standing / Crouching / Crawling / Covering.
Standing: not moving → **Stand Idles**; walk → Walk table; run → Run table (by RunningDatabasesType);
sprint (not colliding) → Sprint table; stairs; WallCollide when colliding.
- **Stand Idles:** Idles (speed 0–20, no turn, no land); FromCrouch (stance transition);
  stops by speed: Walk_Stops 20–170, RelaxedRun_Stops 170–400, Run_Stops ≥ 400;
  TurnInPlace (when ShouldTurnInPlace); Idle lands light/heavy.
- **Run-RelaxedRun** (rows, conditions):
  - Starts_F/B/L/R by MovementDirection and IsStarting.
  - Loops_All (always unless landing).
  - GaitTransition (dir F, last gait Walk, not starting).
  - Turns_F / Pivots_FL_FR (dir F, IsPivoting).
  - Pivots_F_B_L_R (IsPivoting).
  - Spins_F/B/LL/RL (ShouldSpin, recent direction differs).
  - PivotsCircling (circle-shaped pivot, not starting, not spinning).
  - Lands light/heavy; FromTraversal.
- **Walk-DefaultWalk:** Starts_F_B / Starts_L_R by direction, Loops, GaitTransitions (from run/sprint),
  Turns_F, Pivots_F/B/FL_FR/BL_BR/LL/RL/F_Prisms by direction and recent direction, Spins, Lands,
  FromTraversal.
- **Sprint-DefaultRun:** Run_Starts_All, Run_Loops_All, Run_GaitTransition, Run_Turns_F, Run_Pivots_*,
  Run_Spins_F/B, Run lands, FromTraversal.
- Full row dumps are produced by `tools/agls/study/chooser.py` (§9).

**Per-database biases** [Asset] (a negative bias is cheaper):
Loops 0 / 0; Starts cont −0.05…−0.08, base −0.02; Stops cont **−0.2**; Pivots cont −0.02…−0.03;
Turns cont −0.03…−0.1; Spins cont −0.05…−0.1; TurnInPlace cont −0.2, base −0.1; Idles base **+0.1**;
WallCollide base −0.15; stairs base −0.45…−0.7.
Normalization set `ALS_PSN_NormalizeAll` for all standing locomotion (stairs use their own set).
Tags used by the logic: Pivots, Turns, Stops, Run_Stops, Spins, TurnInPlace, Collide.

### 4.7 Search, blend and post-processing
**Schemas** [Asset] (trajectory sample: time, features, weight; ×channel weight):
- `ALS_PSS_Default` (loops, pivots, turns, gait transitions):
  - traj ×1: −0.05 PosXY 0.5 | 0 VelXY+FacingXY 1 | 0.35 PosXY+FacingXY 1 | 0.7 VelXY+PosXY+FacingXY 1 | 1.0 VelDirXY 1.5
  - foot_l rel foot_r position ×1; foot_l/r velocity ×0.3; pelvis heading (Y axis) ×0.1.
- `ALS_PSS_Stop`: traj ×**5**: −0.05 PosXY 0.3 | 0 VelDir+VelXY+FacingXY 2 | 0.35 PosXY+FacingXY | 0.7 VelXY+PosXY+FacingXY;
  pelvis heading 0.3.
- `ALS_PSS_Starts` (RelaxedRun Starts L/R): traj ×2: −0.1 Vel+Pos+Facing 1.2 | 0 Vel+Pos+Facing | 0.35 Pos+VelDir |
  0.7 Pos+VelDir | 1.0 Pos+VelDir+Facing; foot position 0.7, velocity 0.4.
- `ALS_PSS_Spins`: −0.125 Pos+VelDir+Facing | 0 Vel+Pos+VelDir+Facing | 0.5 Pos+VelDir | 0.7 Vel+Facing | 1.0 VelDir 1.5;
  heading 0, foot velocity 0.35.
- `ALS_PSS_TurnInPlace`: −0.2 Facing | 0 / 0.3 / 0.7 Pos+VelDir+Facing (1, 1.1, 1.2) | 1.0 Facing 1.3; foot position 0.5.
- `ALS_PSS_Idle`: like Stop without the 1.0 sample, plus a pelvis Pose channel.
- `AGLS_PSS_Jump`: traj ×8, 3-D features.
- `AGLS_PSS_WallCollision`: traj ×4 out to 0.3 s.
- `AGLS_PSS_Stairs`: Phase curve ×2.
- All schemas: `NormalizeWithCommonSchema`; foot velocities share normalization group `FeetVelZ`.

**MM node** [Asset/BP]
- Blend HermiteCubic; play rate 0.85–1.15 (TurnInPlace 0.85–1.0; stairs 0.6–1.2).
- `MaxBlendInTimeToOverrideAnimation 0.03`; `PlayerDepthBlendInTimeMultiplier 1.1`; notifies filtered.
- Blend time 0.5 s (0.3 just landed); blend profile `FastRootAndIK`.
- Notify recency timeout 0.2 s (sprint 0.16 s).
- Interrupt (`InterruptOnDatabaseChange`) when any of these change: colliding, crawl enter/leave,
  stance, on-stairs, ground state, movement state, gait (unless the current DB is tagged Stops),
  locomotion mode → cover, databases finished loading; also cover idle transition.
  Otherwise **DoNotInterrupt**: the node keeps playing until the search finds a better pose.
- Other node fields are UE defaults (verify).

**Post-MM**
- OrientationWarping [Asset/BP]: Graph mode, RootBoneTransform space, spine_01–03 + ik_foot bones,
  `LocomotionAngleDeltaThreshold 135`, `RotationInterpSpeed 8`, `MaxRootMotionDeltaToCompensateDegrees 60`.
  Alpha = clip curve `Enable_OrientationWarping` (×0.2 when crawling).
  Direction = LastNonZeroVelocity (the lerp factor to NearFuture is 0).
- StrideWarping in the blend stack: alpha = 1 − clamp(Disable_FootIK_L + R), grounded only.
  StrideScaleModifier interp increasing 8; alpha interp 6 up / 12 down.
- Steering [BP]:
  - Enabled when the blend stack is active and IsMoving, or in air.
  - DesiredFacing = trajectory facing at `MapRange(curve SteeringTargetTime, 0, 1, 0.6, 1.2)` s
    (1.2 when crawling).
  - TargetTime = `MapRange(SteeringTargetTime, 0, 1, (Spins ? 0.3 : 0.3), 0.6)`; 0.2 on stairs; ×0.5 when aiming.
  - Node 2: `DisableSteeringBelowSpeed 10`, scale ratio 0.3–1.7. A second steering node is used for
    TurnInPlace when |RotationAmount| > 2.
- OffsetRootBone [Asset/BP]:
  - Rotation: Accumulate (grounded locomotion); Interpolate (crawl, half-life 0.1); Release while a
    montage slot is active, melee, inspect, vehicle.
  - Translation: Interpolate while grounded and moving (half-life 0.3 moving, 0.1 stopped), else Release.
  - Translation radius = 0.
- DeadBlending (curves BasePose_* filtered), `ExtrapolationHalfLife 0.5`, max translation velocity 400.

### 4.8 Essential values [BP `UpdateEssentialValuesSafe`]
- RootTransform = OffsetRoot node transform with yaw +90.
- ActorAcceleration = CMC input acceleration. Velocity = CMC velocity. Speed = |v.xy|.
- AccelerationC = Δv / max(dt, 0.001). LastNonZeroVelocity when speed > 5.
- `IsMovingC` = |input accel| > 0.01 and |velocity| > 0.2. The two operands are property-access
  bindings, read as input acceleration and velocity (same as the AI C++).
- AimYawRate = Δcontrol yaw / dt. RootYawChangeSpeed = FInterpTo(…, 6).

### 4.9 Ready / aim state
- **Player** [BP, rifle overlay state machine `ALS_OverlayState_Rifle`]:
  - Enter aim when the rotation mode is Aiming (enum 2).
  - Leave Ready once the state has run **> 3 s and speed > 10**.
  - Leave aim when not Aiming and the AI recoil slot weight < 0.5.
  - The aim transition anims are crossfaded by elapsed time / `ToAimingTransitionPlayRate`:
    one blend over 0.75–1, the other over 0–0.25.
  - States are skipped under tags PicaxeClimb, LadderClimb, … (`ShouldSkipReadyStateWhenTags`).
  - The full state-machine wiring is not decoded.
- **AI** [C++ `CreateOverlayPosesModeState`]:
  - Aiming → Aiming. On leaving aim → Ready for 3.0 s.
  - Ready → Relaxed when the timer < 0.2, or the timer < 1.5 and moving, or sprinting, in an action, or in air.

### 4.10 ALS layering [graph `LayerBlending` of AGLS_PlayerAnimBP, `docs/agls_graphs/LayerBlending.txt`]
(The C++ `JWAN_LayerBlendingLogic` is not used by the player and lays both arm passes on in mesh space. Below, MS and LS
are the space of the *blend*: LS arms turn with the trunk.)
```
AddMS = MeshSpaceAdditive(Base − BasePose)   AddLS = LocalSpaceAdditive(Base − BasePose)
Legs   = lerp(Base, Overlay ⊕ AddMS,                 Layering_Legs)
Pelvis = lerp(Base, Overlay ⊕ AddMS,                 Layering_Pelvis)
Spine  = lerp(Base, Overlay ⊕ AddMS·Spine_Add,       Layering_Spine)
Head   = lerp(Base, Overlay ⊕ AddMS·Head_Add,        Layering_Head)
ArmL/R = lerp(Base, Overlay ⊕ AddLS·Arm_X_Add,       Layering_Arm_X)
chain: Legs ←(pelvis mask, MS)Pelvis ←(spine mask)Spine·Layering_Spine ←(neck mask)Head·Layering_Head
       ←(arm mask MS)Arm·ArmX_MS ←(arm mask LS)Arm·Layering_Arm_X_LS ←(hand mask)Overlay·Layering_Hand_X
ArmX_MS = 1 − floor(Layering_Arm_X_LS)
```
Masks [Asset]:
- pelvis = pelvis with thighs at depth −1 (MS)
- spine = spine_01 depth 3 (MS)
- head = neck_01 (MS)
- arms = clavicle_l/r depth 1 (MS and LS variants)
- hands = finger roots + `VB LHS/RHS_ik_hand_gun`
- curves = `VB Curves`

`BasePose_N` / `BasePose_CLF` are smoothed with constant interp 1.4; `Weight_Gait` with interp 5.

### 4.11 Rifle overlay (`ALS_OverlayState_Rifle`) [Asset/BP]
- Poses: `RifleDefinitionData.OverlayPosesPart01`, falling back to `ALS_Props_Rifle_M4A1_Poses`;
  crawl uses `Part02`, falling back to `ALS_Crawl_Props_Rifle_M4A1_Poses`.
  The aim-transition anims come from the definition too.
- Aim sweeps: `ALS_Props_Rifle_Aim_Sweep` and `_Crouched`, sampled by AimSweepTime = map(pitch, −90…90 → 1…0).
- Moving arms: `Run_F_Arms`, `Sprint_F_Arms`, `Sprint_F_Impulse_Arms`, in the Locomotion sync group as
  AlwaysFollower, weighted by `1 − Weight_Gait`.
- Secondary motion: `ALS_N_SecondaryMotion` in the SecondaryMotion sync group, applied as an additive
  with mapped alpha 0.35→0 (and 0.2).
- Clipping poses `ALS_Props_RifleClipping_*` driven by a wall trace, FInterpTo 10.
- Cover-idle additive. Equip anims. Slots: OverrideOverlayPoses, AiRecoilSlot.
- BlendListByInt for hand-offset poses: cover/crouch index 0–3, blend 0.1.
- Hand IK [Asset IK layer]:
  - `CopyBone ik_hand_gun → VB RHS_ik_hand_gun` and `VB LHS_ik_hand_gun` (alpha curve `Set_VB_ToSource`).
  - `TwoBoneIK hand_l → VB RHS_ik_hand_l` and `hand_r → VB LHS_ik_hand_r`
    (alpha from `SetAlphaHandIK_L/R`, which reads Enable_HandIK curves).
  - Meaning: the virtual bones are parented under each hand's gun bone, so the left hand follows the
    gun held by the right, and vice versa.

### 4.12 IK layer (`AGLS_PlayerDefaultIK_Layer`) [Asset]
- FootPlacement:
  - pelvis MaxOffset 250, LinearStiffness 200, HorizontalRebalancing 0.5, MaxOffsetHorizontal 16.
  - Legs use `footspeed_l/r`, `Disable_FootLock_*`, `Disable_FootIK_*` (AGLS bug: both legs use `Disable_FootIK_R`).
  - Plant: UnplantRadius 20, ReplantRatio 0.2, UnplantAngle 60, ReplantAngleRatio 0.2.
  - Trace: start −30, end 60, sweep radius 3, max ground penetration 20.
- LegIK (soft 0.99, min rotation angle 15, knee twist correction).
- SlopeWarping (MaxStepHeight 65, foot size 4, interp 5).
- StrideWarping (scale interp 5).
- RemapCurves: `contact = (1 − contact)·100`.
- ControlRig `ALS_ControlRig_FootsIK` (alpha 1 − BasePose_Ladder) and `AGLS_Biper_FootPlacement`.
- Pushing hand IK and LookAt.
- AI simple foot IK [C++]:
  - sphere trace from foot +50 to −45, radius 0.1; foot height 13.5.
  - offset interp 30 when the target is below, 15 above; rotation interp 30.
  - pelvis goes to the lowest foot offset, interp 10 up / 15 down.

### 4.13 Aim values [C++]
- SmoothedAim = RInterpTo(control rotation, 10).
- Aim angle measured against actor yaw + curve `AimingRotationOffset`, lerped toward +180 by `Aiming_Offset_Type`.
- Spine yaw per bone = AimYaw / N (velocity mode excluded).
  Smoothed with RInterpTo_Constant at `map(|Δ|, 30..80 → 300..20)` (min 120 when aiming).

### 4.14 Other systems (all have readable C++) — inventory for later phases

| System | Source | Assets pulled? |
|---|---|---|
| Traversal / mantle / predictable jump | `Cpp_TraversalActionComponent` (990 lines), `ALS_TraversalAnims`, `ALS_MantleAssetChooser` | Traversal anims yes |
| Ledge climbing, corners, rope, zipline | `Cpp_DynamicClimbingComponent` (2.8k), `AGLS_AdvancedLedgesFinder` | partly |
| Cover | `Cpp_CoverSystemV2`, cover chooser rows | Cover anims yes |
| Ladder | `Cpp_LadderClimbingComponent` | – |
| Sliding / fall damage | `Cpp_FallDamageAndSliding` | – |
| Motion warping / matched montages | `JacobMotionWarpingComponent`, `Cpp_MatchedMontageComponent` | – |
| Rolls | chooser `AGLS_Player_RollMontagesResult`, `ALS_AnimMan_CharacterBP.GetRollAnimation`, `TryPlayRollMontage` (done, phase 8) | Rolls yes |
| Guns (attach, shot traces, dispersion, switching) | `AGLS_GunsFunctionalityHelper`, `AGLS_RifleModelDefinition` | Guns yes |
| Melee | `MeleeCombatCoreComponent` (1.9k) | – |
| Hit reactions / dying | `CombatCore` (`CombatHitReactionsDatabase`, `DyingSequencesDatabase`) | yes |
| Human AI (sight, cover search, behaviour) | `AGLS_HumanAI_*`, `ClimbingNavigation`, `STE_HumanAI_SightPerceptionCore` | – |
| AI anim instance (C++ mirror of the player logic) | `AGLS_AI_AnimInstanceBase` (2.5k) | – |

---

## 5. Proposed Godot architecture

```
game/agls/
  movement/agls_movement.gd        CMC port (§4.1) + MovementParamsControl (presets, curves, gait, direction)
  movement/agls_rotation.gd        §4.2
  anim/agls_anim_core.gd           essential values, trajectory (§4.4), predicates (§4.5)
  anim/agls_chooser.gd             evaluates exported chooser JSON, AllResults
  anim/agls_motion_matcher.gd      schema features, normalization, biases, interrupt rules, search
  anim/agls_blend_stack.gd         active clips, HermiteCubic weights, play-rate matching
  anim/mods/steering.gd, offset_root.gd, orientation_warp.gd, stride_warp.gd
  layering/agls_layering.gd        §4.10
  overlays/rifle_overlay.gd ...    §4.11, one per OverlayState
  ik/foot_placement.gd, leg_ik.gd, slope_warp.gd, hand_ik_vb.gd
tools/agls/
  export_clips.py                  clips + ALL curves + ik_* side tracks (no BoneMap loss)
  export_chooser.py, export_schemas.py, build_databases.py (UE sampling: schema sample rate, mirror off)
```
Data lives in gitignored folders (AGLS assets are never committed).

## 6. Build order and acceptance (one phase per session, verified by video + probe numbers)
1. **Data pipeline** (done 2026-12-10, `tools/agls/mm_data.py`):
   - clip export with curves and ik bones;
   - chooser, schema and database export;
   - pull the missing LFS animations (RelaxedRun, RelaxedWalk, Jumps, InAir, Crouch).
   - Accept when: feature vectors of 5 known frames match a reference within tolerance; curves present.
2. **Movement + rotation** (done 2026-12-10, `game/agls/movement/agls_movement.gd`, test `tools/agls_movement_test.gd`):
   - CMC port and Relaxed preset.
   - Accept when: start, stop and 180° tests give velocity curves equal to the analytic CMC
     integration; turn rates match §4.2.
3. **Trajectory + predicates** (done 2026-12-11, `game/agls/anim/agls_trajectory.gd`, test
   `tools/agls_trajectory_test.gd` 25/25).
4. **Chooser + MM + blend stack** (done 2026-12-11, `game/agls/anim/`): starts, loops, turns, stops,
   pivots, idle chosen from the right databases (`tools/loco_probe.tscn`); no churn.
5. **Steering + offset root + orientation warping** (done 2026-12-11; stride warping not ported).
6. **Layering + rifle overlay + VB hand IK** (done 2026-12-11; owner chose AGLS's right-hand rig).
7. **IK layer:** foot placement, leg IK, slope warping (FootPlacement done 2026-12-12, `agls_foot_placement.gd`; LegIK and SlopeWarping not yet).
8. **Crouch, crawl, roll, climbing timing** (done 2026-12-12, AGENT_HANDOFF phase 8):
   - Sources: `ALS_Base_CharacterBP` (CheckCanEndCrawl, Crawl-DoEveryFrame,
     UpdateCrawlRotation, CalculateGroundedRotationRate, TryPlayRollMontage,
     UpdateMoveModelOnStateChanged), `ALS_AnimMan_CharacterBP.GetRollAnimation`,
     `AGLS_PlayerAnimBP` (UpdateMainStates, Get_MMInterruptMode,
     StanceTransitionTimer), `AGLS_PlayerDefaultIK_Layer.GroundFootsAlpha`,
     `ALS_OverlayState_Rifle` (GetBasePoseCLF, RifleOverlayPosesCrawl),
     `RifleDefinition_AK47`, `MovementPreset_Crawl`, `MovementCurve_Crawling`,
     `AGLS_Player_RollMontagesResult`, `PSD_Dense_Rolls`, roll montages
     (MMAM_*), `BP_DynamicClimbingComponent_v2` (SequencePlayTime).
   - Accept: chooser picks per segment in `loco_probe.tscn -- script=stance`;
     climb test rolls; video.
9. Later phases: traversal, cover, the rest of climbing (grab timing, the
   ledge-climbing anim graph), AI, using §4.14 sources.

## 7. Engine references (checked against UE docs 2026-12-11) and remaining unknowns
AnimBP node overrides decoded with `anim_nodes.py` (everything else is engine default):
- MotionMatching: HermiteCubic, PlayRate 0.85–1.15, filter notifies, MaxBlendInTimeToOverride 0.03,
  PlayerDepthBlendInTimeMultiplier 1.1; BlendTime comes from the `Get_MMBlendTime` binding.
  **Not overridden:** PoseJumpThresholdTime, PoseReselectHistory, SearchThrottleTime, MaxActiveBlends.
- OffsetRootBone: `RotationHalfLife 0.1`. Steering_0: `DisableSteeringBelowSpeed −1`.
  Steering_2: below 10 cm/s off, scale 0.3–1.7. Both have a bool alpha blended over 0.1 s, linear.

UE documentation semantics (Pose Search / Animation Warping API pages, UE 5.3+ Python API):
- `SearchThrottleTime`: the minimum time between searches. The locomotion default searches on
  every update.
- `PoseJumpThresholdTime`: never jump to poses of the same segment within this time of the
  continuing pose.
- `PoseReselectHistory`: a pose picked within this many seconds can't be picked again, across all
  segments. The debugging page says it is on in the default configuration. Port value 0.3 s
  (engine header default, from memory; the docs give no number).
- `PlayRate` range: compensates for speed differences between the movement model and the clip.
- Trajectory: samples are in SkeletalMeshComponent space.
- Blend stack: MaxActiveBlends > 0 enables it. Overflow is accumulated into a stored pose.
- Steering: (1) scales the clip's root-motion rotation within `AnimatedTargetTime` so the clip
  reaches `TargetOrientation`, clamped to [Min, Max]ScaleRatio; (2) any remaining error is added
  as a spring correction that converges in roughly `ProceduralTargetTime`. Below
  `DisableSteeringBelowSpeed` it is fully off.
- StrideWarping: `StrideScale = LocomotionSpeed / RootMotionSpeed`; skipped below the minimum
  root-motion speed (starts/stops).
- OrientationWarping: it twists the spine and rotates the IK feet toward the locomotion direction,
  with the split set by `DistributedBoneOrientationAlpha`. Above the angle threshold, the
  direction is inverted (back-pedal instead of a 180° warp).
- Holden, "Code vs Data Driven Displacement": the simulation object (capsule) is authoritative
  and the character is pulled toward it. AGLS does exactly this: translation radius 0 (the mesh is
  locked to the capsule position); rotation accumulates from the animation and is steered back.

More engine behaviour confirmed in the docs and used by the port:
- `EInputQueryPose::UseContinuingPose` is the default for pose channels: the query reuses the
  continuing pose's database features when its schema matches (AGLS doesn't override it).
  They are the features of **one row** (`FSearchContext::ContinuingPoseValues`, by database and pose index), never a lerp of
  two: with a lerp the playing clip loses against its own other cycles every second step (the tip-toe run, 2026-12-24).
- NormalizationSet: channels are normalized together across the set's databases when
  `CanBeNormalizedWith` holds (same class and cardinality, same NormalizationGroup or settings).
- Database `PoseSearchMode` isn't set in AGLS: engine default PCAKDTree.

Values read from the AnimBP class defaults (`class_defaults.py`):
- Locomotion Steering: AnimatedTargetTime 2, RootMotionThreshold 1, DisableSteeringBelowSpeed 10,
  DisableAdditiveBelowSpeed −1, scale 0.3–1.7, alpha bool 0.1 s linear.
- Turn-in-place Steering: AnimatedTargetTime 5, ProceduralTargetTime 0.2, scale 0.5–1.5, never off.
- OrientationWarping: DistributedBoneOrientationAlpha 0.5, MaxCorrectionDegrees 180,
  MaxRootMotionDeltaToCompensateDegrees 60, CounterCompensateInterpSpeed 45,
  MinRootMotionSpeedThreshold 10.
- StrideWarping: scale clamp 0–1, interp 8 up / 10 down, MinRootMotionSpeedThreshold 10;
  `CanUseStrideWarpingInBlendStack` true.
- OffsetRootBone: MaxTranslationError/MaxRotationError −1, no velocity clamps.

Still unknown:
- `FPoseSearchTrajectoryData` defaults.
- Steering's additive formula (port: remaining error x dt / ProceduralTargetTime).
- The `FastRootAndIK` blend profile weights live in the skeleton asset (decodable).
- AnimGraph pin wiring (exact node order) is not decoded. The order in §2 is inferred.
- Character focusing: which property-access bindings feed `GetTrajectoryInFacingProperties`.

## 8. Tools (in `tools/agls/study/`)
- `kismet.py`: Kismet bytecode disassembler for UE5 BP functions (`python3 kismet.py <uasset> <Function>`).
- `chooser.py`: decodes ChooserTable / InstancedStruct assets to JSON; `chooser_table.py` prints rows.
- `softpaths.py`: soft-object-path table reader (resolves database names).
- `curve_keys.py`: RichCurve key scanner (movement and rotation curves).
- `schemas.py`, `databases.py`: dump PoseSearch schemas and database settings.
