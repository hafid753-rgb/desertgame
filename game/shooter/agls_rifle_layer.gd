class_name AglsRifleLayer
extends SkeletonModifier3D
## The Rifle overlay state of AGLS (ALS v4 layering), on the boy's rig.
##
## OVERLAY (before the foot plant): the upper body takes AGLS's rifle pose
## clips over whatever the base layer plays: Relaxed / Ready from
## ALS_Props_Rifle_Poses (stand: frames 0 / 9, crouch: 2 / 4), Aiming from
## ALS_Props_Rifle_Aim_Sweep(_Crouched) sampled at AimSweepTime, actions
## (reload, shot recoil) on top. Then ALS's spine rotation: the aim yaw / 4
## on each of Spine, Chest, UpperChest, Neck.
##   AimSweepTime = MapRangeClamped(AimingAngle.Pitch, -90, 90, 1, 0)
##   SpineRotation.Yaw = AimingAngle.Yaw / 3
## (UHelpfulFunctionsBPLibrary::UpdateAimingValues, AGLS)
## HANDS (last): ALS hand IK. The clips carry the hand targets as the
## mannequin's ik_hand_r / ik_hand_l bones (the arm bones of the overlay
## poses are not on the weapon); they are evaluated from the same clips at
## the same times, taken relative to UpperChest, scaled to the boy's arms,
## and both arms are solved onto them. The weapon rides AGLS's
## hand_RifleSocket on the solved right hand.

## GRIP (after every other pose layer, inertialization included): the
## weapon rides the final right hand, and the left hand is put exactly on the
## AK's handguard where AGLS's AK-47 poses hold it (the grip relative to the
## gun, from ALS_Props_Rifle_AK-47_Poses: the overlay AGLS assigns the AK in
## RifleDefinition_AK47), so no later layer can move a hand off the gun.
enum Phase { OVERLAY, HANDS, GRIP }

## AGLS's AK-47 overlay poses (RifleDefinition_AK47 -> OverlayPosesPart01):
## the generic rifle poses hold the support hand ~20 cm further back, on an
## M4-length handguard (on the AK that is the magazine well).
const POSES := "agls_rifle/ALS_Props_Rifle_AK-47_Poses"
const SWEEP := "agls_rifle/ALS_Props_Rifle_Aim_Sweep"
const SWEEP_C := "agls_rifle/ALS_Props_Rifle_Aim_Sweep_Crouched"
## Crawling (RifleDefinition_AK47 -> OverlayPosesPart02, the rifle overlay's
## RifleOverlayPosesCrawl, blended in by BasePose_Crawl), and its aim sweep.
## Same frame layout as the standing set (Enable_SpineRotation marks aim
## frames 4 / 5 / 8 in both): relaxed 0, ready 2, aim 4.
const POSES_CRAWL := "agls_rifle/ALS_Crawl_Props_Rifle_AK-47_Poses"
const SWEEP_CRAWL := "agls_rifle/ALS_Crawl_Props_Rifle_Aim_Sweep"
enum Slot { RELAXED, READY, AIM }

## The pistols: AGLS's overlay states Pistol 1H and Pistol 2H, built like the
## rifle's (three states, a pose sheet, a crawl sheet, aim sweeps; decoded in
## docs/agls_graphs/Pistol_*.txt). %s is the gun's own sheet (PistolDefinition:
## OverlayPosesPart01). A held pistol is attached to VB RHS_ik_hand_gun
## (AGLS_PlayerGunsFunctionalityExtend, AttachPistolTo): the pose's weapon bone
## as it sits in the right hand; the right hand is the pose's own (no IK) and
## the left one is IK'd onto the gun where Enable_HandIK_L says so.
const PISTOL_POSES := {"1h": "agls_pistol/ALS_Props_Pistol_%s_1H_Poses", "2h": "agls_pistol/ALS_Props_Pistol_%s_2H_Poses"}
const PISTOL_CRAWL := {"1h": "agls_pistol/ALS_Crawl_Pistol_1H_Poses", "2h": "agls_pistol/ALS_Crawl_Pistol_2H_Poses"}
const PISTOL_SWEEPS := {
	"1h": ["agls_pistol/ALS_Props_Pistol_1H_Aim_Sweep", "agls_pistol/ALS_Props_Pistol_1H_Aim_Sweep_Crouched", "agls_pistol/ALS_Crawl_Pistol_1H_Aim_Sweep"],
	"2h": ["agls_pistol/ALS_Props_Pistol_2H_Aim_Sweep", "agls_pistol/ALS_Props_Pistol_2H_Aim_Sweep_Crouched", "agls_pistol/ALS_Crawl_Pistol_2H_Aim_Sweep"],
}
var hold := "rifle"            # rifle, 1h or 2h
var pose_set := "Default"      # the pistol's sheet: Default or DesertEagle
var cover_mode := 0.0          # BlendOverlayWithCoverModeC (the pistols' cover frames)
## Going from one hold to another without a clip (one hand <-> two hands): the
## old state's sources fade out (Start -> Loop: 0.35 s).
const HOLD_BLEND := 0.35
var _hold_old := ""
var _set_old := "Default"
var _hold_w := 1.0


func set_hold(h: String, sheet := "Default", blend := false) -> void:
	if h == hold and sheet == pose_set:
		return
	_hold_old = hold if blend else ""
	_set_old = pose_set
	_hold_w = 0.0 if blend else 1.0
	hold = h
	pose_set = sheet


func _root_layer() -> AglsRifleLayer:
	var l := self
	while l.source:
		l = l.source
	return l
## The overlay pose frames (ALS_Props_Rifle_AK-47_Poses; read from the
## clip: pelvis height, hand height and the Enable_SpineRotation curve):
## standing relaxed 0, ready 2, aiming 4; crouched relaxed 6, ready 7, aim 8.
const FPS := 30.0
## ALS's neutral stance: the base layer's additive is taken against it
## (FJWAN_LayerBlendingLogic BasePosesInput, AGLS: BasePose_N).
const BASE_POSE := "agls_loco/ALS_N_Pose"
## ... and its crouched one, by BasePose_CLF (AGLS BasePosesData: N / CLF;
## crawling with a rifle UnmaskCrawlBasePose keeps this pair, not
## MM_Crawling_BasePoses).
const BASE_POSE_CLF := "agls_loco/ALS_CLF_Pose"
## ... and while crawling AGLS's own prone base pose (BasePosesData's
## BasePose_Crawl blend: MM_Crawling_BasePoses, frame 0); against N / CLF the
## crawl's Base - BasePose difference twisted the prone body.
const BASE_POSE_CRAWL := "agls_rifle/MM_Crawling_BasePoses"
## FJWAN_LayerBlendingLogic's regions: which bones take which layering curves.
const LEGS := ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]
const PELVIS := ["Hips"]
const SPINE := ["Spine", "Chest", "UpperChest"]
const HEAD := ["Neck", "Head"]
const ARM_L := ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]
const ARM_R := ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]
## the spine pass's mask: LayeredBoneBlend, branch filter spine_01, BlendDepth 3
const SPINE_MASK := {"Spine": 1.0 / 3.0, "Chest": 2.0 / 3.0, "UpperChest": 1.0}
## audit: the arms always in mesh space and the spine without its mask, as before 2026-12-23
static var _ARMS_MESH := OS.get_cmdline_user_args().has("arms=mesh")
const CURVE_NAMES := ["Layering_Legs", "Layering_Pelvis", "Layering_Spine", "Layering_Spine_Add", "Layering_Head",
	"Layering_Head_Add", "Layering_Arm_L", "Layering_Arm_L_Add", "Layering_Arm_L_LS", "Layering_Arm_R",
	"Layering_Arm_R_Add", "Layering_Arm_R_LS", "Layering_Hand_L", "Layering_Hand_R", "Enable_HandIK_L",
	"Enable_HandIK_R", "Enable_SpineRotation", "Retarget_Hand_L_BlendToSource", "Retarget_Hand_R_BlendToSource"]
## ALS_AimingAndOffset, Spine Rotation, state Def: ModifyBone (additive,
## component space) on spine_01..03 by SpineRotationC each. AGLS_PlayerAnimBP
## calls UpdateAimingValues(10, NumOfSpineBones 3, ...): the chest, and all that
## hangs from it, gets the whole aim yaw.
const SPINE_ROT := ["Spine", "Chest", "UpperChest"]
const SPINE_ROT_OLD := ["Spine", "Chest", "UpperChest", "Neck"]   # audit: a quarter each
static var _OLD_SPINE := OS.get_cmdline_user_args().has("spinerot=old")
var spine_yaw := 0.0        # what the spine rotation turned the chest by (rad)
var _spine_c := 0.0         # SpineRotationC.Yaw (deg, one bone's)

var phase := Phase.OVERLAY
var model: BoyModel
var rifle: Node3D
var aim_point := Vector3.INF
var aiming := 0.0           # 0..1: blend to the aim sweep
var ready_amount := 1.0     # 0 relaxed .. 1 ready (when not aiming)
var crouched := 0.0         # 0 stand .. 1 crouch pose set (BasePose_CLF)
var crawl := 0.0            # 0 .. 1 crawl pose set (BasePose_Crawl)
var base_clf := 0.0         # layering base pose: 0 ALS_N_Pose .. 1 ALS_CLF_Pose
var spine_weight := 1.0     # 0 in cover: the cover clip keeps the trunk
## The overlay's legs and pelvis (AGLS's ready/aim stance, knees bent) only
## while standing: over AGLS's motion-matching loops the leg additive against
## ALS_N_Pose doubled the crouch into a lunge. 1 standing .. 0 moving.
var legs_weight := 1.0
## Degrees the chest leans back from AGLS's ready pose (the owner's ask).
var chest_straighten := 0.0   # AGLS's lean as authored (owner, 2026-12-11)
## The right hand where the overlay put it (chest space, before IK): its
## locomotion sway (Layering_Arm_R_Add) moves the gun's front (HANDS records).
var anim_right := Vector3.INF
## The stock's end in the rifle's frame (+Z muzzle, +Y up): it sits on the
## chest (AGLS's pose decides where), the front follows the hands.
const BUTT := Vector3(0.0, 0.02, -0.30)
## AGLS's rifle overlay (ALS_OverlayState_Rifle) layers these arm cycles
## over the pose while running / sprinting: mesh-space rotation additives
## (reference: their frame 0), synced to the locomotion by their Left /
## Right markers. [length, Left marker, Right marker] in seconds.
const RUN_ARMS := "agls_rifle/ALS_Props_Rifle_Run_F_Arms"
const SPRINT_ARMS := "agls_rifle/ALS_Props_Rifle_Sprint_F_Arms"
const SPRINT_IMPULSE := "agls_pistol/ALS_Props_Rifle_Sprint_F_Impulse_Arms"      # (exported with the pistols, tools/agls/build.py)
const ARM_CYCLES := {RUN_ARMS: [0.8, 0.0356, 0.4332], SPRINT_ARMS: [0.6, 0.0538, 0.354]}
## ALS_N_SecondaryMotion: breathing and shoulder sway (local additive, 2.6 s)
const SECONDARY := "agls_rifle/ALS_N_SecondaryMotion"
const SECONDARY_BONES: Array[String] = ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder"]
const SECONDARY_ALPHA := 0.35
## How much of the right arm's walking sway (the overlay's 0.4 x arm
## additive) reaches the gun's front.
const WALK_SWAY := 1.0
var _cycles := {}             # clip -> Array[Transform3D]: hand(t) * hand(0)^-1, chest space, 30 fps
var _arm_phase := 0.0         # normalized, synced to the feet
var _arm_rate := 1.25
var _was_contact := [false, false]
var _last_step := -1.0
var _clock := 0.0
var _sway_avg := Vector3.INF
var _secondary_t := 0.0
var _dt := 0.0
var action := ""            # an AGLS clip over the upper body (reload, recoil)
var action_t := 0.0
var action_w := 0.0
var left_ik := 1.0
## The Layering_* / Enable_HandIK_* curves of a full-body clip playing under
## the overlay (AGLS's traversal montages: down to -1 where the clip takes a
## region back from the rifle pose), added to the overlay's. {} for none.
var clip_curves := {}
var socket := Transform3D.IDENTITY   # hand_RifleSocket relative to RightHand
var solved_left := Vector3.ZERO      # the left wrist after the hands IK (tests)
var solved_hand := Vector3.ZERO      # the right wrist the weapon was placed on (tests)
## Blends the rifle from the hand to this transform (slung on the back while
## the layer fades out for a climb or a roll).
var rifle_to := Transform3D.IDENTITY
var rifle_to_w := 0.0
## The same place relative to UpperChest: read from the pose being drawn (the
## world transform above is last frame's). INF origin: not set.
var rifle_to_rel := Transform3D(Basis.IDENTITY, Vector3.INF)
func _rifle_to(sk: Skeleton3D) -> Transform3D:
	if rifle_to_rel.origin == Vector3.INF:
		return rifle_to
	if _root_layer().holding != "rifle":        # the holster rides the hips
		return (sk.global_transform * sk.get_bone_global_pose(_ids["Hips"])).orthonormalized() * rifle_to_rel
	return on_back(sk, rifle_to_rel)


