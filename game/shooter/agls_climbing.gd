class_name AglsClimbing
extends RefCounted
## AGLS dynamic ledge climbing on the hero. The ledge maths is the C++ port in
## AglsLedges; this is the part AGLS keeps in its Blueprints
## (BP_DynamicClimbingComponent_v2 and the DLC_V3_Climbing anim graph),
## rebuilt around AGLS's own clips:
##
##   grab:   from the ground (MM_Climb_FromGroundToLedge_Mid_*), in the air
##           (CMC_Climb_Transition_Fall_To_Climb_*), from a top above
##           (CMC_Climb_Drop_To_Ledge_01)
##   hang:   braced (CMC_Climb_Hanging_Idle) or free (FreeHangIdleLoop01) as
##           CheckFootIkValidC decides; the hands fitted to the ledge
##   shimmy: the move cycles along the ledge, the ledge found again every
##           frame (UpdateLedgePerFrameC); corners at its ends (CheckCanStartCornerC)
##   jumps:  Space + direction to the next ledge (StartJumpNextLedge and the
##           JumpNextLedge states: AGLS's jump blend spaces blended by jump
##           direction, length and free hang, the capsule moved by the blended
##           Extract_Root curves), Space + back with the camera turned away to
##           a ledge behind (CheckCanJumpBackC, Leap_Back)
##   leave:  Space + forward with room on top climbs up (CheckAndTryStartMantle:
##           AGLS's mantle, MAM_Neutral_Mantle_2m), Left Alt lets go
##
## Each move plays the clip from its own root travel, warped so it ends on
## the ledge found (AGLS warps its montages onto the ledge the same way).

const LIB := "agls_climb/"
const HANG := {false: "CMC_Climb_Hanging_Idle", true: "CMC_Climb_FreeHangIdleLoop01"}
const CYCLE := {false: ["CMC_Climb_MoveCycle_LH_L", "CMC_Climb_MoveCycle_RH_R"],
	true: ["CMC_Climb_MoveCycle_FH_LH_L", "CMC_Climb_MoveCycle_FH_RH_R"]}
const LOOPS := ["CMC_Climb_FreeHangIdleLoop01", "CMC_Climb_MoveCycle_LH_L", "CMC_Climb_MoveCycle_RH_R",
	"CMC_Climb_MoveCycle_FH_LH_L", "CMC_Climb_MoveCycle_FH_RH_R"]
const JUMPS := {false: ["CMC_Shimmy_Long_LH_L", "CMC_Shimmy_Long_LH_U", "CMC_Shimmy_Long_LH_D", "CMC_Shimmy_Long_LH_UL",
		"CMC_Shimmy_Long_LH_LD", "CMC_Shimmy_Long_RH_R", "CMC_Shimmy_Long_RH_UR", "CMC_Shimmy_Long_RH_RD",
		"CMC_Climb_Short_Leap_Move_L", "CMC_Climb_Short_Leap_Move_R", "CMC_Climb_Short_Leap_Move_LU", "CMC_Climb_Short_Leap_Move_RU",
		"CMC_Climb_Short_Leap_Move_LD", "CMC_Climb_Short_Leap_Move_RD", "CMC_Climb_Huge_Jump_LH_L", "CMC_Climb_Huge_Jump_RH_R",
		"CMC_Climb_Huge_Jump_LH_LU", "CMC_Climb_Huge_Jump_RH_RU", "CMC_Climb_Huge_Jump_LH_LD", "CMC_Climb_Huge_Jump_RH_RD"],
	true: ["CMC_Shimmy_Long_FH_LH_L", "CMC_Shimmy_Long_FH_LH_U", "CMC_Shimmy_Long_FH_LH_D", "CMC_Shimmy_Long_FH_LH_UL",
		"CMC_Shimmy_Long_FH_LH_LD", "CMC_Shimmy_Long_FH_RH_UR", "CMC_Shimmy_Long_FH_RH_RD"]}
## DLC_V3_Climbing JumpNextLedge1 / JumpNextLedge2 (the two states hold the
## same graph; the state machine alternates them by JumpNextLedgeSwitch, so a
## jump right after a jump enters a freshly initialized state). Index 0 the
## left pose, 1 the right (BlendListByEnum on MovingDirection: NewEnumerator1
## the right, every other value the left).
const JNL_SHORT := ["CMC_Climb_Shimmy_Short_LUD", "CMC_Climb_Shimmy_Short_RUD"]
const JNL_LONG := ["CMC_Climb_Shimmy_Long_LUD", "CMC_Climb_Shimmy_Long_RUD_V2"]
const JNL_HUGE := ["CMC_Climb_HugeJump_LUD", "CMC_Climb_HugeJump_RUD"]   # SetJumpBlendSpaceLH / RH
const JNL_LONG_FH := ["CMC_Climb_Shimmy_Long_FH_LUD", "CMC_Climb_Shimmy_Long_FH_RUD"]
const JNL_LEAP := ["CMC_Climb_Leap_Short_L", "CMC_Climb_Leap_Short_R"]
const JNL_STRIDE := "CMC_Climb_Stride_30Frames_NoCurves"
const JNL_STRIDE_FH := "CMC_Climb_Stride_40Frames_FH"
const CORNER := {"outer_L": "CMC_Climb_Corner_Outer_L2", "outer_R": "CMC_Climb_Corner_Outer_R",
	"outer_L_FH": "CMC_Climb_Corner_Outer_L_FH", "outer_R_FH": "CMC_Climb_Corner_Outer_R_FH",
	"inner_L": "CMC_Climb_Corner_Inner_L", "inner_R": "CMC_Climb_Corner_Inner_R"}
const CENTER := 0.85              # the hero's capsule centre above his feet
## BP_DynamicClimbingComponent_v2 timing [Asset]: each move plays its clip on
## normalized time over SequencePlayTime (AnimNormalizedFrameTime), not at
## the clip's own length. AllSequencesTimeMultiply 1.
const JUMP_NEXT_LEDGE_TIME := 1.05     # ConstJumpNextLedgeTime
const CORNER_TIME := 1.0               # CornerTimeDuration
const DROP_TO_LEDGE_TIME := 1.0        # StartDropToLedge: AllSequencesTimeMultiply x 1
## BP_DynamicClimbingComponent_v2 MantleTraceSettings (Mantle_TraceSettings,
## cm in the asset): MaxLedgeHeight 240, MinLedgeHeight 100, ReachDistance 70,
## ForwardTraceRadius 30, DownwardTraceRadius 30; PBPI_RunMantleCheck adds
## MaxForwarIterations 3.
const MANTLE_TRACE := {"max": 2.40, "min": 1.00, "reach": 0.70, "fwd_r": 0.30, "down_r": 0.30, "iters": 3}
## ALS_MantleAssetChooser (MantleType, MantleHeight, vertical speed) rows a
## mantle that is not a falling catch can reach, and the MantleAssetData each
## returns, for the Default overlay (climbing turns the rifle overlay to
## Default: "Fix Rifle Overlay When Climbing"):
##   HighMantle (0) -> MantleAsset_Falling: MAM_Neutral_Mantle_2m, start
##     0.1..0.45 s, play rate 1.2..1.35
##   LowMantle (1) -> MantleAsset_GroundLow: AGLS_N_Mantle_1m_Montage_Default,
##     start 0..0.45 s, play rate 1..1.2 (MinAnimStartAt / MinPlayRate defaults)
const MANTLE_ASSETS := {
	0: {"montage": "MAM_Neutral_Mantle_2m", "start": Vector2(0.1, 0.45), "rate": Vector2(1.2, 1.35)},
	1: {"montage": "AGLS_N_Mantle_1m_Montage_Default", "start": Vector2(0.0, 0.45), "rate": Vector2(1.0, 1.2)},
}

var hero: CharacterBody3D
var model: BoyModel
var ledges: AglsLedges
var state := ""                   # "", "HANG", "ACTION"
var ledge := {}
var free_hang := false
var moving := 0                   # shimmy: -1 left, +1 right
var action := {}
var hand_fit := 0.0               # the model raised/lowered so the hands meet the ledge
## ... and moved toward the wall (m, body forward): the man's arms reach less
## far ahead of his body than the mannequin AGLS was made on. Capped so his
## face keeps clear of the wall; AglsContactIK places the hands the rest.
var hand_fit_fwd := 0.0
var fit_mem_f := {false: 0.0, true: 0.0}
const HEAD_CLEAR := 0.15
const WRIST_BACK := 0.05
var fit_mem := {false: 0.0, true: 0.0}    # the settled fit per hang (braced, free)
var fit_known := {false: false, true: false}
var shimmy_v := 0.0               # signed shimmy speed (m/s), eased in and out
var _hang_t := 0.0
var last := ""                    # the last move started (tests, the demo)
## Physics frame: ExitLedgeClimbingFunction puts the component's tick on
## OptimalizedTickDelta (0.06 s): no search for a ledge until then.
var no_grab_until := 0
## ... and BlockLedgeHoldStartUsingMM for 0.25 s: no traversal LedgeHold rows.
var no_mm_grab_until := 0
var _root_tracks := {}
## UE Motion Warping on AGLS's traversal montages (tools/agls/montage_warps.py:
## each montage's AnimNotifyState_MotionWarping windows, RootMotionModifier
## SkewWarp to FrontLedge), keyed by the sequence name.
static var _warps := {}
var warp_end_error := 0.0         # m, the warped root against the hang at the end (tests)
var _axis := Vector2.ZERO         # the movement input this tick (x forward, y right)
## BP_DynamicClimbingComponent_v2 JumpDirection (set by StartJumpNextLedge,
## kept after the jump) and DLC_V3_Climbing SmoothJumpDirection
## (DoWhenClimbing: Vector2DInterpTo towards JumpDirection, speed 12, every
## update while climbing): the jump blend spaces' input.
var jump_dir := Vector2.ZERO
var smooth_jdir := Vector2.ZERO
var _spaces := {}


func _init(p_hero: CharacterBody3D, p_model: BoyModel) -> void:
	hero = p_hero
	model = p_model
	ledges = AglsLedges.new(p_hero, CENTER)
	for n in LOOPS:
		var a := model.anim.get_animation(LIB + n)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR


func active() -> bool:
	return state != ""


# --- clip root travel ----------------------------------------------------------------

func _root_track(a: Animation) -> int:
	if _root_tracks.has(a):
		return _root_tracks[a]
	var idx := -1
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and str(a.track_get_path(i).get_concatenated_subnames()) == "Root":
			idx = i
	_root_tracks[a] = idx
	return idx


## MotionMatch(AnimInstance, [montage], 'PoseHistory') as TryActivateTraversalAction
## and MantleStart call it: the best pose of the database the montage's
## PoseSearchBranchIn names (PSD_ClimbLedgeAction for the ledge grabs,
## PSD_TraversalAction for the mantle) inside that window, against the
## character's trajectory, pose history and InteractionTransform. 0 without
## the matcher.
var last_match_t := -1.0
func _match_start(montage: String) -> float:
	last_match_t = -1.0
	var am := model as AglsMan
	var data := AglsMMData.get_data()
	var mi := data.montage(montage)
	if am == null or am.core == null or mi.is_empty() or am.core.traj.times.size() < 2 or am.core.history.pose.is_empty():
		return 0.0
	var bi: Array = mi["windows"].get("AnimNotifyState_PoseSearchBranchIn", [0.0, 0.0])
	var c := am.core
	var r := c.matcher.branch_in(String(mi.get("branch_db", "PSD_ClimbLedgeAction")), {String(mi["sequence"]): Vector2(bi[0], bi[1])},
		{"traj": c.traj, "pose": c.history.pose, "mesh_yaw": c.mesh_yaw if not is_nan(c.mesh_yaw) else hero.rotation.y,
		"origin": c.traj.position_at(0.0), "interaction": c.interaction})
	if r.is_empty():
		return 0.0
	last_match_t = float(r["time"])
	if OS.get_cmdline_user_args().has("climblog"): print("CLIMBLOG match %s t=%.3f cost %.2f (window %.2f..%.2f)" % [r["clip"], last_match_t, r["cost"], bi[0], bi[1]])
	return last_match_t


## ALS_TraversalAnims, LedgeHold rows for ObstacleDepth 1..2 (a free hang):
## [montage, Speed min, max] (cm/s, inclusive).
const FREE_HANG_HOLDS := [
	["MM_MA_Climb_FallToLedgeHold_FreeHangHold_01", 0.0, 0.0],
	["MM_MA_Climb_JumpToLedgeHold_FreeHangHold_01", 0.0, 0.0],
	["MM_MA_Climb_FallToLedgeHold_FreeHangHold_02", 0.0, 80.0],
	["MM_MA_Climb_JumpToLedgeHold_FreeHangHold_02", 0.0, 80.0],
]


## ... and its rows for ObstacleDepth 0 (a braced ledge caught in the air).
const SAFE_LANDS := [
	["MM_MA_Climb_FallToLedgeHold_SafeLand_01", 0.0, 0.0],
	["MM_MA_Climb_FallToLedgeHold_SafeLand_02", 0.0, 0.0],
	["MM_MA_Climb_FallToLedgeHold_SafeLand_03", 0.0, 0.0],
	["MM_MA_Climb_FallToLedgeHold_SafeLand_04", 0.0, 0.0],
	["MM_MA_Climb_JumpToLedgeHold_SafeLand_01", 0.0, 0.0],
	["MM_MA_Climb_JumpToLedgeHold_SafeLand_02", 0.0, 0.0],
]


## MotionMatch(ChoosedAnims, PoseHistory) over several montages: the best
## {clip (sequence), time, montage} in their PoseSearchBranchIn windows.
func _match_best(montages: Array) -> Dictionary:
	var am := model as AglsMan
	var data := AglsMMData.get_data()
	var windows := {}
	var by_seq := {}
	var db := "PSD_ClimbLedgeAction"
	for mn in montages:
		var mi := data.montage(mn)
		if mi.is_empty():
			continue
		var bi: Array = mi["windows"].get("AnimNotifyState_PoseSearchBranchIn", [0.0, 0.0])
		windows[String(mi["sequence"])] = Vector2(bi[0], bi[1])
		by_seq[String(mi["sequence"])] = mn
		db = String(mi.get("branch_db", db))
	if windows.is_empty():
		return {}
	var seq := String(windows.keys()[0])
	var t := 0.0
	if am and am.core and am.core.traj.times.size() >= 2 and not am.core.history.pose.is_empty():
		var c := am.core
		var r := c.matcher.branch_in(db, windows, {"traj": c.traj, "pose": c.history.pose,
			"mesh_yaw": c.mesh_yaw if not is_nan(c.mesh_yaw) else hero.rotation.y,
			"origin": c.traj.position_at(0.0), "interaction": c.interaction})
		if not r.is_empty():
			seq = String(r["clip"])
			t = float(r["time"])
			if OS.get_cmdline_user_args().has("climblog"): print("CLIMBLOG match %s t=%.3f cost %.2f of %s" % [seq, t, r["cost"], windows.keys()])
	return {"clip": seq, "time": t, "montage": by_seq[seq]}


