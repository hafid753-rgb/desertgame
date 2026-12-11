class_name AglsAnimCore
extends RefCounted
## The AGLS player AnimBP's motion matching path (rewrite spec §4.4-4.8):
## essential values -> trajectory -> predicates -> database chooser ->
## motion matching (interrupt mode, blend time, play rate range) -> blend
## stack. Grounded standing locomotion only for now (stance 0, no cover,
## stairs, traversal or landings in the chooser context yet).
##
## Owner calls update() once per frame with the character state; the blend
## stack (a SkeletonModifier3D on the skeleton) writes the pose and records
## the pose history the next query reads.

const RUNNING_TYPE_RELAXED_RUN := 2      # player RunningDatabasesType
const RECENT_TIME := [0.15, 0.12, 0.1]   # MovementDirection_Recent limit per gait

var data: AglsMMData
var traj := AglsTrajectory.new()
var chooser: AglsChooser
var matcher: AglsMotionMatcher
var stack: AglsBlendStack
var history := AglsPoseHistory.new()
var offset := AglsOffsetRoot.new()
var mesh_yaw := NAN                       # offset-root (visual) yaw, world
# AnimBP state
var gait := 1
var gait_last_frame := 1
var prev_gait := 1
var direction := 0
var direction_last_frame := 0
var direction_recent := 0
var direction_time := 0.0
var db_tags: Array = []
var just_landed := false
var pred := {}
var dbs: Array = []
var interrupt := false
var last := {}
var search_us := 0


func _init() -> void:
	data = AglsMMData.get_data()
	chooser = AglsChooser.new(data)
	matcher = AglsMotionMatcher.new(data)


static func available() -> bool:
	return AglsMMData.available()


func reset() -> void:
	matcher.reset()
	offset = AglsOffsetRoot.new()
	mesh_yaw = NAN
	traj = AglsTrajectory.new()
	history.reset()
	if stack:
		stack.clear()