## The slung rifle on the pack this frame, world. North's rucksack leans with
## his whole back (shares: tools/north/overhaul/build.py, PACK), so its grip and
## its butt are carried as the pack's own surface is.
static func on_back(sk: Skeleton3D, rel: Transform3D) -> Transform3D:
	var gun := sk.get_bone_global_rest(sk.find_bone("UpperChest")).orthonormalized() * rel
	var grip := Vector3.ZERO
	var butt := Vector3.ZERO
	var b := gun.basis
	for p in [["UpperChest", 0.45], ["Chest", 0.40], ["Spine", 0.15]]:
		var i := sk.find_bone(p[0])
		var m := sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()
		grip += (m * gun.origin) * float(p[1])
		butt += (m * (gun * BUTT)) * float(p[1])
		if p[0] == "Chest":
			b = m.basis.orthonormalized() * gun.basis
	b = Basis(Quaternion((b * BUTT).normalized(), (butt - grip).normalized())) * b
	var t := sk.global_transform * Transform3D(b.orthonormalized(), grip)
	return Transform3D(t.basis.orthonormalized(), t.origin)
## How far the right arm may keep the overlay's own pose where AGLS's
## Enable_HandIK_R is off (0: always IK to the retarget target). The hero sets
## it on the ground (rolls, climbs and actions keep the IK hold).
var right_fk := 0.0
var source: AglsRifleLayer           # HANDS reads the overlay's blend from it

## AGLS's overlay override (ALS_OverlayState_Rifle, state Loop: a
## BlendListByInt by the main instance's OverlayOverrideStateC, which the
## montages' OverlayOverride_NotifyState sets for their window and puts back
## to 0 after; every roll montage sets 2). Pose 2 is ALS_Props_Rifle_Poses at
## 0.31 s (the in-air frame) through a ModifyCurve that sets
## Layering_Arm_L_Add and Layering_Arm_R_Add to 0: no locomotion additive on
## the arms, and Layering_Arm_X_LS stays 1, so they hold the rifle to the chest
## and go round with it. Blend time 0.3 s (the node's pins). The AK-47 set's same frame is used, as everywhere else in this
## overlay (the generic set holds the support hand on an M4-length
## handguard). Audit: -- rolloverride=off.
const OVERRIDE_TIMES := {2: 0.31}
const OVERRIDE_BLEND := 0.3
## The pistols' own override poses (frame, blend time); they keep the frame's
## arm additives (no ModifyCurve there).
const PISTOL_OVERRIDE := {"1h": [5, 0.3], "2h": [3, 0.1]}
var _ovr_clip := POSES
var override_state := 0
var _ovr_w := 0.0
var _ovr_t := 0.31
static var _no_override := OS.get_cmdline_user_args().has("rolloverride=off")

var _ids := {}
var _tracks := {}           # clip -> {bone: track index}
var _fingers: Array[String] = []


func _ready() -> void:
	var sk := get_skeleton()
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		_ids[n] = i
		if n.contains("Thumb") or n.contains("Index") or n.contains("Middle") or n.contains("Ring") or n.contains("Little"):
			_fingers.append(n)


var _clips := {}
func _anim(clip: String) -> Animation:
	var a: Animation = _clips.get(clip)
	if a == null and model.anim.has_animation(clip):
		a = model.anim.get_animation(clip)
		_clips[clip] = a
	return a


func _track_map(clip: String) -> Dictionary:
	if not _tracks.has(clip):
		var m := {}
		var a := _anim(clip)
		if a:
			for t in a.get_track_count():
				if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
					m[String(a.track_get_path(t).get_concatenated_subnames())] = t
		_tracks[clip] = m
	return _tracks[clip]


## The same by bone index, -1 where the clip has no track.
var _by_bone := {}
func _rot_tracks(clip: String) -> PackedInt32Array:
	if not _by_bone.has(clip):
		var tm := _track_map(clip)
		var m := PackedInt32Array()
		for n in _name_of:
			m.append(int(tm.get(n, -1)))
		_by_bone[clip] = m
	return _by_bone[clip]


## A bone's local rotation in an AGLS clip at a time (or null).
func _sample(clip: String, bone: String, t: float):
	var tm := _track_map(clip)
	if not tm.has(bone):
		return null
	var a := _anim(clip)
	return a.rotation_track_interpolate(tm[bone], clampf(AglsLibrary.pose_time(clip, t), 0.0, a.length))


func _process_modification_with_delta(delta: float) -> void:
	_dt = delta
	var sk := get_skeleton()
	if sk == null or model == null or _ids.is_empty():
		return
	if phase == Phase.OVERLAY:
		_overlay(sk)
	elif phase == Phase.HANDS:
		_hands(sk)
	else:
		_grip(sk)


func _fwd() -> Vector3:
	var f := -model.global_basis.z
	f.y = 0.0
	return f.normalized()


## AGLS UpdateAimingValues: the aim angle relative to the actor.
func aiming_angle() -> Vector2:
	if aim_point == Vector3.INF:
		return Vector2.ZERO
	var sk := get_skeleton()
	var chest := (sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])).origin
	var to := aim_point - chest
	var fwd := _fwd()
	var flat := Vector3(to.x, 0, to.z).normalized()
	var yaw := rad_to_deg(atan2(fwd.cross(flat).y, fwd.dot(flat)))
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	return Vector2(yaw, pitch)


## The pose sources of one overlay slot: [clip, time (s), weight], the
## ALS_OverlayState_Rifle state graphs node for node (decoded in
## docs/agls_graphs/Rifle_Relaxed.txt, Rifle_Ready.txt). Each TwoWayBlend's
## alpha is its curve through the node's FInputScaleBiasClamp
## (tick_alphas). The arm cycles over Relaxed's run and sprint frames are in
## _arm_swing. Not ported yet: cover / flashlight variants (their alphas are
## 0 here).
func _slot_srcs(slot: int) -> Array:
	# one graph, one set of alphas: the HANDS and GRIP steps ask the overlay
	# (with their own they always read the standing frame, and in a sprint the
	# left hand went 10 cm up the rifle and pulled it to his face)
	if source and not _GRIP_OLD:
		return source._slot_srcs(slot)
	var out := _hold_srcs(slot, hold, pose_set)
	if _hold_w < 1.0 and _hold_old != "":
		for x in out:
			x[2] = float(x[2]) * _hold_w
		for x in _hold_srcs(slot, _hold_old, _set_old):
			x[2] = float(x[2]) * (1.0 - _hold_w)
			out.append(x)
	return out.filter(func(x): return float(x[2]) > 1e-4)


## Pistol 1H / 2H, Relaxed, Ready and Aiming: frames of the sheet by gait and
## stance (docs/agls_graphs/Pistol_1H_Relaxed.txt ...). Not ported: the frames
## for ladders, traversals and the flashlight.
func _pistol_srcs(slot: int, h: String, sheet: String) -> Array:
	var p: String = PISTOL_POSES[h] % sheet
	var x: String = PISTOL_CRAWL[h]
	var up := 1.0 - crawl
	var clf := clampf(base_clf, 0.0, 1.0)      # TwoWayBlend_11: GetBasePoseCLF
	var g0 := clampf(gait, 0.0, 1.0)           # Weight_Gait
	var g1 := clampf(gait - 1.0, 0.0, 1.0)     # Weight_Gait, bias -1
	var c := 0.8 * clampf(cover_mode, 0.0, 1.0)
	var out := []
	var add := func(clip: String, frame: int, w: float) -> void:
		out.append([clip, frame / FPS, w])
	var stand := up * (1.0 - clf)
	if slot == Slot.RELAXED:
		add.call(p, 0, stand * (1.0 - g0) * (1.0 - c))
		add.call(p, 12, stand * (1.0 - g0) * c)
		add.call(p, 1, stand * g0 * (1.0 - g1) * (1.0 - c))
		add.call(p, 13, stand * g0 * (1.0 - g1) * c)
		add.call(p, 2, stand * g0 * g1 * (1.0 - c))
		add.call(p, 15, stand * g0 * g1 * c)
		add.call(p, 8, up * clf)
		add.call(x, 0, crawl * (1.0 - _a_speed))
		add.call(x, 1, crawl * _a_speed)
	elif slot == Slot.READY:
		add.call(p, 4, stand * (1.0 - g0) * (1.0 - c))
		add.call(p, 16, stand * (1.0 - g0) * c)
		add.call(p, 5, stand * g0 * (1.0 - c))
		add.call(p, 17, stand * g0 * c)
		add.call(p, 9, up * clf)
		add.call(x, 2 if h == "1h" else 0, crawl * (1.0 - _a_speed))
		add.call(x, 1, crawl * _a_speed)
	else:
		add.call(p, 6, stand * (1.0 - g0))
		add.call(p, 7, stand * g0)
		add.call(p, 10, up * clf)
		add.call(x, 4, crawl * (1.0 - _a_speed))
		add.call(x, 5, crawl * _a_speed)
	return out


func _hold_srcs(slot: int, h: String, sheet: String) -> Array:
	if h != "rifle":
		return _pistol_srcs(slot, h, sheet)
	var up := 1.0 - crawl                      # TwoWayBlend_17: BasePose_Crawl
	var out := []
	if slot == Slot.RELAXED:
		# crawl: TwoWayBlend_9 (MoveData_Speed 10..50) between t0 and 0.04 s
		out.append([POSES_CRAWL, 0.0, crawl * (1.0 - _a_speed)])
		out.append([POSES_CRAWL, 0.04, crawl * _a_speed])
		var air := _a_air                      # TwoWayBlend_3: Weight_InAir
		var clf := clampf(base_clf, 0.0, 1.0)  # TwoWayBlend_0: GetBasePoseCLF
		var g1 := clampf(gait, 0.0, 1.0)       # TwoWayBlend_1: Weight_Gait
		var ground := up * (1.0 - air)
		out.append([POSES, 0.31, up * air])
		out.append([POSES, 0.21, ground * clf])
		var stand := ground * (1.0 - clf)
		out.append([POSES, 0.0, stand * (1.0 - g1)])
		out.append([POSES, 0.04, stand * g1 * (1.0 - _a_gait1)])                  # walk
		out.append([POSES, 9.0 / FPS, stand * g1 * _a_gait1 * (1.0 - _a_gait2)])  # run
		out.append([POSES, 10.0 / FPS, stand * g1 * _a_gait1 * _a_gait2])         # sprint
	elif slot == Slot.READY:
		# crawl: TwoWayBlend_9 between the crawl poses' frames 2 and 3
		out.append([POSES_CRAWL, 2.0 / FPS, crawl * (1.0 - _a_speed)])
		out.append([POSES_CRAWL, 3.0 / FPS, crawl * _a_speed])
		# MultiWayBlend_1 (normalized): BasePoseN -> TwoWayBlend_1, CLF -> 0.24 s
		var n := maxf(base_n, 0.0)
		var c := maxf(base_clf, 0.0)
		var tot := n + c
		var wn := n / tot if tot > 1e-4 else 1.0
		var g := clampf(gait, 0.0, 1.0)        # TwoWayBlend_1: Weight_Gait
		out.append([POSES, 0.08, up * wn * (1.0 - g)])
		out.append([POSES, 0.11, up * wn * g])
		out.append([POSES, 0.24, up * (1.0 - wn)])
	else:
		# Rifle Aiming: crawl TwoWayBlend_9 (MoveData_Speed) between the crawl
		# poses at 0.15 s and 0.18 s; MultiWayBlend_1 (BasePoseN / CLF):
		# N = TwoWayBlend_1 (Weight_Gait) between 0.14 s and 0.18 s, CLF 0.28 s.
		# The aim sweeps are added on top in mesh space (_aim_additive).
		out.append([POSES_CRAWL, 0.15, crawl * (1.0 - _a_speed)])
		out.append([POSES_CRAWL, 0.18, crawl * _a_speed])
		var wn := _wn()
		var g := clampf(gait, 0.0, 1.0)
		out.append([POSES, 0.14, up * wn * (1.0 - g)])
		out.append([POSES, 0.18, up * wn * g])
		out.append([POSES, 0.28, up * (1.0 - wn)])
	return out


