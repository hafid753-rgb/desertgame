class_name AglsTrajectory
extends RefCounted
## AGLS trajectory + predicates (rewrite spec §4.4-4.5), ported 1:1 from:
##  - C++ `UAGLS_BlueprintFunctionsLibraryP2::PoseSearchGenerateTransformTrajectoryExtend`
##    (PoseSearchTrajectoryUpdateData, UpdateHistory_TransformHistoryWithZ,
##    UpdatePrediction_SimulateCharacterMovement);
##  - UE `FPoseSearchTrajectoryData::StepCharacterMovementGroundPrediction`
##    (the CMC friction turn / braking, one step per prediction sample);
##  - BP `GenerateTrajectory` (derived values, circling) and the predicate
##    functions of `AGLS_PlayerAnimBP` (GetIsMoving, GetIsStarting, GetIsPivoting,
##    GetIsPivotingSmallDelta, GetShouldTurnInPlace, GetShouldSpinTransition,
##    GetIsCirclingTresholds), C++ GetIsStoping, GetIsPivotingInCircleShape,
##    Get_TrajectoryTurnAngle, Get_TrajectoryFacingDelta.
##
## Units: Godot metres / seconds internally. The AGLS thresholds are in cm, so
## the predicates compare `x * 100`. Angles exposed to the chooser
## (turn_angle, future_facing_delta, angular velocities) are in degrees with
## the UE sign (+ = turn right); Godot yaw (+ = left) is negated.
## World collisions (HandleTransformTrajectoryWorldCollisions: floor
## projection) are not applied yet; flat ground only.

const HIST := 30                 # history samples (one per frame: interval -1)
const PRED := 25                 # prediction samples
const PRED_DT := 0.05            # s per prediction sample
const LERP_SAMPLES := 10         # facing lerp (8 when crawling)
const IDLE_MAX_CONTROLLER_YAW_RATE := 2.0     # TrajData_Idle (deg/s)
const MOVING_MAX_CONTROLLER_YAW_RATE := 0.0   # TrajData_MovingA
## The player's (the consts above); AGLS's zombie predicts 15 samples of 0.1 s
## and doesn't ease the facing in.
var pred := PRED
var pred_dt := PRED_DT
var ease_facing := true
var idle_max_rate := IDLE_MAX_CONTROLLER_YAW_RATE
# GetIsCirclingTresholds: [past, current, angle]
const CIRCLING_STAND := [160.0, 20.0, 30.0]
const CIRCLING_STAND_PAD := [120.0, 20.0, 30.0]
const CIRCLING_CROUCH := [130.0, 10.0, 25.0]

# samples 0..HIST-1 = history, HIST = current (time dt), HIST+1.. = prediction
var times := PackedFloat32Array()
var pos := PackedVector3Array()
var yaw := PackedFloat32Array()        # Godot facing yaw (rad)
var _ready_samples := false
var _prev_control_yaw := NAN           # DesiredControllerYawLastUpdate

# derived (BP GenerateTrajectory), velocities in m/s
var past_velocity := Vector3.ZERO      # Trj_PastVelocity      [-0.15, -0.05]
var near_future_velocity := Vector3.ZERO  # [0.1, 0.2]
var future_velocity := Vector3.ZERO    # Trj_FutureVelocity    [0.4, 0.5]
var turn_angle := 0.0                  # Traj_TurnAngle (deg, UE sign)
var future_facing_delta := 0.0         # FutureFacingDelta (deg, UE sign)
var past_angular_velocity := 0.0       # deg/s (UE sign) [-0.4, -0.3]
var current_angular_velocity := 0.0    # deg/s [0, 0.2]
var circling_time := 0.0               # Traj_CirclingTime
var is_circling := false               # Traj_IsCircling
var pivoting_in_circle := false        # Traj_IsPivotingInCircleShape
var controller_yaw_rate := 0.0         # deg/s, Godot sign
# essential values (BP UpdateEssentialValuesSafe), measured after the move
var accel_c := Vector3.ZERO            # AccelerationC = dv / max(dt, 0.001)
var last_non_zero_velocity := Vector3.ZERO
var _prev_vel := Vector3.ZERO