## BPI_Set_InteractionTransform on the anim instance: origin and the
## rotation's UE axes as world directions (the feature channels that query
## it read them). `x`, `y`, `z`: the UE X, Y, Z axes.
func _set_interaction(origin: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:
	var am := model as AglsMan
	if am and am.core:
		am.core.interaction = {"origin": origin, "axes": [x, y, z]}


## AGLS's warp windows for a sequence ({} if its montage has none).
static func warp_data(seq: String) -> Dictionary:
	if _warps.is_empty():
		var f := "res://game/art/third_party/agls/montage_warps.json"
		_warps = {"_": true}
		if FileAccess.file_exists(f):
			_warps.merge(JSON.parse_string(FileAccess.get_file_as_string(f)))
	return _warps.get(seq, {})


## One step of the action's root under UE Motion Warping (RootMotionModifier
## SkewWarp, AGLS's settings): outside the windows the clip's root motion as
## is; inside a window this frame's root motion is put through the linear map
## that takes the window's remaining root motion onto the vector to the warp
## target (the part along it scaled and skewed, the rest kept), so the root
## lands on the target at the window's end; MaxSpeedClampRatio caps the
## warped step at that multiple of the clip's. Where the remaining root motion
## is ~0 the difference is added linearly (AddTranslationEasingFunc Linear).
## The target: AGLS warps the clip's `attach` point onto FrontLedge (the
## ledge origin). Traversals do that (bone_at). The ledge moves were ported
## while the `attach` track was missing from the export: their root target at a
## window's end is the hang transform minus the clip's root motion from that
## time to its end.
static var _WARP_OVER := OS.get_cmdline_user_args().has("warpend=over")   # audit
func _warped_step(a: Dictionary, t: float) -> Vector3:
	var clip: String = a["clip"]
	var t0: float = a.get("prev_t", 0.0)
	a["prev_t"] = t
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	var pos: Vector3 = a["pos"]
	var d := from.basis * (root_at(clip, t) - root_at(clip, t0))
	for w in a["warps"]:
		var ws: float = w["start"]
		var we: float = w["end"]
		if t <= ws or t0 >= we:
			continue
		var target := to.origin - from.basis * (root_at(clip, float(a["dur"])) - root_at(clip, we))
		if a.has("targets"):      # a traversal's named targets (absent: RemoveWarpTarget)
			if not (a["targets"] as Dictionary).has(w["target"]):
				continue
			# EWarpPointAnimProvider::Bone: that bone lands on the target, not
			# the root (attach: the ledge, as the clip has it)
			target = (a["targets"][w["target"]] as Vector3) - to.basis * bone_at(clip, String(w.get("bone", "")), we)
		var rem := from.basis * (root_at(clip, we) - root_at(clip, t0))
		var want := target - pos
		# a frame over the window's end: warped up to it, the clip's own after
		var after := Vector3.ZERO
		if t > we and not _WARP_OVER:
			after = from.basis * (root_at(clip, t) - root_at(clip, we))
			d = rem
		var out := d
		if rem.length() > 1e-4:
			var n := rem.normalized()
			var along := d.dot(n)
			out = (d - n * along) + want * (along / rem.length())
		else:
			out = d + (want - rem) * clampf((t - t0) / maxf(we - t0, 1e-4), 0.0, 1.0)
		var clamp_r: float = w.get("max_speed_clamp_ratio", 0.0)
		if clamp_r > 0.0 and d.length() > 1e-6 and out.length() > d.length() * clamp_r:
			out = out.normalized() * d.length() * clamp_r
		d = out + after
		break
	# the capsule (MOVE_Flying) sweeps and slides on what it hits, except in
	# the montage's DisableCollision window (its NotifyBegin makes the capsule
	# IgnoreComponentWhenMoving the ledge's component)
	var sweep := true
	for nc in a.get("nocol", []):
		if t > float(nc[0]) and t0 < float(nc[1]):
			sweep = false
	if not sweep or d.length() < 1e-6:
		return pos + d
	var keep := hero.global_transform
	hero.global_position = pos
	var moved := Vector3.ZERO
	var left := d
	for _i in 3:
		var col := hero.move_and_collide(left, true, 0.001)
		if col == null:
			moved += left
			break
		moved += col.get_travel()
		left = col.get_remainder().slide(col.get_normal())
		hero.global_position = pos + moved
		if left.length() < 1e-5:
			break
	hero.global_transform = keep
	return pos + moved


## The clip's root at time t, in the body's frame (the rig is turned 180).
func root_at(clip: String, t: float) -> Vector3:
	var a := model.anim.get_animation(clip)
	var i := _root_track(a)
	if i < 0:
		return Vector3.ZERO
	var r := a.position_track_interpolate(i, clampf(t, 0.0, a.length))
	return Vector3(-r.x, r.y, -r.z)


## A child bone of the root (attach, interaction) at t, off the root, in the
## body's frame.
func bone_at(clip: String, bone: String, t: float) -> Vector3:
	if bone == "":
		return Vector3.ZERO
	var a := model.anim.get_animation(clip)
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and a.track_get_path(i).get_concatenated_subnames() == bone:
			var r := a.position_track_interpolate(i, clampf(t, 0.0, a.length))
			return Vector3(-r.x, r.y, -r.z)
	return Vector3.ZERO


## The clip's root yaw (rad) at t: its Root rotation track (the man's
## skeleton has no Root bone, so the capsule carries the turn).
func root_yaw_at(clip: String, t: float) -> float:
	var a := model.anim.get_animation(clip)
	if a == null:
		return 0.0
	var key := "rot:" + clip
	if not _root_tracks.has(key):
		var idx := -1
		for i in a.get_track_count():
			if a.track_get_type(i) == Animation.TYPE_ROTATION_3D and str(a.track_get_path(i).get_concatenated_subnames()) == "Root":
				idx = i
		_root_tracks[key] = idx
	var ri: int = _root_tracks[key]
	if ri < 0:
		return 0.0
	return Basis(a.rotation_track_interpolate(ri, clampf(t, 0.0, a.length))).get_euler().y


## How far through its turn the clip is at t (0..1), following the clip's own
## root yaw; clips that hardly turn ease across (smoothstep).
func turn_fraction(clip: String, t: float, dur: float) -> float:
	var u := t / maxf(0.001, dur)
	var y0 := root_yaw_at(clip, 0.0)
	var total := angle_difference(y0, root_yaw_at(clip, dur))
	if absf(total) < deg_to_rad(15.0):
		return smoothstep(0.15, 0.85, u)
	return clampf(angle_difference(y0, root_yaw_at(clip, t)) / total, 0.0, 1.0)


func travel(clip: String) -> Vector3:
	var a := model.anim.get_animation(clip)
	return root_at(clip, a.length) - root_at(clip, 0.0)


# --- moves ---------------------------------------------------------------------------

func _hang_xform(l: Dictionary) -> Transform3D:
	var cap := AglsLedges.ledge_to_capsule(l["origin"])
	return Transform3D(cap.basis, cap.origin - Vector3.UP * CENTER)


## Plays `clip` as a move to `to` (the body's transform, feet origin): the
## clip's root travel scaled per axis to land there (axes the clip hardly
## moves along take the difference in linearly); the turn eases across.
func _start(clip: String, to: Transform3D, next: String, new_ledge := {}, rate := 1.0, start_t := 0.0, montage := "") -> void:
	if OS.get_cmdline_user_args().has("climblog"): print("CLIMBLOG %.2f %s rate=%.2f" % [Time.get_ticks_msec() / 1000.0, clip, rate])
	var name := LIB + clip if not clip.contains("/") else clip
	var a := model.anim.get_animation(name)
	if a == null:
		push_warning("AGLS climb clip missing: " + name)
		hero.global_transform = to
		state = next
		return
	_end_add_done = false
	_idle_layer(false, 0.0)
	var from := hero.global_transform
	var want := from.basis.inverse() * (to.origin - from.origin)
	var got := travel(name)
	var scale := Vector3.ZERO
	var add := Vector3.ZERO
	for k in 3:
		if absf(got[k]) > 0.08 and signf(got[k]) == signf(want[k]):
			scale[k] = want[k] / got[k]
		else:
			scale[k] = 1.0
			add[k] = want[k] - got[k]
	var free := false
	if next == "HANG" and not new_ledge.is_empty():
		free = not ledges.braced(AglsLedges.ledge_to_capsule(new_ledge["origin"]))
		if not fit_known[free] and not OS.get_cmdline_user_args().has("nofitpredict"):   # (A/B: the learned-only fit)
			var pf := _predict_fit(free, to, new_ledge)
			if not is_nan(pf.x):
				if OS.get_cmdline_user_args().has("fitlog"):
					print("FITPRED free=%s up %.3f fwd %.3f" % [free, pf.x, pf.y])
				fit_mem[free] = pf.x
				fit_mem_f[free] = pf.y
				fit_known[free] = true
	action = {"clip": name, "t": 0.0, "dur": a.length, "from": from, "to": to, "scale": scale, "add": add,
		"next": next, "ledge": new_ledge, "rate": rate, "free": free, "fit0": hand_fit, "fit0f": hand_fit_fwd}
	# the warp windows of the montage that plays (several montages can play
	# one sequence), else of the sequence
	var wd := {} if OS.get_cmdline_user_args().has("motionwarp=off") else warp_data(montage if montage != "" else clip.get_file())   # audit: the port before
	if not wd.is_empty():
		action["warps"] = wd["warps"]
		action["nocol"] = wd.get("disable_collision", [])
		action["pos"] = from.origin
		# the montage starts where the motion match put it
		action["t"] = clampf(start_t, 0.0, a.length)
		action["prev_t"] = action["t"]
		model.clip_time = action["t"]
	shimmy_v = 0.0
	model.clip_speed_scale = 1.0
	model.set("clip_blend", 0.1)
	state = "ACTION"
	last = clip
	moving = 0
	model.clip_override = name
	# the first frame shows the start time (0 showed the clip's first pose for
	# a frame before a matched start)
	model.clip_time = float(action["t"])


## BP_TraversalActionsComponent.TryActivateTraversalAction on a
## CheckTraversalActionFast result (agls_traversal.gd check()): the chooser's
## montages, BPI_Set_InteractionTransform(front ledge, MakeRotFromZ(into the
## face)), MotionMatch over them ('PoseHistory') for the montage and its
## start time, the warp targets:
##   FrontLedge  the front ledge, facing into the obstacle (rotation warped)
##   BackLedge   (hurdle, vault) the back ledge
##   BackFloor   (hurdle, high vault) from the back ledge on by the clip's own
##               |Distance_From_Ledge at the first BackLedge window's end - at
##               the first BackFloor window's end| (x 0.5 for a high vault),
##               at the height of the floor behind
## PlayTraversalAnimAction: MOVE_Flying, MovementState Mantling, the capsule
## ignoring the obstacle, the overlay locked as it is (BlockOverlayChanging).
func start_traversal(r: Dictionary) -> bool:
	var speed := Vector2(hero.velocity.x, hero.velocity.z).length()
	var ms := AglsTraversal.montages(r, speed)
	if ms.is_empty():
		return false
	var into: Vector3 = r["into"]
	_set_interaction(r["front"], AglsTrace.right_of(into), Vector3.UP, into)
	var m := _match_best(ms)
	if m.is_empty():
		return false
	var montage := String(m["montage"])
	var wd := warp_data(montage)
	var clip := "agls_traversal/" + String(m["clip"])
	if wd.is_empty() or model.anim.get_animation(clip) == null:
		push_warning("AGLS traversal montage missing: " + montage)
		return false
	var act := int(r["action"])
	var targets := {"FrontLedge": r["front"]}
	var first := {}               # target -> its first window's end
	for w in wd["warps"]:
		if not first.has(w["target"]):
			first[w["target"]] = float(w["end"])
	var d_back := 0.0
	if act in [AglsTraversal.HURDLE, AglsTraversal.VAULT] and first.has("BackLedge") and r["has_back"]:
		targets["BackLedge"] = r["back"]
		d_back = AglsLibrary.curve_ci(clip, "distance_from_ledge", float(first["BackLedge"]) * 30.0) * 0.01
	if act in [AglsTraversal.HURDLE, AglsTraversal.HIGH_VAULT] and first.has("BackFloor") and r["has_floor"]:
		var d_floor := AglsLibrary.curve_ci(clip, "distance_from_ledge", float(first["BackFloor"]) * 30.0) * 0.01
		var bf: Vector3 = (r["back"] as Vector3) + into * absf(d_back - d_floor) * (0.5 if act == AglsTraversal.HIGH_VAULT else 1.0)
		bf.y = (r["floor"] as Vector3).y
		targets["BackFloor"] = bf
	_start(clip, Transform3D(AglsTrace.face(into), r["front"]), "", {}, 1.0, float(m["time"]), montage)
	if state != "ACTION":
		return false
	action["targets"] = targets
	action["traversal"] = act
	action["mantle"] = {"montage": montage, "window": wd.get("blend_out_window", []),
		"condition": int(wd.get("blend_out_condition", 0)), "time": float(wd.get("blend_out_time", 0.25)),
		"auto": float((wd.get("blend_out", [0.25]) as Array)[0]), "collider": r.get("collider")}
	if r.get("collider") is PhysicsBody3D:
		hero.add_collision_exception_with(r["collider"])
	model.set("clip_blend", float((wd.get("blend_in", [0.25]) as Array)[0]))
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG traversal %d %s t0 %.3f speed %.2f h %.2f d %.2f targets %s" % [act, montage, float(m["time"]), speed, r["height"], r["depth"], targets])
	return true


## A traversal montage's frame: root motion under the warp windows (they
## warp the rotation too where the target is the front ledge), the capsule's
## velocity the root motion's (UE: CharacterMovement under root motion).
static var _PATHLOG := OS.get_cmdline_user_args().has("pathlog")
func _tick_traversal(a: Dictionary, delta: float) -> void:
	var t0 := float(a["t"])
	a["t"] = minf(t0 + delta * float(a["rate"]), float(a["dur"]))
	var t: float = a["t"]
	var was: Vector3 = a["pos"]
	a["from"] = Transform3D(hero.global_basis.orthonormalized(), was)     # root motion runs along the body's facing
	a["pos"] = _warped_step(a, t)
	var b := hero.global_basis.orthonormalized()
	for w in a["warps"]:
		if w["target"] == "FrontLedge" and t > float(w["start"]) and t0 < float(w["end"]):
			var left := maxf(float(w["end"]) - t0, 1e-4)
			b = b.slerp((a["to"] as Transform3D).basis, clampf((t - t0) / left, 0.0, 1.0)).orthonormalized()
	hero.global_transform = Transform3D(b, a["pos"])
	hero.velocity = ((a["pos"] as Vector3) - was) / maxf(delta, 1e-4)
	model.clip_override = a["clip"]
	model.clip_time = t
	if _PATHLOG:      # the body to the ledge, in the game and as the clip has it
		var q := bone_at(a["clip"], "attach", t)
		var rl: Vector3 = b.inverse() * ((a["targets"]["FrontLedge"] as Vector3) - (a["pos"] as Vector3))
		print("PATH %s t %.3f fwd %.3f up %.3f | clip fwd %.3f up %.3f" % [String(a["clip"]).get_file().trim_prefix("MM_Neutral_Traversal_"), t, -rl.z, rl.y, -q.z, q.y])
	_mantle_blend_out(a)


func _tick_action(delta: float) -> void:
	var a: Dictionary = action
	if a.has("traversal"):
		_tick_traversal(a, delta)
		return
	if a.has("jnl"):
		_tick_jnl(a, delta)
		return
	if a.has("corner"):
		_tick_corner(a, delta)
		return
	if a.has("jb"):
		_tick_jump_back(a, delta)
		return
	a["t"] = minf(float(a["t"]) + delta * float(a["rate"]), float(a["dur"]))
	var t: float = a["t"]
	var u := t / maxf(0.001, float(a["dur"]))
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	# the capsule turns as the clip's root does (a fixed smoothstep lagged the
	# outer corner's authored turn by up to 32 deg mid-move: the feet and
	# hands swung on the wall)
	var turn := turn_fraction(a["clip"], t, float(a["dur"]))
	if a.has("warps"):
		a["pos"] = _warped_step(a, t)
		if OS.get_cmdline_user_args().has("warplog"):
			var sk: Skeleton3D = model.skel
			var rf := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightFoot")).origin)
			print("WARPLOG %s t %.3f pos %s rfoot %s fitf %.3f fit %.3f" % [a["clip"].get_file(), t, a["pos"], rf, hand_fit_fwd, hand_fit])
		hero.global_transform = Transform3D(from.basis.slerp(to.basis, turn).orthonormalized(), a["pos"])
	elif a.has("prep"):
		hero.global_transform = _prep_capsule(a, t, u)
	else:
		var r := root_at(a["clip"], t) - root_at(a["clip"], 0.0)
		var local := r * (a["scale"] as Vector3) + (a["add"] as Vector3) * smoothstep(0.0, 1.0, u)
		hero.global_transform = Transform3D(from.basis.slerp(to.basis, turn).orthonormalized(), from.origin + from.basis * local)
	model.clip_override = a["clip"]
	model.clip_time = t
	_check_end_additive()
	_idle_layer(false, delta)
	# the short ledge jump's hand IK (CMC_HandsIK_Global, alpha CMC-Hands_IK)
	var hik: AglsHandsIK = model.get("hands_ik")
	if hik:
		var jump: bool = a.has("hand") and not (a["ledge"] as Dictionary).is_empty()
		hik.alpha = AglsLibrary.curve_at(a["clip"], "CMC-Hands_IK", t * 30.0) if jump else 0.0
		if jump:
			hik.target_ledge = a["ledge"]
			hik.hand = int(a["hand"])
	if a.has("mantle") and _mantle_blend_out(a):
		return
	if t >= float(a["dur"]) - 0.0001:
		if hik:
			hik.alpha = 0.0
		if a.has("mantle"):
			_mantle_stop(a)
		if a.has("warps"):
			warp_end_error = (a["pos"] as Vector3).distance_to(to.origin)
		hero.global_transform = to
		model.clip_time = -1.0
		if a["next"] == "HANG":
			ledge = a["ledge"]
			free_hang = a["free"]
			state = "HANG"
			_hang_t = 0.0
		else:
			state = ""
			model.clip_override = ""
			_idle_layer(false, 0.0)
		action = {}


## Space on the ground facing a wall the traversal can't take: a ledge in
## reach (1.7 to 3.7 m up) to jump and hang from.
func try_grab_from_ground() -> bool:
	if active():
		return false
	var fwd := -hero.global_basis.z
	var feet := hero.global_position
	var h := 1.6
	while h <= 3.7:
		var o := feet + Vector3.UP * h
		var l := ledges.try_create(o - fwd * 0.05, fwd, 0.0, true, 0.75)
		var top: float = (l["origin"]["location"] as Vector3).y - feet.y if l["valid"] else 0.0
		if l["valid"] and top >= 1.7 and top <= 3.7:
			# TryActivateTraversalForClimb -> TryActivateTraversalAction (action
			# 5, LedgeHold) -> ALS_TraversalAnims / LedgeHold rows on the floor
			# (ObstacleDepth -1): by speed 0-60 Stand, 60-250 Walk, 250+ Run
			# cm/s; the montage plays at its own length
			var sp := Vector2(hero.velocity.x, hero.velocity.z).length() * 100.0
			var clip := "MM_Climb_FromGroundToLedge_Mid_" + ("Stand" if sp < 60.0 else ("Walk" if sp < 250.0 else "Run"))
			# BPI_Set_InteractionTransform before the match: FrontLedge (the
			# ledge origin) 90 cm down for a LedgeHold, MakeRotFromZ(its
			# forward): UE X right, Y up, Z into the face
			var lin: Vector3 = l["origin"]["normal"]
			_set_interaction((l["origin"]["location"] as Vector3) + Vector3.DOWN * 0.90, AglsTrace.right_of(lin), Vector3.UP, lin)
			# PrepareAndStartLedgeClimbing passes HasBackLedge = the ledge's free
			# hang, which makes the chooser's ObstacleDepth 1.1: the FreeHangHold
			# rows (by speed), motion matched across them
			if not ledges.braced(AglsLedges.ledge_to_capsule(l["origin"])) and not OS.get_cmdline_user_args().has("fhgrab=old"):
				var m := _match_best(FREE_HANG_HOLDS.filter(func(r): return sp >= float(r[1]) and sp <= float(r[2])).map(func(r): return r[0]))
				if not m.is_empty():
					_start(String(m["clip"]), _hang_xform(l), "HANG", l, 1.0, float(m["time"]), String(m["montage"]))
					return true
			# then MotionMatch(ChoosedAnims, 'PoseHistory'): the start time in
			# the montage's PoseSearchBranchIn window (PSD_ClimbLedgeAction)
			_start(clip, _hang_xform(l), "HANG", l, 1.0, _match_start("MM_MA_Climb_FromGroundToLedge_Mid_" + clip.get_slice("_Mid_", 1)))
			return true
		h += 0.2
	return false


## Every frame in the air: a ledge to catch along the fall. As in the
## component's tick, only while a direction is held (AxisValuesC != 0): with
## none he falls past the ledges. Audit: airgrab=free (the port before).
func try_grab_in_air(dir: Vector3) -> bool:
	if (hero.ctl["move"] as Vector2) == Vector2.ZERO and not OS.get_cmdline_user_args().has("airgrab=free"):
		return false
	if active() or hero.velocity.y > 1.5 or Engine.get_physics_frames() < no_grab_until:
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.1:
		return false
	var l := ledges.find_during_fall(hero.global_position + Vector3.UP * CENTER, flat.normalized())
	if not l["valid"]:
		return false
	# PrepareAndStartLedgeClimbing: PrepareAnimType -> AnimsDurationList
	# {0: 1.2, 1: 0.5, 2: 1.6, 3: 2.3, 4: 0.8} as SequencePlayTime.
	# PlayHardLand = MapRangeClamped(|velocity|, 100, 600, 0, 1) > 0.75;
	# HitWall = a 20 cm sphere trace from the capsule target (+10 cm up) 35 cm
	# forward. Braced: hard 0 else 1; free hang: no wall 2, wall: hard 3 else 4.
	# (Type -> clip by the clips' lengths: Fall_To_Climb_01 1.17, _02 0.67,
	# _04 1.67, _05 2.33, _03 0.8.)
	var to := _hang_xform(l)
	var hard := remap(clampf(hero.velocity.length() * 100.0, 100.0, 600.0), 100.0, 600.0, 0.0, 1.0) > 0.75
	var free := not ledges.braced(AglsLedges.ledge_to_capsule(l["origin"]))
	# CanStartUsingTraversalComp (true: BlockLedgeHoldStartUsingMM is off):
	# TryActivateTraversalForClimb first. ObstacleDepth 1.1 for a free hang,
	# else 0 in the air; ALS_TraversalAnims' LedgeHold rows by Speed
	# (VSizeXY, cm/s): FreeHangHold (0..0 / 0..80), SafeLand (0..0). None
	# fits: the component's own clips below. Audit: -- airgrab=old.
	if not OS.get_cmdline_user_args().has("airgrab=old") and Engine.get_physics_frames() >= no_mm_grab_until:
		var sp := Vector2(hero.velocity.x, hero.velocity.z).length() * 100.0
		var rows: Array = FREE_HANG_HOLDS if free else SAFE_LANDS
		var fit := rows.filter(func(r): return sp >= float(r[1]) - 0.5 and sp <= float(r[2]) + 0.5).map(func(r): return r[0])
		if not fit.is_empty():
			var lin: Vector3 = l["origin"]["normal"]
			_set_interaction((l["origin"]["location"] as Vector3) + Vector3.DOWN * 0.90, AglsTrace.right_of(lin), Vector3.UP, lin)
			var m := _match_best(fit)
			if not m.is_empty():
				_start(String(m["clip"]), to, "HANG", l, 1.0, float(m["time"]), String(m["montage"]))
				return true
	var kind := (0 if hard else 1)
	if free:
		kind = (3 if hard else 4) if _hit_wall(to) else 2
	var clip: String = GRAB_CLIPS[kind]
	hero.velocity = Vector3.ZERO
	_start(clip, to, "HANG", l, _rate_for(clip, GRAB_TIMES[kind]))
	if not OS.get_cmdline_user_args().has("climbprep=old"):
		action["prep"] = {"turn180": false}
	return true


const GRAB_TIMES := {0: 1.2, 1: 0.5, 2: 1.6, 3: 2.3, 4: 0.8}
const GRAB_CLIPS := {0: "CMC_Climb_Transition_Fall_To_Climb_01", 1: "CMC_Climb_Transition_Fall_To_Climb_02",
	2: "CMC_Climb_Transition_Fall_To_Climb_04", 3: "CMC_Climb_Transition_Fall_To_Climb_05",
	4: "CMC_Climb_Transition_Fall_To_Climb_03"}


func _hit_wall(capsule: Transform3D) -> bool:
	var sh := SphereShape3D.new()
	sh.radius = 0.20
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, capsule.origin + Vector3.UP * 0.10)
	q.motion = -capsule.basis.z * 0.35
	q.exclude = [hero.get_rid()]
	var r := hero.get_world_3d().direct_space_state.cast_motion(q)
	return r.size() == 2 and r[1] < 1.0