## The aim sweeps of the hold in use: [standing, crouched, crawling, weight].
func _sweeps() -> Array:
	var l := _root_layer()
	var of := func(h: String) -> Array:
		return [SWEEP, SWEEP_C, SWEEP_CRAWL] if h == "rifle" else PISTOL_SWEEPS[h]
	var out := [of.call(l.hold) + [l._hold_w if l._hold_old != "" else 1.0]]
	if l._hold_w < 1.0 and l._hold_old != "":
		out.append(of.call(l._hold_old) + [1.0 - l._hold_w])
	return out


## MultiWayBlend's normalized BasePoseN weight (against BasePoseCLF).
func _wn() -> float:
	var n := maxf(base_n, 0.0)
	var c := maxf(base_clf, 0.0)
	return n / (n + c) if n + c > 1e-4 else 1.0


## The aim sweeps are AAT_RotationOffsetMeshSpace additives against their
## own frame 15 (RefPoseType ABPT_LocalAnimFrame, RefFrameIndex 15). Rifle
## Aiming applies them with ApplyMeshSpaceAdditive: MultiWayBlend_0
## (BasePoseN: Aim_Sweep, CLF: Aim_Sweep_Crouched) over the stand/crouch
## pose, the crawl sweep over the crawl pose, all at RifleAimSweepTime.
## Returns bone -> mesh-space rotation offset.
const SWEEP_REF_FRAME := 15.0
var _sweep_ref := {}
func _aim_additive(sweep_t: float) -> Array[Quaternion]:
	var up := 1.0 - crawl
	var wn := _wn()
	var out: Array[Quaternion] = []
	var list := []
	for h in _sweeps():
		list.append_array([[h[0], up * wn * h[3]], [h[1], up * (1.0 - wn) * h[3]], [h[2], crawl * h[3]]])
	for c in list:
		var w: float = c[1]
		if w <= 1e-4:
			continue
		var a := _anim(c[0])
		if a == null:
			continue
		if not _sweep_ref.has(c[0]):
			_sweep_ref[c[0]] = _globals(_clip_locals(c[0], SWEEP_REF_FRAME / FPS))
		_add_ms(out, _globals(_clip_locals(c[0], sweep_t * a.length)), _sweep_ref[c[0]], w)
	return out


## One more mesh-space additive (`cur` less `ref`, by `w`) onto those in `out`
## (none yet: empty).
func _add_ms(out: Array[Quaternion], cur: Array[Quaternion], ref: Array[Quaternion], w: float) -> void:
	if out.is_empty():
		out.resize(cur.size())
		out.fill(Quaternion.IDENTITY)
	for b in cur.size():
		out[b] = out[b] * Quaternion.IDENTITY.slerp(cur[b] * ref[b].inverse(), w)


## A clip's local rotations at a time, the rest where it has no track.
## (All poses here are rotations by bone index.)
func _clip_locals(clip: String, t: float) -> Array[Quaternion]:
	var out := _rests.duplicate()
	var a := _anim(clip)
	if a == null:
		return out
	var m := _rot_tracks(clip)
	var at := clampf(AglsLibrary.pose_time(clip, t), 0.0, a.length)
	for b in m.size():
		if m[b] >= 0:
			out[b] = a.rotation_track_interpolate(m[b], at)
	return out


## Applies a mesh-space rotation additive to local rotations
## (FAnimationRuntime: base to mesh space, offset * mesh, back to local).
func _apply_ms_additive(local: Array[Quaternion], add: Array[Quaternion]) -> Array[Quaternion]:
	var g := _globals(local)
	if not add.is_empty():
		for b in g.size():
			g[b] = add[b] * g[b]
	var out: Array[Quaternion] = []
	out.resize(g.size())
	for i in _order:
		var p := _parent_of[i]
		out[i] = (g[p].inverse() * g[i]).normalized() if p >= 0 else g[i]
	return out


## audit: each step with its own gait alphas, as before 2026-12-23
static var _GRIP_OLD := OS.get_cmdline_user_args().has("grip=old")


## Rifle Relaxed's ApplyMeshSpaceAdditive_3 and _4: the arms' swing over the
## run frame (Run_F_Arms, alpha VelocityBlend.F mapped to 0..0.4) and over the
## sprint frame (Sprint_F_Arms, or Sprint_F_Impulse_Arms by the acceleration
## forward, 0..0.25 -> 0..1; alpha 0.22), each clip against its own first
## frame, in step with the feet (sync group Locomotion). bone -> rotation.
var run_forward := 0.0      # VelocityBlend.F
var accel_forward := 0.0    # RelativeAccelerationAmount.X
var _a_impulse := 0.0
const RUN_SWING := 0.4
const SPRINT_SWING := 0.22
static var _NO_SWING := OS.get_cmdline_user_args().has("swingarms=off")
func _arm_swing() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	if hold != "rifle":
		return out
	var g := clampf(gait, 0.0, 1.0) * (1.0 - clampf(base_clf, 0.0, 1.0)) * (1.0 - _a_air) * (1.0 - crawl) * _a_gait1 * (1.0 - ready_amount)
	if g <= 1e-3 or _NO_SWING:
		return out
	_advance_arm_phase(move_speed * 0.01)
	var imp := _a_impulse if _anim(SPRINT_IMPULSE) else 0.0
	for c in [[RUN_ARMS, RUN_SWING * run_forward * (1.0 - _a_gait2)], [SPRINT_ARMS, SPRINT_SWING * _a_gait2 * (1.0 - imp)], [SPRINT_IMPULSE, SPRINT_SWING * _a_gait2 * imp]]:
		var w: float = c[1]
		var a := _anim(c[0])
		if w <= 1e-3 or a == null:
			continue
		if not _swing_ref.has(c[0]):
			_swing_ref[c[0]] = _globals(_clip_locals(c[0], 0.0))
		_add_ms(out, _globals(_clip_locals(c[0], _arm_phase * a.length)), _swing_ref[c[0]], w)
	return out


var _swing_ref := {}


## The base pose's curves this frame (AnimInstance GetCurveValue).
var gait := 0.0          # Weight_Gait (0 idle, 1 walk, 2 run, 3 sprint)
var in_air := 0.0        # Weight_InAir
var move_speed := 0.0    # MoveData_Speed (cm/s)
var base_n := 1.0        # BasePose_N
var _a_speed := 0.0
var _a_air := 0.0
var _a_gait1 := 0.0
var _a_gait2 := 0.0


## The blend nodes' FInputScaleBiasClamp (map range, bias, clamp, then
## FInterpTo with separate rising / falling speeds; speed 0 = instant),
## settings as decoded from ALS_OverlayState_Rifle.
func tick_alphas(delta: float) -> void:
	# BlendListByInt: linear crossfade over the new child's blend time
	var ovr := OVERRIDE_TIMES.has(override_state) and not _no_override
	if ovr:
		_ovr_t = OVERRIDE_TIMES[override_state] if hold == "rifle" else float(PISTOL_OVERRIDE[hold][0]) / FPS
		_ovr_clip = POSES if hold == "rifle" else PISTOL_POSES[hold] % pose_set
	_ovr_w = move_toward(_ovr_w, 1.0 if ovr else 0.0, delta / (OVERRIDE_BLEND if hold == "rifle" else float(PISTOL_OVERRIDE[hold][1])))
	if _hold_w < 1.0:
		_hold_w = minf(_hold_w + delta / HOLD_BLEND, 1.0)
		if _hold_w >= 1.0:
			_hold_old = ""
	_a_speed = _isbc(_a_speed, clampf(remap(move_speed, 10.0, 50.0, 0.0, 1.0), 0.0, 1.0), 10.0, 10.0, delta)
	_a_air = _isbc(_a_air, in_air, 0.0, 10.0, delta)
	_a_gait1 = _isbc(_a_gait1, clampf(gait - 1.0, 0.0, 1.0), 0.0, 10.0, delta)
	_a_gait2 = _isbc(_a_gait2, clampf(gait - 2.0, 0.0, 1.0), 0.0, 12.0, delta)
	_a_impulse = _isbc(_a_impulse, clampf(accel_forward / 0.25, 0.0, 1.0), 10.0, 10.0, delta)      # TwoWayBlend_5


static func _isbc(cur: float, target: float, up_speed: float, down_speed: float, delta: float) -> float:
	var sp := up_speed if target > cur else down_speed
	if sp <= 0.0:
		return target
	var d := target - cur
	if absf(d) < 1e-6:
		return target
	return cur + d * clampf(delta * sp, 0.0, 1.0)


## The aim sweep sources at AimSweepTime (0..1).
func _sweep_srcs(sweep_t: float) -> Array:
	var up := 1.0 - crawl
	var out := []
	for h in _sweeps():
		for c in [[h[0], (1.0 - crouched) * up], [h[1], crouched * up], [h[2], crawl]]:
			var a := _anim(c[0])
			out.append([c[0], sweep_t * (a.length if a else 1.0), float(c[1]) * float(h[3])])
	return out


## The local rotations mixed over sources; `has` says which bones any source
## has (the others are left as they came).
func _mix_rots(srcs: Array, has: PackedByteArray) -> Array[Quaternion]:
	var n := _name_of.size()
	var q: Array[Quaternion] = []
	q.resize(n)
	has.resize(n)
	has.fill(0)
	var acc := PackedFloat64Array()
	acc.resize(n)
	for c in srcs:
		var w: float = c[2]
		if w <= 1e-4:
			continue
		var a := _anim(c[0])
		if a == null:
			continue
		var m := _rot_tracks(c[0])
		var t := clampf(AglsLibrary.pose_time(c[0], c[1]), 0.0, a.length)
		for b in n:
			var k := m[b]
			if k < 0:
				continue
			acc[b] += w
			if has[b]:
				q[b] = q[b].slerp(a.rotation_track_interpolate(k, t), w / acc[b])
			else:
				q[b] = a.rotation_track_interpolate(k, t)
				has[b] = 1
	return q


func _mix_pos(srcs: Array, b: String) -> Vector3:
	var p := Vector3.ZERO
	var acc := 0.0
	for c in srcs:
		var w: float = c[2]
		if w <= 1e-4:
			continue
		acc += w
		p = p.lerp(_sample_pos(c[0], b, c[1]), w / acc)
	return p


func _mix_curve(srcs: Array, cname: String) -> float:
	var v := 0.0
	var acc := 0.0
	for c in srcs:
		var w: float = c[2]
		if w <= 1e-4:
			continue
		acc += w
		v += w * AglsLibrary.curve_at(c[0], cname, float(c[1]) * FPS)
	return v / acc if acc > 0.0 else 0.0