## One frame. `s` is the character state:
##  pos (Vector3 capsule/mesh position), vel (Vector3), accel (Vector3 input
##  acceleration m/s^2 = input * max_accel), capsule_yaw, mesh_yaw (offset-root
##  yaw, rad), control_yaw, orient_to_movement (bool), params (AglsMovement
##  .params()), analog (input length), grounded, stance, gamepad, crawling.
func update(dt: float, s: Dictionary) -> void:
	var p: Vector3 = s["pos"]
	var v: Vector3 = s["vel"]
	v.y = 0.0
	var a: Vector3 = s["accel"]
	a.y = 0.0
	var capsule_yaw: float = s["capsule_yaw"]
	var control_yaw: float = s.get("control_yaw", capsule_yaw)
	var orient: bool = s.get("orient_to_movement", true)
	var prm: Dictionary = s["params"]
	var speed_cm := Vector2(v.x, v.z).length() * 100.0
	if dt > 0.0:
		accel_c = (v - _prev_vel) / maxf(dt, 0.001)
	_prev_vel = v
	if speed_cm > 5.0:
		last_non_zero_velocity = v
	# config: TrajData_Idle when SpeedC <= 1 and not GetIsMoving (last frame's values)
	var idle := speed_cm <= 1.0 and not _get_is_moving(a)
	var max_rate := idle_max_rate if idle else MOVING_MAX_CONTROLLER_YAW_RATE
	# PoseSearchTrajectoryUpdateData
	if is_nan(_prev_control_yaw):
		_prev_control_yaw = control_yaw
	var dyaw := rad_to_deg(angle_difference(_prev_control_yaw, control_yaw))
	_prev_control_yaw = control_yaw
	if dt > 1e-8:
		controller_yaw_rate = dyaw / dt
		if max_rate >= 0.0:
			controller_yaw_rate = signf(controller_yaw_rate) * minf(absf(controller_yaw_rate), max_rate)
	var facing := capsule_yaw if orient else control_yaw
	var begin_facing := capsule_yaw     # actor yaw composed with mesh relative rotation
	_init_samples(p, facing, dt)
	_update_history(p, v, dt)
	_predict(dt, p, v, a, facing, begin_facing, orient, prm, float(s.get("analog", 1.0)),
		bool(s.get("grounded", true)), LERP_SAMPLES - (2 if s.get("crawling", false) else 0))
	_derive(dt, v, float(s.get("mesh_yaw", capsule_yaw)), s)


func _init_samples(p: Vector3, facing: float, dt: float) -> void:
	if _ready_samples:
		return
	_ready_samples = true
	var n := HIST + 1 + pred
	times.resize(n)
	pos.resize(n)
	yaw.resize(n)
	for i in n:
		times[i] = (i - HIST) * (dt if i <= HIST else pred_dt)
		pos[i] = p
		yaw[i] = facing


func _update_history(p: Vector3, v: Vector3, dt: float) -> void:
	# Samples[HIST] is last frame's current sample
	var inferred_ground := (p - pos[HIST]) - v * dt
	inferred_ground.y = 0.0 if absf(inferred_ground.y) < 1e-6 else inferred_ground.y
	for i in HIST - 1:
		times[i] = times[i + 1] - dt
		pos[i] = pos[i + 1] + inferred_ground
		yaw[i] = yaw[i + 1]
	times[HIST - 1] = 0.0
	pos[HIST - 1] = pos[HIST]
	yaw[HIST - 1] = yaw[HIST]


func _predict(dt: float, p: Vector3, v: Vector3, a: Vector3, facing: float, begin: float,
		orient: bool, prm: Dictionary, analog: float, grounded: bool, lerp_n: int) -> void:
	var cur_p := p
	var cur_v := v
	var cur_a := a
	var cur_f := facing
	var t := dt
	var rot_step := deg_to_rad(controller_yaw_rate) * pred_dt
	var d := derived_params(prm, analog, a)
	var last := times.size() - 1
	var i := HIST
	while true:
		pos[i] = cur_p
		times[i] = t
		# bUseLerpingMode + bUseLerpShortestPath (RLerp shortest)
		var alpha := clampf(float(i - HIST) / float(lerp_n), 0.0, 1.0) if ease_facing else 1.0
		yaw[i] = begin + angle_difference(begin, cur_f) * alpha
		if i == last:
			break
		cur_p += cur_v * pred_dt
		t += pred_dt
		if grounded:
			cur_a = cur_a.rotated(Vector3.UP, rot_step)
			cur_v = ground_step(pred_dt, cur_v, cur_a, d)
			cur_f += rot_step
			if orient and cur_a.length_squared() > 1e-8:
				# QInterpConstantTo(..., RotateTowardsMovementSpeed = 0): speed 0 jumps to target
				cur_f = AglsMovement.yaw_of(cur_a)
		i += 1


## FDerived for the prediction (MaxSpeed, Friction, BrakingDeceleration).
## With zero acceleration UE uses GroundFriction x BrakingFrictionFactor;
## ground_step's braking path (AglsMovement._brake) applies that factor itself,
## so the ground friction is passed in both cases.
static func derived_params(prm: Dictionary, analog: float, _a: Vector3) -> Dictionary:
	return {"max_speed": maxf(float(prm["max_speed"]) * clampf(analog, 0.0, 1.0), AglsMovement.MIN_ANALOG_WALK),
		"friction": float(prm["friction"]), "braking": maxf(0.0, float(prm["braking"])),
		"brake_friction": float(prm.get("brake_friction", prm["friction"]))}