## Left Alt on a top, walking off its edge: down to hang from it.
func try_drop_to_ledge() -> bool:
	if active():
		return false
	var l := ledges.check_drop_to_ledge()
	if not l["valid"]:
		return false
	_start("CMC_Climb_Drop_To_Ledge_01", _hang_xform(l), "HANG", l, _rate_for("CMC_Climb_Drop_To_Ledge_01", DROP_TO_LEDGE_TIME))
	# StartDropToLedge: PrepareAnimType 6 (the 180 turn), Action None
	if not OS.get_cmdline_user_args().has("climbprep=old"):
		action["prep"] = {"turn180": true}
	return true


## ChooseInterpolationMethod, Action None while the sequence timer runs (a
## grab in the air, a drop to the ledge; not from traversal):
## ExtractedTransformsInterpolation(start, target, the clip's
## Extract_Root-Loc_X, _Y, _Z (the time itself without them), rotation
## Lerp(Extract_Root-Rot_Yaw, 1, CMC_RotationBlendingCurvesP2.Y), location
## alpha P2.Y, the 180 variant (through the target's yaw + 90) when
## PrepareAnimType is 6), all at the normalized time.
func _prep_capsule(a: Dictionary, t: float, nt: float) -> Transform3D:
	var clip: String = a["clip"]
	var cv := AglsLibrary.curves(clip)
	var f := t * 30.0
	var c := Vector3(nt, nt, nt)
	if cv.has("Extract_Root-Loc_X") and cv.has("Extract_Root-Loc_Y") and cv.has("Extract_Root-Loc_Z"):
		c = Vector3(AglsLibrary.curve_at(clip, "Extract_Root-Loc_X", f), AglsLibrary.curve_at(clip, "Extract_Root-Loc_Y", f), AglsLibrary.curve_at(clip, "Extract_Root-Loc_Z", f))
	var p2y := AglsCurveAsset.value("CMC_RotationBlendingCurvesP2", 1, nt)
	var rot := lerpf(AglsLibrary.curve_at(clip, "Extract_Root-Rot_Yaw", f), 1.0, p2y)
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	var d := from.basis.inverse() * (to.origin - from.origin)
	var p := from.origin + from.basis * Vector3(d.x * c.x, d.y * c.z, d.z * c.y)
	p = p.lerp(to.origin, clampf(p2y, 0.0, 1.0))
	var b: Basis
	rot = clampf(rot, 0.0, 1.0)
	if (a["prep"] as Dictionary).get("turn180", false):
		var mid := (Basis(Vector3.UP, deg_to_rad(-90.0)) * to.basis).orthonormalized()
		b = from.basis.slerp(mid, rot / 0.5) if rot < 0.5 else mid.slerp(to.basis, (rot - 0.5) / 0.5)
	else:
		b = from.basis.slerp(to.basis, rot)
	return Transform3D(b.orthonormalized(), p)


## The play rate that fits a clip into AGLS's SequencePlayTime.
func _rate_for(clip: String, seq_time: float) -> float:
	var a := model.anim.get_animation(LIB + clip)
	return a.length / maxf(seq_time, 0.05) if a else 1.0


func let_go() -> void:
	if state != "":
		var hz := Engine.physics_ticks_per_second
		no_grab_until = Engine.get_physics_frames() + ceili(0.06 * hz)
		no_mm_grab_until = Engine.get_physics_frames() + ceili(0.25 * hz)
	if action.has("mantle"):
		_mantle_stop(action)
	state = ""
	action = {}
	moving = 0
	_idle_layer(false, 0.0)
	model.clip_override = ""
	model.clip_time = -1.0
	hero.velocity = hero.global_basis.z * 0.8      # a small push off the wall


## A ledge `dir` away (x right, y up, metres) from the hands, nearest first.
func _find_toward(dir: Vector2) -> Dictionary:
	var f := ledges.finding_origin()
	var o: Vector3 = f[0]
	var fwd: Vector3 = f[1]
	var right := AglsTrace.right_of(fwd)
	var here_y: float = (ledge["origin"]["location"] as Vector3).y
	var here_p: Vector3 = ledge["origin"]["location"]
	var n := dir.normalized()
	var d := 0.5
	while d <= 1.7:
		var p := o + right * n.x * d + Vector3.UP * n.y * d - fwd * 0.1
		var l := ledges.try_create(p, fwd, 0.0, true, 0.6)
		if l["valid"]:
			var at: Vector3 = l["origin"]["location"]
			var moved := Vector2((at - here_p).dot(right), at.y - here_y)
			if moved.length() > 0.35 and moved.normalized().dot(n) > 0.6:
				return l
		d += 0.15
	return AglsLedges.no_ledge()


func _jump_to(l: Dictionary) -> void:
	var to := _hang_xform(l)
	var want := hero.global_basis.inverse() * (to.origin - hero.global_position)
	# BP_DynamicClimbingComponent_v2::StartJumpNextLedge (decompiled): the
	# target capsule relative to the actor, UE axes Y right / Z up, in cm
	var rel_y := want.x * 100.0
	var rel_z := want.y * 100.0
	var jdir := Vector2(clampf(remap(rel_y, -40.0, 40.0, -1.0, 1.0), -1.0, 1.0), clampf(remap(rel_z, -65.0, 65.0, -1.0, 1.0), -1.0, 1.0))
	var jl := clampf(Vector2(absf(rel_y), absf(rel_z)).length() / 10.0 / 12.0, 0.0, 1.0)   # JumpLengthNotRound
	var next_free := not ledges.braced(AglsLedges.ledge_to_capsule(l["origin"]))
	# JumpType (the short leap with hand IK): 0.2 < length < 0.8, the target
	# -20..70 cm above, braced now and next, sideways enough, not straight up
	var short: bool = jl > 0.2 and jl < 0.8 and rel_z > -20.0 and rel_z < 70.0 and not free_hang \
		and absf(jdir.x) > 0.2 and not next_free \
		and not (absf(jdir.x) < 0.5 and absf(absf(jdir.y) - 1.0) <= 0.4)
	# PlayHugeJumps: far and level (distance over 148..152 cm, or over 140 cm
	# one time in four: RandomInteger(4) == 1) or far down to the side
	var dist := to.origin.distance_to(hero.global_position) * 100.0
	var huge: bool = (rel_z < -80.0 and absf(rel_y) > 110.0) or ((dist > randf_range(148.0, 152.0) \
		or (dist > 140.0 and randi() % 4 == 1)) and absf(jdir.x) > 0.75 and absf(jdir.y) < 0.35)
	if huge:
		short = false
	# SequencePlayTime = ConstJumpNextLedgeTime x MapRangeClamped(JumpLength,
	# 0.2, 1, 0.65, 1.15) x (short ? 0.9 : 1)
	var seq := JUMP_NEXT_LEDGE_TIME * remap(clampf(jl, 0.2, 1.0), 0.2, 1.0, 0.65, 1.15) * (0.9 if short else 1.0)
	if OS.get_cmdline_user_args().has("climbjump=old"):   # audit: the port before (one clip, travel-scaled)
		_jump_to_old(l, to, want, jdir, short, huge, seq)
		return
	# the short leap's own JumpDirection: MapRangeClamped(|Y|, 20, 65, 0.3, 1)
	# towards the side, the height as before
	if short:
		jdir.x = remap(clampf(absf(rel_y), 20.0, 65.0), 20.0, 65.0, 0.3, 1.0) * (1.0 if rel_y > 0.0 else -1.0)
	# MovementDirection: NewEnumerator1 (the right) when the target is to the
	# right, NewEnumerator2 when not; either at random within 0.8 cm of level
	var side := 1 if rel_y > 0.0 else 0
	if absf(rel_y) <= 0.8:
		side = randi() % 2
	# DLC_V3_Climbing PrapareToJumpNextLedge: JumpLength (x 0.75 at half the
	# range or less), UseGrabTransitionAsJump = JumpType, UseHugeJumpAnim =
	# (AnimsIndex == 1), BlendingWithFreeHang (0 braced to braced, 1 braced
	# to free hang, 2 free hang to braced, 3 free hang to free hang)
	var fh_mode := (3 if next_free else 2) if free_hang else (1 if next_free else 0)
	jump_dir = jdir
	var j := {"side": side, "length": jl * (1.0 if jl > 0.5 else 0.75), "short": short, "huge": huge, "fh_mode": fh_mode}
	# the move is named after the sample that weighs most at the jump's own
	# direction (the tests, the logs); the clip player holds it under the mix
	var rep := _jnl_dominant(j, jdir)
	_start(rep, to, "HANG", l, 1.0)
	action["clip_len"] = action["dur"]
	action["dur"] = seq
	action["jnl"] = j
	action["hand"] = side
	action["jump"] = "next"
	action["jdir"] = jdir
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG jump next: rel (%.0f, %.0f) cm, JumpDirection %s, JumpLength %.2f, short %s, huge %s, free %d, %.2f s" % [rel_y, rel_z, jdir, float(j["length"]), short, huge, fh_mode, seq])
	_tick_jnl(action, 0.0)