func _mix_ik(srcs: Array) -> Dictionary:
	var out := {}
	var acc := 0.0
	for c in srcs:
		var w: float = c[2]
		if w <= 1e-4:
			continue
		acc += w
		var t := _ik_of(c[0], c[1])
		out = t if out.is_empty() else _blend(out, t, w / acc)
	return out


## The overlay pose for the current blend (relaxed / ready / aim sweep /
## action), every bone: local rotations and the hips' position.
func _overlay_pose(_sk: Skeleton3D) -> Dictionary:
	var ang := aiming_angle()
	var sweep_t := remap(clampf(ang.y, -90.0, 90.0), -90.0, 90.0, 1.0, 0.0)
	var sr := _slot_srcs(Slot.RELAXED)
	var sy := _slot_srcs(Slot.READY)
	var n := _name_of.size()
	var aim_local: Array[Quaternion] = []
	if aiming > 0.001:
		var hb := PackedByteArray()
		var base := _mix_rots(_slot_srcs(Slot.AIM), hb)
		for b in n:
			if not hb[b]:
				base[b] = _rests[b]
		aim_local = _apply_ms_additive(base, _aim_additive(sweep_t))
		if not _recoils.is_empty():
			aim_local = _apply_ms_additive(aim_local, _recoil_additive())
	var has := PackedByteArray()
	var rot := _mix_rots(sr, has)
	var swing := _arm_swing()
	if not swing.is_empty():
		for b in n:
			if not has[b]:
				rot[b] = _rests[b]
				has[b] = 1
		rot = _apply_ms_additive(rot, swing)
	var hy := PackedByteArray()
	var qy := _mix_rots(sy, hy) if ready_amount != 0.0 else rot
	var over := _anim(_ovr_clip) if _ovr_w > 0.001 else null
	var mo := _rot_tracks(_ovr_clip) if over else PackedInt32Array()
	var to := clampf(AglsLibrary.pose_time(_ovr_clip, _ovr_t), 0.0, over.length) if over else 0.0
	var act := _anim(action) if action != "" and action_w > 0.001 else null
	var ma := _rot_tracks(action) if act else PackedInt32Array()
	var ta := clampf(AglsLibrary.pose_time(action, action_t), 0.0, act.length) if act else 0.0
	for b in n:
		if not has[b]:
			continue
		var o := rot[b]
		if ready_amount != 0.0:
			o = o.slerp(qy[b] if hy[b] else o, ready_amount)
		if aiming > 0.001:
			o = o.slerp(aim_local[b], aiming)
		if over and mo[b] >= 0:
			o = o.slerp(over.rotation_track_interpolate(mo[b], to), _ovr_w)
		if act and ma[b] >= 0:
			o = o.slerp(act.rotation_track_interpolate(ma[b], ta), action_w)
		rot[b] = o
	# the translated bones follow the same blend: the hips, and the feet's IK
	# bones (ik_foot_l / _r, component space: ik_foot_root sits on the root)
	var out := {"rot": rot, "has": has}
	for b in ["Hips", "ik_foot_l", "ik_foot_r"]:
		var x := _mix_pos(sr, b).lerp(_mix_pos(sy, b), ready_amount)
		if aiming > 0.001 and not _HIPS_OLD:
			x = x.lerp(_mix_pos(_slot_srcs(Slot.AIM), b) + _sweep_pos(b, sweep_t), aiming)
		if _ovr_w > 0.001:
			x = x.lerp(_sample_pos(_ovr_clip, b, _ovr_t), _ovr_w)
		if action != "" and action_w > 0.001 and _has_pos(action, b) and not _HIPS_OLD:
			x = x.lerp(_sample_pos(action, b, action_t), action_w)
		out[b] = x
	out["hips"] = out["Hips"]
	return out


## The aim sweeps' translation offset of a bone (the additive's other half:
## against frame 15, like _aim_additive's rotations).
func _sweep_pos(b: String, sweep_t: float) -> Vector3:
	var up := 1.0 - crawl
	var wn := _wn()
	var out := Vector3.ZERO
	var list := []
	for h in _sweeps():
		list.append_array([[h[0], up * wn * h[3]], [h[1], up * (1.0 - wn) * h[3]], [h[2], crawl * h[3]]])
	for c in list:
		var a := _anim(c[0])
		if a and float(c[1]) > 1e-4:
			out += (_sample_pos(c[0], b, sweep_t * a.length) - _sample_pos(c[0], b, SWEEP_REF_FRAME / FPS)) * float(c[1])
	return out


func _has_pos(clip: String, bone: String) -> bool:
	var a := _anim(clip)
	return a != null and a.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_POSITION_3D) >= 0


## audit: the hips without the aim pose's own height, as before 2026-12-21
static var _HIPS_OLD := OS.get_cmdline_user_args().has("aimhips=old")

## The feet's IK bones (ik_foot_l / _r) after layering, skeleton space, and
## the base pose's they came from. The Legs pass blends the whole pose, so
## AGLS's IK feet are overlay + (base - ALS base pose) in translation, while
## the FK feet swing with the legs' mesh-space rotations (25-45 cm off the
## ground in an aimed strafe). Foot Placement and Leg IK work on the IK
## bones. The base pose's IK foot is its FK foot here (0.3-2.8 cm apart, a
## constant that cancels while planted). Empty while the layer is off.
var ik_feet := PackedVector3Array()
var ik_feet_base := PackedVector3Array()
func _layer_ik_feet(sk: Skeleton3D, ov: Dictionary, neu: Dictionary, alpha: float) -> void:
	var out := PackedVector3Array()
	var base := PackedVector3Array()
	for c in [["LeftFoot", "ik_foot_l"], ["RightFoot", "ik_foot_r"]]:
		var f := AglsPoseHistory.global_pose(sk, _ids[c[0]]).origin
		base.append(f)
		out.append(f + ((ov[c[1]] as Vector3) - (neu[c[1]] as Vector3)) * clampf(alpha, 0.0, 1.0))
	ik_feet = out
	ik_feet_base = base


func _sample_pos(clip: String, bone: String, t: float) -> Vector3:
	var a := _anim(clip)
	if a == null:
		return Vector3.ZERO
	var i := a.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_POSITION_3D)
	return a.position_track_interpolate(i, clampf(AglsLibrary.pose_time(clip, t), 0.0, a.length)) if i >= 0 else Vector3.ZERO


## The layering curves of the overlay's current blend (the pose frames carry
## them; the aim sweep has none: aiming takes the aim pose frame's).
func layering() -> Dictionary:
	var out := {}
	var sr := _slot_srcs(Slot.RELAXED)
	var sy := _slot_srcs(Slot.READY)
	var sa := _slot_srcs(Slot.AIM)
	for c in CURVE_NAMES:
		var v := lerpf(_mix_curve(sr, c), _mix_curve(sy, c), ready_amount)
		out[c] = lerpf(v, _mix_curve(sa, c), aiming)
		if _ovr_w > 0.001:
			var ov := 0.0 if _ovr_clip == POSES and (c == "Layering_Arm_L_Add" or c == "Layering_Arm_R_Add") else AglsLibrary.curve_at(_ovr_clip, c, _ovr_t * FPS)
			out[c] = lerpf(out[c], ov, _ovr_w)
		if equipping() and action_w > 0.001:
			# the overlay's Start state: the equip clip's own layering curves
			# (no hand IK, no spine aim, no arm additive while he draws)
			out[c] = lerpf(out[c], AglsLibrary.curve_at(action, c, action_t * FPS), action_w)
		if clip_curves.has(c):
			out[c] = clampf(float(out[c]) + float(clip_curves[c]), 0.0, 1.0)
	return out


## 1 while the overlay has this arm, 0 where a clip's Layering_Arm_X takes it:
## AGLS's hand IK bones are then the clip's own, so the IK does nothing.
func _arm_kept(side: String) -> float:
	var l := self
	while l.source:      # GRIP -> HANDS -> OVERLAY, which has the clip's curves
		l = l.source
	return clampf(1.0 + float(l.clip_curves.get("Layering_Arm_" + side, 0.0)), 0.0, 1.0)


## The layering curves this overlay last applied (layering() before its
## first frame).
func last_layering() -> Dictionary:
	return _layer if not _layer.is_empty() else layering()


## The layering base pose: ALS_N_Pose / ALS_CLF_Pose by BasePose_CLF.
var _base_poses := {}
func _neutral() -> Dictionary:
	if _base_poses.is_empty():
		for k in [BASE_POSE, BASE_POSE_CLF, BASE_POSE_CRAWL]:
			_base_poses[k] = {"rot": _clip_locals(k, 0.0), "hips": _sample_pos(k, "Hips", 0.0),
				"ik_foot_l": _sample_pos(k, "ik_foot_l", 0.0), "ik_foot_r": _sample_pos(k, "ik_foot_r", 0.0)}
	var up := _mix_base(_base_poses[BASE_POSE], _base_poses[BASE_POSE_CLF], clampf(base_clf, 0.0, 1.0))
	return _mix_base(up, _base_poses[BASE_POSE_CRAWL], clampf(crawl, 0.0, 1.0))


