class_name AglsMovement
extends RefCounted
## AGLS movement model, ported 1:1 (docs/AGLS_GODOT_REWRITE_SPEC.md 4.1-4.3).
##
## Sources:
##   MovementParamsControlComponent.cpp [C++]: allowed / actual gait, smoothed
##     gait map, dynamic sprint params, strafe speed map, orientation intent,
##     movement direction state.
##   PlayerPresets/MovementPreset_Relaxed + Curves/* [Asset]: speeds, curves.
##   ALS_Base_CharacterBP UpdateGroudedRotation / CalculateGroundedRotationRate /
##     LimitRotation [BP]: capsule yaw.
##   UE CharacterMovementComponent CalcVelocity / ApplyVelocityBraking /
##     PhysicsRotation (orient to movement), with the AGLS CMC defaults
##     (BrakingFrictionFactor 2, no separate braking friction, MinAnalogWalkSpeed 25).
##
## Units: metres, seconds, degrees for rates. Yaw is Godot rotation.y (radians,
## + = left turn, forward = -Z). UE "right of" angles are positive, so UE
## direction angles are computed as angle_difference(move_yaw, intent_yaw).
##
## Use: each physics frame call tick() (the component's tick, before the
## movement), then velocity = calc_velocity(...) (the CMC), then
## yaw = update_rotation(...) (the character's grounded rotation).
## step() is the same velocity integration as a pure function, for the
## trajectory predictor.

enum Gait { WALK, RUN, SPRINT }
enum Mode { VELOCITY, LOOKING, AIMING }
enum Stance { STAND, CROUCH }
enum Dir { F, B, LL, LR, RL, RR }

# UE CharacterMovementComponent constants / AGLS CMC settings
const BRAKING_FRICTION_FACTOR := 2.0
const BRAKING_SUBSTEP := 1.0 / 33.0          # clamped to [1/75, 1/20] in UE
const BRAKE_TO_STOP := 0.10                  # BRAKE_TO_STOP_VELOCITY 10 cm/s
const MIN_ANALOG_WALK := 0.25                # MinAnalogWalkSpeed 25 cm/s
const OVER_VELOCITY := 1.01                  # IsExceedingMaxSpeed tolerance
const GAIT_MAP_INTERP := 8.0                 # GaitMapInterpSpeed

# Curves, linear keys [Asset]. Movement curve: x accel, y braking, z friction
# (cm units); time = smoothed gait 0 idle .. 3 sprint, 4 = dynamic sprint.
const CURVE_STAND_RELAXED := {
	"accel": [[0.0, 550.0], [1.0, 550.0], [2.0, 600.0], [3.0, 800.0], [4.0, 600.0]],
	"brake": [[0.0, 500.0], [1.0, 500.0], [2.0, 500.0], [3.0, 500.0], [4.0, 500.0]],
	"friction": [[0.0, 3.0], [1.0, 3.0], [2.0, 3.0], [3.0, 5.0], [4.0, 3.0]],
}
const CURVE_CROUCH := {
	"accel": [[0.0, 700.0], [1.0, 750.0], [2.0, 800.0], [3.0, 800.0], [4.0, 400.0]],
	"brake": [[0.0, 500.0], [1.0, 500.0], [2.0, 500.0], [3.0, 500.0]],
	"friction": [[0.0, 4.0], [1.0, 4.0], [2.0, 4.0], [3.0, 4.0], [4.0, 4.0]],
}
# MovementCurve_Crawling [Asset]
const CURVE_CRAWL := {
	"accel": [[0.0, 500.0], [1.0, 500.0], [2.0, 500.0], [2.4, 400.0], [3.0, 400.0]],
	"brake": [[0.0, 300.0], [1.0, 300.0], [2.0, 250.0], [3.0, 200.0]],
	"friction": [[0.0, 5.0], [1.0, 5.0], [2.0, 4.0], [3.0, 3.0]],
}
# rotation rate (deg/s): keys 1,2 walk; 3,4 run; 5,6 sprint
const ROT_RELAXED := [[0.0, 400.0], [1.0, 400.0], [2.0, 230.0], [3.0, 500.0], [4.0, 250.0], [5.0, 600.0], [6.0, 300.0]]
const ROT_CROUCH := [[0.0, 400.0], [1.0, 400.0], [2.0, 150.0], [3.0, 400.0], [4.0, 150.0], [5.0, 400.0], [6.0, 150.0]]
# Curve_StrafeSpeedMap: |velocity angle vs actor| (deg) -> 0 fwd, 1 side, 2 back
const STRAFE_MAP := [[0.0, 0.0], [30.0, 0.0], [80.0, 1.0], [100.0, 1.0], [150.0, 2.0], [180.0, 2.0]]