## s: pos, vel, input (Vector3, |.| <= 1), params (AglsMovement.params()),
## max_accel, capsule_yaw, mesh_yaw, control_yaw, rotation_mode, gait,
## direction (AglsMovement.Dir), grounded, gamepad.
func update(dt: float, s: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	if is_nan(mesh_yaw):
		mesh_yaw = float(s["capsule_yaw"])
	s["mesh_yaw"] = mesh_yaw
	var input: Vector3 = s["input"]
	var vel: Vector3 = s["vel"]
	var speed_cm := Vector2(vel.x, vel.z).length() * 100.0
	# UpdateMainStates
	prev_gait = gait
	gait = int(s.get("gait", 1))
	# movement direction (BP: MovementDirection_Recent latches after RecentTimeLimit)
	var collected := int(s.get("direction", 0))
	if direction != direction_last_frame:
		direction_time = 0.0
	direction_time += dt
	if direction_time >= RECENT_TIME[clampi(gait, 0, 2)]:
		direction_recent = direction
	direction = collected
	direction_last_frame = direction
	# trajectory
	var ts := {"pos": s["pos"], "vel": vel, "accel": input.limit_length(1.0) * float(s.get("max_accel", 0.0)),
		"capsule_yaw": s["capsule_yaw"], "mesh_yaw": s.get("mesh_yaw", s["capsule_yaw"]),
		"control_yaw": s.get("control_yaw", s["capsule_yaw"]),
		"orient_to_movement": int(s.get("rotation_mode", 0)) == AglsMovement.Mode.VELOCITY,
		"params": s["params"], "analog": minf(input.length(), 1.0), "grounded": s.get("grounded", true),
		"stance": 0, "gamepad": s.get("gamepad", false)}
	traj.update(dt, ts)
	var ps := ts.duplicate()
	ps.merge({"gait": gait, "rotation_mode": s.get("rotation_mode", 0), "db_tags": db_tags,
		"is_moving_c": input.length() * float(s.get("max_accel", 0.0)) * 100.0 > 0.01 and vel.length() * 100.0 > 0.2,
		"enable_transition": stack.curve("enable_transition") if stack and not stack.players.is_empty() else 1.0,
		"aim_yaw_rate": s.get("aim_yaw_rate", 0.0)})
	pred = traj.predicates(ps)
	# chooser (AllResults)
	var ctx := {"MovementStateC": 1, "CurrentStance": 0, "bStartCovering": false,
		"GetIsMoving": pred["is_moving"], "CurrentGait": gait, "GetIsColliding": false,
		"CapsuleCollidingC": false, "OnStairsC": false, "JustTraversed": false,
		"SpeedC": speed_cm, "GetShouldTurnInPlace": pred["should_turn_in_place"],
		"JustLanded_Light": just_landed, "JustLanded_Heavy": false, "bStanceTransition": false,
		"RunningDatabasesType": RUNNING_TYPE_RELAXED_RUN, "WalkingDatabasesType": 0, "SprintingDatabasesType": 0,
		"MovementDirection": direction, "MovementDirection_Recent": direction_recent,
		"GaitLastFrame": gait_last_frame, "GetIsStarting": pred["is_starting"],
		"GetIsPivoting": pred["is_pivoting"], "GetIsPivotingSmallDelta": pred["is_pivoting_small_delta"],
		"GetShouldSpinTransition": pred["should_spin"], "Traj_IsPivotingInCircleShape": pred["pivoting_in_circle"],
		"GetIsPivotingInCircleShape": pred["pivoting_in_circle"], "GetIsStoping": pred["is_stopping"],
		"Traj_CirclingTime": pred["circling_time"], "IsWalkOnSlope": false, "IsEndingStairsWalk": false}
	dbs = chooser.evaluate(ctx)
	# Get_MMInterruptMode: InterruptOnDatabaseChange on a gait change unless stopping
	interrupt = prev_gait != gait and not db_tags.has("Stops")
	gait_last_frame = gait
	var rate_range := Vector2(0.85, 1.0 if db_tags.has("TurnInPlace") else 1.15)
	var r := matcher.update(dt, dbs, interrupt, {"traj": traj, "pose": history.pose,
		"mesh_yaw": s.get("mesh_yaw", s["capsule_yaw"]), "origin": traj.position_at(0.0)}, rate_range)
	if stack:
		if r["jump"] or stack.players.is_empty():
			stack.push(String(r["clip"]), float(r["time"]), 0.3 if just_landed else 0.5)
		stack.advance(dt, float(r["rate"]))
		if stack.top_clip() == matcher.clip:
			matcher.time = stack.top_time()
	db_tags = data.tags(String(r["db"]))
	# OffsetRootBone (Accumulate) + Steering (spec §4.7)
	if stack and not stack.players.is_empty():
		var top := stack.top_clip()
		var tt := stack.top_time()
		var stt := clampf(data.curve(top, "steeringtargettime", tt), 0.0, 1.0)
		var aiming := int(s.get("rotation_mode", 0)) == AglsMovement.Mode.AIMING
		mesh_yaw = offset.update(dt, float(s["capsule_yaw"]), stack.root_dyaw, {
			"target": traj.yaw_at(lerpf(0.6, 1.2, stt)),
			"anim_turn": data.root_yaw_at(top, tt + AglsOffsetRoot.LOCO["animated"]) - data.root_yaw_at(top, tt),
			"tip_anim_turn": data.root_yaw_at(top, tt + AglsOffsetRoot.TIP["animated"]) - data.root_yaw_at(top, tt),
			"root_speed": stack.root_velocity.length(),
			"proc_time": lerpf(0.3, 0.6, stt) * (0.5 if aiming else 1.0),
			"loco_on": pred["is_moving"],
			"tip_on": db_tags.has("TurnInPlace") and absf(data.curve(top, "rotationamount", tt)) > 2.0})
	last = r
	search_us = Time.get_ticks_usec() - t0
	return r