func _mix_base(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w <= 1e-3:
		return a
	if w >= 0.999:
		return b
	var rot: Array[Quaternion] = (a["rot"] as Array[Quaternion]).duplicate()
	var other: Array[Quaternion] = b["rot"]
	for k in rot.size():
		rot[k] = rot[k].slerp(other[k], w)
	var out := {"rot": rot}
	for k in ["hips", "ik_foot_l", "ik_foot_r"]:
		out[k] = (a[k] as Vector3).lerp(b[k], w)
	return out


## Skeleton-space rotations from local ones (parents first).
func _globals(local: Array[Quaternion]) -> Array[Quaternion]:
	var g: Array[Quaternion] = []
	g.resize(local.size())
	for i in _order:
		var p := _parent_of[i]
		g[i] = g[p] * local[i] if p >= 0 else local[i]
	return g


## From the clavicle held in mesh space (a) to the one that turns with the trunk
## (b). In a roll the two drift half a turn apart; the short way round (UE's)
## then changes sides and the arms swing over in one frame, so the way once
## taken is kept until the blend is over. Ours, a correction only.
var _turn_way := {}
func _arm_turn(bone: String, a: Quaternion, b: Quaternion, w: float) -> Quaternion:
	if w <= 0.001 or w >= 0.999:
		_turn_way.erase(bone)
		return a if w < 0.5 else b
	var d := (a.inverse() * b).normalized()
	if d.dot(_turn_way.get(bone, Quaternion.IDENTITY)) < 0.0:
		d = -d
	_turn_way[bone] = d
	var v := Vector3(d.x, d.y, d.z)
	if v.length() < 1e-5:
		return a
	return (a * Quaternion(v.normalized(), 2.0 * atan2(v.length(), d.w) * w)).normalized()


var _order: Array[int] = []
var _name_of := PackedStringArray()
var _parent_of := PackedInt32Array()
var _rests: Array[Quaternion] = []
func _parents_first(sk: Skeleton3D) -> void:
	for i in sk.get_bone_count():
		_name_of.append(sk.get_bone_name(i))
		_parent_of.append(sk.get_bone_parent(i))
		_rests.append(sk.get_bone_rest(i).basis.get_rotation_quaternion())
	var done := {}
	while _order.size() < sk.get_bone_count():
		for i in sk.get_bone_count():
			if done.has(i):
				continue
			var p := sk.get_bone_parent(i)
			if p < 0 or done.has(p):
				_order.append(i)
				done[i] = true


## LayerBlending, the graph of AGLS_PlayerAnimBP itself
## (docs/agls_graphs/LayerBlending.txt; the C++ node FJWAN_LayerBlendingLogic
## looks the same but no player asset uses it, and it differs in the arms):
## the base layer's motion is taken as an additive against ALS's neutral pose
## (in mesh space and in local space) and laid back over the overlay pose
## region by region, each region then blended over the base by its curve:
##   legs   overlay + 1.0 x mesh-space additive,            by Layering_Legs
##   pelvis overlay + 1.0 x mesh-space additive,            by Layering_Pelvis
##   spine  overlay + Layering_Spine_Add x mesh additive,   by Layering_Spine,
##          its mask rising from spine_01 to spine_03 (BlendDepth 3)
##   head   overlay + Layering_Head_Add x mesh additive,    by Layering_Head
##   arms   overlay + Layering_Arm_X_Add x local additive,  by Layering_Arm_X,
##          laid on in mesh space by 1 - floor(Layering_Arm_X_LS), then in
##          local space by Layering_Arm_X_LS: the rifle's relaxed and ready
##          frames have LS 1, so the arms lean with the trunk; aiming has 0
##   hands  the overlay's fingers by Layering_Hand_X
## then the spine rotation (aim yaw / 3 on spine_01..03) by
## Enable_SpineRotation.
func _overlay(sk: Skeleton3D) -> void:
	if _order.is_empty():
		_parents_first(sk)
	var cur := layering()
	_layer = cur
	var ov := _overlay_pose(sk)
	var orot: Array[Quaternion] = ov["rot"]
	var ohas: PackedByteArray = ov["has"]
	var neu := _neutral()
	var prot: Array[Quaternion] = neu["rot"]
	_layer_ik_feet(sk, ov, neu, float(cur["Layering_Legs"]) * legs_weight)
	var n := _name_of.size()
	var brot: Array[Quaternion] = []
	brot.resize(n)
	for b in n:
		brot[b] = sk.get_bone_pose_rotation(b)
		if not ohas[b]:
			orot[b] = brot[b]
	var bhips := sk.get_bone_pose_position(_ids["Hips"])
	var bg := _globals(brot)
	var pg := _globals(prot)
	var og := _globals(orot)
	var sw := spine_weight
	if _regions.is_empty():
		_regions = [_region(LEGS), _region(PELVIS, SPINE), _region(SPINE), _region(HEAD), _region(ARM_L + _fingers_of("Left")), _region(ARM_R + _fingers_of("Right"))]
	# per region: [bones, those and all above them, add alpha, blend alpha, mesh space additive]
	var regions := [
		_regions[0] + [1.0, cur["Layering_Legs"] * legs_weight, true],
		_regions[1] + [1.0, cur["Layering_Pelvis"] * legs_weight, true],
		_regions[2] + [cur["Layering_Spine_Add"], cur["Layering_Spine"] * sw, true],
		_regions[3] + [cur["Layering_Head_Add"], cur["Layering_Head"] * sw, true],
		_regions[4] + [cur["Layering_Arm_L_Add"], cur["Layering_Arm_L"], false],
		_regions[5] + [cur["Layering_Arm_R_Add"], cur["Layering_Arm_R"], false],
	]
	var final_local := brot.duplicate()
	var final_g: Array[Quaternion] = []
	final_g.resize(n)
	var kind := PackedByteArray()          # by bone: 1 a wanted skeleton-space rotation (mesh-space passes), 2 a local one (the arms)
	kind.resize(n)
	var want: Array[Quaternion] = []
	want.resize(n)
	var arm_root := {}      # clavicle -> [its skeleton-space rotation, LS]
	var pelvis_g := bg      # the Pelvis pose: what the spine's mask rises out of
	for r in regions.size():
		var bones: PackedInt32Array = regions[r][0]
		var need: PackedInt32Array = regions[r][1]
		var add_a: float = regions[r][2]
		var blend_a: float = regions[r][3]
		if blend_a <= 0.001:
			continue
		var ms: bool = regions[r][4]
		# overlay + additive for this region's alpha, blended over the base
		# (local space); only the region's own bones and those they hang from
		var rl: Array[Quaternion] = []
		rl.resize(n)
		var rg: Array[Quaternion] = []
		rg.resize(n)
		if ms:
			var xg: Array[Quaternion] = []
			xg.resize(n)
			for i in need:
				var ad := bg[i] * pg[i].inverse()
				xg[i] = Quaternion.IDENTITY.slerp(ad, add_a) * og[i]
				var p := _parent_of[i]
				rl[i] = brot[i].slerp((xg[p].inverse() * xg[i]).normalized() if p >= 0 else xg[i], blend_a)
				rg[i] = rg[p] * rl[i] if p >= 0 else rl[i]
		else:
			for i in need:
				var ad := brot[i] * prot[i].inverse()
				rl[i] = brot[i].slerp((Quaternion.IDENTITY.slerp(ad, add_a) * orot[i]).normalized(), blend_a)
				var p := _parent_of[i]
				rg[i] = rg[p] * rl[i] if p >= 0 else rl[i]
		for i in bones:
			if not ms and not _ARMS_MESH:
				want[i] = rl[i]
				kind[i] = 2
			elif r == 2 and legs_weight > 0.999 and not _ARMS_MESH:
				want[i] = pelvis_g[i].slerp(rg[i], SPINE_MASK[_name_of[i]])
				kind[i] = 1
			else:
				want[i] = rg[i]
				kind[i] = 1
		if not ms and not _ARMS_MESH:
			arm_root[bones[0]] = [rg[bones[0]], clampf(float(cur["Layering_Arm_L_LS" if r == 4 else "Layering_Arm_R_LS"]), 0.0, 1.0)]
		if r == 1:
			pelvis_g = rg
			var oh: Vector3 = ov["hips"]
			var x := oh + (bhips - (neu["hips"] as Vector3))
			sk.set_bone_pose_position(_ids["Hips"], bhips.lerp(x, blend_a))
	# assemble parents first: mesh-space bones keep their region's skeleton
	# rotation under the final parents. In the arms both passes lay on the whole
	# branch, so they differ in the clavicle only: held in mesh space, or turning
	# with the trunk; below it the arm pose's own local rotations
	for i in _order:
		var p := _parent_of[i]
		var pgq := final_g[p] if p >= 0 else Quaternion.IDENTITY
		if arm_root.has(i):
			final_local[i] = _arm_turn(_name_of[i], (pgq.inverse() * (arm_root[i][0] as Quaternion)).normalized(), want[i], arm_root[i][1])
		elif kind[i] == 1:
			final_local[i] = (pgq.inverse() * want[i]).normalized()
		elif kind[i] == 2:
			final_local[i] = want[i]
		final_g[i] = pgq * final_local[i]
	# the hands' fingers: the overlay's by Layering_Hand_X
	for side in [["Left", cur["Layering_Hand_L"]], ["Right", cur["Layering_Hand_R"]]]:
		var w: float = side[1]
		if w > 0.001:
			for f in _fingers_of(side[0]):
				var i: int = _ids[f]
				if ohas[i]:
					final_local[i] = final_local[i].slerp(orot[i], w)
	for b in n:
		sk.set_bone_pose_rotation(b, final_local[b])
	# the spine rotation, around the actor's up
	var ang := aiming_angle()
	if _OLD_SPINE:
		var yaw := deg_to_rad(clampf(ang.x, -89.0, 89.0)) / 4.0 * float(cur["Enable_SpineRotation"])
		if absf(yaw) > 1e-4:
			for b in SPINE_ROT_OLD:
				_rotate_global(sk, _ids[b], Vector3.UP, yaw)
		return
	# UpdateAimingValues: RInterpTo_Constant to AimingAngle.Yaw / 3, at 300
	# deg/s a bone, down to 120 (aiming; else 20) from 30 to 80 deg behind
	var turn := ang.x / SPINE_ROT.size()
	var behind := absf(turn - _spine_c)
	_spine_c = move_toward(_spine_c, turn, remap(clampf(behind, 30.0, 80.0), 30.0, 80.0, 300.0, 120.0 if aiming > 0.5 else 20.0) * _dt)
	var each := deg_to_rad(_spine_c) * float(cur["Enable_SpineRotation"])
	spine_yaw = each * SPINE_ROT.size()
	if absf(each) > 1e-4:
		for b in SPINE_ROT:
			_rotate_global(sk, _ids[b], Vector3.UP, each)


## [a region's bones, with all they hang from (parents first; `also`: what
## else is read of its pose)]
var _regions := []
func _region(names: Array, also := []) -> Array:
	var own := PackedInt32Array()
	var need := {}
	for list in [names, also]:
		for nm in list:
			if not _ids.has(nm):
				continue
			var i: int = _ids[nm]
			if list == names:
				own.append(i)
			while i >= 0:
				need[i] = true
				i = _parent_of[i]
	var all := PackedInt32Array()
	for i in _order:
		if need.has(i):
			all.append(i)
	return [own, all]


var _layer := {}
var _finger_cache := {}
func _fingers_of(side: String) -> Array:
	if not _finger_cache.has(side):
		var out := []
		for n in _fingers:
			if n.begins_with(side):
				out.append(n)
		_finger_cache[side] = out
	return _finger_cache[side]


func _rotate_global(sk: Skeleton3D, id: int, axis: Vector3, angle: float) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var g := (sk.global_transform * sk.get_bone_global_pose(id)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * Quaternion(axis.normalized(), angle) * g).normalized())


## AnimGraphNode_TwoBoneIK_1 / _4 (hand_l, hand_r): JointTarget is the hand in
## BCS_ParentBoneSpace with no offset, the forearm's origin: the elbow where the
## pose has it. A fixed point under the shoulder swung the elbow at zero IK
## weight too, and flipped it when the hand passed over that point.
static var _OLD_ELBOW := OS.get_cmdline_user_args().has("elbow=old")