# MovementPreset_Relaxed [Asset]; speeds (fwd, side, back) in cm/s
const PRESET_RELAXED := {
	"stand": {
		Mode.VELOCITY: {"walk": [200.0, 180.0, 150.0], "run": [375.0, 375.0, 360.0], "sprint": [500.0, 350.0, 310.0]},
		Mode.LOOKING: {"walk": [200.0, 180.0, 150.0], "run": [375.0, 370.0, 340.0], "sprint": [500.0, 350.0, 310.0]},
		Mode.AIMING: {"walk": [200.0, 180.0, 150.0], "run": [360.0, 360.0, 340.0], "sprint": [500.0, 350.0, 310.0]},
		"curve": CURVE_STAND_RELAXED, "rot": ROT_RELAXED,
	},
	"crouch": {
		Mode.VELOCITY: {"walk": [200.0, 180.0, 150.0], "run": [200.0, 180.0, 150.0], "sprint": [250.0, 180.0, 150.0]},
		Mode.LOOKING: {"walk": [200.0, 180.0, 150.0], "run": [200.0, 180.0, 150.0], "sprint": [250.0, 180.0, 150.0]},
		Mode.AIMING: {"walk": [200.0, 180.0, 150.0], "run": [200.0, 180.0, 150.0], "sprint": [250.0, 180.0, 150.0]},
		"curve": CURVE_CROUCH, "rot": ROT_CROUCH,
	},
	"stairs": {"walk": [100.0, 100.0, 100.0], "run": [160.0, 160.0, 160.0], "sprint": [240.0, 240.0, 240.0]},
	"run_db": "RelaxedRun", "sprint_db": "NormalRun",
	"can_sprint_no_input": false,
	"dynamic_sprint": true,
	"dyn_accel_range": [700.0, 300.0],
	"dyn_friction_range": [0.0, 500.0],
	"sprint_only_forward": false, "sprint_forward_threshold": 0.5,
	"sprint_dir_always_forward": false,
}

# MovementPreset_Crawl [Asset]: set by UpdateMoveModelOnStateChanged when
# MovementState becomes Crawl (SetNewMovementPreset, no transition); every
# gait 75 cm/s, aiming 20; class defaults otherwise (no dynamic sprint,
# CanSetSprintGaitWhenNoInputs false). RotationRate_Crawling is not read:
# CalculateGroundedRotationRate returns 100 while crawling.
const _CRAWL_SPEEDS := {"walk": [75.0, 75.0, 75.0], "run": [75.0, 75.0, 75.0], "sprint": [75.0, 75.0, 75.0]}
const _CRAWL_AIM := {"walk": [20.0, 20.0, 20.0], "run": [20.0, 20.0, 20.0], "sprint": [20.0, 20.0, 20.0]}
const PRESET_CRAWL := {
	"stand": {Mode.VELOCITY: _CRAWL_SPEEDS, Mode.LOOKING: _CRAWL_SPEEDS, Mode.AIMING: _CRAWL_AIM,
		"curve": CURVE_CRAWL, "rot": ROT_CROUCH},
	"crouch": {Mode.VELOCITY: _CRAWL_SPEEDS, Mode.LOOKING: _CRAWL_SPEEDS, Mode.AIMING: _CRAWL_AIM,
		"curve": CURVE_CRAWL, "rot": ROT_CROUCH},
	"stairs": _CRAWL_SPEEDS,
	"run_db": "Default", "sprint_db": "Default",
	"can_sprint_no_input": false,
	"dynamic_sprint": false,
	"dyn_accel_range": [300.0, 500.0],
	"dyn_friction_range": [0.0, 500.0],
	"sprint_only_forward": false, "sprint_forward_threshold": 0.5,
	"sprint_dir_always_forward": false,
}