func _jump_to_old(l: Dictionary, to: Transform3D, want: Vector3, jdir: Vector2, short: bool, huge: bool, seq: float) -> void:
	var pool: Array = []
	for c in JUMPS[free_hang]:
		var is_short: bool = "Short_Leap" in c
		var is_huge: bool = "Huge_Jump" in c
		if (short and is_short) or (huge and is_huge) or (not short and not huge and not is_short and not is_huge):
			pool.append(c)
	if pool.is_empty():
		pool = JUMPS[free_hang]
	var best := ""
	var best_d := INF
	for c in pool:
		if model.anim.get_animation(LIB + c) == null:
			continue
		var g := travel(LIB + c)
		var d := Vector2(g.x - want.x, g.y - want.y).length()
		if d < best_d:
			best_d = d
			best = c
	_start(best, to, "HANG", l, _rate_for(best, seq))
	action["hand"] = 0 if want.x < 0.0 else 1
	action["jump"] = "next"
	action["jdir"] = jdir


func _space(n: String) -> AglsBlendSpace:
	if not _spaces.has(n):
		_spaces[n] = AglsBlendSpace.load_space(n)
	return _spaces[n]


## A blend space evaluator's samples (UE: samples without sync markers run
## phase-locked, each at the normalized time of its own length), appended to
## `out` as [clip, time (s), pose weight, curve weight, group]: the sample's
## weight at p times the weights the graph above it gives the pose and its
## curves.
func _bs_into(out: Array, bs_name: String, p: Vector2, nt: float, pose_w: float, curve_w: float, group: String) -> void:
	if pose_w <= 1e-5 and curve_w <= 1e-5:
		return
	var bs := _space(bs_name)
	if bs == null:
		push_warning("AGLS blend space missing: " + bs_name)
		return
	for sw in bs.weights(p.x, p.y):
		var s: Dictionary = bs.samples[int(sw[0])]
		var clip := LIB + String(s["clip"])
		var a := model.anim.get_animation(clip)
		if a == null:
			continue
		out.append([clip, nt * a.length, pose_w * float(sw[1]), curve_w * float(sw[1]), group])


## DLC_V3_Climbing JumpNextLedge1 / 2, every blend space at (SmoothJumpDirection,
## NormalizedAnimPlayTime):
##   TwoWayBlend, alpha FreeHangBlendingAlpha:
##     A (braced): BlendListByBool UseGrabTransitionAsJump
##       true:  GrabAnimTransitionForShortDistance, CMC_Climb_Leap_Short_L / _R
##              (the reaching hand's IK: CMC_HandsIK_Global, alpha curve
##              CMC-Hands_IK; the state with it blends in over 0.15 s)
##       false: LayeredBoneBlend (from root, local space, the base's curves)
##              base TwoWayBlend (alpha JumpLength) Shimmy_Short_LUD / _RUD and
##              Shimmy_Long_LUD / _RUD_V2 (HugeJump_LUD / _RUD with
##              UseHugeJumpAnim), layer CMC_Climb_Stride_30Frames_NoCurves at
##              0 s, weight MapRange(JumpLength, 0..1 -> 0.2..0)
##     B (free hang): the same over Shimmy_Short_* and Shimmy_Long_FH_*, layer
##       CMC_Climb_Stride_40Frames_FH at 0 s, MapRange(.. -> 0.3..0) (no curves)
##   (ModifyCurve FootLock_L / _R and Weight_Gait: curves the port has no use for)
func _jnl_mix(j: Dictionary, p: Vector2, nt: float) -> Array:
	var side := int(j["side"])
	var jl: float = j["length"]
	var fh := _free_hang_alpha(int(j["fh_mode"]), nt)
	var out := []
	if j["short"]:
		_bs_into(out, JNL_LEAP[side], p, nt, 1.0 - fh, 1.0 - fh, "leap")
	else:
		var ws := remap(jl, 0.0, 1.0, 0.2, 0.0)
		_bs_into(out, JNL_SHORT[side], p, nt, (1.0 - fh) * (1.0 - ws) * (1.0 - jl), (1.0 - fh) * (1.0 - jl), "short")
		_bs_into(out, (JNL_HUGE if j["huge"] else JNL_LONG)[side], p, nt, (1.0 - fh) * (1.0 - ws) * jl, (1.0 - fh) * jl, "long")
		if (1.0 - fh) * ws > 1e-5:
			out.append([LIB + JNL_STRIDE, 0.0, (1.0 - fh) * ws, 0.0, "stride"])
	var wf := remap(jl, 0.0, 1.0, 0.3, 0.0)
	_bs_into(out, JNL_SHORT[side], p, nt, fh * (1.0 - wf) * (1.0 - jl), fh * (1.0 - jl), "fh_short")
	_bs_into(out, JNL_LONG_FH[side], p, nt, fh * (1.0 - wf) * jl, fh * jl, "fh_long")
	if fh * wf > 1e-5:
		out.append([LIB + JNL_STRIDE_FH, 0.0, fh * wf, 0.0, "stride"])
	return out


## The sample clip weighing most in the jump at direction p (mid-jump).
func _jnl_dominant(j: Dictionary, p: Vector2) -> String:
	var best := ""
	var best_w := -1.0
	for s in _jnl_mix(j, p, 0.5):
		if s[4] != "stride" and float(s[2]) > best_w:
			best_w = float(s[2])
			best = String(s[0]).get_file()
	return best


## FreeHangBlendingAlpha: by BlendingWithFreeHang 0, X, 1 - X or 1, X being
## CMC_BlendingWithFreeHangCurve at the normalized time (0 up to 0.4, a cubic
## step with flat tangents to 1 at 0.6, 1 after), clamped 0.04..0.98.
static func _free_hang_alpha(mode: int, nt: float) -> float:
	var x := smoothstep(0.4, 0.6, nt)
	var v := 0.0
	match mode:
		1:
			v = x
		2:
			v = 1.0 - x
		3:
			v = 1.0
	return clampf(v, 0.04, 0.98)


## A curve of a mix (UE blends a pose's curves with its bones: a source
## without the curve adds nothing); NAN when no source in it has the curve
## (UAnimInstance::GetCurveValue finds none). `group` limits it to one part.
static func _mix_curve(mix: Array, n: String, group := "") -> float:
	var v := 0.0
	var found := false
	for s in mix:
		if float(s[3]) <= 1e-5 or (group != "" and s[4] != group):
			continue
		var cv := AglsLibrary.curves(s[0])
		if not cv.has(n):
			continue
		found = true
		v += float(s[3]) * AglsLibrary.curve_at(s[0], n, float(s[1]) * 30.0)
	return v if found else NAN


## FMath::InterpEaseInOut(0, 1, a, exp) (UE Ease EaseInOut; EAlphaBlendOption
## CubicInOut with exp 3).
static func _ease_in_out(a: float, e: float) -> float:
	a = clampf(a, 0.0, 1.0)
	return 0.5 * pow(2.0 * a, e) if a < 0.5 else 1.0 - 0.5 * pow(2.0 * (1.0 - a), e)


## UKismetMathLibrary::Vector2DInterpTo.
static func _v2_interp_to(cur: Vector2, target: Vector2, dt: float, speed: float) -> Vector2:
	if speed <= 0.0:
		return target
	var d := target - cur
	if d.length_squared() < 1e-4:
		return target
	return cur + d * clampf(dt * speed, 0.0, 1.0)


## A JumpNextLedge action's frame. BP_DynamicClimbingComponent_v2 runs the
## move on AnimNormalizedFrameTime (the timer over SequencePlayTime) and moves
## the capsule in ChooseInterpolationMethod, JumpNextLedge branch: the pose's
## Extract_Root-Loc_X / _Y / _Z curves (all three, or the time itself when the
## pose has none of them) x MapRangeClamped(time, 0, 0.05 -> 0, 1) into
## Functions_Library_01 ExtractedTransformsInterpolation(start, target): in
## the start's frame forward follows the Y curve, right the X curve, up the Z
## curve; then lerped onto the target by MapRangeClamped(time, 0.85, 1); the
## rotation RLerp by Ease(MapRangeClamped(time, 0.2, 0.6), EaseInOut, exp 2).
## A step of a metre or more from the capsule is not taken.
func _tick_jnl(a: Dictionary, delta: float) -> void:
	var j: Dictionary = a["jnl"]
	a["t"] = minf(float(a["t"]) + delta, float(a["dur"]))
	var t: float = a["t"]
	var nt := clampf(t / maxf(0.001, float(a["dur"])), 0.0, 1.0)
	var mix := _jnl_mix(j, smooth_jdir, nt)
	a["mix"] = mix
	var c := Vector3(_mix_curve(mix, "Extract_Root-Loc_X"), _mix_curve(mix, "Extract_Root-Loc_Y"), _mix_curve(mix, "Extract_Root-Loc_Z"))
	if is_nan(c.x) or is_nan(c.y) or is_nan(c.z):
		c = Vector3(nt, nt, nt)
	c *= clampf(nt / 0.05, 0.0, 1.0)
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	var d := from.basis.inverse() * (to.origin - from.origin)   # x right, y up, z back
	var p := from.origin + from.basis * Vector3(d.x * c.x, d.y * c.z, d.z * c.y)
	p = p.lerp(to.origin, clampf((nt - 0.85) / 0.15, 0.0, 1.0))
	var rot := _ease_in_out((nt - 0.2) / 0.4, 2.0)
	if p.distance_to(hero.global_position) < 1.0:
		hero.global_transform = Transform3D(from.basis.slerp(to.basis, rot).orthonormalized(), p)
	model.clip_override = a["clip"]
	model.clip_time = nt * float(a.get("clip_len", 0.0))
	_check_end_additive()
	_idle_layer(false, delta)
	var cm = model.get("clip_mix")
	if cm:
		var src := []
		for s in mix:
			if float(s[2]) > 1e-4:
				src.append([model.anim.get_animation(s[0]), s[1], s[2]])
		cm.sources = src
	# the short leap's hand IK: the rig's alpha is the leap pose's CMC-Hands_IK,
	# its state (PlayAnimWithIK) blending in from PlayAnimWithoutIK over 0.15 s
	# CubicInOut once the latter has weight (at once), all under the braced
	# side's weight
	var hik: AglsHandsIK = model.get("hands_ik")
	if hik:
		var ik := 0.0
		if j["short"]:
			var hc := _mix_curve(mix, "CMC-Hands_IK", "leap")
			# the rig's AlphaScaleBiasClamp (max 0.9), then the state's weight
			ik = clampf(hc, 0.0, AglsHandsIK.ALPHA_MAX) * _ease_in_out(t / 0.15, 3.0) if not is_nan(hc) else 0.0
		hik.alpha = ik
		hik.target_ledge = a["ledge"]
		hik.hand = int(j["side"])
	if OS.get_cmdline_user_args().has("climblog") and Engine.get_physics_frames() % 6 == 0:
		print("CLIMBLOG jnl t %.2f nt %.2f smooth %s curves %s pos %s" % [t, nt, smooth_jdir, c, hero.global_position])
	if t >= float(a["dur"]) - 0.0001:
		if hik:
			hik.alpha = 0.0
		hero.global_transform = to
		model.clip_time = -1.0
		ledge = a["ledge"]
		free_hang = a["free"]
		state = "HANG"
		_hang_t = 0.0
		action = {}


## BP_DynamicClimbingComponent_v2.CheckAndTryStartMantle (Space with the
## forward axis >= 0 and |right| < 0.5, no action running, not holding a
## beam): ALS_Base_CharacterBP PBPI_RunMantleCheck (CheckMantle with the
## component's MantleTraceSettings, along the actor's forward: UseOnlyForwardAxis)
## and the top less than 1.8 m above the feet (LedgeWS.Z - actor Z < 180 cm,
## LedgeWS being the capsule standing on the top); the climbing then ends
## (IsClimbingC off, Action None, the overlay unlocked) and
## PBPI_RunMantleStart passes MantleStart the capsule transform lowered by
## its half height (the top point, facing into the face) as MantleLedgeWS.
## CMC_Climb_To_Standing is not used by AGLS (no Blueprint plays it).
func _climb_up() -> bool:
	if OS.get_cmdline_user_args().has("climbup=old"):   # audit: the port before
		return _climb_up_old()
	var trv: AglsTraversal = hero.get("traversal")
	if trv == null:
		return false
	# MOVE_Flying while climbing: never a falling catch
	var m := trv.check_mantle(MANTLE_TRACE, -hero.global_basis.z, false)
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG mantle check %s" % str({"valid": m["valid"], "height": m.get("height", 0.0), "type": m.get("type", -1)}))
	if not m["valid"] or float(m["height"]) >= 1.80:
		return false
	return _mantle_start(m)


## ALS_MantleAssetChooser's FallingCatch rows: [montage, vertical speed min,
## max (cm/s), start time range, play rate range] (MantleAssetData; RightHand,
## the rifle's, is the same montage as Default in all three).
const FALL_MANTLES := [
	["MAM_Neutral_Mantle_2m", -150.0, 9999.0, Vector2(0.1, 0.45), Vector2(1.2, 1.35)],
	["MM_MantleFromFall_01_Montage", -400.0, -150.0, Vector2(0.0, 0.3), Vector2(1.15, 1.2)],
	["MM_MantleFromHighFall_01_Montage", -999.0, -400.0, Vector2(0.0, 0.8), Vector2(1.05, 1.15)],
]


## ALS_Base_CharacterBP's tick, MovementState InAir and movement input held:
## ChooseAndRunInAirTraversalActionMode. With a walkable floor within 4 cm:
## the grounded traversal check. Else CheckAndStartMantle(InAirTraceSettings):
## CheckMantle (velocity offset x0.2), then MantleStart.
func try_traversal_in_air(dir: Vector3, floor_near: bool) -> bool:
	var trv: AglsTraversal = hero.get("traversal")
	if trv == null or active() or dir.length() < 0.3 or Engine.get_physics_frames() < no_grab_until:
		return false
	if floor_near:
		var r := trv.check(dir, true)
		return r["valid"] and int(r.get("action", 0)) != 0 and start_traversal(r)
	var a: Dictionary = AglsTraversal.SETTINGS[false]
	var m := trv.check_mantle({"max": a["max"], "min": a["min"], "reach": a["reach"], "fwd_r": AglsTraversal.FORWARD_RADIUS,
		"down_r": a["down_r"], "iters": a["iterations"]}, dir, true, 0.85, 0.9, 0.2)
	if not m["valid"] or float(m["height"]) <= 0.02:
		return false
	var vz := hero.velocity.y * 100.0
	for row in FALL_MANTLES:
		if vz >= float(row[1]) and vz <= float(row[2]):
			return _fall_mantle(m, row)
	return false


func _fall_mantle(m: Dictionary, row: Array) -> bool:
	var montage := String(row[0])
	var wd := warp_data(montage)
	var clip := "agls_traversal/" + String(wd.get("sequence", ""))
	if wd.is_empty() or model.anim.get_animation(clip) == null:
		push_warning("AGLS mantle montage missing: " + montage)
		return false
	var into: Vector3 = m["into"]
	var top: Vector3 = m["top"]
	# (the two fall montages have no branch-in: MotionMatch leaves time 0)
	var t0 := clampf(_match_start(montage) if not AglsMMData.get_data().montage(montage).is_empty() else 0.0, (row[3] as Vector2).x, (row[3] as Vector2).y)
	var rate := clampf(1.0, (row[4] as Vector2).x, (row[4] as Vector2).y)
	_set_interaction(top, into, AglsTrace.right_of(into), Vector3.UP)
	_start(clip, Transform3D(AglsTrace.face(into), top), "", {}, rate, t0, montage)
	if state != "ACTION":
		return false
	action["targets"] = {"FrontLedge": top}
	action["traversal"] = AglsTraversal.MANTLE
	action["mantle"] = {"montage": montage, "window": wd.get("blend_out_window", []),
		"condition": int(wd.get("blend_out_condition", 0)), "time": float(wd.get("blend_out_time", 0.25)),
		"auto": float((wd.get("blend_out", [0.25]) as Array)[0]), "collider": m["collider"]}
	if m["collider"] is PhysicsBody3D:
		hero.add_collision_exception_with(m["collider"])
	model.set("clip_blend", float((wd.get("blend_in", [0.25]) as Array)[0]))
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG air mantle %s height %.2f vz %.2f start %.3f rate %.2f" % [montage, float(m["height"]), hero.velocity.y, t0, rate])
	return true