func _hands(sk: Skeleton3D) -> void:
	if rifle == null:
		return
	if source:
		aim_point = source.aim_point
		aiming = source.aiming
		ready_amount = source.ready_amount
		crouched = source.crouched
		crawl = source.crawl
		base_clf = source.base_clf
		action = source.action
		action_t = source.action_t
		action_w = source.action_w
		_ovr_w = source._ovr_w
		_ovr_t = source._ovr_t
		_ovr_clip = source._ovr_clip
		_layer = source._layer
	# the owner's ask: the chest a little straighter than AGLS's ready lean
	# (spread over the three spine bones, before anything anchors to it)
	if chest_straighten != 0.0:
		var right := _fwd().cross(Vector3.UP).normalized()
		for b in ["Spine", "Chest", "UpperChest"]:
			_rotate_global(sk, _ids[b], right, deg_to_rad(chest_straighten) / 3.0)
	# AGLS's secondary motion (breathing, shoulder sway) over the torso
	_secondary(sk)
	# the right hand where the overlay (with the locomotion's arm additive)
	# has it, chest space, before any IK: its sway moves the gun's front
	var uc0 := (sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])).orthonormalized()
	anim_right = uc0.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])).origin
	# AGLS's IK retargeter puts the hands where the source mannequin's are
	# (Retarget_Hand_X_BlendToSource): the clip's ik_hand_r / ik_hand_l
	# relative to UpperChest, scaled to his arms; the weapon rides the right.
	var uc := sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])
	uc = uc.orthonormalized()
	# ALS hand IK: the clip's own ik_hand_r / ik_hand_l (relative to
	# UpperChest, profile axes), for the same blend the overlay used
	var tg := ik_targets()
	var k := _arm_scale(sk)
	var fwd := _fwd()
	var side := fwd.cross(Vector3.UP)
	var inv := sk.global_transform.affine_inverse()
	# (the hand targets are virtual bones on the hands, VB RHS_ik_hand_gun: the
	# spine rotation turns them with the chest; the component-space aim too)
	var comp := _component(sk)
	if source and not _OLD_SPINE:
		comp.basis = Basis(Vector3.UP, source.spine_yaw) * comp.basis
	var want_r := _want(uc, comp, tg, "r", k)
	# AGLS retargets the hands onto the source mannequin's *layered* pose, so
	# the locomotion's arm additive (Layering_Arm_R_Add) still moves the hand
	# and the gun it holds: add the layered hand's motion around its recent
	# average (the static pose frame alone made the gun a gimbal)
	if _sway_avg == Vector3.INF:
		_sway_avg = anim_right
	_sway_avg = _sway_avg.lerp(anim_right, 1.0 - exp(-_dt / 0.45))
	want_r.origin += uc.basis * ((anim_right - _sway_avg) * WALK_SWAY * (1.0 - 0.6 * aiming))
	if phase == Phase.HANDS:
		var fk_r := (sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])).origin
		var fk_l := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).origin
		dbg_fk_off[0] += 1.0
		dbg_fk_off[1] += fk_r.distance_to(want_r.origin)
		dbg_fk_off[2] += fk_l.distance_to(_want(uc, comp, tg, "l", k).origin)
	var rw := float(_layer.get("Retarget_Hand_R_BlendToSource", 1.0)) if _layer.has("Retarget_Hand_R_BlendToSource") else 1.0
	var rsh := (sk.global_transform * sk.get_bone_global_pose(_ids["RightUpperArm"])).origin
	# AGLS IKs the right hand only where its overlay's Enable_HandIK_R curve
	# says so (aiming); at the ready and relaxed the right arm is the overlay's
	# own (FK) pose, the gun riding it and the left hand IK'd onto the gun.
	# Forcing the retarget target there (chest-relative, the chest pitched by
	# the run's lean) tipped the muzzle down to the hip while running.
	var fk_r := (sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])).orthonormalized()
	# (the overlay override's pose stands in for every state, aiming too, and has
	# no Enable_HandIK_R: AGLS's right arm is then the pose's own, over the IK
	# hold rolls otherwise keep)
	var ik_w := clampf(maxf(float(_layer.get("Enable_HandIK_R", 1.0)), maxf(smoothstep(0.0, 1.0, aiming), 1.0 - right_fk) * (1.0 - _ovr_w)), 0.0, 1.0)
	if _ARMS_MESH:
		ik_w = clampf(maxf(maxf(float(_layer.get("Enable_HandIK_R", 1.0)), smoothstep(0.0, 1.0, aiming)), (1.0 - right_fk) * (1.0 - _ovr_w)), 0.0, 1.0)
	ik_w *= _arm_kept("R")
	var lik := left_ik * _arm_kept("L")
	var pistol := source != null and source.hold != "rifle"
	if pistol or in_swap():
		ik_w = 0.0       # (the pose's own arm; the left hand is the GRIP step's)
		lik = 0.0
	if source:
		socket = held_socket()
	var goal_r := Transform3D(Basis(fk_r.basis.get_rotation_quaternion().slerp(want_r.basis.get_rotation_quaternion(), ik_w)), fk_r.origin.lerp(want_r.origin, ik_w))
	BoyLimbIK._solve(sk, _ids["RightUpperArm"], _ids["RightLowerArm"], _ids["RightHand"], inv * goal_r.origin, inv * (rsh + Vector3.DOWN * 0.5 + side * 0.25) if _OLD_ELBOW else Vector3.INF)
	_set_global_basis(sk, _ids["RightHand"], goal_r.basis)
	var hand := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var at := hand.orthonormalized() * socket
	rifle.global_transform = at.interpolate_with(_rifle_to(sk), rifle_to_w) if rifle_to_w > 0.0 else at
	solved_hand = hand.origin
	if lik > 0.001:
		var want_l := _want(uc, comp, tg, "l", k)
		var lsh := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"])).origin
		var lh := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).origin
		BoyLimbIK._solve(sk, _ids["LeftUpperArm"], _ids["LeftLowerArm"], _ids["LeftHand"], inv * lh.lerp(want_l.origin, lik), inv * (lsh + Vector3.DOWN * 0.5 - side * 0.2) if _OLD_ELBOW else Vector3.INF)
		var lg := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).basis.get_rotation_quaternion()
		_set_global_basis(sk, _ids["LeftHand"], Basis(lg.slerp(want_l.basis.get_rotation_quaternion(), lik)))
	solved_left = (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).origin


## The support hand on the gun: AGLS's AK-47 ready pose, left wrist relative
## to the right (the gun rides the right hand), in the profile's hand axes.
## Unscaled: the gun is its real size whatever the arms.
## Audit: FK hands (overlay output) against the retarget hand goals.
static var dbg_fk_off := [0.0, 0.0, 0.0]
var _left_grip := Transform3D.IDENTITY
var _left_grip_ok := false
var _grips := {}
func _grip_at(clip: String, t: float) -> Transform3D:
	var key := clip + ":" + str(t)
	if not _grips.has(key):
		var x := _ik_of(clip, t)
		_grips[key] = (x["rc"] as Transform3D).orthonormalized().affine_inverse() * (x["lc"] as Transform3D).orthonormalized()
	return _grips[key]


func _grip_mix(srcs: Array) -> Transform3D:
	var g := Transform3D.IDENTITY
	var acc := 0.0
	for c in srcs:
		var w: float = c[2]
		if w <= 1e-4:
			continue
		acc += w
		var x := _grip_at(c[0], c[1])
		g = x if acc == w else g.interpolate_with(x, w / acc)
	return g


## ik_hand_l relative to ik_hand_gun (= the right hand) in the AK poses, for
## the overlay's current blend (ALS hand IK: the left hand's target rides the
## gun).
func left_grip() -> Transform3D:
	var a := _grip_mix(_slot_srcs(Slot.RELAXED))
	var b := _grip_mix(_slot_srcs(Slot.READY))
	var c := _grip_mix(_slot_srcs(Slot.AIM))
	var g := a.interpolate_with(b, ready_amount).interpolate_with(c, aiming)
	return g.interpolate_with(_grip_at(_ovr_clip, _ovr_t), _ovr_w) if _ovr_w > 0.001 else g


## Ours, not AGLS's (the owner's yes, 2026-12-22): lying down, its clips carry
## the muzzle 24 cm into the ground and lie with the magazine in it. The gun is
## first pitched up round the grip, FLOOR_PITCH at most, then lifted by what is
## still under; the right hand goes with it and the left hand's grip follows.
## Off in rolls and climbs (`floor_on`). Audit: gunfloor=off.
static var _NO_GUN_FLOOR := OS.get_cmdline_user_args().has("gunfloor=off")
const GUN_LOW := [Vector3(0.0, 0.072, 0.672), Vector3(0.0, 0.066, 0.42), Vector3(0.0, -0.134, 0.254), Vector3(0.0, -0.05, 0.166), Vector3(0.0, -0.06, 0.0), Vector3(0.0, -0.015, -0.303)]
const FLOOR_GAP := 0.012
const FLOOR_PITCH := deg_to_rad(28.0)
const FLOOR_LIFT := 0.24
var floor_on := false                # set on the HANDS layer by the hero
var _floor_w := 0.0


func _under(gun: Transform3D, space: PhysicsDirectSpaceState3D, k: int) -> float:
	var p: Vector3 = gun * (GUN_LOW[k] as Vector3)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(gun.origin.y, p.y) + 0.35, p.z), p + Vector3.DOWN * 0.05, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return 0.0
	return maxf((hit["position"] as Vector3).y + FLOOR_GAP - p.y, 0.0)


func _off_the_floor(sk: Skeleton3D, gun: Transform3D, amount: float) -> Transform3D:
	_floor_w = move_toward(_floor_w, 1.0 if source.floor_on else 0.0, _dt * 6.0)
	var w := _floor_w * amount
	if w <= 0.001:
		return gun
	var space := sk.get_world_3d().direct_space_state
	var out := gun
	var front := maxf(_under(gun, space, 0), _under(gun, space, 1))
	if front > 0.0:
		var barrel := gun.basis.z.normalized()
		var axis := barrel.cross(Vector3.UP)
		if axis.length() > 0.05:
			out.basis = Basis(axis.normalized(), minf(front / 0.62, FLOOR_PITCH) * w) * out.basis
	var lift := 0.0
	for k in GUN_LOW.size():
		lift = maxf(lift, _under(out, space, k))
	out.origin.y += minf(lift, FLOOR_LIFT) * w
	if out.is_equal_approx(gun):
		return gun
	var inv := sk.global_transform.affine_inverse()
	var hand := out * source.socket.affine_inverse()
	BoyLimbIK._solve(sk, _ids["RightUpperArm"], _ids["RightLowerArm"], _ids["RightHand"], inv * hand.origin, Vector3.INF)
	_set_global_basis(sk, _ids["RightHand"], hand.basis)
	# (an arm at full stretch falls short: the gun stays in the hand)
	return (sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])).orthonormalized() * source.socket