var preset: Dictionary = PRESET_RELAXED
var crawling := false                 # MovementState Crawl (5)
var stance := Stance.STAND
var rotation_mode := Mode.VELOCITY
var desired_gait := Gait.RUN
var gait := Gait.RUN                  # actual gait (AllowedGait -> ActualGait)
var stairs_alpha := 0.0
var smooth_gait := 1.0                # SmoothGaitTransition (curve time)
# CMC params written by tick() (SI)
var max_speed := 3.75
var max_accel := 5.5
var braking := 5.0
var friction := 3.0
# direction state
var direction := Dir.F
var prev_direction := Dir.F
var orientation_intent := Vector3.FORWARD
var rotation_offset_presim := 0.0
# derived values
var accel_c := Vector3.ZERO           # physical acceleration (AccelerationC), m/s^2
var aim_yaw_rate := 0.0               # deg/s (AimYawRateC)
var rotation_rate := 400.0            # deg/s, CMC RotationRate.Yaw
var target_yaw := 0.0                 # TargetRotation (looking / aiming)
var _prev_vel := Vector3.ZERO
var _prev_control_yaw := NAN


static func eval_curve(keys: Array, t: float) -> float:
	if keys.is_empty():
		return 0.0
	if t <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			return lerpf(a[1], b[1], (t - a[0]) / maxf(b[0] - a[0], 1e-6))
	return keys[keys.size() - 1][1]


static func map_range_clamped(v: float, a: float, b: float, c: float, d: float) -> float:
	if is_equal_approx(a, b):
		return d if v >= b else c
	return lerpf(c, d, clampf((v - a) / (b - a), 0.0, 1.0))