## BP_TraversalActionsComponent.MantleStart:
##   ALS_MantleAssetChooser (MantleType, Speed = velocity Z) -> MantleAssetData
##   -> the montage for the overlay; BPI_Set_InteractionTransform(MantleLedgeWS);
##   MotionMatch over that montage ('PoseHistory'), its time clamped to
##   [MinAnimStartAt, MaxAnimStartAt] and its WantedPlayRate (1: no future
##   properties) to [MinPlayRate, MaxPlayRate]; warp target FrontLedge =
##   MantleLedgeWS; PlayTraversalAnimAction: the capsule ignores the top's
##   component while the montage plays (IgnoreComponentWhenMoving), MOVE_Flying,
##   MovementState Mantling; MantleStop when it blends out.
func _mantle_start(m: Dictionary) -> bool:
	var row: Dictionary = MANTLE_ASSETS.get(int(m["type"]), {})
	if row.is_empty():
		return false
	var montage: String = row["montage"]
	var wd := warp_data(montage)
	var clip := "agls_traversal/" + String(wd.get("sequence", ""))
	if wd.is_empty() or model.anim.get_animation(clip) == null:
		push_warning("AGLS mantle montage missing: " + montage)
		return false
	var into: Vector3 = m["into"]
	var top: Vector3 = m["top"]
	var st: Vector2 = row["start"]
	var rr: Vector2 = row["rate"]
	var t0 := clampf(_match_start(montage), st.x, st.y)
	var rate := clampf(1.0, rr.x, rr.y)
	# MantleStart sets the InteractionTransform after its MotionMatch (the
	# match reads the one the last traversal action left): MantleLedgeWS,
	# rotation MakeRotFromX(into the face): UE X into, Y right, Z up
	_set_interaction(top, into, AglsTrace.right_of(into), Vector3.UP)
	_start(clip, Transform3D(AglsTrace.face(into), top), "", {}, rate, t0, montage)
	if state != "ACTION":
		return false
	action["mantle"] = {"montage": montage, "window": wd.get("blend_out_window", []),
		"condition": int(wd.get("blend_out_condition", 0)), "time": float(wd.get("blend_out_time", 0.25)),
		"auto": float((wd.get("blend_out", [0.25]) as Array)[0]), "collider": m["collider"]}
	# PlayTraversalAnimAction: CapsuleComponent->IgnoreComponentWhenMoving(FrontLedge component)
	if m["collider"] is PhysicsBody3D:
		hero.add_collision_exception_with(m["collider"])
	model.set("clip_blend", float((wd.get("blend_in", [0.25]) as Array)[0]))   # the montage's BlendIn
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG mantle %s height %.2f start %.3f (match %.3f) rate %.2f" % [montage, float(m["height"]), t0, last_match_t, rate])
	return true


static var _NO_EXIT_DB := OS.get_cmdline_user_args().has("exitdb=off")   # audit
var blend_out_time := 0.25     # the last traversal montage's
var out_montage := ""          # and its name


func montage_blend_in() -> float:
	return float((warp_data(String((action.get("mantle", {}) as Dictionary).get("montage", ""))).get("blend_in", [0.25]) as Array)[0])


## The mantle montage hands back to locomotion, and MantleStop runs: inside
## its BP_NotifyState_MontageBlendOut window when the condition holds
## (Montage_Stop over BlendOutTime), else at the montage's own blend out
## (BlendOut before its end).
func _mantle_blend_out(a: Dictionary) -> bool:
	var m: Dictionary = a["mantle"]
	var t: float = a["t"]
	var blend := -1.0
	var w: Array = m["window"]
	if w.size() == 2 and t >= float(w[0]) and t <= float(w[1]) and _blend_out_condition(int(m["condition"])):
		blend = float(m["time"])
	elif t >= float(a["dur"]) - float(m["auto"]) - 0.0001:
		blend = float(m["auto"])
	if blend < 0.0:
		return false
	_mantle_stop(a)
	blend_out_time = blend
	out_montage = String(m["montage"])
	model.set("next_blend", blend)
	# JustTraversed: the montage's MovingTraversal curve while it blends out
	var am := model as AglsMan
	if am and am.core and not _NO_EXIT_DB and (warp_data(String(m["montage"])).get("curves", {}) as Dictionary).has("MovingTraversal"):
		am.core.traversed_t = blend
	model.clip_time = -1.0
	model.clip_override = ""
	state = ""
	action = {}
	_idle_layer(false, 0.0)
	return true


## BP_NotifyState_MontageBlendOut.Received_NotifyTick, E_TraversalBlendOutCondition.
func _blend_out_condition(c: int) -> bool:
	var moving_input := _axis.length() > 0.1
	match c:
		0:
			return true                      # Force Blend Out
		1:
			return moving_input              # With Movement Input: GetLastInputVector != 0
		2:
			return not hero.is_on_floor()    # If Falling
		3:
			return not moving_input          # With Not Movement Input
		4:
			return moving_input              # With Acceleration: |CurrentAcceleration| > 20 cm/s2
		5:
			return _axis != Vector2.ZERO     # With Input Axis: forward or right axis != 0
	return false


## The IK retargeter's hand goals for the clip he plays (source_hands.json, the
## mannequin's wrists; tools/agls/source_hands.py), each frame of a climb and
## through its blend-out. Weight: the clip's Retarget_Hand_X_BlendToSource, by
## the montage's own weight. Audit: -- srchands=off.
static var _src := {}
static var _NO_SRC := OS.get_cmdline_user_args().has("srchands=off")
var _held := []                # the hang's hand goals while he holds still there
var _src_play := {}            # {clip (full name), t, w}
## The body raised to where his shorter arms reach those goals (as fit_hands
## does in the hang), in the capsule's frame. Only what lacks, by their weight.
var source_lift := Vector3.ZERO
const LIFT_MAX := 0.15
func source_hands(delta: float) -> void:
	var ik: AglsClimbHandsIK = model.get("source_hands")
	if ik == null or _NO_SRC:
		return
	if _src.is_empty():
		var f := "res://game/art/third_party/agls/source_hands.json"
		_src = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else {"_": {}}
	if state == "HANG":
		_held = _hang_goals(_ik_ledge) if moving == 0 and not _ik_ledge.is_empty() and _hand_ik_alpha.x > 0.5 and _hand_ik_alpha.y > 0.5 else []
	var playing := state == "ACTION" and _src.has(String(action.get("clip", "")).get_file())
	if playing:
		if _src_play.get("clip", "") != action["clip"]:
			_src_play = {"clip": action["clip"], "w": 0.0}
			if not (action.get("ledge", {}) as Dictionary).is_empty():
				_src_play["holds"] = _hang_goals(_ledge_points(action["ledge"]))
			elif not _held.is_empty():
				# up from the hang: the hands are on the ledge already and stay
				# on it, from the hang's hold to the clip's by its blend in
				_src_play["from"] = _held
		_src_play["t"] = float(action["t"])
		_src_play["w"] = minf(float(_src_play["w"]) + delta / maxf(montage_blend_in(), 1e-3), 1.0)
		_held = []
	elif not _src_play.is_empty():
		_src_play["t"] += delta
		_src_play["w"] -= delta / maxf(blend_out_time, 1e-3)
		if float(_src_play["w"]) <= 0.0:
			_src_play = {}
	var want := Vector3.ZERO
	if ik.source_dir != Vector3.ZERO and not _src_play.is_empty():
		var u := hero.global_basis.inverse() * ik.source_dir
		want = u * clampf(source_lift.dot(u) + ik.source_lack, 0.0, LIFT_MAX) * maxf(ik.source_w.x, ik.source_w.y)
	source_lift = source_lift.lerp(want, 1.0 - exp(-30.0 * delta))
	if state != "HANG":
		_held = []
	if _src_play.is_empty():
		ik.source_w = Vector2.ZERO
		return
	var c: Dictionary = _src[String(_src_play["clip"]).get_file()]
	var fr := float(_src_play["t"]) * 30.0
	ik.source_space = hero
	# from the ledge (attach): Godot's retarget scales the clip's root and
	# attach to his height, the hand on the ledge stays its own size
	var ledge_at := bone_at(_src_play["clip"], "attach", float(_src_play["t"]))
	for i in 2:
		var side: String = ["L", "R"][i]
		var keys: Array = c[side]
		var k := clampi(int(fr), 0, keys.size() - 1)
		var a: Array = keys[k]
		var b: Array = keys[mini(k + 1, keys.size() - 1)]
		ik.source_goals[i] = ledge_at + Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), clampf(fr - k, 0.0, 1.0))
		var on := 0.0
		if c.has("hold"):
			# a grab from the ground has no such curve: its hand's way to where
			# it holds, ended on the hang's own hand goal, and on as it nears
			var left := (ik.source_goals[i] as Vector3) - ledge_at
			on = 1.0 - smoothstep(0.08, 0.45, left.length())
			if (_src_play.get("holds", []) as Array).is_empty():
				on = 0.0
			else:
				ik.source_goals[i] = hero.global_transform.affine_inverse() * (_src_play["holds"][i] as Vector3) + left
		else:
			on = AglsLibrary.curve_ci(_src_play["clip"], "retarget_hand_%s_blendtosource" % side.to_lower(), fr)
		var ease := smoothstep(0.0, 1.0, float(_src_play["w"]))
		if _src_play.has("from") and playing:
			ik.source_goals[i] = (hero.global_transform.affine_inverse() * (_src_play["from"][i] as Vector3)).lerp(ik.source_goals[i], ease)
			ik.source_w[i] = lerpf(1.0, clampf(on, 0.0, 1.0), ease)
		else:
			ik.source_w[i] = ease * clampf(on, 0.0, 1.0)


## MantleStop: the capsule collides with the top's component again.
func _mantle_stop(a: Dictionary) -> void:
	var col = a["mantle"].get("collider")
	if col is PhysicsBody3D and is_instance_valid(col):
		hero.remove_collision_exception_with(col)


func _climb_up_old() -> bool:
	var o: Dictionary = ledge["origin"]
	var into: Vector3 = o["normal"]
	var top := (o["location"] as Vector3) + into * 0.38
	if not ledges.tr.capsule_has_room(top + Vector3.UP * (CENTER + 0.03), 0.28, 0.82):
		return false
	var down := ledges.tr.line(top + Vector3.UP * 0.3, top + Vector3.DOWN * 0.3)
	if down["hit"]:
		top.y = (down["impact"] as Vector3).y
	_start("CMC_Climb_To_Standing_FreeHang" if free_hang else "CMC_Climb_To_Standing",
		Transform3D(AglsTrace.face(into), top), "")
	return true


## While hanging. axis: x forward (W), y right (D); jump: Space; drop: Left Alt;
## cam_fwd for the jump-back check (the camera turned away from the wall).
func tick(delta: float, axis: Vector2, jump: bool, drop: bool, cam_fwd: Vector3) -> void:
	_tick(delta, axis, jump, drop, cam_fwd)
	_normal_climbing_post(delta)


## DLC_V3_Climbing NormalClimbing, after its (NORMAL) Locomotion state
## machine: the ClimbAddtiveLayer slot (the jump-end additive) as a mesh-space
## additive at AddtiveAnimSlotAlpha (interpolated at speed 8: free hang 0;
## no action or past 0.65 of one, MapRangeClamped(HandIKAlpha_L + _R, 0..1 ->
## 0.1..0.8); a short move 0.6; else 0), then CMC_Climb_HeadPoseCorrect at
## 0.1 s as a mesh-space additive (alpha 1), and ModifyCurve
## BasePose_CMC_Climbing = 1 (the climbing feet IK's alpha). HandIKAlpha_X =
## the pose's Enable_HandIK_X clamped 0..1 while the IK ledge's middle is
## within 80 cm of the capsule centre (UpdateHandsIK), else 0. The ledge
## grabs from the ground and the mantle are main-graph montages: not this.
const HEAD_POSE := "CMC_Climb_HeadPoseCorrect"
var _slot_alpha := 0.0
var _hand_ik_alpha := Vector2.ZERO
var _ik_ls := {}        # TargetIK_LedgeLS: {left, right, left_n, right_n}
var _ik_ledge := {}     # TargetIK_LedgeWS (eased)
var _fh_smooth := 0.0   # FreeHangSmoothBlend


static func _ledge_points(l: Dictionary) -> Dictionary:
	return {"left": l["left"]["location"], "right": l["right"]["location"],
		"left_n": l["left"]["normal"], "right_n": l["right"]["normal"]}
func _normal_climbing_post(delta: float) -> void:
	var on := state == "HANG" or (state == "ACTION" and not String(action.get("clip", "")).begins_with("agls_traversal/"))
	var chik: AglsClimbHandsIK = model.get("climb_hands")
	if not on or OS.get_cmdline_user_args().has("climbpost=off"):   # audit: the layer before
		model.set("climb_curves", {})
		_slot_alpha = 0.0
		_ik_ledge = {}
		_ik_ls = {}
		if chik:
			chik.alpha_target = Vector2.ZERO
			chik.hold = true
		return
	# the pose's curves this frame
	var fik := Vector2.ONE
	var hik := Vector2.ZERO
	var corner := 0.0
	if state == "HANG":
		if moving == 0:
			# Idle: ModifyCurve Enable_FootIK_L/R 1; the hands' curves from its mix
			hik = Vector2(_curve_of_sources(_idle_srcs, "Enable_HandIK_L"), _curve_of_sources(_idle_srcs, "Enable_HandIK_R"))
		# (MoveLeft/Right: ModifyCurve Enable_HandIK_L/R 0, Enable_FootIK_L/R 1)
	elif action.has("mix"):
		var m: Array = action["mix"]
		fik = Vector2(maxf(_nz(_mix_curve(m, "Enable_FootIK_L")), 0.0), maxf(_nz(_mix_curve(m, "Enable_FootIK_R")), 0.0))
		hik = Vector2(_nz(_mix_curve(m, "Enable_HandIK_L")), _nz(_mix_curve(m, "Enable_HandIK_R")))
		corner = maxf(_nz(_mix_curve(m, "CMC-CornerAlpha")), 0.0)
		if action.has("corner") and (action["corner"] as Dictionary)["outer"] and free_hang:
			fik = Vector2.ZERO   # CornerOuter's free-hang ModifyCurve: Enable_FootIK_L/R 0
		if (action.get("jnl", {}) as Dictionary).get("short", false):
			# GrabAnimTransitionForShortDistance's ModifyCurve: Enable_HandIK_L/R 1
			# in PlayAnimWithoutIK, 0 in PlayAnimWithIK (blended in over 0.15 s)
			hik = Vector2.ONE * (1.0 - _ease_in_out(float(action["t"]) / 0.15, 3.0))
	else:
		var clip: String = action.get("clip", "")
		var f := float(action.get("t", 0.0)) * 30.0
		fik = Vector2(AglsLibrary.curve_at(clip, "Enable_FootIK_L", f), AglsLibrary.curve_at(clip, "Enable_FootIK_R", f))
		hik = Vector2(AglsLibrary.curve_at(clip, "Enable_HandIK_L", f), AglsLibrary.curve_at(clip, "Enable_HandIK_R", f))
		corner = AglsLibrary.curve_at(clip, "CMC-CornerAlpha", f)
	model.set("climb_curves", {"basepose_cmc_climbing": 1.0, "enable_footik_l": fik.x, "enable_footik_r": fik.y, "cmc-corneralpha": corner})
	# the IK ledge (TryCreateLedgeForHandsIK): in a move with a ledge to end on,
	# from 0.15 of its time TLerp(IK ledge, the new ledge, MapRangeClamped(time,
	# 0.15, 0.3)) every frame; else the ledge held; then TInterpTo 6
	var want := {}
	if state == "ACTION" and not (action.get("ledge", {}) as Dictionary).is_empty():
		var nt2 := float(action.get("t", 0.0)) / maxf(0.001, float(action.get("dur", 1.0)))
		if _ik_ls.is_empty():
			_ik_ls = _ledge_points(ledge if not ledge.is_empty() else action["ledge"])
		if nt2 > 0.15:
			var np := _ledge_points(action["ledge"])
			var k := clampf((nt2 - 0.15) / 0.15, 0.0, 1.0)
			for side in ["left", "right"]:
				_ik_ls[side] = (_ik_ls[side] as Vector3).lerp(np[side], k)
				_ik_ls[side + "_n"] = (_ik_ls[side + "_n"] as Vector3).lerp(np[side + "_n"], k).normalized()
		want = _ik_ls
	elif not ledge.is_empty():
		_ik_ls = _ledge_points(ledge)
		want = _ik_ls
	if want.is_empty():
		_ik_ledge = {}
	elif _ik_ledge.is_empty():
		_ik_ledge = want.duplicate()
	else:
		for side in ["left", "right"]:
			_ik_ledge[side] = AglsClimbFeetIK.vinterp_to(_ik_ledge[side], want[side], delta, 6.0)
			_ik_ledge[side + "_n"] = AglsClimbFeetIK.vinterp_to(_ik_ledge[side + "_n"], want[side + "_n"], delta, 6.0).normalized()
	# IdleHandIK_X (UpdateHandsIK): the point lowered by HandsConstOffsetZ
	# (Lerp(7, 10, FreeHangSmoothBlend) cm) and moved along its forward by
	# -4 cm (left) / HandRightOffsetF (Lerp(-7, -3, ..)) (right);
	# FreeHangSmoothBlend = FInterpTo(.., FreeHang, 6)
	_fh_smooth = AglsClimbFeetIK.finterp_to(_fh_smooth, 1.0 if free_hang else 0.0, delta, 6.0)
	var near := false
	if not _ik_ledge.is_empty():
		var goals := _hang_goals(_ik_ledge)
		# HandIKAlpha only while the goals' middle is within 80 cm of the capsule centre
		near = (((goals[0] as Vector3) + (goals[1] as Vector3)) * 0.5).distance_to(hero.global_position + Vector3.UP * 0.9) < 0.8
		if chik:
			chik.targets = goals
	if chik:
		# out of reach (or no ledge): IdleHandIK_X = the hand sockets themselves
		chik.hold = _ik_ledge.is_empty() or not near
	_hand_ik_alpha = Vector2(clampf(hik.x, 0.0, 1.0), clampf(hik.y, 0.0, 1.0)) if near else Vector2.ZERO
	if chik:
		# the short leap's own rig (AglsHandsIK) takes the reaching hand there
		chik.alpha_target = _hand_ik_alpha
	# AddtiveAnimSlotAlpha, interpolated (AlphaScaleBiasClamp InterpSpeed 8)
	var target := 0.0
	if not free_hang:
		var act := 0 if state == "HANG" else (5 if action.get("jump", "") == "next" else -1)
		var nt := float(action.get("t", 0.0)) / maxf(0.001, float(action.get("dur", 1.0))) if state == "ACTION" else 0.0
		if act == 0 or nt > 0.65:
			target = remap(clampf(_hand_ik_alpha.x + _hand_ik_alpha.y, 0.0, 1.0), 0.0, 1.0, 0.1, 0.8)
	_slot_alpha = AglsClimbFeetIK.finterp_to(_slot_alpha, target, delta, 8.0)
	# CMC_Climb_HeadPoseCorrect over everything
	var cm2 = model.get("clip_mix")
	var hp := model.anim.get_animation(LIB + HEAD_POSE)
	if cm2 and hp:
		var adds := []
		for e in cm2.ms_additives:
			if e[0] != hp:
				adds.append(e)
		cm2.ms_additives = adds + [[hp, 0.1, 0.0, 1.0]]


