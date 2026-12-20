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
##   jumps:  Space + direction to the next ledge (Shimmy_Long, Short_Leap_Move,
##           Huge_Jump: the clip whose travel is nearest), Space + back with the
##           camera turned away to a ledge behind (CheckCanJumpBackC, Leap_Back)
##   leave:  Space + forward with room on top climbs up (CMC_Climb_To_Standing),
##           Left Alt lets go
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
var no_grab_until := 0            # physics frame: no catching a ledge right after letting go
var _root_tracks := {}
## UE Motion Warping on AGLS's traversal montages (tools/agls/montage_warps.py:
## each montage's AnimNotifyState_MotionWarping windows, RootMotionModifier
## SkewWarp to FrontLedge), keyed by the sequence name.
static var _warps := {}
var warp_end_error := 0.0         # m, the warped root against the hang at the end (tests)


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


## TryActivateTraversalAction's MotionMatch over the chosen montage: the
## best pose of PSD_ClimbLedgeAction inside the montage's PoseSearchBranchIn
## window, against the character's trajectory and pose history. 0 without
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
	var r := c.matcher.branch_in("PSD_ClimbLedgeAction", {String(mi["sequence"]): Vector2(bi[0], bi[1])},
		{"traj": c.traj, "pose": c.history.pose, "mesh_yaw": c.mesh_yaw if not is_nan(c.mesh_yaw) else hero.rotation.y,
		"origin": c.traj.position_at(0.0)})
	if r.is_empty():
		return 0.0
	last_match_t = float(r["time"])
	if OS.get_cmdline_user_args().has("climblog"): print("CLIMBLOG match %s t=%.3f cost %.2f (window %.2f..%.2f)" % [r["clip"], last_match_t, r["cost"], bi[0], bi[1]])
	return last_match_t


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
## ledge origin); the exported `attach` track is the root itself, so the root
## target at a window's end is taken from the clip's own geometry: the hang
## transform minus the clip's root motion from that time to its end.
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
		var rem := from.basis * (root_at(clip, we) - root_at(clip, t0))
		var want := target - pos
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
		d = out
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
func _start(clip: String, to: Transform3D, next: String, new_ledge := {}, rate := 1.0, start_t := 0.0) -> void:
	if OS.get_cmdline_user_args().has("climblog"): print("CLIMBLOG %.2f %s rate=%.2f" % [Time.get_ticks_msec() / 1000.0, clip, rate])
	var name := LIB + clip if not clip.contains("/") else clip
	var a := model.anim.get_animation(name)
	if a == null:
		push_warning("AGLS climb clip missing: " + name)
		hero.global_transform = to
		state = next
		return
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
	var wd := {} if OS.get_cmdline_user_args().has("motionwarp=off") else warp_data(clip.get_file())   # audit: the port before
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
	state = "ACTION"
	last = clip
	moving = 0
	model.clip_override = name
	model.clip_time = 0.0


func _tick_action(delta: float) -> void:
	var a: Dictionary = action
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
	else:
		var r := root_at(a["clip"], t) - root_at(a["clip"], 0.0)
		var local := r * (a["scale"] as Vector3) + (a["add"] as Vector3) * smoothstep(0.0, 1.0, u)
		hero.global_transform = Transform3D(from.basis.slerp(to.basis, turn).orthonormalized(), from.origin + from.basis * local)
	model.clip_override = a["clip"]
	model.clip_time = t
	# the short ledge jump's hand IK (CMC_HandsIK_Global, alpha CMC-Hands_IK)
	var hik: AglsHandsIK = model.get("hands_ik")
	if hik:
		var jump: bool = a.has("hand") and not (a["ledge"] as Dictionary).is_empty()
		hik.alpha = AglsLibrary.curve_at(a["clip"], "CMC-Hands_IK", t * 30.0) if jump else 0.0
		if jump:
			hik.target_ledge = a["ledge"]
			hik.hand = int(a["hand"])
	if t >= float(a["dur"]) - 0.0001:
		if hik:
			hik.alpha = 0.0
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
			# then MotionMatch(ChoosedAnims, 'PoseHistory'): the start time in
			# the montage's PoseSearchBranchIn window (PSD_ClimbLedgeAction)
			_start(clip, _hang_xform(l), "HANG", l, 1.0, _match_start("MM_MA_Climb_FromGroundToLedge_Mid_" + clip.get_slice("_Mid_", 1)))
			return true
		h += 0.2
	return false


## Every frame in the air: a ledge to catch along the fall.
func try_grab_in_air(dir: Vector3) -> bool:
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
	var kind := (0 if hard else 1)
	if free:
		kind = (3 if hard else 4) if _hit_wall(to) else 2
	var clip: String = GRAB_CLIPS[kind]
	hero.velocity = Vector3.ZERO
	_start(clip, to, "HANG", l, _rate_for(clip, GRAB_TIMES[kind]))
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
	return true


## The play rate that fits a clip into AGLS's SequencePlayTime.
func _rate_for(clip: String, seq_time: float) -> float:
	var a := model.anim.get_animation(LIB + clip)
	return a.length / maxf(seq_time, 0.05) if a else 1.0


