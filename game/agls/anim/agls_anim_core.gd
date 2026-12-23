class_name AglsAnimCore
extends RefCounted
## The AGLS player AnimBP's motion matching path (rewrite spec §4.4-4.8):
## essential values -> trajectory -> predicates -> database chooser ->
## motion matching (interrupt mode, blend time, play rate range) -> blend
## stack. Grounded locomotion: standing, crouching (stance 1) and crawling
## (MovementState 5); no cover, stairs, traversal or landings in the chooser
## context yet.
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
## TraversalInteractionInterface InteractionTransform (BPI_Set_ /
## BPI_Get_InteractionTransform): set by the traversal actions and mantles,
## read by the feature channels that query it. {origin: world position,
## axes: [UE X, Y, Z] as world directions}; {} until something sets it.
var interaction := {}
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
# UpdateMainStates: stance and movement state (Grounded 1, Crawl 5)
const STATE_GROUNDED := 1
const STATE_CRAWL := 5
const STANCE_TRANSITION_TIME := 0.2      # StanceTransitionTimer
var stance := 0
var prev_stance := 0
var movement_state := STATE_GROUNDED
var prev_movement_state := STATE_GROUNDED
var last_movement_state := STATE_GROUNDED
## JustTraversed: MovingTraversal > 0 (a curve of the 1 m traversal montages,
## left in the pose while one blends out), the slot no longer active, the
## trajectory turning <= 50 deg. Set to the blend-out's length on the way out.
var traversed_t := 0.0
static var _LATE_STATE := OS.get_cmdline_user_args().has("getup=old")
var stance_transition := false           # bStanceTransition
var _stance_timer := -1.0
var ground_state := 0                    # MovementGroundState (IsMovingC)
## A montage playing on the Grounded Slot: {clip, t, rate, end, blend_out}.
var montage := {}
var montage_dyaw := 0.0                  # its root turn this update (rad, Godot sign)
var _next_blend := -1.0
var prev_ground_state := 0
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


## Montage_Play on the Grounded Slot: `clip` from `t0` at `rate`, handing
## back to matching at `end` (its blend-out start) over `blend_out`.
func play_montage(clip: String, t0: float, rate: float, end: float, blend_in := 0.25, blend_out := 0.25) -> void:
	if stack == null:
		return
	montage = {"clip": clip, "t": t0, "rate": rate, "end": end, "blend_out": blend_out}
	stack.push(clip, t0, blend_in)


## Montage_Stop (an early blend-out).
func stop_montage(blend_out := 0.25) -> void:
	if montage.is_empty():
		return
	montage["end"] = float(montage["t"])
	montage["blend_out"] = blend_out


func reset() -> void:
	montage = {}
	matcher.reset()
	offset = AglsOffsetRoot.new()
	mesh_yaw = NAN
	traj = AglsTrajectory.new()
	history.reset()
	if stack:
		stack.clear()


## Matching hands the pose to another system (a montage, climbing, the air):
## only what belongs to the matching goes (the continuing pose, the stack,
## a montage). The trajectory and the pose history describe the character,
## not the matching, and keep running through observe() (UE's
## CharacterTrajectory component and PoseHistory record whatever plays).
func release() -> void:
	montage = {}
	matcher.reset()
	if stack:
		stack.clear()


## Matching takes the pose back: the visual root continues from where the
## outgoing animation left it (`visual_yaw`, world), not from the capsule.
func resume(visual_yaw: float) -> void:
	montage = {}
	matcher.reset()
	if stack:
		stack.clear()
	mesh_yaw = visual_yaw
	offset = AglsOffsetRoot.new()
	offset.reset(visual_yaw)