static func _nz(v: float) -> float:
	return 0.0 if is_nan(v) else v


## A curve over [clip name, time, -, weight] entries (missing adds nothing).
static func _curve_of_sources(srcs: Array, n: String) -> float:
	var v := 0.0
	for s in srcs:
		if String(s[0]) == "" or float(s[3]) <= 1e-5:
			continue
		v += float(s[3]) * AglsLibrary.curve_at(s[0], n, float(s[1]) * 30.0)
	return v


func _tick(delta: float, axis: Vector2, jump: bool, drop: bool, cam_fwd: Vector3) -> void:
	_axis = axis
	if state != "":
		smooth_jdir = _v2_interp_to(smooth_jdir, jump_dir, delta, 12.0)
		# UpdateWhenClimbing: HandDirection towards (Right, Forward) while
		# there is input and no action
		var hd_to := Vector2(clampf(axis.y, -1.0, 1.0), clampf(axis.x, -1.0, 1.0)) if state == "HANG" and axis != Vector2.ZERO else Vector2.ZERO
		hand_dir = _v2_interp_to(hand_dir, hd_to, delta, 6.0)
		if state == "ACTION":   # SequencePlayer: VInterpTo(HandDirection, 0, 10) in a move
			hand_dir = _v2_interp_to(hand_dir, Vector2.ZERO, delta, 10.0)
	if state == "ACTION":
		_tick_action(delta)
		return
	if state != "HANG":
		return
	if drop:
		let_go()
		return
	var ax := Vector2(signf(axis.x) if absf(axis.x) > 0.4 else 0.0, signf(axis.y) if absf(axis.y) > 0.4 else 0.0)
	# CheckCanJumpBackC runs every hang tick he isn't shimmying (its pose
	# alpha: JumpBackPoseAlphaC)
	if moving == 0:
		var jb_to := Vector2.ZERO
		if cam_fwd.dot(-hero.global_basis.z) < 0.22 and ax.x != 0.0 and ax.y == 0.0:
			if float(ledges.check_jump_back(Vector2(ax.x, 0.0), false)["lean"]) > 0.0:
				jb_to = Vector2(1.0, remap(clampf(axis.x, -1.0, 1.0), -1.0, 1.0, 0.0, 1.0))
		jump_back_alpha = _v2_interp_to(jump_back_alpha, jb_to, delta, 8.0)
	if jump:
		if ax.x > 0.0 and ax.y == 0.0:
			var up := _find_toward(Vector2(0, 1))
			if up["valid"]:
				_jump_to(up)
			elif not _climb_up():
				pass
			return
		if ax.x < 0.0 and ax.y == 0.0 and cam_fwd.dot(-hero.global_basis.z) < 0.22:
			var jb := ledges.check_jump_back(Vector2(-1, 0), true)
			if jb["valid"] and not OS.get_cmdline_user_args().has("climbjumpback=old"):
				_start_jump_back(jb["ledge"])
				return
			if jb["valid"]:   # audit: the port before (Leap_Back_01 travel-scaled)
				# StartJumpBack: JumpAnimDuration x MapRangeClamped(distance / 10,
				# 5, 18 -> 0.85, 1.03) x 0.92
				var jto := _hang_xform(jb["ledge"])
				var dist := Vector2(jto.origin.x - hero.global_position.x, jto.origin.z - hero.global_position.z).length() * 100.0
				var la := model.anim.get_animation(LIB + "CMC_Leap_Back_01")
				var jseq := (la.length if la else 1.0) * remap(clampf(dist / 10.0, 5.0, 18.0), 5.0, 18.0, 0.85, 1.03) * 0.92
				_start("CMC_Leap_Back_01", jto, "HANG", jb["ledge"], _rate_for("CMC_Leap_Back_01", jseq))
				action["jump"] = "back"
				return
		if ax != Vector2.ZERO:
			var l := _find_toward(Vector2(ax.y, ax.x))
			if l["valid"]:
				_jump_to(l)
		return
	if OS.get_cmdline_user_args().has("climbshimmy=old"):   # audit: the shimmy before the port
		_shimmy_old(delta, ax)
		return
	_shimmy(delta, axis, ax)


## BP_DynamicClimbingComponent_v2's shimmy (Action ShortMove), every hang tick:
##  CheckLedgeWhenClimibing: with CanMoveLeftRightOnLedge (last tick's
##    StartMoveLeft/Right), UpdateLedgePerFrameC(SlopeScale (1, 0.4),
##    ConstMovementL/R-Offset 18 cm, InputLock Shift): the ledge again 18 cm
##    along the right axis; the capsule target = ConvertLedgeToCapPositionC
##    of it. None found: Action None, and the corner check runs.
##  CheckCanMovingLeftOrRight: |right| > 0.5, |forward| < 0.4 and a capsule
##    (radius x 0.55, half height x 0.65) swept 12 cm that way hits nothing.
##  StartMoveLeft/Right: the capsule TInterpTo's the target at
##    InterpolatedMovementSpeed 6 x clamp(|AxisValuesInterp.Y| x 1.2, 0.25, 1)
##    x MapRangeClamped(the pose's CMC-MovingOffsetScale, 0.8..1 -> 0.3..1)
##    (AxisValuesInterp: FInterpTo 12 of the input); MovementDirectionWithStride
##    = (clamp(MapRangeClamped(|rel Y|, 10..40 cm -> 0.15..0.95) x clamp(rel Y,
##    -1, 1) x MapRangeClamped(6, 2..8 -> 1..6), -1, 1), clamp(MapRangeClamped(
##    rel Z, -8..8 -> -1..1))) x StrideScaleByInputStart (MapRangeClamped(
##    |AxisValuesInterp.Y|, 0.9..1, MapRangeClamped(this tick's capsule step
##    (cm) x MapRangeClamped(18 x 6, 20..320 -> 1..0.1), 0.3..1 -> 0.7..1), 1)
##    x MapRangeClamped(|right|, 0.2..0.8 -> 0.1..1)), rel = the target
##    against the actor; AnimNormalizedFrameTime = MapRangeClamped(
##    |AxisValuesInterp.Y|, 0..1 -> (right held 2, else 0.5)..1.2) x
##    MapRangeClamped(18, 25..50 -> 1..1.5) (the cycle's play rate);
##    MovementDirection by the sign of rel Y.
## DLC_V3_Climbing MoveLeft/Right: braced, CMC_Climb_Short_MoveCycle_L / _R
## (BlendListByEnum MovingDirection, 0.1 s) at (-|X| / |X|, Y) of
## MovementDirectionWithStride, a blend space player at NormalizedAnimPlayTime;
## free hang, TwoWayBlend (alpha |X|) of CMC_Climb_Stride_40Frames_FH and
## MoveCycle_FH_LH_L / FH_RH_R at that rate; ModifyCurve Enable_HandIK 0,
## Enable_FootIK 1. Conduit <-> MoveLeft/Right: 0.2 s.
const SHIMMY_SPACES := ["CMC_Climb_Short_MoveCycle_L", "CMC_Climb_Short_MoveCycle_R"]
const SHIMMY_FH := ["CMC_Climb_MoveCycle_FH_LH_L", "CMC_Climb_MoveCycle_FH_RH_R"]
const MOVE_OFFSET := 0.18           # ConstMovementL/R-Offset
const MOVE_SPEED := 6.0             # InterpolatedMovementSpeed
var _axis_interp := Vector2.ZERO    # AxisValuesInterpC (x forward, y right)
var _can_move_lr := false           # CanMoveLeftRightOnLedge
var _mdws := Vector2.ZERO           # MovementDirectionWithStride
var _shimmy_rate := 1.0             # AnimNormalizedFrameTime while moving
var _move_dir := 1                  # MovementDirection: 0 left, 1 right
var _move_r := 1.0                  # BlendListByEnum: the right player's weight
var _phase := [0.0, 0.0]            # the two blend space players' normalized time
var _fh_t := [0.0, 0.0, 0.0]        # free hang players: cycle L, cycle R, stride
var _shimmy_mix := []               # [clip, time, pose w, curve w, group]
func _shimmy(delta: float, axis: Vector2, ax: Vector2) -> void:
	_axis_interp = Vector2(AglsClimbFeetIK.finterp_to(_axis_interp.x, axis.x, delta, 12.0),
		AglsClimbFeetIK.finterp_to(_axis_interp.y, axis.y, delta, 12.0))
	var right_axis := clampf(axis.y, -1.0, 1.0)
	var right := AglsTrace.right_of(-hero.global_basis.z)
	# CheckLedgeWhenClimibing
	var valid := true
	if _can_move_lr:
		var nl := ledges.update_per_frame(ledge, Vector2(0, right_axis), false, Vector2(1.0, 0.4), MOVE_OFFSET)
		if nl["valid"]:
			ledge = nl
		else:
			valid = false
	var target := _hang_xform(ledge)
	var moved := false
	if valid:
		# CheckCanMovingLeftOrRight + StartMoveLeft/Right
		var center := hero.global_position + Vector3.UP * CENTER
		var can: bool = absf(axis.y) > 0.5 and absf(axis.x) < 0.4 \
			and not bool(hero_trace().capsule(center, center + right * right_axis * 0.12, AglsLedges.CAP_RADIUS * 0.55, AglsLedges.CAP_HALF * 0.65)["hit"])
		_can_move_lr = can
		if can:
			moved = true
			var curve := _nz(_mix_curve(_shimmy_mix, "CMC-MovingOffsetScale"))
			var spd := MOVE_SPEED * clampf(absf(_axis_interp.y * 1.2), 0.25, 1.0) * clampf(remap(curve, 0.8, 1.0, 0.3, 1.0), 0.3, 1.0)
			var k := clampf(delta * spd, 0.0, 1.0)
			var before := hero.global_position
			hero.global_transform = Transform3D(hero.global_basis.slerp(target.basis, k).orthonormalized(), hero.global_position.lerp(target.origin, k))
			var step := before.distance_to(hero.global_position) * 100.0
			var input_start := clampf(remap(clampf(absf(_axis_interp.y), 0.9, 1.0), 0.9, 1.0,
				clampf(remap(clampf(step * clampf(remap(MOVE_OFFSET * 100.0 * MOVE_SPEED, 20.0, 320.0, 1.0, 0.1), 0.1, 1.0), 0.3, 1.0), 0.3, 1.0, 0.7, 1.0), 0.7, 1.0), 1.0), 0.0, 1.0) \
				* clampf(remap(clampf(absf(right_axis), 0.2, 0.8), 0.2, 0.8, 0.1, 1.0), 0.1, 1.0)
			var rel := hero.global_basis.inverse() * (target.origin - before) * 100.0
			var mx := clampf(remap(clampf(absf(rel.x), 10.0, 40.0), 10.0, 40.0, 0.15, 0.95) * clampf(rel.x, -1.0, 1.0) * remap(MOVE_SPEED, 2.0, 8.0, 1.0, 6.0), -1.0, 1.0)
			var my := clampf(remap(clampf(rel.y, -8.0, 8.0), -8.0, 8.0, -1.0, 1.0), -1.0, 1.0)
			_mdws = Vector2(mx, my) * input_start
			_shimmy_rate = remap(clampf(absf(_axis_interp.y), 0.0, 1.0), 0.0, 1.0, 2.0 if right_axis != 0.0 else 0.5, 1.2)
			_move_dir = 1 if rel.x > 0.0 else 0
	else:
		_can_move_lr = false
	if not moved and ax.y != 0.0 and ax.x == 0.0:
		# the corner check (CheckCanStartCornerC; StartCorner)
		var c := ledges.check_corner(ledge, Vector2(0, ax.y))
		if c["corner"]:
			_shimmy_mix = []
			moving = 0
			_start_corner(c, ax.y > 0.0)
			return
	var was := moving
	moving = (1 if _move_dir == 1 else -1) if moved else 0
	if moving == 0:
		_shimmy_mix = []
		model.clip_override = LIB + HANG[free_hang]
		model.clip_time = -1.0
		model.clip_speed_scale = 1.0
		_idle_layer(true, delta)
		return
	if was == 0:
		# the state (re)entered: its players start over
		_phase = [0.0, 0.0]
		_fh_t = [0.0, 0.0, 0.0]
		_move_r = 1.0 if _move_dir == 1 else 0.0
	_move_r = move_toward(_move_r, 1.0 if _move_dir == 1 else 0.0, delta / 0.1)
	_shimmy_mix = _shimmy_pose(delta)
	model.clip_override = LIB + CYCLE[free_hang][_move_dir]
	model.clip_time = -1.0
	model.clip_speed_scale = 1.0
	_idle_layer(false, delta)
	var cm = model.get("clip_mix")
	if cm:
		var src := []
		for e in _shimmy_mix:
			if float(e[2]) > 1e-4:
				src.append([model.anim.get_animation(e[0]), e[1], e[2]])
		cm.sources = src


## The MoveLeft/Right pose this tick: [clip, time, pose w, curve w, group].
func _shimmy_pose(delta: float) -> Array:
	var out := []
	var wr := _ease_in_out(_move_r, 3.0)   # BlendListByEnum (Cubic)
	if not free_hang:
		for side in 2:
			var w := wr if side == 1 else 1.0 - wr
			var p := Vector2(absf(_mdws.x) * (1.0 if side == 1 else -1.0), _mdws.y)
			var tmp := []
			_bs_into(tmp, SHIMMY_SPACES[side], p, 0.0, 1.0, 1.0, "cycle")
			# a blend space player: its normalized time advances by
			# rate / (its samples' lengths, weighted)
			var length := 0.0
			for e in tmp:
				length += float(e[2]) * model.anim.get_animation(e[0]).length
			_phase[side] = fposmod(float(_phase[side]) + delta * _shimmy_rate / maxf(length, 0.01), 1.0)
			if w <= 1e-4:
				continue
			for e in tmp:
				var a := model.anim.get_animation(e[0])
				out.append([e[0], float(_phase[side]) * a.length, float(e[2]) * w, float(e[3]) * w, "cycle"])
		return out
	var ax := clampf(absf(_mdws.x), 0.0, 1.0)
	var stride := model.anim.get_animation(LIB + JNL_STRIDE_FH)
	if stride:
		_fh_t[2] = fposmod(float(_fh_t[2]) + delta, stride.length)
		out.append([LIB + JNL_STRIDE_FH, _fh_t[2], 1.0 - ax, 1.0 - ax, "stride"])
	for side in 2:
		var a := model.anim.get_animation(LIB + SHIMMY_FH[side])
		if a == null:
			continue
		_fh_t[side] = fposmod(float(_fh_t[side]) + delta * _shimmy_rate, a.length)
		var w := (wr if side == 1 else 1.0 - wr) * ax
		if w > 1e-4:
			out.append([LIB + SHIMMY_FH[side], _fh_t[side], w, w, "cycle"])
	return out


