class_name AglsZombieCore
extends RefCounted
## AGLS's zombie AnimBP (AGLS_Zombie_AnimBP over UAGLS_AI_ZombieAnimInstCore /
## UAGLS_AI_AnimInstanceSimpleCore), the matching path: essential values ->
## trajectory -> predicates -> AGLS_ZombieAI_MovementDatabase chooser -> motion
## matching over its own databases -> blend stack -> OffsetRootBone + Steering.
## The same classes as the player's (AglsAnimCore), on the zombie's data
## (tools/agls/mm_data.py --set=zombie) and with its AnimBP's rules:
##  - GenerateTrajectory(30, 0.1, 15), facing the controller's yaw;
##  - IsMoving: velocity and future velocity (0.4-0.5 s) both above 0.2 cm/s;
##    IsStarting: moving and the future 20 cm/s faster; IsPivoting: the future
##    turned by 20 deg (sprinting) or 30;
##  - InterruptOnDatabaseC: gait, stance, movement state, capsule colliding or
##    IsMoving changed;
##  - blend times (MotionMatchingPostSelection): 0.5 s when standing, 0.32
##    walking, 0.5 running (0.3 against a wall);
##  - Steering: facing at 0.5 s, AnimatedTargetTime 0.5, ProceduralTargetTime 0.2;
##  - OffsetRootBone: rotation Accumulate (Release while a slot plays),
##    translation Interpolate while moving (half-life 0.2 s), at most 60 / 40 /
##    30 cm by gait, 30 against a wall and 15 while it attacks close by.
## A montage of the BaseLayer slots (screams, looking about, falls) plays in the
## stack, as AglsAnimCore's does.

enum Gait { WALK, RUN, SPRINT }
const STATE_GROUNDED := 1
const STATE_CRAWL := 5
const MOVE_TOLERANCE := 0.002            # 0.2 cm/s
const STARTING_OFFSET := 0.20            # IsStartingSpeedOffset 20 cm/s
const FACING_AT := 0.5                   # GetDesiredFacing
const STEER_ANIMATED := 0.5              # (AglsOffsetRoot.TIP has the rest of its Steering: 0.2 s, 0.5..1.5)
const TRANSLATION_HALF_LIFE := 0.2       # GetOffsetRootTranslationHalfLife, moving
const RELEASE_HALF_LIFE := 0.1

var data: AglsMMData
var traj := AglsTrajectory.new()
var chooser: AglsChooser
var matcher: AglsMotionMatcher
var stack: AglsBlendStack
var history := AglsPoseHistory.new()
var offset := AglsOffsetRoot.new()
## The visual root against the capsule (OffsetRootBone): yaw, world; the
## position's lead or lag, world metres.
var mesh_yaw := NAN
var mesh_offset := Vector3.ZERO
var gait := Gait.WALK
var movement_state := STATE_GROUNDED
var colliding := false
var is_moving := false
var starting := false
var pivoting := false
var near_attack := 0.0                   # NearEnemyAttackingAlpha, set by the owner
var lod := 0                             # LOD_State, set by the owner (AglsDetail)
var montage := {}                        # {clip, t, rate, end, blend_out}
var dbs: Array = []
var last := {}
var search_us := 0
var _next_blend := -1.0
var _interrupt_next := false


static func available() -> bool:
	return AglsMMData.available(AglsMMData.ZOMBIE)


func _init() -> void:
	data = AglsMMData.get_data(AglsMMData.ZOMBIE)
	chooser = AglsChooser.new(data)
	matcher = AglsMotionMatcher.new(data)
	history.data = data
	_new_trajectory()


func _new_trajectory() -> void:
	traj = AglsTrajectory.new()
	traj.pred = 15
	traj.pred_dt = 0.1
	traj.ease_facing = false
	traj.idle_max_rate = 100.0           # TrajectoryConfigIdle


func reset() -> void:
	montage = {}
	matcher.reset()
	offset = AglsOffsetRoot.new()
	mesh_yaw = NAN
	mesh_offset = Vector3.ZERO
	history.reset()
	_new_trajectory()
	if stack:
		stack.clear()


## A montage on a full-body slot: `clip` from `t0` at `rate` until `end` (its
## blend-out's start), then matching again over `blend_out`.
func play_montage(clip: String, t0 := 0.0, rate := 1.0, end := -1.0, blend_in := 0.25, blend_out := 0.25) -> void:
	if stack == null:
		return
	var length := float(data.clip(clip).get("length", 0.0))
	montage = {"clip": clip, "t": t0, "rate": rate, "end": end if end > 0.0 else length - blend_out, "blend_out": blend_out}
	stack.push(clip, t0, blend_in)


func stop_montage(blend_out := 0.25) -> void:
	if not montage.is_empty():
		montage["end"] = float(montage["t"])
		montage["blend_out"] = blend_out