## While another system plays: keep the trajectory and the pose history fed
## with the character's real motion and the pose actually shown.
func observe(dt: float, s: Dictionary, sk: Skeleton3D, to_body: Transform3D) -> void:
	var input: Vector3 = s.get("input", Vector3.ZERO)
	var cap: float = s["capsule_yaw"]
	if (s.get("params", {}) as Dictionary).is_empty():
		if sk:
			history.update(dt, sk, to_body)
		return
	traj.update(dt, {"pos": s["pos"], "vel": s["vel"],
		"accel": input.limit_length(1.0) * float(s.get("max_accel", 0.0)),
		"capsule_yaw": cap, "mesh_yaw": s.get("visual_yaw", cap), "control_yaw": s.get("control_yaw", cap),
		"orient_to_movement": int(s.get("rotation_mode", 0)) == AglsMovement.Mode.VELOCITY,
		"params": s.get("params", {}), "analog": minf(input.length(), 1.0), "grounded": s.get("grounded", true),
		"stance": stance, "crawling": movement_state == STATE_CRAWL, "gamepad": s.get("gamepad", false)})
	if sk:
		history.update(dt, sk, to_body)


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
	# (UpdateMainStatesValues: LastMovementStateC is the state just left, set
	# in the same update; a frame late, the first search out of the crawl was
	# not offered AGLS's get-up clips and jumped to a crouch; audit getup=old)
	if _LATE_STATE and prev_movement_state != movement_state:
		last_movement_state = prev_movement_state
	prev_movement_state = movement_state
	movement_state = int(s.get("movement_state", STATE_GROUNDED))
	if prev_movement_state != movement_state and not _LATE_STATE:
		last_movement_state = prev_movement_state
	prev_stance = stance
	stance = int(s.get("stance", 0))
	# bStanceTransition: set on a stance change, or on entering / leaving the
	# crawl; while it is set and StanceTransitionTimer is not running, the
	# timer starts (0.2 s, not looping); when it fires the flag clears
	if _stance_timer >= 0.0:
		_stance_timer -= dt
		if _stance_timer < 0.0:
			stance_transition = false
	if stance != prev_stance:
		stance_transition = true
	var crawl_change := movement_state != prev_movement_state \
			and (movement_state == STATE_CRAWL or prev_movement_state == STATE_CRAWL)
	if crawl_change:
		stance_transition = true
	if stance_transition and _stance_timer < 0.0:
		_stance_timer = STANCE_TRANSITION_TIME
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
		"stance": stance, "crawling": movement_state == STATE_CRAWL, "gamepad": s.get("gamepad", false)}
	traj.update(dt, ts)
	var ps := ts.duplicate()
	ps.merge({"gait": gait, "rotation_mode": s.get("rotation_mode", 0), "db_tags": db_tags,
		"is_moving_c": input.length() * float(s.get("max_accel", 0.0)) * 100.0 > 0.01 and vel.length() * 100.0 > 0.2,
		"enable_transition": stack.curve("enable_transition") if stack and not stack.players.is_empty() else 1.0,
		"aim_yaw_rate": s.get("aim_yaw_rate", 0.0)})
	pred = traj.predicates(ps)
	# a montage on the Grounded Slot (the aimed turns in place) plays over the
	# matching: the stack runs it alone; when it ends, matching searches again
	# and blends in by the montage's blend-out time
	if not montage.is_empty() and stack:
		var mt: float = montage["t"]
		var nt := mt + dt * float(montage["rate"])
		# UE weights a montage's root motion by its blend weight (the slot's
		# root motion blend): during the 0.25 s blend-in the pose is still
		# mostly the idle, so the full root turn there swung the planted feet
		# round (worst on the short crouch / crawl turns). The stack's root
		# turn is that weighted sum over its players.
		var full_dyaw := data.root_yaw_at(String(montage["clip"]), nt) - data.root_yaw_at(String(montage["clip"]), mt)
		stack.advance(dt, float(montage["rate"]))
		montage_dyaw = full_dyaw if OS.get_cmdline_user_args().has("montageroot=full") else stack.root_dyaw
		montage["t"] = nt
		# OffsetRootBone in Release (a montage slot is active): the offset rides
		# the turning capsule and is blended out by RotationHalfLife. Audit:
		# -- montageoffset=snap (dropped in one frame: he jerked round by it)
		var left := angle_difference(float(s["capsule_yaw"]), mesh_yaw) * exp(-dt * log(2.0) / AglsOffsetRoot.ROTATION_HALF_LIFE)
		if OS.get_cmdline_user_args().has("montageoffset=snap"):
			left = 0.0
		mesh_yaw = wrapf(float(s["capsule_yaw"]) + montage_dyaw + left, -PI, PI)
		offset.yaw = mesh_yaw
		if nt < float(montage["end"]):
			return {}
		_next_blend = float(montage["blend_out"])
		montage = {}
		matcher.reset()
	montage_dyaw = 0.0
	# chooser (AllResults)
	prev_ground_state = ground_state
	ground_state = 1 if bool(ps["is_moving_c"]) else 0
	var ctx := {"MovementStateC": movement_state, "CurrentStance": stance, "bStartCovering": false,
		"LastMovementStateC": last_movement_state, "EnableCrawlLayOnBack": false,
		"GetIsMoving": pred["is_moving"], "CurrentGait": gait, "GetIsColliding": false,
		"CapsuleCollidingC": false, "OnStairsC": false, "JustTraversed": traversed_t > 0.0 and absf(traj.turn_angle) <= 50.0,
		"SpeedC": speed_cm, "GetShouldTurnInPlace": pred["should_turn_in_place"],
		"JustLanded_Light": just_landed, "JustLanded_Heavy": false, "bStanceTransition": stance_transition,
		"RunningDatabasesType": RUNNING_TYPE_RELAXED_RUN, "WalkingDatabasesType": 0, "SprintingDatabasesType": 0,
		"MovementDirection": direction, "MovementDirection_Recent": direction_recent,
		"GaitLastFrame": gait_last_frame, "GetIsStarting": pred["is_starting"],
		"GetIsPivoting": pred["is_pivoting"], "GetIsPivotingSmallDelta": pred["is_pivoting_small_delta"],
		"GetShouldSpinTransition": pred["should_spin"], "Traj_IsPivotingInCircleShape": pred["pivoting_in_circle"],
		"GetIsPivotingInCircleShape": pred["pivoting_in_circle"], "GetIsStoping": pred["is_stopping"],
		"Traj_CirclingTime": pred["circling_time"], "IsWalkOnSlope": false, "IsEndingStairsWalk": false}
	traversed_t -= dt
	dbs = chooser.evaluate(ctx)
	# Get_MMInterruptMode: InterruptOnDatabaseChange on entering / leaving the
	# crawl, a stance change, MovementGroundState (IsMovingC) or MovementState
	# changing, or a gait change unless stopping (stairs, capsule colliding and
	# locomotion mode are constant here)
	interrupt = crawl_change or stance != prev_stance or ground_state != prev_ground_state \
			or movement_state != prev_movement_state or (prev_gait != gait and not db_tags.has("Stops"))
	gait_last_frame = gait
	var rate_range := Vector2(0.85, 1.0 if db_tags.has("TurnInPlace") else 1.15)
	var r := matcher.update(dt, dbs, interrupt, {"traj": traj, "pose": history.pose,
		"mesh_yaw": s.get("mesh_yaw", s["capsule_yaw"]), "origin": traj.position_at(0.0)}, rate_range)
	if stack:
		if (r["jump"] or stack.players.is_empty()) and String(r["clip"]) != "":
			stack.push(String(r["clip"]), float(r["time"]), _next_blend if _next_blend > 0.0 else (0.3 if just_landed else 0.5))
			_next_blend = -1.0
		stack.advance(dt, float(r["rate"]))
		if stack.top_clip() == matcher.clip:
			matcher.time = stack.top_time()
	db_tags = data.tags(String(r["db"]))
	# OffsetRootBone (Accumulate) + Steering (spec §4.7)
	if stack and not stack.players.is_empty():
		var top := stack.top_clip()
		var tt := stack.top_time()
		# curves from the blended pose (UE GetCurveValue); the future root yaw
		# from the dominant clip (the Steering node's current asset)
		var stt := clampf(stack.curve("steeringtargettime"), 0.0, 1.0)
		var aiming := int(s.get("rotation_mode", 0)) == AglsMovement.Mode.AIMING
		mesh_yaw = offset.update(dt, float(s["capsule_yaw"]), stack.root_dyaw, {
			"target": traj.yaw_at(lerpf(0.6, 1.2, stt)),
			"anim_turn": data.root_yaw_at(top, tt + AglsOffsetRoot.LOCO["animated"]) - data.root_yaw_at(top, tt),
			"tip_anim_turn": data.root_yaw_at(top, tt + AglsOffsetRoot.TIP["animated"]) - data.root_yaw_at(top, tt),
			"root_speed": stack.root_velocity.length(),
			"proc_time": lerpf(0.3, 0.6, stt) * (0.5 if aiming else 1.0),
			"loco_on": pred["is_moving"],
			"tip_on": db_tags.has("TurnInPlace") and absf(stack.curve("rotationamount")) > 2.0})
	last = r
	search_us = Time.get_ticks_usec() - t0
	return r