## UE FPoseSearchTrajectoryData::StepCharacterMovementGroundPrediction.
static func ground_step(h: float, v: Vector3, a: Vector3, d: Dictionary) -> Vector3:
	if a.length_squared() < 1e-12:
		return AglsMovement._brake(v, h, float(d.get("brake_friction", d["friction"])), float(d["braking"]))
	var adir := a.normalized()
	var vs := v.length()
	v = v - (v - adir * vs) * minf(h * float(d["friction"]), 1.0)
	v += a * h
	return v.limit_length(float(d["max_speed"]))


# --- sampling (UPoseSearchTrajectoryLibrary, no extrapolation: clamped) ---

func sample_index(t: float) -> int:
	var n := times.size()
	if t <= times[0]:
		return 0
	for i in range(1, n):
		if times[i] >= t:
			return i - 1
	return n - 2


func position_at(t: float) -> Vector3:
	var i := sample_index(t)
	var t0 := times[i]
	var t1 := times[i + 1]
	var w := clampf((t - t0) / (t1 - t0), 0.0, 1.0) if t1 > t0 else 0.0
	return pos[i].lerp(pos[i + 1], w)


func yaw_at(t: float) -> float:
	var i := sample_index(t)
	var t0 := times[i]
	var t1 := times[i + 1]
	var w := clampf((t - t0) / (t1 - t0), 0.0, 1.0) if t1 > t0 else 0.0
	return yaw[i] + angle_difference(yaw[i], yaw[i + 1]) * w


func velocity(t1: float, t2: float) -> Vector3:
	return (position_at(t2) - position_at(t1)) / (t2 - t1)


## deg/s, UE sign
func angular_velocity(t1: float, t2: float) -> float:
	return -rad_to_deg(angle_difference(yaw_at(t1), yaw_at(t2))) / (t2 - t1)


## UE MakeRotFromX(v).Yaw in degrees, mapped so UE yaw 0 = Godot -Z.
static func ue_yaw(v: Vector3) -> float:
	if Vector2(v.x, v.z).length_squared() < 1e-12:
		return 0.0
	return -rad_to_deg(AglsMovement.yaw_of(v))


# --- derived values (BP GenerateTrajectory) ---

func _derive(dt: float, v: Vector3, mesh_yaw: float, s: Dictionary) -> void:
	past_velocity = velocity(-0.15, -0.05)
	near_future_velocity = velocity(0.1, 0.2)
	future_velocity = velocity(0.4, 0.5)
	turn_angle = wrapf(ue_yaw(future_velocity) - ue_yaw(v), -180.0, 180.0)
	future_facing_delta = facing_delta([0.0, 0.5, 0.75, 1.0], mesh_yaw)
	past_angular_velocity = angular_velocity(-0.4, -0.3)
	current_angular_velocity = angular_velocity(0.0, 0.2)
	var th: Array = CIRCLING_STAND
	if int(s.get("stance", 0)) == 1:
		th = CIRCLING_CROUCH
	elif s.get("gamepad", false):
		th = CIRCLING_STAND_PAD
	var th_past := float(th[0])
	var th_cur := float(th[1])
	var cw := past_angular_velocity < -th_past and current_angular_velocity < -th_cur
	var ccw := past_angular_velocity > th_past and current_angular_velocity > th_cur
	if (cw or ccw) and absf(turn_angle) > float(th[2]):
		circling_time += dt                # no clamp on the rise (BP)
	else:
		circling_time = clampf(circling_time - dt, 0.0, 0.4)
	is_circling = circling_time > 0.1
	pivoting_in_circle = bool(s.get("grounded", true)) and _pivoting_in_circle_shape(s)


## Get_TrajectoryFacingDelta (UE sign, degrees, may exceed 180).
func facing_delta(ts: Array, root_yaw: float) -> float:
	var r: Array = []
	for t in ts:
		r.append(yaw_at(t))
	var ang := -rad_to_deg(angle_difference(root_yaw, r[0]))
	for i in r.size() - 1:
		ang += -rad_to_deg(angle_difference(r[i], r[i + 1]))
	return ang


