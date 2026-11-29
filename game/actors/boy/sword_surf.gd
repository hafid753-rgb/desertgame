class_name SwordSurf
extends RefCounted
## Sword-surfing physics (journey mode). The boy rides his oversized takouba
## like a sandboard. Everything is momentum: there is no target speed.
##
##   * gravity along the slope accelerates, uphill decelerates, so speed
##     carries from one dune face onto the next
##   * friction depends on the surface (soft sand, hard pan, rock) and grows
##     with the normal force; air drag grows with speed squared
##   * the board has a heading; velocity off the heading is scrubbed by edge
##     grip and only part of it is turned into forward speed, so hard turns
##     cost speed (and are slower to make at high speed)
##   * braking drags the blade edge: more grip, much more friction
##   * a crest whose far side drops faster than gravity can follow launches
##     the rider with the speed and the vertical velocity he had
##   * landings are judged by impact speed and board alignment
## The node-independent rules make it testable headless (tests/journey_test.gd).

const SLOPE_GAIN := 0.62        # share of g*sin(slope) that accelerates the board
const MU := {"sand": 0.075, "pan": 0.035, "rock": 0.32, "water": 0.5}
const NORMAL_FRICTION := 0.55   # scales mu * g * cos(slope)
const AIR_DRAG := 0.0032        # per metre: decel = AIR_DRAG * v^2
const GRIP := 4.2
const BRAKE_GRIP := 8.5
const BRAKE_MU := 0.55
const CARVE_KEEP := 0.62        # share of scrubbed lateral speed kept as forward speed
const TURN_RATE := 2.5          # rad/s at low speed
const MAX_SPEED := 27.0
const LAUNCH_MIN_SPEED := 6.5
const PUSH_ACCEL := 1.6
const PUSH_MAX := 2.6
const STOP_SPEED := 0.45
const STOP_TIME := 0.7

var heading := Vector3.FORWARD
var vel := Vector3.ZERO          # horizontal velocity
var vy := 0.0                    # vertical velocity while grounded
var compression := 0.3           # 0 upright .. 1 deep crouch (for the pose)
var lean := 0.0                  # roll into the turn (radians, + = right)
var braking := false
var surface := "sand"
var _idle_t := 0.0
var _yaw_rate := 0.0
var _desired_prev := 0.0


func start(initial_vel: Vector3, facing: Vector3) -> void:
	vel = Vector3(initial_vel.x, 0, initial_vel.z)
	var f := Vector3(facing.x, 0, facing.z)
	heading = (vel.normalized() if vel.length() > 0.6 else f.normalized())
	if heading.length() < 0.5:
		heading = Vector3.FORWARD
	vy = 0.0
	_desired_prev = 0.0
	_idle_t = 0.0
	compression = 0.6


func speed() -> float:
	return vel.length()