static func yaw_of(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


static func dir_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _settings() -> Dictionary:
	return preset["crouch" if stance == Stance.CROUCH else "stand"]


func _speeds(g: int, actor_yaw: float, vel: Vector3) -> float:
	var key: String = ["walk", "run", "sprint"][g]
	var sp: Array
	if stairs_alpha > 0.5:
		sp = preset["stairs"][key]
	else:
		sp = _settings()[rotation_mode][key]
	return strafe_speed(sp, actor_yaw, vel)


## GetTargetSpeedWithStrafe: fwd/side/back speed picked by the angle between
## velocity and the actor (UKismetAnimationLibrary::CalculateDirection), in m/s.
static func strafe_speed(sp: Array, actor_yaw: float, vel: Vector3) -> float:
	var ang := 0.0
	if Vector2(vel.x, vel.z).length() > 1e-4:
		ang = absf(rad_to_deg(angle_difference(actor_yaw, yaw_of(vel))))
	var m := eval_curve(STRAFE_MAP, ang)
	var cm: float
	if m < 1.0:
		cm = map_range_clamped(m, 0.0, 1.0, sp[0], sp[1])
	else:
		cm = map_range_clamped(m, 1.0, 2.0, sp[1], sp[2])
	return cm * 0.01


func allowed_gait() -> int:
	if stance == Stance.STAND:
		if rotation_mode != Mode.AIMING:
			if desired_gait == Gait.SPRINT and stairs_alpha > 0.5:
				return Gait.RUN
			return desired_gait
		return Gait.RUN if desired_gait == Gait.SPRINT else desired_gait
	return Gait.RUN if desired_gait == Gait.SPRINT else desired_gait


func actual_gait(allowed: int, input: Vector3, speed: float) -> int:
	if preset["sprint_only_forward"] and allowed == Gait.SPRINT:
		if input.length() < 0.05 and preset["can_sprint_no_input"] and speed < 0.05:
			return allowed
		if input.dot(orientation_intent) < preset["sprint_forward_threshold"]:
			return Gait.RUN
	if preset["can_sprint_no_input"]:
		return allowed
	if input.length() > 0.01 or speed > 0.20:
		return allowed
	return Gait.RUN if allowed == Gait.SPRINT else allowed


## MovementParamsControlComponent tick (runs before the CMC each frame).
## `input` is the pending input vector (world, length <= 1); `control_yaw` the
## camera / aim yaw; `mods` adds anim curves Modify_Deceleration (cm/s^2) and
## Modify_GroundFriction.
func tick(dt: float, vel: Vector3, input: Vector3, actor_yaw: float, control_yaw: float,
		grounded := true, mods := {}) -> void:
	vel.y = 0.0
	var speed := vel.length()
	# derived: physical acceleration and aim yaw rate
	if dt > 0.0:
		accel_c = (vel - _prev_vel) / maxf(dt, 0.001)
		if not is_nan(_prev_control_yaw):
			aim_yaw_rate = absf(rad_to_deg(angle_difference(_prev_control_yaw, control_yaw))) / maxf(dt, 0.001)
	_prev_vel = vel
	_prev_control_yaw = control_yaw
	var allowed := allowed_gait()
	gait = actual_gait(allowed, input, speed)
	if grounded:
		# UpdateMappedSpeedInterpMode (UseInterpModeToCalculateGaitMap = true)
		var want := 1.0 + float(gait)
		var delta := absf(want - smooth_gait)
		smooth_gait = move_toward(smooth_gait, want, (GAIT_MAP_INTERP + delta * 2.0) * dt)
		# UpdateDynamicMovementSettings
		max_speed = _speeds(gait, actor_yaw, vel)
		var curve: Dictionary = _settings()["curve"]
		var sm := smooth_gait
		var acc := eval_curve(curve["accel"], sm)
		var fr := eval_curve(curve["friction"], sm)
		if preset["dynamic_sprint"] and sm >= 3.0:
			var ra: Array = preset["dyn_accel_range"]
			var rf: Array = preset["dyn_friction_range"]
			acc = eval_curve(curve["accel"], sm + map_range_clamped(speed * 100.0, ra[0], ra[1], 0.0, 1.0))
			fr = eval_curve(curve["friction"], sm + map_range_clamped(speed * 100.0, rf[0], rf[1], 0.0, 1.0))
		var br := eval_curve(curve["brake"], sm) + float(mods.get("modify_deceleration", 0.0))
		fr += float(mods.get("modify_groundfriction", 0.0))
		max_accel = acc * 0.01
		braking = br * 0.01
		friction = fr
	orientation_intent = _orientation_intent(input, actor_yaw, control_yaw, grounded)
	_update_direction(vel, input, actor_yaw)


func _orientation_intent(input: Vector3, actor_yaw: float, control_yaw: float, grounded: bool) -> Vector3:
	var control_dir := dir_of(control_yaw)
	if grounded:
		if input.length() > 1e-4:
			return input.normalized() if rotation_mode == Mode.VELOCITY else control_dir
		if rotation_mode != Mode.AIMING:
			return orientation_intent
		if absf(rad_to_deg(angle_difference(control_yaw, actor_yaw))) > 60.0:
			return control_dir
		return orientation_intent
	if rotation_mode == Mode.VELOCITY:
		return orientation_intent
	return control_dir


func _update_direction(vel: Vector3, input: Vector3, actor_yaw: float) -> void:
	var saved := direction
	if rotation_mode == Mode.VELOCITY:
		prev_direction = saved
		direction = Dir.F
		return
	var move_dir := input        # grounded: GetCurrentMovementDirection = movement input
	if move_dir.length() < 0.001:
		prev_direction = saved
		direction = Dir.F
		return
	var ang := rad_to_deg(angle_difference(yaw_of(move_dir), yaw_of(orientation_intent)))
	if prev_direction == Dir.F:
		var cond: bool
		if rotation_offset_presim == 0.0:
			cond = rad_to_deg(angle_difference(actor_yaw, yaw_of(orientation_intent))) > 0.0
		else:
			cond = rotation_offset_presim > 0.0
		if cond:
			if ang >= -180.0 and ang <= -170.0:
				ang = 179.0
		else:
			if ang >= 170.0 and ang <= 180.0:
				ang = -179.0
	var th := Vector4(-60, 60, -120, 120) if (direction == Dir.F or direction == Dir.B) else Vector4(-40, 40, -140, 140)
	var nd: int
	if ang >= th.x and ang <= th.y:
		nd = Dir.F
	elif ang >= th.z and ang <= th.x:
		nd = Dir.LL
	elif ang >= th.y and ang <= th.w:
		nd = Dir.RL
	else:
		nd = Dir.B
	if gait == Gait.SPRINT and preset["sprint_dir_always_forward"]:
		nd = Dir.F
	prev_direction = saved
	direction = nd


func params() -> Dictionary:
	return {"max_speed": max_speed, "max_accel": max_accel, "braking": braking, "friction": friction}


## UE CharacterMovementComponent::CalcVelocity for walking (no fluid, no path
## following), horizontal only. `input` is the input vector (length <= 1:
## AnalogInputModifier).
func calc_velocity(vel: Vector3, input: Vector3, dt: float) -> Vector3:
	return step(vel, input, dt, params())


static func step(vel: Vector3, input: Vector3, dt: float, p: Dictionary) -> Vector3:
	var v := Vector3(vel.x, 0.0, vel.z)
	if dt < 1e-6:
		return v
	var analog := clampf(input.length(), 0.0, 1.0)
	var accel := Vector3(input.x, 0.0, input.z).limit_length(1.0) * float(p["max_accel"])
	var fric := maxf(0.0, float(p["friction"]))
	var max_input_speed := maxf(float(p["max_speed"]) * analog, MIN_ANALOG_WALK)
	var max_speed_v := max_input_speed
	var zero_accel := accel.length_squared() < 1e-12
	var over_max := v.length_squared() > max_speed_v * max_speed_v * OVER_VELOCITY
	if zero_accel or over_max:
		var old := v
		# (bUseSeparateBrakingFriction, the zombie's: brake_friction instead)
		v = _brake(v, dt, float(p.get("brake_friction", fric)), float(p["braking"]))
		if over_max and v.length_squared() < max_speed_v * max_speed_v and accel.dot(old) > 0.0:
			v = old.normalized() * max_speed_v
	elif not zero_accel:
		var adir := accel.normalized()
		var vs := v.length()
		v = v - (v - adir * vs) * minf(dt * fric, 1.0)
	if not zero_accel:
		var new_max := v.length() if v.length_squared() > max_input_speed * max_input_speed * OVER_VELOCITY else max_input_speed
		v += accel * dt
		v = v.limit_length(new_max)
	return v


## UE ApplyVelocityBraking (friction x BrakingFrictionFactor, constant
## deceleration, substepped, never reverses, snaps to 0 below 10 cm/s).
static func _brake(v: Vector3, dt: float, fric: float, decel: float) -> Vector3:
	if v.length_squared() < 1e-12:
		return v
	var f := maxf(0.0, fric * BRAKING_FRICTION_FACTOR)
	var b := maxf(0.0, decel)
	if f == 0.0 and b == 0.0:
		return v
	var old := v
	var remaining := dt
	var max_step := clampf(BRAKING_SUBSTEP, 1.0 / 75.0, 1.0 / 20.0)
	var rev := Vector3.ZERO if b == 0.0 else -b * v.normalized()
	while remaining >= 1e-6:
		var h := minf(max_step, remaining * 0.5) if (remaining > max_step and f != 0.0) else remaining
		remaining -= h
		v = v + (-f * v + rev) * h
		if v.dot(old) <= 0.0:
			return Vector3.ZERO
	var vs2 := v.length_squared()
	if vs2 <= 1e-8 or (b != 0.0 and vs2 <= BRAKE_TO_STOP * BRAKE_TO_STOP):
		return Vector3.ZERO
	return v


## MovementState Crawl on / off: UpdateMoveModelOnStateChanged swaps the
## preset (MovementPreset_Crawl / the default) without a transition.
func set_crawling(on: bool) -> void:
	crawling = on
	preset = PRESET_CRAWL if on else PRESET_RELAXED


## UpdateCrawlRotation [BP]. Moving (CanUpdateMovingRotation(40)): the target
## turns toward the last velocity yaw at the crawl rate (100 deg/s,
## RInterpTo_Constant), the actor follows it (RInterpTo, speed 12). Still:
## aiming keeps the body within 100 deg of the aim (LimitRotation(-100, 100,
## 20)); otherwise the clip's RotationAmount turns him toward the camera
## (SmoothCharacterRotation, speed MapRangeClamped(|amount|, 0, 15, 10, 50)).
func update_crawl_rotation(dt: float, yaw: float, vel: Vector3, input: Vector3, control_yaw: float,
		is_moving: bool, last_vel_yaw: float, mesh_yaw := NAN, rotation_amount := 0.0) -> float:
	rotation_rate = calc_rotation_rate(true, true)
	var speed := Vector2(vel.x, vel.z).length()
	if is_moving or input.length() > 0.0 or speed > 0.40:
		var d := angle_difference(target_yaw, last_vel_yaw)
		var stepr := deg_to_rad(rotation_rate) * dt
		target_yaw = wrapf(target_yaw + clampf(d, -stepr, stepr), -PI, PI)
		return r_interp_to(yaw, target_yaw, dt, 12.0)
	target_yaw = yaw
	if rotation_mode == Mode.AIMING:
		return _limit_rotation(dt, yaw, control_yaw, mesh_yaw if not is_nan(mesh_yaw) else yaw, -100.0, 100.0, 20.0)
	if absf(rotation_amount) > 0.2:
		return r_interp_to(yaw, control_yaw, dt, map_range_clamped(absf(rotation_amount), 0.0, 15.0, 10.0, 50.0))
	return yaw


## CalculateGroundedRotationRate [BP] (deg/s).
func calc_rotation_rate(has_input: bool, crawling := false) -> float:
	if crawling:
		return 100.0
	var rot: Array = _settings()["rot"]
	var keys: Array = [[1.0, 2.0], [3.0, 4.0], [5.0, 6.0]][gait]
	var lo := eval_curve(rot, keys[0])
	var hi := eval_curve(rot, keys[1])
	if not has_input:
		return 600.0
	if rotation_mode == Mode.VELOCITY:
		return map_range_clamped(accel_c.length() * 100.0, 200.0, 1000.0, lo, hi)
	return map_range_clamped(aim_yaw_rate, 80.0, 200.0, lo, hi)


## UpdateGroudedRotation [BP] + the CMC's orient-to-movement (velocity mode).
## Returns the new actor yaw.
##   input:           movement input (world, <= 1)
##   control_yaw:     camera / aim yaw
##   mesh_yaw:        actor yaw including the anim root offset (LimitRotation)
##   rotation_amount: anim curve RotationAmount (idle turn in place, looking)
##   yaw_offset:      anim curve YawOffset (deg)
func update_rotation(dt: float, yaw: float, vel: Vector3, input: Vector3, control_yaw: float,
		is_moving: bool, mesh_yaw := NAN, rotation_amount := 0.0, yaw_offset := 0.0) -> float:
	var has_input := input.length() > 0.0
	rotation_rate = calc_rotation_rate(Vector3(input.x, 0, input.z).length() > 0.1)
	var speed := Vector2(vel.x, vel.z).length()
	var can_move_rot := is_moving or has_input or speed > 0.40
	if can_move_rot:
		match rotation_mode:
			Mode.VELOCITY:
				target_yaw = yaw
				# CMC PhysicsRotation, bOrientRotationToMovement: turn toward the
				# acceleration direction at a constant RotationRate (FixedTurn)
				if Vector2(input.x, input.z).length_squared() > 1e-8:
					var want := yaw_of(input)
					var d := angle_difference(yaw, want)
					var stepr := deg_to_rad(rotation_rate) * dt
					yaw += clampf(d, -stepr, stepr)
				return wrapf(yaw, -PI, PI)
			_:
				# RInterpTo_Constant(Target, Control + YawOffset, rate), then RInterpTo(actor, Target, 20)
				var want := control_yaw - deg_to_rad(yaw_offset)   # UE yaw + = right = Godot -
				var d := angle_difference(target_yaw, want)
				var stepr := deg_to_rad(rotation_rate) * dt
				target_yaw = wrapf(target_yaw + clampf(d, -stepr, stepr), -PI, PI)
				yaw = r_interp_to(yaw, target_yaw, dt, 20.0)
				return yaw
	# not moving
	match rotation_mode:
		Mode.AIMING:
			yaw = _limit_rotation(dt, yaw, control_yaw, mesh_yaw if not is_nan(mesh_yaw) else yaw, -100.0, 100.0, 20.0)
		Mode.LOOKING:
			if absf(rotation_amount) > 0.4:
				yaw -= deg_to_rad(rotation_amount * dt * 30.0)            # AddActorLocalRotation (UE + = right)
				var s := map_range_clamped(absf(rotation_amount), 1.0, 10.0, 20.0, 0.2)
				yaw = r_interp_to(yaw, control_yaw, dt, s)
	target_yaw = yaw
	return wrapf(yaw, -PI, PI)


func _limit_rotation(dt: float, yaw: float, control_yaw: float, mesh_yaw: float, lo: float, hi: float, speed: float) -> float:
	# UE delta = Control - ActorFromRootOffset, + = control to the right
	var d := -rad_to_deg(angle_difference(mesh_yaw, control_yaw))
	if d >= lo and d <= hi:
		return yaw
	# target = control yaw + (delta > 0 ? min : max), in UE yaw
	var off := lo if d > 0.0 else hi
	var target := control_yaw - deg_to_rad(off)
	return r_interp_to(yaw, target, dt, speed)


## UE RInterpTo on yaw (exponential-ish: step = delta * clamp(dt * speed, 0, 1)).
static func r_interp_to(cur: float, target: float, dt: float, speed: float) -> float:
	if speed <= 0.0:
		return target
	var d := angle_difference(cur, target)
	if absf(d) < 1e-6:
		return target
	return wrapf(cur + d * clampf(dt * speed, 0.0, 1.0), -PI, PI)