func let_go() -> void:
	if state != "":
		no_grab_until = Engine.get_physics_frames() + int(0.9 * Engine.physics_ticks_per_second)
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
	# one time in four) or far down to the side
	var dist := to.origin.distance_to(hero.global_position) * 100.0
	var huge: bool = (rel_z < -80.0 and absf(rel_y) > 110.0) or ((dist > randf_range(148.0, 152.0) \
		or (dist > 140.0 and randi_range(0, 4) == 1)) and absf(jdir.x) > 0.75 and absf(jdir.y) < 0.35)
	if huge:
		short = false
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
	# SequencePlayTime = ConstJumpNextLedgeTime x MapRangeClamped(JumpLength,
	# 0.2, 1, 0.65, 1.15) x (short ? 0.9 : 1)
	var seq := JUMP_NEXT_LEDGE_TIME * remap(clampf(jl, 0.2, 1.0), 0.2, 1.0, 0.65, 1.15) * (0.9 if short else 1.0)
	_start(best, to, "HANG", l, _rate_for(best, seq))
	# MovingDirection: the reaching hand is the one on the jump's side
	action["hand"] = 0 if want.x < 0.0 else 1


func _climb_up() -> bool:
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
	if state == "ACTION":
		_tick_action(delta)
		return
	if state != "HANG":
		return
	if drop:
		let_go()
		return
	var ax := Vector2(signf(axis.x) if absf(axis.x) > 0.4 else 0.0, signf(axis.y) if absf(axis.y) > 0.4 else 0.0)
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
			if jb["valid"]:
				# StartJumpBack: JumpAnimDuration x MapRangeClamped(distance / 10,
				# 5, 18 -> 0.85, 1.03) x 0.92
				var jto := _hang_xform(jb["ledge"])
				var dist := Vector2(jto.origin.x - hero.global_position.x, jto.origin.z - hero.global_position.z).length() * 100.0
				var la := model.anim.get_animation(LIB + "CMC_Leap_Back_01")
				var jseq := (la.length if la else 1.0) * remap(clampf(dist / 10.0, 5.0, 18.0), 5.0, 18.0, 0.85, 1.03) * 0.92
				_start("CMC_Leap_Back_01", jto, "HANG", jb["ledge"], _rate_for("CMC_Leap_Back_01", jseq))
				return
		if ax != Vector2.ZERO:
			var l := _find_toward(Vector2(ax.y, ax.x))
			if l["valid"]:
				_jump_to(l)
		return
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
				var side := "L" if moving < 0 else "R"
				var key := ("outer_" if c["outer"] else "inner_") + side + ("_FH" if free_hang and c["outer"] else "")
				# StartCorner: CornerTimeDuration x (outer 1, inner 0.8..0.9 at random)
				var cseq := CORNER_TIME * (1.0 if c["outer"] else randf_range(0.8, 0.9))
				_start(CORNER[key], _hang_xform(c["ledge"]), "HANG", c["ledge"], _rate_for(CORNER[key], cseq))
				return
			moving = 0
			shimmy_v = 0.0
	model.clip_override = LIB + (CYCLE[free_hang][0 if moving < 0 else 1] if moving != 0 else HANG[free_hang])
	model.clip_time = -1.0
	model.clip_speed_scale = clampf(absf(shimmy_v) / maxf(speed, 0.01), 0.3, 1.0) if moving != 0 else 1.0
	_idle_layer(moving == 0, delta)


## DLC_V3_Climbing (NORMAL) Locomotion, state Idle, with no hand direction
## input (HandDirection 0) and not aiming above the ledge: braced, the
## Hanging_Idle_Poses frame at 0.00 s under CMC_Climb_Additive_Hang (mesh
## space, alpha 0.8: the alpha is bound to the ladder pose alpha, 0 on a
## wall, mapped 0..1 -> 0.8..0.1); free hang, the frame at 0.53 s under
## CMC_Climb_Additive_FreeHang (alpha 1, play rate 0.84). Both additives are
## AAT_RotationOffsetMeshSpace against their own frame 0. The idle loop the
## clip player holds stays under it (inertialization keys off its changes).
const IDLE_POSE := {false: 0.0, true: 0.53}
const IDLE_ADD := {false: ["CMC_Climb_Additive_Hang", 0.8, 1.0], true: ["CMC_Climb_Additive_FreeHang", 1.0, 0.84]}
var _idle_t := 0.0
func _idle_layer(on: bool, delta: float) -> void:
	var cm = model.get("clip_mix")
	if cm == null:
		return
	if not on or OS.get_cmdline_user_args().has("climbidle=old"):
		cm.sources = []
		cm.ms_additives = []
		return
	var poses := model.anim.get_animation(LIB + "CMC_Climb_Hanging_Idle_Poses")
	var ad: Array = IDLE_ADD[free_hang]
	var add := model.anim.get_animation(LIB + String(ad[0]))
	if poses == null or add == null:
		cm.sources = []
		cm.ms_additives = []
		return
	_idle_t = fposmod(_idle_t + delta * float(ad[2]), add.length)
	cm.sources = [[poses, IDLE_POSE[free_hang], 1.0]]
	cm.ms_additives = [[add, _idle_t, 0.0, float(ad[1])]]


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
	var want := clampf((l["origin"]["location"] as Vector3).y + 0.02 - hy, -0.4, 0.4)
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