## One grounded step. n: floor normal. dir: stick direction (world, flat,
## length 0..1). Returns {"launch": bool, "exit": bool}.
func step(n: Vector3, dir: Vector3, brake: bool, gravity: float, delta: float) -> Dictionary:
	braking = brake
	var slope := acos(clampf(n.y, -1.0, 1.0))
	var dh := Vector3(n.x, 0, n.z)
	dh = dh.normalized() if dh.length() > 0.0001 else Vector3.ZERO
	# 1. gravity along the slope
	vel += dh * gravity * sin(slope) * SLOPE_GAIN * delta
	# 2. steering: the board turns toward the stick, slower at speed
	var spd := vel.length()
	var before := heading
	if dir.length() > 0.15:
		var target := Vector3(dir.x, 0, dir.z).normalized()
		var rate := TURN_RATE * lerpf(1.0, 0.55, clampf(spd / MAX_SPEED, 0.0, 1.0)) * dir.length()
		heading = _turn_toward(heading, target, rate * delta)
	elif spd > 0.8:
		heading = _turn_toward(heading, vel.normalized(), 1.5 * delta)
	# a foot push to creep across flat sand toward the next slope
	if dir.length() > 0.5 and dir.normalized().dot(heading) > 0.5 and spd < PUSH_MAX:
		vel += heading * PUSH_ACCEL * delta
	_yaw_rate = lerpf(_yaw_rate, before.signed_angle_to(heading, Vector3.UP) / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	# 3. edge grip: scrub velocity off the heading, keep part of it
	var along := vel.dot(heading)
	var lat := vel - heading * along
	var k := 1.0 - exp(-(BRAKE_GRIP if brake else GRIP) * delta)
	var scrub := lat * k
	vel -= scrub
	vel += heading * signf(along if absf(along) > 0.01 else 1.0) * scrub.length() * CARVE_KEEP
	# 4. friction (surface, normal force, brake) and air drag
	var mu: float = MU.get(surface, MU["sand"]) + (BRAKE_MU if brake else 0.0)
	var decel := mu * gravity * cos(slope) * NORMAL_FRICTION + AIR_DRAG * spd * spd
	spd = vel.length()
	if spd > 0.0:
		vel = vel.normalized() * maxf(0.0, spd - decel * delta)
	if vel.length() > MAX_SPEED:
		vel = vel.normalized() * MAX_SPEED
	spd = vel.length()
	# 5. vertical: follow the surface, or fly off a crest
	var desired := -(n.x * vel.x + n.z * vel.z) / maxf(n.y, 0.2)
	var launch := false
	if spd > LAUNCH_MIN_SPEED and vy > -1.0 and desired < vy - gravity * delta * 1.15:
		launch = true          # keep vy: the ground falls away faster than we do
	else:
		vy = desired
	var dvy := (desired - _desired_prev) / maxf(delta, 0.0001)
	_desired_prev = desired
	# 6. pose: compression from vertical acceleration, speed and braking
	var target_c := clampf(0.3 + dvy * 0.025 + spd / MAX_SPEED * 0.3 + (0.25 if brake else 0.0), 0.0, 1.0)
	compression = lerpf(compression, target_c, 1.0 - exp(-8.0 * delta))
	lean = lerpf(lean, clampf(-_yaw_rate * spd * 0.045, -0.6, 0.6), 1.0 - exp(-9.0 * delta))
	# 7. come to rest on flat ground
	var exit := false
	if spd < STOP_SPEED and slope < deg_to_rad(6.0):
		_idle_t += delta
		exit = _idle_t > STOP_TIME
	else:
		_idle_t = 0.0
	return {"launch": launch, "exit": exit}


## Air step: the rider can twist the board a little; no grip.
func air_step(dir: Vector3, air_vel: Vector3, delta: float) -> void:
	vel = Vector3(air_vel.x, 0, air_vel.z)
	if dir.length() > 0.15:
		heading = _turn_toward(heading, Vector3(dir.x, 0, dir.z).normalized(), 1.2 * delta)
	compression = lerpf(compression, 0.55, 1.0 - exp(-4.0 * delta))
	lean = lerpf(lean, 0.0, 1.0 - exp(-3.0 * delta))


## Landing verdict from the vertical impact speed and board alignment.
## Returns "clean", "rough" or "fall"; adjusts speed accordingly.
func land(impact: float, air_vel: Vector3) -> String:
	var flat := Vector3(air_vel.x, 0, air_vel.z)
	var align := heading.dot(flat.normalized()) if flat.length() > 1.0 else 1.0
	vel = flat
	vy = 0.0
	compression = clampf(0.5 + impact * 0.05, 0.5, 1.0)
	if impact < 11.0 and align > 0.5:
		vel *= 1.0 - impact * 0.012
		return "clean"
	if impact < 16.0 and align > 0.0:
		vel *= 0.55
		return "rough"
	vel *= 0.2
	return "fall"


static func _turn_toward(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	var a := from.signed_angle_to(to, Vector3.UP)
	return from.rotated(Vector3.UP, clampf(a, -max_angle, max_angle)).normalized()