## C++ GetIsPivotingInCircleShape (4 points over [-0.5, -0.1]).
func _pivoting_in_circle_shape(s: Dictionary) -> bool:
	if not _get_is_moving(s["accel"]):
		return false
	var n := 4
	var first_offset := 0.0
	var first_facing := 0.0
	for i in range(1, n):
		var ta := lerpf(-0.5, -0.1, float(i - 1) / float(n - 1))
		var tb := lerpf(-0.5, -0.1, float(i) / float(n - 1))
		var va := velocity(ta, ta + 0.1) * 100.0
		var vb := velocity(tb, tb + 0.1) * 100.0
		va.y = 0.0
		vb.y = 0.0
		if _near_zero(va, 0.1) or _near_zero(vb, 0.1):
			return false
		var pa := position_at(ta)
		var pb := position_at(tb)
		if Vector2(pb.x - pa.x, pb.z - pa.z).length() * 100.0 < 10.0 / n:
			return false
		var da := va.normalized()
		var db := vb.normalized()
		if da.cross(Vector3.UP).dot(db.cross(Vector3.UP)) >= 0.8:
			return false
		# RelT = MakeRelativeTransform(T(0, PosB), T(yaw(DirA), PosB)): same
		# position, so the local offset is always 0 (AGLS quirk, kept)
		var rel_y := 0.0
		if i == 1:
			first_offset = rel_y
			first_facing = yaw_at(ta)
		elif (first_offset < 0.0 and rel_y * 10.0 > 0.0) or (first_offset >= 0.0 and rel_y * 10.0 < 0.0):
			return false
		if absf(rad_to_deg(angle_difference(first_facing, yaw_at(tb)))) > 10.0:
			return false
	return true


# --- predicates (BP / C++), `s` as in update() plus:
#  is_moving_c, gait, rotation_mode,
#  db_tags (Array), enable_transition (curve), aim_yaw_rate (deg/s),
#  focusing, looting, locomotion_mode (0), cover (bool) ---

static func _near_zero(v: Vector3, tol: float) -> bool:
	# UE Equal_VectorVector(A, 0, Tol): component-wise
	return absf(v.x) <= tol and absf(v.y) <= tol and absf(v.z) <= tol


func _get_is_moving(input_accel: Vector3) -> bool:
	return not _near_zero(input_accel * 100.0, 2.0) and not _near_zero(future_velocity * 100.0, 10.0)


func predicates(s: Dictionary) -> Dictionary:
	var v: Vector3 = s["vel"]
	var speed := Vector2(v.x, v.z).length() * 100.0
	var fut := Vector2(future_velocity.x, future_velocity.z).length() * 100.0
	var past := Vector2(past_velocity.x, past_velocity.z).length() * 100.0
	var tags: Array = s.get("db_tags", [])
	var stance := int(s.get("stance", 0))
	var crawling: bool = s.get("crawling", false)
	var gait := int(s.get("gait", 1))
	var mode := int(s.get("rotation_mode", 0))
	var moving := _get_is_moving(s["accel"])
	var starting := false
	if moving and not tags.has("Pivots"):
		if s.get("cover", false):
			starting = fut >= speed + 8.0 and past < 30.0
		elif stance == 1:
			starting = fut >= speed + 20.0 and past < 100.0
		elif stance == 0:
			starting = speed <= 100.0 and fut >= speed + 80.0 and past < 100.0
	var stopping := not bool(s.get("is_moving_c", moving)) and fut < 10.0 and speed > 10.0 and not tags.has("Pivots")
	var pivoting: bool
	if crawling:
		pivoting = absf(turn_angle) > 20.0 and not is_circling
	elif stance == 0:
		pivoting = absf(turn_angle) > 50.0 and not is_circling
	else:
		pivoting = absf(turn_angle) > 50.0
	var small_th := 30.0 if gait == 0 else 33.0
	var small_delta := absf(turn_angle) > small_th and not is_circling
	var tip := false
	if mode != 2 and absf(future_facing_delta) >= 50.0 and not _near_zero(accel_c * 100.0, 5.0) and speed < 50.0:
		tip = bool(s.get("grounded", true)) and int(s.get("locomotion_mode", 0)) == 0 \
			and not s.get("looting", false) and float(s.get("enable_transition", 1.0)) > 0.85 \
			and absf(float(s.get("aim_yaw_rate", 0.0))) < 100.0
	var spin_th := 90.0 if (s.get("focusing", false) and mode != 2 and gait != 2) else 120.0
	var spin := speed > 20.0 and not tags.has("Turns") and absf(future_facing_delta) > spin_th
	return {"is_moving": moving, "is_starting": starting, "is_stopping": stopping,
		"is_pivoting": pivoting, "is_pivoting_small_delta": small_delta,
		"should_turn_in_place": tip, "should_spin": spin,
		"is_circling": is_circling, "circling_time": circling_time,
		"pivoting_in_circle": pivoting_in_circle,
		"turn_angle": turn_angle, "future_facing_delta": future_facing_delta}