## s: pos, vel, accel (world, m/s2: input times MaxAcceleration), params
## (max_speed, friction, braking, brake_friction), capsule_yaw, control_yaw,
## gait, movement_state, colliding.
func update(dt: float, s: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var capsule: float = s["capsule_yaw"]
	if is_nan(mesh_yaw):
		mesh_yaw = capsule
	var vel: Vector3 = s["vel"]
	var speed := Vector2(vel.x, vel.z).length()
	var prev_gait := gait
	var prev_state := movement_state
	var prev_colliding := colliding
	var prev_moving := is_moving
	gait = int(s.get("gait", gait))
	movement_state = int(s.get("movement_state", STATE_GROUNDED))
	colliding = bool(s.get("colliding", false))
	traj.update(dt, {"pos": s["pos"], "vel": vel, "accel": s["accel"], "capsule_yaw": capsule, "mesh_yaw": mesh_yaw,
		"control_yaw": s["control_yaw"], "orient_to_movement": false, "params": s["params"], "analog": 1.0,
		"grounded": true, "stance": 0, "crawling": movement_state == STATE_CRAWL})
	var fut := traj.future_velocity
	is_moving = _above(vel, MOVE_TOLERANCE) and _above(fut, MOVE_TOLERANCE)
	var fut_speed := Vector2(fut.x, fut.z).length()
	starting = is_moving and fut_speed >= speed + STARTING_OFFSET
	pivoting = absf(traj.turn_angle) >= (20.0 if gait == Gait.SPRINT else 30.0)
	if not montage.is_empty() and stack:
		if _advance_montage(dt, capsule):
			return {}
	dbs = chooser.evaluate({"LOD_State": lod, "MovementStateC": movement_state, "IsMovingC": is_moving, "GaitC": gait,
		"SpeedC": speed * 100.0, "CapsuleCollidingC": colliding, "JustLanedHeavy": false, "IsStarting": starting, "IsPivoting": pivoting})
	# (a sprint slowing to a run is no interruption)
	var gait_changed := gait != prev_gait and not (prev_gait == Gait.SPRINT and gait == Gait.RUN)
	var interrupt := gait_changed or movement_state != prev_state or colliding != prev_colliding or is_moving != prev_moving or _interrupt_next
	_interrupt_next = false
	var r := matcher.update(dt, dbs, interrupt, {"traj": traj, "pose": history.pose, "mesh_yaw": mesh_yaw,
		"origin": traj.position_at(0.0)}, Vector2(0.85, 1.15))
	if stack:
		if (r["jump"] or stack.players.is_empty()) and String(r["clip"]) != "":      # (nothing found yet on his first frame)
			var blend := 0.5 if speed < 0.60 and fut_speed < 0.20 else 0.32 if gait == Gait.WALK else 0.3 if colliding else 0.5
			stack.push(String(r["clip"]), float(r["time"]), _next_blend if _next_blend > 0.0 else blend)
			_next_blend = -1.0
		stack.advance(dt, float(r["rate"]))
		if stack.top_clip() == matcher.clip:
			matcher.time = stack.top_time()
	if stack and not stack.players.is_empty():
		var top := stack.top_clip()
		var tt := stack.top_time()
		mesh_yaw = offset.update(dt, capsule, stack.root_dyaw, {"target": traj.yaw_at(FACING_AT),
			"tip_anim_turn": data.root_yaw_at(top, tt + STEER_ANIMATED) - data.root_yaw_at(top, tt),
			"root_speed": stack.root_velocity.length(), "loco_on": false, "tip_on": is_moving})
		_move_root(dt, vel)
	last = r
	search_us = Time.get_ticks_usec() - t0
	return r


static func _above(v: Vector3, tol: float) -> bool:
	return absf(v.x) > tol or absf(v.y) > tol or absf(v.z) > tol


## The montage advances; false once it has handed back to the matching.
func _advance_montage(dt: float, capsule: float) -> bool:
	var mt: float = montage["t"]
	var nt := mt + dt * float(montage["rate"])
	stack.advance(dt, float(montage["rate"]))
	montage["t"] = nt
	# OffsetRootBone in Release: the offsets fade out by their half-lives
	var left := angle_difference(capsule, mesh_yaw) * exp(-dt * log(2.0) / AglsOffsetRoot.ROTATION_HALF_LIFE)
	mesh_yaw = wrapf(capsule + left, -PI, PI)
	offset.yaw = mesh_yaw
	mesh_offset *= exp(-dt * log(2.0) / RELEASE_HALF_LIFE)
	if nt < float(montage["end"]):
		return true
	_next_blend = float(montage["blend_out"])
	montage = {}
	matcher.reset()
	_interrupt_next = true
	return false


## OffsetRootBone's translation, Interpolate: the root goes where the clip's
## feet carry it and is drawn back to the capsule.
func _move_root(dt: float, vel: Vector3) -> void:
	if not is_moving:
		mesh_offset *= exp(-dt * log(2.0) / RELEASE_HALF_LIFE)
		return
	var rv := Basis(Vector3.UP, mesh_yaw) * stack.root_velocity
	mesh_offset += Vector3(rv.x - vel.x, 0.0, rv.z - vel.z) * dt
	mesh_offset *= exp(-dt * log(2.0) / TRANSLATION_HALF_LIFE)
	mesh_offset = mesh_offset.limit_length(0.30 if colliding else 0.15 if near_attack > 0.5 else [0.30, 0.40, 0.60][gait])