## BP_DynamicClimbingComponent_v2.StartCorner: Action CornerOuter (b2) /
## CornerInner (b3), SequencePlayTime = CornerTimeDuration x (outer 1, inner
## 0.8..0.9 at random); the start (SavedCapsuleTransformWS) and the target
## (the corner ledge's capsule); MovementDirection: outer, by the side the
## target lies; inner, by the right axis.
func _start_corner(c: Dictionary, right_held: bool) -> void:
	var outer: bool = c["outer"]
	var side := "R" if right_held else "L"
	var key := ("outer_" if outer else "inner_") + side + ("_FH" if free_hang and outer else "")
	var to := _hang_xform(c["ledge"])
	var cseq := CORNER_TIME * (1.0 if outer else randf_range(0.8, 0.9))
	if OS.get_cmdline_user_args().has("climbcorner=old"):   # audit: the corner clip, travel-scaled
		_start(CORNER[key], to, "HANG", c["ledge"], _rate_for(CORNER[key], cseq))
		return
	var right := right_held
	if outer:
		right = (hero.global_basis.inverse() * (to.origin - hero.global_position)).x > 0.0
	_start(CORNER[key], to, "HANG", c["ledge"], 1.0)
	action["clip_len"] = action["dur"]
	action["dur"] = cseq
	action["corner"] = {"outer": outer, "right": right}
	_tick_corner(action, 0.0)


## A corner's frame. The capsule (ChooseInterpolationMethod): outer,
## TLerp by FreeHangAlpha (FInterpTo 8 of FreeHang) of
##   braced ExtractedTransformsInterpolation(start, target, X, Y, Z of
##     CMC_CornerOuterCurve, rotation CMC_RotationBlendingCurvesP2.Y, 90)
##   free hang (Y, X, Z of CMC_CornerOuterFH_Curve, rotation its X)
## inner, (Y, X, Z of CMC_CornerInnerCurve, rotation P2.X, location alpha
## P2.Z); all at the normalized time. The pose (CornerOuter / CornerInner
## states): braced, CMC_Corner_Animations at (+-0.7 by MovementDirection,
## outer -1 / inner +1) at the normalized time (70 % the corner clip, 30 % the
## stride pose); free hang outer, CMC_Corner_FH_Animations at (+-1, -1);
## BlendListByBool FreeHang 0.25 s.
func _tick_corner(a: Dictionary, delta: float) -> void:
	var cn: Dictionary = a["corner"]
	a["t"] = minf(float(a["t"]) + delta, float(a["dur"]))
	var t: float = a["t"]
	var nt := clampf(t / maxf(0.001, float(a["dur"])), 0.0, 1.0)
	_fh_alpha_c = AglsClimbFeetIK.finterp_to(_fh_alpha_c, 1.0 if free_hang else 0.0, delta, 8.0)
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	var tr: Transform3D
	if cn["outer"]:
		var c := AglsCurveAsset.vector("CMC_CornerOuterCurve", nt)
		var r := AglsCurveAsset.vector("CMC_RotationBlendingCurvesP2", nt)
		var fh := AglsCurveAsset.vector("CMC_CornerOuterFH_Curve", nt)
		var braced_t := _extracted_interp(from, to, c.x, c.y, c.z, r.y, 0.0)
		var fh_t := _extracted_interp(from, to, fh.y, fh.x, fh.z, fh.x, 0.0)
		tr = Transform3D(braced_t.basis.slerp(fh_t.basis, _fh_alpha_c).orthonormalized(), braced_t.origin.lerp(fh_t.origin, _fh_alpha_c))
	else:
		var c := AglsCurveAsset.vector("CMC_CornerInnerCurve", nt)
		var r := AglsCurveAsset.vector("CMC_RotationBlendingCurvesP2", nt)
		tr = _extracted_interp(from, to, c.y, c.x, c.z, r.x, r.z)
	hero.global_transform = tr
	# the pose
	var mix := []
	var x := 0.7 if cn["right"] else -0.7
	if cn["outer"] and free_hang:
		_bs_into(mix, "CMC_Corner_FH_Animations", Vector2(1.0 if cn["right"] else -1.0, -1.0), nt, 1.0, 1.0, "corner")
	else:
		_bs_into(mix, "CMC_Corner_Animations", Vector2(x, -1.0 if cn["outer"] else 1.0), nt, 1.0, 1.0, "corner")
	a["mix"] = mix
	model.clip_override = a["clip"]
	model.clip_time = nt * float(a.get("clip_len", 0.0))
	_idle_layer(false, delta)
	var cm = model.get("clip_mix")
	if cm:
		var src := []
		for e in mix:
			if float(e[2]) > 1e-4:
				src.append([model.anim.get_animation(e[0]), e[1], e[2]])
		cm.sources = src
	if t >= float(a["dur"]) - 0.0001:
		hero.global_transform = to
		model.clip_time = -1.0
		ledge = a["ledge"]
		free_hang = a["free"]
		state = "HANG"
		_hang_t = 0.0
		action = {}


## Functions_Library_01.ExtractedTransformsInterpolation (no 180 turn): in
## the start's frame forward follows vy, right vx, up vz; then lerped onto
## the target by alpha; the rotation RLerp (shortest) by rot.
static func _extracted_interp(a: Transform3D, b: Transform3D, vx: float, vy: float, vz: float, rot: float, alpha: float) -> Transform3D:
	var d := a.basis.inverse() * (b.origin - a.origin)   # x right, y up, z back
	var p := a.origin + a.basis * Vector3(d.x * vx, d.y * vz, d.z * vy)
	p = p.lerp(b.origin, clampf(alpha, 0.0, 1.0))
	return Transform3D(a.basis.slerp(b.basis, clampf(rot, 0.0, 1.0)).orthonormalized(), p)


var _fh_alpha_c := 0.0   # the component's FreeHangAlpha


## BP_DynamicClimbingComponent_v2.StartJumpBack: Action JumpBackToNextLedge
## (b6); JumpBackType = free hang now ? (free next ? 3 : 2) : (free next ? 1
## : 0) (next: a 20 cm sphere from the target capsule 39 cm down, 55 cm
## along its forward, finds no wall); JumpLength = MapRangeClamped(the
## target's flat distance / 10, 5..18 -> 0..1); SequencePlayTime =
## JumpBackDuration (braced 1.1, -> free 1.7, free 2.5, free -> free 2.54)
## x MapRangeClamped(JumpLength, 0..1 -> 0.85..1.03) x 0.92; MovementDirection
## NewEnumerator3 (the 180 turn's middle yaw +90). The JumpBack state:
## CMC_Climb_Jump_Back at X (0, 0.75, 0.5, 0.25 by the type: Leap_Back_01,
## 04, 03, 02) at the normalized time.
const JUMP_BACK_TIME := [1.1, 1.7, 2.5, 2.54]
const JUMP_BACK_X := [0.0, 0.75, 0.5, 0.25]
func _start_jump_back(l: Dictionary) -> void:
	var to := _hang_xform(l)
	var next_free := not ledges.braced(AglsLedges.ledge_to_capsule(l["origin"]))
	var type := (3 if next_free else 2) if free_hang else (1 if next_free else 0)
	var flat := Vector2(to.origin.x - hero.global_position.x, to.origin.z - hero.global_position.z).length() * 100.0
	var jl := clampf((flat / 10.0 - 5.0) / 13.0, 0.0, 1.0)
	var seq := float(JUMP_BACK_TIME[type]) * remap(jl, 0.0, 1.0, 0.85, 1.03) * 0.92
	var mix := []
	_bs_into(mix, "CMC_Climb_Jump_Back", Vector2(float(JUMP_BACK_X[type]), 0.0), 0.5, 1.0, 1.0, "jumpback")
	var rep := "CMC_Leap_Back_01"
	var best := -1.0
	for e in mix:
		if float(e[2]) > best:
			best = float(e[2])
			rep = String(e[0]).get_file()
	_start(rep, to, "HANG", l, 1.0)
	action["clip_len"] = action["dur"]
	action["dur"] = seq
	action["jump"] = "back"
	action["jb"] = {"x": float(JUMP_BACK_X[type])}
	_tick_jump_back(action, 0.0)


## A jump back's frame (ChooseInterpolationMethod, JumpBackToNextLedge):
## ExtractedTransformsInterpolation(start, target, the pose's
## Extract_Root-Loc_X, _Y, _Z, rotation its Extract_Root-Rot_Yaw, location
## alpha clamp(time^8), the turn through the target's yaw + 90 (UE; the
## 180 variant: the first half to that middle, the second on to the target).
func _tick_jump_back(a: Dictionary, delta: float) -> void:
	a["t"] = minf(float(a["t"]) + delta, float(a["dur"]))
	var t: float = a["t"]
	var nt := clampf(t / maxf(0.001, float(a["dur"])), 0.0, 1.0)
	var mix := []
	_bs_into(mix, "CMC_Climb_Jump_Back", Vector2(float(a["jb"]["x"]), 0.0), nt, 1.0, 1.0, "jumpback")
	a["mix"] = mix
	var cx := _nz(_mix_curve(mix, "Extract_Root-Loc_X"))
	var cy := _nz(_mix_curve(mix, "Extract_Root-Loc_Y"))
	var cz := _nz(_mix_curve(mix, "Extract_Root-Loc_Z"))
	var rot := clampf(_nz(_mix_curve(mix, "Extract_Root-Rot_Yaw")), 0.0, 1.0)
	var from: Transform3D = a["from"]
	var to: Transform3D = a["to"]
	var d := from.basis.inverse() * (to.origin - from.origin)
	var p := from.origin + from.basis * Vector3(d.x * cx, d.y * cz, d.z * cy)
	p = p.lerp(to.origin, clampf(pow(nt, 8.0), 0.0, 1.0))
	# the middle: the target's yaw + 90 in UE (clockwise from above)
	var mid := (Basis(Vector3.UP, deg_to_rad(-90.0)) * to.basis).orthonormalized()
	var b: Basis
	if rot < 0.5:
		b = from.basis.slerp(mid, rot / 0.5)
	else:
		b = mid.slerp(to.basis, (rot - 0.5) / 0.5)
	hero.global_transform = Transform3D(b.orthonormalized(), p)
	model.clip_override = a["clip"]
	model.clip_time = nt * float(a.get("clip_len", 0.0))
	_check_end_additive()
	_idle_layer(false, delta)
	var cm = model.get("clip_mix")
	if cm:
		var src := []
		for e in mix:
			if float(e[2]) > 1e-4:
				src.append([model.anim.get_animation(e[0]), e[1], e[2]])
		cm.sources = src
	if t >= float(a["dur"]) - 0.0001:
		hero.global_transform = to
		model.clip_time = -1.0
		ledge = a["ledge"]
		free_hang = a["free"]
		state = "HANG"
		_hang_t = 0.0
		action = {}


func hero_trace() -> AglsTrace:
	return ledges.tr


func _shimmy_old(delta: float, ax: Vector2) -> void:
	# shimmy along the ledge: the speed eases in and out (a quarter second) and
	# the move cycle plays at the rate of the speed, so the hands don't slide
	var dir := int(ax.y)
	var cyc_i := 0 if (dir if dir != 0 else int(signf(shimmy_v))) < 0 else 1
	var cyc: String = LIB + CYCLE[free_hang][cyc_i]
	var speed := travel(cyc).length() / model.anim.get_animation(cyc).length
	if dir != 0 and signf(shimmy_v) != 0.0 and signf(shimmy_v) != dir:
		shimmy_v = move_toward(shimmy_v, 0.0, speed / 0.18 * delta)
	else:
		shimmy_v = move_toward(shimmy_v, dir * speed, speed / 0.25 * delta)
	moving = int(signf(shimmy_v)) if absf(shimmy_v) > 0.02 else 0
	if moving != 0:
		var right := AglsTrace.right_of(-hero.global_basis.z)
		var keep := hero.global_position
		hero.global_position += right * shimmy_v * delta
		var nl := ledges.update_per_frame(ledge, Vector2(0, moving))
		if nl["valid"]:
			ledge = nl
			var want := _hang_xform(nl)
			hero.global_transform = Transform3D(hero.global_basis.slerp(want.basis, 1.0 - exp(-10.0 * delta)).orthonormalized(),
				hero.global_position.lerp(Vector3(hero.global_position.x, want.origin.y, hero.global_position.z), 1.0 - exp(-12.0 * delta)))
			# keep the set distance from the face
			var into: Vector3 = nl["origin"]["normal"]
			var gap := (want.origin - hero.global_position).dot(into)
			hero.global_position += into * gap
		else:
			hero.global_position = keep
			var c := ledges.check_corner(ledge, Vector2(0, moving))
			if c["corner"]:
				_start_corner(c, moving > 0)
				return
			moving = 0
			shimmy_v = 0.0
	model.clip_override = LIB + (CYCLE[free_hang][0 if moving < 0 else 1] if moving != 0 else HANG[free_hang])
	model.clip_time = -1.0
	model.clip_speed_scale = clampf(absf(shimmy_v) / maxf(speed, 0.01), 0.3, 1.0) if moving != 0 else 1.0
	_idle_layer(moving == 0, delta)