func _grip(sk: Skeleton3D) -> void:
	if rifle == null or source == null or not source.active:
		return
	var g := sk.global_transform
	var inv := g.affine_inverse()
	var fwd := _fwd()
	var side := fwd.cross(Vector3.UP)             # the body's right
	var away := source.rifle_to_w
	# AGLS's rig (owner's choice 2026-12-11): the gun rides the final right
	# hand's hand_RifleSocket; the left hand is IK'd onto the gun
	# (VB LHS_ik_hand_gun: the left grip relative to the gun)
	var hand := (g * sk.get_bone_global_pose(_ids["RightHand"])).orthonormalized()
	var gun := hand * source.socket
	if away > 0.0:
		gun = gun.interpolate_with(source._rifle_to(sk), away)
	if not _NO_GUN_FLOOR:
		gun = _off_the_floor(sk, gun, 1.0 - away)
		hand.origin = (g * sk.get_bone_global_pose(_ids["RightHand"])).origin
	rifle.global_transform = gun
	solved_hand = hand.origin
	# Enable_HandIK_L: the overlay pose's own say whether the left hand is on
	# the gun (off in AGLS's one-handed frames)
	aiming = source.aiming
	ready_amount = source.ready_amount
	crouched = source.crouched
	crawl = source.crawl
	_ovr_w = source._ovr_w
	_ovr_t = source._ovr_t
	_ovr_clip = source._ovr_clip
	var w := source.left_ik * _arm_kept("L") * (1.0 - away) * float(source._layer.get("Enable_HandIK_L", 1.0))
	_grip_w = w
	if w <= 0.001:
		return
	var want := gun * source.socket.affine_inverse() * left_grip()
	var lh := (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin
	var lsh := (g * sk.get_bone_global_pose(_ids["LeftUpperArm"])).origin
	var reach := (g * sk.get_bone_global_pose(_ids["LeftLowerArm"])).origin.distance_to(lsh) \
		+ (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin.distance_to((g * sk.get_bone_global_pose(_ids["LeftLowerArm"])).origin)
	BoyLimbIK._solve(sk, _ids["LeftUpperArm"], _ids["LeftLowerArm"], _ids["LeftHand"], inv * lh.lerp(want.origin, w), inv * (lsh + Vector3.DOWN * 0.5 - side * 0.2) if _OLD_ELBOW else Vector3.INF)
	var lg := (g * sk.get_bone_global_pose(_ids["LeftHand"])).basis.get_rotation_quaternion()
	_set_global_basis(sk, _ids["LeftHand"], Basis(lg.slerp(want.basis.get_rotation_quaternion(), w)))
	solved_left = (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin
	grip_error = solved_left.distance_to(want.origin)
	grip_reach = lsh.distance_to(want.origin) / reach


var grip_error := 0.0     # the left wrist's distance from its grip (tests)
var _grip_w := 0.0


## hand(t) * hand(0)^-1 in chest space for an arm cycle at a normalized
## phase (the additive's motion of the hand, so of the gun), arm-scaled.
func _cycle_at(clip: String, phase: float, k: float) -> Transform3D:
	if not _cycles.has(clip):
		var len_: float = ARM_CYCLES[clip][0]
		var n := int(round(len_ * FPS)) + 1
		var arr: Array[Transform3D] = []
		var h0: Transform3D = _ik_of(clip, 0.0)["r"]
		for f in n:
			var h: Transform3D = _ik_of(clip, f / FPS)["r"]
			arr.append(h * h0.affine_inverse())
		_cycles[clip] = arr
	var frames: Array = _cycles[clip]
	var x := fposmod(phase, 1.0) * (frames.size() - 1)
	var i := int(floor(x))
	var a: Transform3D = frames[i]
	var b: Transform3D = frames[mini(i + 1, frames.size() - 1)]
	var t := a.interpolate_with(b, x - i)
	t.origin *= k
	return t


## The arm cycle's phase, kept in step with the feet the way UE's sync
## markers do: a foot's contact (the clip's contact curve) puts the phase at
## that foot's marker; between steps it runs at the measured step rate.
func _advance_arm_phase(speed: float) -> void:
	_clock += _dt
	var plant = model.get("_plant")
	var markers: Array = ARM_CYCLES[RUN_ARMS]
	var stepped := false
	if plant:
		var cc: Array = plant.contact_curve
		for i in 2:
			var on := float(cc[i]) > 0.5
			if on and not _was_contact[i] and float(cc[i]) >= 0.0:
				var target: float = float(markers[1 + i]) / float(markers[0])
				var step := _clock - _last_step
				if _last_step > 0.0 and step > 0.15 and step < 1.0:
					_arm_rate = 0.5 / step
				_last_step = _clock
				_arm_phase += wrapf(target - _arm_phase, -0.5, 0.5) * 0.7
				stepped = true
			_was_contact[i] = on
	if not stepped and _clock - _last_step > 1.0:
		_arm_rate = speed / 4.2 / float(markers[0])
	_arm_phase = fposmod(_arm_phase + _dt * _arm_rate, 1.0)


## The right hand's sway from the locomotion (the overlay's arm additive),
## chest space: its motion around its own recent average.
func _walk_sway(aim_w: float) -> Vector3:
	if source.anim_right == Vector3.INF:
		return Vector3.ZERO
	if _sway_avg == Vector3.INF:
		_sway_avg = source.anim_right
	_sway_avg = _sway_avg.lerp(source.anim_right, 1.0 - exp(-_dt / 0.45))
	var body := model.get_parent() as CharacterBody3D
	var speed := Vector2(body.velocity.x, body.velocity.z).length() if body else 0.0
	var w := WALK_SWAY * (1.0 - smoothstep(2.4, 3.6, speed) * (1.0 - aim_w)) * (1.0 - 0.6 * aim_w)
	return (source.anim_right - _sway_avg) * w


## ALS_N_SecondaryMotion over the torso: a local-space additive (each bone's
## rotation relative to the clip's first frame), free-running.
func _secondary(sk: Skeleton3D) -> void:
	var a := _anim(SECONDARY)
	if a == null:
		return
	_secondary_t = fposmod(_secondary_t + _dt, a.length)
	for b in SECONDARY_BONES:
		var q0 = _sample(SECONDARY, b, 0.0)
		var q1 = _sample(SECONDARY, b, _secondary_t)
		if q0 == null or q1 == null:
			continue
		var d := ((q0 as Quaternion).inverse() * (q1 as Quaternion)).normalized()
		var id: int = _ids[b]
		sk.set_bone_pose_rotation(id, (sk.get_bone_pose_rotation(id) * Quaternion.IDENTITY.slerp(d, SECONDARY_ALPHA)).normalized())


## The shortest rotation taking direction a to direction b.
static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	a = a.normalized()
	b = b.normalized()
	if a.is_zero_approx() or b.is_zero_approx():
		return Quaternion.IDENTITY
	var d := clampf(a.dot(b), -1.0, 1.0)
	if d > 0.99999:
		return Quaternion.IDENTITY
	var axis := a.cross(b)
	if axis.length() < 1e-6:
		axis = a.cross(Vector3.UP) if absf(a.y) < 0.9 else a.cross(Vector3.RIGHT)
	return Quaternion(axis.normalized(), acos(d))


## How much the left hand is meant to be on the gun this frame (0..1).
func left_ik_weight() -> float:
	return _grip_w
var grip_reach := 0.0


func _set_global_basis(sk: Skeleton3D, id: int, b: Basis) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * b.orthonormalized().get_rotation_quaternion()).normalized())


## A hand target: chest-relative when relaxed / in cover, component space
## when aiming (blended by the aim weight).
func _want(uc: Transform3D, comp: Transform3D, tg: Dictionary, side: String, k: float) -> Transform3D:
	var chest: Transform3D = tg[side]
	chest.origin *= k
	var a := uc * chest
	var c: Transform3D = tg[side + "c"]
	# Aiming (ALS's mesh-space arms, Layering_Arm_*_LS 0): the hand's
	# ORIENTATION stays in component space (the gun points steadily), but its
	# POSITION rides the chest, as an arm hanging from a bobbing shoulder
	# does. All in component space, the gun stood still while the body
	# bobbed around it (a gimbal).
	var uc_clip := (c * (tg[side] as Transform3D).affine_inverse()).origin
	var b := Transform3D(comp.basis * c.basis, uc.origin + comp.basis * ((c.origin - uc_clip) * _comp_scale))
	return a.interpolate_with(b, lerpf(smoothstep(0.0, 1.0, aiming), 1.0, _ovr_w) if _ARMS_MESH else smoothstep(0.0, 1.0, aiming) * (1.0 - _ovr_w))


## The boy's component space against the mannequin's: his skeleton's frame,
## positions scaled by the hips' rest height.
func _component(sk: Skeleton3D) -> Transform3D:
	var gs: Skeleton3D = _ghost()["sk"]
	var h := sk.get_bone_global_rest(_ids["Hips"]).origin.y / gs.get_bone_global_rest(gs.find_bone("Hips")).origin.y
	_comp_scale = h * sk.global_transform.basis.get_scale().y
	return sk.global_transform.orthonormalized()


## The boy's arms against the AGLS mannequin's (the IK offsets scale by it).
var _k := 0.0
var _comp_scale := 1.0
func _arm_scale(sk: Skeleton3D) -> float:
	if _k == 0.0:
		var a := sk.get_bone_global_rest(_ids["RightUpperArm"]).origin.distance_to(sk.get_bone_global_rest(_ids["RightLowerArm"]).origin) \
			+ sk.get_bone_global_rest(_ids["RightLowerArm"]).origin.distance_to(sk.get_bone_global_rest(_ids["RightHand"]).origin)
		var g := _ghost()
		var gs: Skeleton3D = g["sk"]
		var b := gs.get_bone_global_rest(gs.find_bone("RightUpperArm")).origin.distance_to(gs.get_bone_global_rest(gs.find_bone("RightLowerArm")).origin) \
			+ gs.get_bone_global_rest(gs.find_bone("RightLowerArm")).origin.distance_to(gs.get_bone_global_rest(gs.find_bone("RightHand")).origin)
		_k = a / b if b > 0.0 else 1.0
	return _k


# --- the AGLS mannequin's IK bones, evaluated from the clips ------------------------

static var _ghost_cache := {}
## The retargeted AGLS skeleton (rests, parents, motion scale), loaded once.
static func _ghost() -> Dictionary:
	if _ghost_cache.is_empty():
		# kept out of the tree for the life of the game (rests and parents only)
		var src := (load(AglsLibrary.SETS["agls_rifle"]) as PackedScene).instantiate()
		var sk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		_ghost_cache["src"] = src
		_ghost_cache["sk"] = sk
		_ghost_cache["scale"] = sk.motion_scale
	return _ghost_cache


## A bone's transform in skeleton space for a clip at a time (FK through its
## parents: animated tracks where the clip has them, rests elsewhere).
func _clip_global(clip: String, bone: String, t: float, cache: Dictionary) -> Transform3D:
	var key := bone
	if cache.has(key):
		return cache[key]
	var g := _ghost()
	var gs: Skeleton3D = g["sk"]
	var id := gs.find_bone(bone)
	var local := gs.get_bone_rest(id)
	var a := _anim(clip)
	if a:
		t = AglsLibrary.pose_time(clip, t)
		var path := NodePath("%GeneralSkeleton:" + bone)
		var rt := a.find_track(path, Animation.TYPE_ROTATION_3D)
		var pt := a.find_track(path, Animation.TYPE_POSITION_3D)
		if rt >= 0:
			local.basis = Basis(a.rotation_track_interpolate(rt, clampf(t, 0.0, a.length)))
		if pt >= 0:
			local.origin = a.position_track_interpolate(pt, clampf(t, 0.0, a.length)) * float(g["scale"])
	var parent := gs.get_bone_parent(id)
	var out := local if parent < 0 else _clip_global(clip, gs.get_bone_name(parent), t, cache) * local
	cache[key] = out
	return out


## ik_hand_r / ik_hand_l of one clip pose, relative to UpperChest, turned
## into the profile hands' axes (at Unreal's rest the ik bones coincide with
## hand_r / hand_l, so the fix is their difference there).
func _ik_of(clip: String, t: float) -> Dictionary:
	var c := {}
	var uc := _clip_global(clip, "UpperChest", t, c).orthonormalized().affine_inverse()
	var fix := _axis_fix()
	var r: Transform3D = _clip_global(clip, "ik_hand_r", t, c) * (fix["r"] as Transform3D)
	var l: Transform3D = _clip_global(clip, "ik_hand_l", t, c) * (fix["l"] as Transform3D)
	# chest-relative (follows the body) and component space (ALS: the ik
	# bones are children of root, the weapon line is the character's)
	return {"r": uc * r, "l": uc * l, "rc": r, "lc": l}


static var _fix := {}
static func _axis_fix() -> Dictionary:
	if _fix.is_empty():
		for side in [["r", "ik_hand_r", "RightHand"], ["l", "ik_hand_l", "LeftHand"]]:
			var ik := AglsLibrary.ue_rest(side[1])
			var hand := AglsLibrary.ue_rest(side[2])
			_fix[side[0]] = Transform3D(ik.basis.inverse() * hand.basis, Vector3.ZERO)
	return _fix


func _blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w <= 0.0:
		return a
	if w >= 1.0:
		return b
	var out := {}
	for k in a:
		out[k] = (a[k] as Transform3D).interpolate_with(b[k], w)
	return out


## The hand targets for the current overlay blend (relaxed / ready / aim /
## action), exactly as the overlay chose its poses.
func ik_targets() -> Dictionary:
	var ang := aiming_angle()
	var sweep_t := remap(clampf(ang.y, -90.0, 90.0), -90.0, 90.0, 1.0, 0.0)
	var relaxed := _mix_ik(_slot_srcs(Slot.RELAXED))
	var readyp := _mix_ik(_slot_srcs(Slot.READY))
	var out := _blend(relaxed, readyp, ready_amount)
	out = _blend(out, _mix_ik(_sweep_srcs(sweep_t)), aiming)
	for k in _root_layer()._recoils:
		_kick_target(out, k)
	if _ovr_w > 0.001:
		out = _blend(out, _ik_of(_ovr_clip, _ovr_t), _ovr_w)
	if action != "" and action_w > 0.001:
		out = _blend(out, _ik_of(action, action_t), action_w)
	return out


## hand_RifleSocket (AGLS skeleton) expressed relative to the profile's
## RightHand: from the mannequin's socket (sockets.json, mannequin space) and
## the mannequin's RightHand at Unreal's rest, in the imported frames.
static var _socket_cache := {}
static func socket_relative(name: String = "hand_RifleSocket") -> Transform3D:
	if _socket_cache.has(name):
		return _socket_cache[name]
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/art/third_party/agls/sockets.json"))
	var m: Array = js[name]["global"]
	# row-major 4x4 (glTF/mannequin space)
	var b := Basis(Vector3(m[0], m[4], m[8]), Vector3(m[1], m[5], m[9]), Vector3(m[2], m[6], m[10]))
	var g := Transform3D(b, Vector3(m[3], m[7], m[11]))
	var rel := AglsLibrary.ue_rest("RightHand").affine_inverse() * g
	_socket_cache[name] = rel
	return rel


## Puts the AGLS rifle layers on a BoyModel: its animation sets, the
## overlay before the foot plant, the hands just before the blade tracker
## (which must stay last). Returns [overlay, hands].
static func equip(model: BoyModel, weapon: Node3D) -> Array:
	AglsLibrary.attach(model)
	var overlay := AglsRifleLayer.new()
	overlay.phase = Phase.OVERLAY
	overlay.name = "RifleOverlay"
	var hands := AglsRifleLayer.new()
	hands.phase = Phase.HANDS
	hands.name = "RifleHands"
	hands.socket = socket_relative()
	hands.source = overlay
	for r in [overlay, hands]:
		r.model = model
		r.rifle = weapon
		model.skel.add_child(r)
	var plant_i := 0
	for c in model.skel.get_children():
		if c is BoyFootPlant:
			plant_i = c.get_index()
	model.skel.move_child(overlay, plant_i)
	model.skel.move_child(hands, model.skel.get_child_count() - 2)
	var grip := AglsRifleLayer.new()
	grip.name = "RifleGrip"
	grip.phase = Phase.GRIP
	grip.model = model
	grip.rifle = weapon
	grip.source = hands
	model.skel.add_child(grip)
	return [overlay, hands]


## The shot recoil: AGLS's montages play in AiRecoilSlot, inside the Aiming
## state, and their clips are mesh-space additives against their own first frame.
## They move the aimed pose; they do not replace it (as a pose of their own they
## levelled his arms at every shot, wherever he aimed). A new shot takes over
## from the last one within its BlendIn.
const RECOIL_IN := 0.04
const RECOIL_OUT := 0.25
var _recoils: Array = []       # [clip, time, weight, fading out]
func kick(clip: String) -> void:
	if _anim(clip) == null:
		return
	for r in _recoils:
		r[3] = true
	_recoils.append([clip, 0.0, 0.0, false])


func _tick_recoils(delta: float) -> void:
	for i in range(_recoils.size() - 1, -1, -1):
		var r: Array = _recoils[i]
		r[1] = float(r[1]) + delta
		var a := _anim(r[0])
		if r[3]:
			r[2] = float(r[2]) - delta / RECOIL_IN
		elif float(r[1]) > a.length - RECOIL_OUT:
			r[2] = (a.length - float(r[1])) / RECOIL_OUT
		else:
			r[2] = minf(float(r[2]) + delta / RECOIL_IN, 1.0)
		if float(r[2]) <= 0.0 and float(r[1]) > delta * 1.5:
			_recoils.remove_at(i)


func _recoil_additive() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for r in _recoils:
		var clip: String = r[0]
		if float(r[2]) <= 1e-3:
			continue
		if not _swing_ref.has(clip):
			_swing_ref[clip] = _globals(_clip_locals(clip, 0.0))
		var ref: Array[Quaternion] = _swing_ref[clip]
		var cur := _globals(_clip_locals(clip, minf(float(r[1]), _anim(clip).length)))
		if out.is_empty():
			out.resize(cur.size())
			out.fill(Quaternion.IDENTITY)
		for b in cur.size():
			out[b] = Quaternion.IDENTITY.slerp(cur[b] * ref[b].inverse(), float(r[2])) * out[b]
	return out


## The same for the hands' IK targets: turned in component space, and moved as
## far from the chest as the clip moves them.
func _kick_target(tg: Dictionary, r: Array) -> void:
	var w := float(r[2]) * aiming
	if w <= 1e-3:
		return
	var a := _ik_of(r[0], 0.0)
	var b := _ik_of(r[0], minf(float(r[1]), _anim(r[0]).length))
	for s in ["r", "l"]:
		var ua := ((a[s + "c"] as Transform3D) * (a[s] as Transform3D).affine_inverse()).origin
		var ub := ((b[s + "c"] as Transform3D) * (b[s] as Transform3D).affine_inverse()).origin
		var dp := ((b[s + "c"] as Transform3D).origin - ub) - ((a[s + "c"] as Transform3D).origin - ua)
		var dr := ((b[s + "c"] as Transform3D).basis.get_rotation_quaternion() * (a[s + "c"] as Transform3D).basis.get_rotation_quaternion().inverse()).normalized()
		var c: Transform3D = tg[s + "c"]
		var chest := c * (tg[s] as Transform3D).affine_inverse()
		c = Transform3D(Basis(Quaternion.IDENTITY.slerp(dr, w)) * c.basis, c.origin + dp * w)
		tg[s + "c"] = c
		tg[s] = chest.affine_inverse() * c


## Plays an AGLS clip over the upper body (reload, drawing and holstering).
func play_action(clip: String, blend_in := 0.0) -> void:
	action = clip
	action_t = 0.0
	_action_in = blend_in
	action_w = 0.0 if blend_in > 0.0 else 1.0


var _action_in := 0.0          # a montage's BlendIn


## ALS_OverlayState_Rifle, Start state, entered from the Default overlay (a
## ledge climb sets it): the rifle drawn from the back, then a 0.35 s crossfade
## to Loop. ALS_AttachPropToHand (0.4261 s) moves it from the back to the hand.
const EQUIP_CLIPS := ["agls_rifle/ALSv2_Equip_Rifle_Stand", "agls_rifle/ALSv2_Equip_Rifle_Crouch"]
const EQUIP_ATTACH := 0.4261
const EQUIP_CROSSFADE := 0.35
## The pistols' (drawn from the right hip), and AGLS's clips that put one weapon
## away and draw the other: [gone from the hand, in the hand, crossfade to Loop].
## Times are their ALS_AttachPropToHand notifies.
const DRAWS := {
	"agls_rifle/ALSv2_Equip_Rifle_Stand": [-1.0, 0.4261, 0.35],
	"agls_rifle/ALSv2_Equip_Rifle_Crouch": [-1.0, 0.4261, 0.35],
	"agls_pistol/ALSv2_Equip_Pistol_1H_Stand": [-1.0, 0.4107, 0.25],
	"agls_pistol/ALSv2_Equip_Pistol_1H_Crouch": [-1.0, 0.4107, 0.25],
	"agls_pistol/ALSv2_Equip_Pistol_2H_Stand": [-1.0, 0.4107, 0.35],
	"agls_pistol/ALSv2_Equip_Pistol_2H_Crouch": [-1.0, 0.4107, 0.35],
	"agls_pistol/ALSv2_UnEquipRifle_EquipPistol_1H_Stand": [0.4809, 0.9878, 0.25],
	"agls_pistol/ALSv2_UnEquipRifle_EquipPistol_2H_Stand": [0.4809, 0.9878, 0.35],
	"agls_pistol/ALSv2_UnEquipPistol1H_EquipRifle_Stand": [0.4056, 0.9571, 0.35],
	"agls_pistol/ALSv2_UnEquipPistol1H_Stand": [0.4311, INF, 0.25],
	"agls_pistol/ALSv2_UnEquipPistol1H_Crouch": [0.4311, INF, 0.25],
	"agls_pistol/ALSv2_UnEquipPistol2H_Stand": [0.4311, INF, 0.25],
}


## One weapon going away while another comes: the right hand is the clip's.
func in_swap() -> bool:
	var l := _root_layer()
	return DRAWS.has(l.action) and l.action_w > 0.0 and l.action.begins_with("agls_pistol/")


## The weapon relative to the right hand: AGLS's hand_RifleSocket for the rifle,
## the pose's own weapon bone for a pistol.
var holding := "rifle"          # what the hand carries now (the hero, or a swap, says)
func held_socket() -> Transform3D:
	var l := _root_layer()
	if l.holding == "rifle":
		return socket_relative()
	var g := _gun_mix(l._slot_srcs(Slot.RELAXED)).interpolate_with(_gun_mix(l._slot_srcs(Slot.READY)), ready_amount)
	g = g.interpolate_with(_gun_mix(l._slot_srcs(Slot.AIM)), aiming)
	if _ovr_w > 0.001:
		g = g.interpolate_with(_gun_of(_ovr_clip, _ovr_t), _ovr_w)
	if l.action != "" and l.action_w > 0.001 and l.action.begins_with("agls_pistol/"):
		g = g.interpolate_with(_gun_of(l.action, l.action_t), l.action_w)
	return g


func _gun_mix(srcs: Array) -> Transform3D:
	var g := Transform3D.IDENTITY
	var acc := 0.0
	for c in srcs:
		if not String(c[0]).begins_with("agls_pistol/"):
			continue
		var w: float = c[2]
		acc += w
		var x := _gun_of(c[0], c[1])
		g = x if acc == w else g.interpolate_with(x, w / acc)
	return g if acc > 0.0 else _gun_of(PISTOL_POSES["1h"] % "Default", 0.0)


var _guns := {}
func _gun_of(clip: String, t: float) -> Transform3D:
	var key := "%s:%.3f" % [clip, t]
	if not _guns.has(key):
		var c := {}
		if _guns.size() > 600:
			_guns.clear()
		_guns[key] = _clip_global(clip, "RightHand", t, c).orthonormalized().affine_inverse() * _clip_global(clip, "ik_hand_gun", t, c).orthonormalized()
	return _guns[key]


## Where the holstered pistol sits, against the hips: where the drawing clip's
## hand has it at the notify.
func hip_rest() -> Transform3D:
	var clip := "agls_pistol/ALSv2_Equip_Pistol_1H_Stand"
	var t: float = DRAWS[clip][1]
	var c := {}
	var hips := _clip_global(clip, "Hips", t, c).orthonormalized()
	return hips.affine_inverse() * _clip_global(clip, "RightHand", t, c).orthonormalized() * _gun_of(clip, t)


## The rifle on his back, relative to UpperChest: the angle at which the equip
## clip's hand takes it at the notify (muzzle down, to the left; the unequip clip
## puts it back within 4 cm). The clip holds it to a bare back: with a pack that
## left it hanging in the air behind him. Ours: laid flat on the pack's back face
## (North's rucksack: its straps' buckles stand 32 cm behind the chest joint).
const ON_PACK := Vector3(-0.13, 0.0, -0.342)
## The same for whoever is playing (the scavenger's pack is deeper: scav_finish.gd).
static var on_pack := ON_PACK
var pack := Vector3.INF            # the same for one man only (who carries none: closer)


func back_rest() -> Transform3D:
	var cache := {}
	var uc := _clip_global(EQUIP_CLIPS[0], "UpperChest", EQUIP_ATTACH, cache).orthonormalized()
	var hand := _clip_global(EQUIP_CLIPS[0], "RightHand", EQUIP_ATTACH, cache).orthonormalized()
	var out := uc.affine_inverse() * hand * socket_relative()
	var barrel := Vector3(out.basis.z.x, out.basis.z.y, 0.0).normalized()
	var top := Vector3(out.basis.y.x, out.basis.y.y, 0.0)
	top = (top - barrel * top.dot(barrel)).normalized()
	return Transform3D(Basis(top.cross(barrel), top, barrel), Vector3(on_pack.x if pack == Vector3.INF else pack.x, out.origin.y, on_pack.z if pack == Vector3.INF else pack.z))


func equipping() -> bool:
	return DRAWS.has(action)


## 1 while the weapon being drawn is still on his back (or in the holster), 0 in
## his hand. AGLS snaps it at the notify; eased over 0.08 s here (ours), his hand
## being behind the shoulder.
func equip_on_back() -> float:
	if not equipping() or float(DRAWS[action][0]) >= 0.0:
		return 0.0         # (a swap: the hero moves both weapons)
	var at: float = DRAWS[action][1]
	return 1.0 - smoothstep(at, at + 0.08, action_t)


func stop_action() -> void:
	action = ""
	action_w = 0.0


func tick_action(delta: float, fade_after: float = INF) -> void:
	_tick_recoils(delta)
	if action == "":
		return
	action_t += delta
	var a := _anim(action)
	var length := a.length if a else 0.0
	var end := minf(length, fade_after)
	var fade_rate := 6.0
	if _action_in > 0.0:
		end = length - 0.25        # and its BlendOut (UE's default)
		fade_rate = 4.0
		if action_t <= end:
			action_w = smoothstep(0.0, 1.0, action_t / _action_in)
	if equipping():
		end = length - float(DRAWS[action][2])
		fade_rate = 1.0 / float(DRAWS[action][2])
	if action_t > end:
		action_w = maxf(0.0, action_w - delta * fade_rate)
		if action_w <= 0.0:
			action = ""