## DLC_V3_Climbing (NORMAL) Locomotion, state Idle (not aiming above the
## ledge; the DynamicClimbingSlot montages are not used):
##   braced: TwoWayBlend (alpha JumpBackPoseAlpha.X) of
##       A: TwoWayBlend (alpha HandDirectionBlending: Ease(EaseInOut 2) of
##          |HandDirection| clamped to 1) of the Hanging_Idle_Poses frame at
##          0.00 s and, by BlendListByBool HandDirection.X > 0 (0.1 s linear),
##          CMC_Climb_DirectionBlend_RH / _LH at HandDirection under
##          CMC_Climb_Additive_Hang_Reach_RH / _LH (mesh space, alpha 0.3,
##          playing at 0.9)
##       B: CMC_Climb_PrepareJumpBack_Poses at 0.24 s under Reach_RH (alpha 0.08)
##     under CMC_Climb_Additive_Hang (mesh space, alpha MapRange(
##     JumpBackPoseAlpha.X, 0..1 -> 0.8..0.1))
##   free hang: TwoWayBlend (alpha HandDirectionBlending) of the Idle_Poses
##     frame at 0.53 s and a MultiWayBlend (normalized) of the frames at
##     0.53 s (1), 0.58 s (HandDirection.Y clamped 0..1) and 0.62 / 0.64 s
##     (blended by HandDirection.X; weight |X| x 2 clamped 0..1), under
##     CMC_Climb_Additive_FreeHang (alpha 1, play rate 0.84).
## The additives are AAT_RotationOffsetMeshSpace against their own frame 0.
## The idle loop the clip player holds stays under it (inertialization keys
## off its changes).
const IDLE_POSE := {false: 0.0, true: 0.53}
const IDLE_ADD := {false: ["CMC_Climb_Additive_Hang", 0.8, 1.0], true: ["CMC_Climb_Additive_FreeHang", 1.0, 0.84]}
const HAND_BLEND := ["CMC_Climb_DirectionBlend_LH", "CMC_Climb_DirectionBlend_RH"]
const HAND_REACH := ["CMC_Climb_Additive_Hang_Reach_LH", "CMC_Climb_Additive_Hang_Reach_RH"]
var _idle_t := 0.0
## BP_DynamicClimbingComponent_v2 UpdateWhenClimbing: HandDirection, the
## input (x right, y forward) eased in at VInterpTo speed 6 while there is
## input and no action, else eased back to 0.
var hand_dir := Vector2.ZERO
## UCpp_DynamicClimbingComponent JumpBackPoseAlphaC (CheckCanJumpBackC):
## towards (1, MapRangeClamped(forward axis, -1..1 -> 0..1)) at speed 8
## while the camera looks away from the wall (dot < 0.22), only forward /
## back is held and the capsule trace behind finds a wall; else towards 0.
var jump_back_alpha := Vector2.ZERO
var _hd_rh := 0.0                        # BlendListByBool: the right hand branch's weight
var _idle_srcs := []                     # the Idle pose's clips [name, time, -, weight] (its curves)
var _reach_t := [0.0, 0.0, 0.0]          # the three Reach players (LH, RH, the jump back's)
func _idle_layer(on: bool, delta: float) -> void:
	var cm = model.get("clip_mix")
	if cm == null:
		return
	if state == "":
		_end_add = {}
		cm.sources = []
		cm.groups = []
		cm.ms_additives = []
		return
	var end_add := _end_additive(delta)
	cm.groups = []
	if not on or OS.get_cmdline_user_args().has("climbidle=old"):
		cm.sources = []
		cm.ms_additives = end_add
		return
	var poses := model.anim.get_animation(LIB + "CMC_Climb_Hanging_Idle_Poses")
	var ad: Array = IDLE_ADD[free_hang]
	var add := model.anim.get_animation(LIB + String(ad[0]))
	if poses == null or add == null:
		cm.sources = []
		cm.ms_additives = end_add
		return
	_idle_t = fposmod(_idle_t + delta * float(ad[2]), add.length)
	if OS.get_cmdline_user_args().has("climbhand=off"):   # audit: the hang before the HandDirection port
		_idle_srcs = [[LIB + "CMC_Climb_Hanging_Idle_Poses", IDLE_POSE[free_hang], 0.0, 1.0, ""]]
		cm.sources = [[poses, IDLE_POSE[free_hang], 1.0]]
		cm.ms_additives = [[add, _idle_t, 0.0, float(ad[1])]] + end_add
		return
	var hdb := _ease_in_out(clampf(hand_dir.length(), 0.0, 1.0), 2.0)   # HandDirectionBlending
	var pn := LIB + "CMC_Climb_Hanging_Idle_Poses"
	var at := func(t: float) -> float: return AglsLibrary.pose_time(pn, t)   # Step sequences
	if free_hang:
		var w1 := clampf(hand_dir.y, 0.0, 1.0)
		var w2 := clampf(absf(hand_dir.x) * 2.0, 0.0, 1.0)
		var ws := 1.0 + w1 + w2
		var ax := clampf(hand_dir.x, 0.0, 1.0)
		cm.sources = [[poses, at.call(0.53), 1.0 - hdb + hdb / ws], [poses, at.call(0.58), hdb * w1 / ws],
			[poses, at.call(0.62), hdb * w2 / ws * (1.0 - ax)], [poses, at.call(0.64), hdb * w2 / ws * ax]]
		_idle_srcs = []
		for e in cm.sources:
			_idle_srcs.append([pn, e[1], 0.0, e[2], ""])
		cm.ms_additives = [[add, _idle_t, 0.0, float(ad[1])]] + end_add
		return
	_hd_rh = move_toward(_hd_rh, 1.0 if hand_dir.x > 0.0 else 0.0, delta / 0.1)
	var jbx := clampf(jump_back_alpha.x, 0.0, 1.0)
	var w0 := (1.0 - hdb) * (1.0 - jbx)
	var groups := [[[[poses, 0.0, 1.0]], [], w0]]
	_idle_srcs = [[pn, 0.0, 0.0, w0, ""]]
	for side in 2:
		var w := hdb * (_hd_rh if side == 1 else 1.0 - _hd_rh) * (1.0 - jbx)
		var reach := model.anim.get_animation(LIB + HAND_REACH[side])
		if w <= 1e-5 or reach == null:
			continue
		_reach_t[side] = fposmod(_reach_t[side] + delta * 0.9, reach.length)
		var named := []
		_bs_into(named, HAND_BLEND[side], hand_dir, 0.0, 1.0, 1.0, "")
		var src := []
		for e in named:
			src.append([model.anim.get_animation(e[0]), e[1], e[2]])
			_idle_srcs.append([e[0], e[1], 0.0, float(e[3]) * w, ""])
		groups.append([src, [[reach, _reach_t[side], 0.0, 0.3]], w])
	var jb_pose := model.anim.get_animation(LIB + "CMC_Climb_PrepareJumpBack_Poses")
	var jb_reach := model.anim.get_animation(LIB + HAND_REACH[1])
	if jbx > 1e-5 and jb_pose and jb_reach:
		var jt := AglsLibrary.pose_time("CMC_Climb_PrepareJumpBack_Poses", 0.24)
		_reach_t[2] = fposmod(_reach_t[2] + delta * 0.9, jb_reach.length)
		groups.append([[[jb_pose, jt, 1.0]], [[jb_reach, _reach_t[2], 0.0, 0.08]], jbx])
		_idle_srcs.append([LIB + "CMC_Climb_PrepareJumpBack_Poses", jt, 0.0, jbx, ""])
	cm.sources = []
	cm.groups = groups
	cm.ms_additives = [[add, _idle_t, 0.0, remap(jbx, 0.0, 1.0, 0.8, 0.1)]] + end_add


## DLC_V3_Climbing EventGraph, PlayAdditiveJumpEnding (kismet: ubergraph
## 22246-23341): in a JumpNextLedge or JumpBackToNextLedge action, the first
## frame the clip's CMC_SoundsFX curve is below -0.8 (the hands landing on
## the next ledge; DoOnce, reset outside those actions) plays
## CMC_Climb_JumpEndAdditive_D for a jump back or a jump straight down
## (|SmoothJumpDirection.X| < 0.2 and .Y < -0.4), else _R / _L by
## MovingDirection, as a dynamic montage on the ClimbAddtiveLayer slot: from
## 0.1 s, rate 1, blend in 0.2 s, out 0.25 s. The clips are
## AAT_RotationOffsetMeshSpace against their own frame 40 (R), 43 (L), 44 (D).
const END_ADD := {"R": ["CMC_Climb_JumpEndAdditive_R", 40], "L": ["CMC_Climb_JumpEndAdditive_L", 43], "D": ["CMC_Climb_JumpEndAdditive_D", 44]}
var _end_add := {}            # {anim, t, ref}
var _end_add_done := false    # the DoOnce


func _check_end_additive() -> void:
	if action.is_empty() or not action.has("jump"):
		_end_add_done = false
		return
	if _end_add_done:
		return
	var clip: String = action["clip"]
	# the pose's curve (the jump's blend of clips, else the clip's)
	var fx := _mix_curve(action["mix"], "CMC_SoundsFX") if action.has("mix") else AglsLibrary.curve_at(clip, "CMC_SoundsFX", float(action["t"]) * 30.0)
	if is_nan(fx) or fx >= -0.8:
		return
	_end_add_done = true
	var key := "D"
	if action["jump"] == "next":
		var jd: Vector2 = smooth_jdir if action.has("jnl") else action.get("jdir", Vector2.ZERO)
		if not (absf(jd.x) < 0.2 and jd.y < -0.4):
			key = "R" if int(action.get("hand", 1)) == 1 else "L"
	var a := model.anim.get_animation(LIB + String(END_ADD[key][0]))
	if a == null:
		return
	_end_add = {"anim": a, "t": 0.1, "ref": float(END_ADD[key][1]) / 30.0}
	if OS.get_cmdline_user_args().has("climblog"):
		print("CLIMBLOG jump end additive %s at %.2f of %s" % [key, float(action["t"]), String(action["clip"]).get_file()])


## The end additive's entry for AglsClipMix this frame (advanced by delta),
## with the montage's blend in / out as its alpha.
func _end_additive(delta: float) -> Array:
	if _end_add.is_empty() or OS.get_cmdline_user_args().has("jumpend=off"):
		return []
	var a: Animation = _end_add["anim"]
	var t: float = float(_end_add["t"]) + delta
	if t >= a.length:
		_end_add = {}
		return []
	_end_add["t"] = t
	var w := clampf((t - 0.1) / 0.2, 0.0, 1.0) * clampf((a.length - t) / 0.25, 0.0, 1.0)
	# the ClimbAddtiveLayer slot's additive node alpha (AddtiveAnimSlotAlpha)
	if not OS.get_cmdline_user_args().has("climbpost=off"):
		w *= _slot_alpha
	return [[a, t, float(_end_add["ref"]), w]]


## AGLS's wrist offsets are for its mannequin's hand; his is smaller (12.4 cm
## to the middle finger's second joint against 16.8), so with the same wrist
## his fingers lay at the ledge's face. The wrist's shift (forward, up) that
## puts them where the mannequin's hook over it (joint from wrist: 8.9 forward,
## 10 up braced; 3.6, 14.3 hanging free). Ours, not AGLS's. Audit: handsize=off.
var _hand_len := 0.0
static var _NO_SIZE := OS.get_cmdline_user_args().has("handsize=off")
## IdleHandIK_L / _R: the ledge's points less HandsConstOffsetZ, moved along
## their forward, which is the stored normal (into the wall).
func _hang_goals(l: Dictionary) -> Array:
	var z_off := lerpf(0.07, 0.10, _fh_smooth)
	var grip := _hand_size()
	var goals := []
	for i in 2:
		var side: String = ["left", "right"][i]
		var f_off := -0.04 if i == 0 else lerpf(-0.07, -0.03, _fh_smooth)
		goals.append((l[side] as Vector3) - Vector3.UP * (z_off - grip.y) + (l[side + "_n"] as Vector3) * (f_off + grip.x))
	return goals


func _hand_size() -> Vector2:
	if _NO_SIZE:
		return Vector2.ZERO
	if _hand_len <= 0.0:                    # from his own skeleton: North's is the mannequin's
		var sk := model.skel
		_hand_len = sk.get_bone_global_rest(sk.find_bone("LeftHand")).origin.distance_to(
			sk.get_bone_global_rest(sk.find_bone("LeftMiddleIntermediate")).origin)
	return Vector2(0.089, 0.100).lerp(Vector2(0.036, 0.143), _fh_smooth) * (1.0 - _hand_len / 0.168)


## The model's height offset that brings the hands onto the ledge (AGLS's
## CMC_HandsIK_Global does this per hand; here the body takes it).
##
## The fit is measured only once a hang has settled (still for a third of a
## second: the clip's blend in would feed back into it) and kept per hang
## type; a move eases from its own start value to the next state's: the
## known fit of the hang it ends in, or none for one that ends standing.
## The model's lift and push toward the wall (Vector2: up, forward) that put
## the hands on the ledge, from world points of the hands, head and feet with
## the current fit (`fit`, `fit_f`) already applied.
func _fit_from(pts: Dictionary, l: Dictionary, fit: float, fit_f: float) -> Vector2:
	var lh: Vector3 = pts["LeftHand"]
	var rh: Vector3 = pts["RightHand"]
	var hy := (lh.y + rh.y) * 0.5 - fit
	# the hands' height AGLS's hand IK puts them at (IdleHandIK: the ledge's
	# points less HandsConstOffsetZ, 7 cm braced, 10 cm free): the body takes
	# the difference our proportions make, the IK the rest per hand
	var goal_y := ((l["left"]["location"] as Vector3).y + (l["right"]["location"] as Vector3).y) * 0.5 - lerpf(0.07, 0.10, _fh_smooth)
	if OS.get_cmdline_user_args().has("climbfit=old"):   # audit: the fit before the hand IK port
		goal_y = (l["origin"]["location"] as Vector3).y + 0.02
	else:
		goal_y += _hand_size().y
	var want := clampf(goal_y - hy, -0.4, 0.4)
	var into: Vector3 = l["origin"]["normal"]
	var edge: Vector3 = l["origin"]["location"]
	var hands_d := (edge - (lh + rh) * 0.5).dot(into) + fit_f - WRIST_BACK
	var head_d := (edge - (pts["Head"] as Vector3)).dot(into) + fit_f - HEAD_CLEAR
	# braced feet stay outside the wall (AglsContactIK takes up ~10 cm by
	# bending the knees more)
	var feet_d := INF
	for fb in ["LeftFoot", "RightFoot"]:
		feet_d = minf(feet_d, (edge - (pts[fb] as Vector3)).dot(into) + fit_f - 0.07 + 0.1)
	return Vector2(want, clampf(minf(minf(hands_d, head_d), feet_d), 0.0, 0.35))


## Before the first hang of a kind (braced / free) the fit is not yet learned
## from the live pose, and was found only after the hands had arrived short
## of the ledge (then slid up the wall). Predict it instead: the hang idle
## clip's first frame by forward kinematics, the body at the hang transform.
func _predict_fit(free: bool, to: Transform3D, l: Dictionary) -> Vector2:
	var a := model.anim.get_animation(LIB + HANG[free])
	var sk := model.skel
	if a == null or sk == null or l.is_empty():
		return Vector2(NAN, NAN)
	var local := {}
	var want_b := ["LeftHand", "RightHand", "Head", "LeftFoot", "RightFoot"]
	var glob := {}
	var pts := {}
	# skeleton -> hero (body) space with no fit: the model's own transform
	# without its position, then every node down to the skeleton
	var tb := Transform3D(model.transform.basis, Vector3.ZERO)
	var nd: Node = sk
	var chain := Transform3D.IDENTITY
	while nd != model:
		chain = (nd as Node3D).transform * chain
		nd = nd.get_parent()
	tb = tb * chain
	for b in want_b:
		var bi := sk.find_bone(b)
		var g := Transform3D.IDENTITY
		while bi >= 0:
			var bn := sk.get_bone_name(bi)
			var rest := sk.get_bone_rest(bi)
			var pos := rest.origin
			var rot := rest.basis.get_rotation_quaternion()
			var pt := a.find_track(NodePath("%GeneralSkeleton:" + bn), Animation.TYPE_POSITION_3D)
			var rt := a.find_track(NodePath("%GeneralSkeleton:" + bn), Animation.TYPE_ROTATION_3D)
			if pt >= 0:
				pos = a.position_track_interpolate(pt, 0.0)
			if rt >= 0:
				rot = a.rotation_track_interpolate(rt, 0.0)
			g = Transform3D(Basis(rot).scaled(rest.basis.get_scale()), pos) * g
			bi = sk.get_bone_parent(bi)
		pts[b] = to * (tb * g).origin
	return _fit_from(pts, l, 0.0, 0.0)


func fit_hands(delta: float) -> float:
	var target := 0.0
	var target_f := 0.0
	var rate := 6.0
	if state == "HANG" and not ledge.is_empty() and model.skel:
		_hang_t = _hang_t + delta if moving == 0 else 0.0
		if _hang_t > 0.35 or not fit_known[free_hang]:
			var sk := model.skel
			var pts := {}
			for b in ["LeftHand", "RightHand", "Head", "LeftFoot", "RightFoot"]:
				pts[b] = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin
			# the hands as the animation has them (before the hand IK moves them)
			var chik: AglsClimbHandsIK = model.get("climb_hands")
			if chik and not OS.get_cmdline_user_args().has("climbfit=old"):
				pts["LeftHand"] = chik.pre_ik[0]
				pts["RightHand"] = chik.pre_ik[1]
			var wf := _fit_from(pts, ledge, hand_fit, hand_fit_fwd)
			var want: float = wf.x
			var want_f: float = wf.y
			if _hang_t > 0.35 and OS.get_cmdline_user_args().has("fitlog") and Engine.get_physics_frames() % 30 == 0:
				print("FITLIVE free=%s up %.3f fwd %.3f (mem %.3f %.3f)" % [free_hang, want, want_f, fit_mem[free_hang], fit_mem_f[free_hang]])
			if _hang_t > 0.35:
				fit_mem[free_hang] = lerpf(fit_mem[free_hang], want, 1.0 - exp(-3.0 * delta)) if fit_known[free_hang] else want
				fit_mem_f[free_hang] = lerpf(fit_mem_f[free_hang], want_f, 1.0 - exp(-3.0 * delta)) if fit_known[free_hang] else want_f
				fit_known[free_hang] = true
			target = fit_mem[free_hang] if fit_known[free_hang] else want
			target_f = fit_mem_f[free_hang] if fit_known[free_hang] else want_f
		else:
			target = fit_mem[free_hang]
			target_f = fit_mem_f[free_hang]
	elif state == "ACTION" and not action.is_empty():
		var u: float = float(action["t"]) / maxf(0.001, float(action["dur"]))
		var f0: float = action["fit0"]
		var f0f: float = action.get("fit0f", 0.0)
		if action["next"] == "HANG":
			var known: bool = fit_known[action["free"]]
			target = lerpf(f0, fit_mem[action["free"]] if known else f0, smoothstep(0.45, 1.0, u))
			target_f = lerpf(f0f, fit_mem_f[action["free"]] if known else f0f, smoothstep(0.45, 1.0, u))
		else:
			target = lerpf(f0, 0.0, smoothstep(0.0, 0.5, u))
			target_f = lerpf(f0f, 0.0, smoothstep(0.0, 0.5, u))
		rate = 14.0
	hand_fit_fwd = lerpf(hand_fit_fwd, target_f, 1.0 - exp(-rate * delta))
	hand_fit = lerpf(hand_fit, target, 1.0 - exp(-rate * delta))
	return hand_fit
