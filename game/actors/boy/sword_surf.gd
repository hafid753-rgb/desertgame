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

const G := 9.81                 # surfing uses real gravity along the slope
const AIR_G := 15.0             # board airs float a little (Journey-like)
const MU := {"lee": 0.03, "windward": 0.045, "sand": 0.06, "pan": 0.09, "rock": 0.35, "water": 0.5}
const MU_STATIC := 0.25
const STATIC_SPEED := 0.15
const DRAG := 0.006             # c: terminal ~15 m/s on 10 deg, ~29 m/s on a 32 deg slip face
const WIND_DIR := Vector2(0.38, -0.925)
const GRIP := 4.2
const BRAKE_GRIP := 8.5
const BRAKE_MU := 0.55
const TURN_DRAG := 0.06        # per (rad/s)^2 of heading change
const CARVE_KEEP := 0.62        # share of scrubbed lateral speed kept as forward speed
const TURN_RATE := 2.5          # rad/s at low speed
const MAX_SPEED := 30.0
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
var curvature := 0.0             # |d heading / ds| (1/m), for sand emission
var _idle_t := 0.0
var _yaw_rate := 0.0
var _desired_prev := 0.0


func start(initial_vel: Vector3, facing: Vector3, n: Vector3 = Vector3.UP) -> void:
	# begin on the tangent plane: on a steep slip face the board must already
	# move along the slope, or the first step skips off it into the air
	n = n.normalized()
	var V := Vector3(initial_vel.x, 0, initial_vel.z)
	var spd := V.length()
	V -= n * V.dot(n)
	V = V.normalized() * spd if V.length() > 0.0001 else Vector3.ZERO
	vel = Vector3(V.x, 0, V.z)
	vy = V.y
	var f := Vector3(facing.x, 0, facing.z)
	heading = (vel.normalized() if vel.length() > 0.6 else f.normalized())
	if heading.length() < 0.5:
		heading = Vector3.FORWARD
	_desired_prev = vy
	_idle_t = 0.0
	compression = 0.6


func speed() -> float:
	return vel.length()


## One grounded step: gravity projected onto the surface (owner rule 4)
##     aSlope = g - (g.N) N
##     a      = aSlope - mu |g.N| V^ - c |V| V
##     V     += a dt, then V is kept in the new tangent plane
## plus static friction, a foot push on flat sand, the board heading with edge
## grip (hard turns cost speed) and crest launches. n: floor normal; dir: stick
## direction (world, flat, 0..1). Returns {"launch": bool, "exit": bool}.
func step(n: Vector3, dir: Vector3, brake: bool, _gravity_unused: float, delta: float) -> Dictionary:
	braking = brake
	n = n.normalized()
	var g := Vector3(0, -G, 0)
	var gn := absf(g.dot(n))
	var slope := acos(clampf(n.y, -1.0, 1.0))
	# start from the previous velocity, kept on the new tangent plane at the
	# same speed (smooth sand curvature neither adds nor removes energy)
	var V := Vector3(vel.x, vy, vel.z)
	var spd0 := V.length()
	V -= n * V.dot(n)
	if V.length() > 0.0001:
		V = V.normalized() * spd0
	var mu: float = _mu(n) + (BRAKE_MU if brake else 0.0)
	var a_slope := g - n * g.dot(n)
	# static friction: a resting board stays put on gentle slopes
	if V.length() < STATIC_SPEED and a_slope.length() <= MU_STATIC * gn and not (dir.length() > 0.5):
		V = Vector3.ZERO
	else:
		var a := a_slope
		if V.length() > 0.0001:
			a -= V.normalized() * mu * gn
			a -= V * DRAG * V.length()
		var V2 := V + a * delta
		# kinetic friction can stop the board but never push it backwards
		if V.length() > 0.0001 and V2.dot(V) < 0.0 and a_slope.length() <= MU_STATIC * gn:
			V2 = Vector3.ZERO
		V = V2
	# heading: the board's long axis in the tangent plane, turned by the stick
	var h := (heading - n * heading.dot(n)).normalized()
	var before := heading
	var spd := V.length()
	if dir.length() > 0.15:
		var target := (dir - n * dir.dot(n)).normalized()
		var rate := TURN_RATE * lerpf(1.0, 0.55, clampf(spd / MAX_SPEED, 0.0, 1.0)) * dir.length()
		h = _turn_toward_n(h, target, n, rate * delta)
	elif spd > 0.8:
		h = _turn_toward_n(h, V.normalized(), n, 1.5 * delta)
	# edge grip: scrub velocity off the heading, keep part of it as speed
	var along := V.dot(h)
	var lat := V - h * along
	var k := 1.0 - exp(-(BRAKE_GRIP if brake else GRIP) * delta)
	var scrub := lat * k
	V -= scrub
	V += h * signf(along if absf(along) > 0.01 else 1.0) * scrub.length() * CARVE_KEEP
	# a foot push to creep across flat sand toward the next slope
	if dir.length() > 0.5 and dir.normalized().dot(Vector3(h.x, 0, h.z).normalized()) > 0.5 and V.length() < PUSH_MAX:
		V += h * PUSH_ACCEL * delta
	# skidding through a hard turn bleeds speed (owner: speed loss when
	# turning aggressively); gentle lines cost almost nothing
	var turn_rate := absf((before - n * before.dot(n)).normalized().signed_angle_to(h, n)) / maxf(delta, 0.0001)
	V *= maxf(0.0, 1.0 - TURN_DRAG * turn_rate * turn_rate * delta)
	if V.length() > MAX_SPEED:
		V = V.normalized() * MAX_SPEED
	heading = Vector3(h.x, 0, h.z).normalized() if Vector3(h.x, 0, h.z).length() > 0.01 else heading
	_yaw_rate = lerpf(_yaw_rate, before.signed_angle_to(heading, Vector3.UP) / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	spd = V.length()
	# crest: if the surface falls away faster than the board can follow, fly
	var launch := false
	if spd > LAUNCH_MIN_SPEED and vy > -1.0 and V.y < vy - AIR_G * delta * 1.15:
		launch = true          # keep the previous vertical speed
	else:
		vy = V.y
	vel = Vector3(V.x, 0, V.z)
	curvature = absf(_yaw_rate) / maxf(spd, 0.5)
	var dvy := (V.y - _desired_prev) / maxf(delta, 0.0001)
	_desired_prev = V.y
	var target_c := clampf(0.3 + dvy * 0.025 + spd / MAX_SPEED * 0.3 + (0.25 if brake else 0.0), 0.0, 1.0)
	compression = lerpf(compression, target_c, 1.0 - exp(-8.0 * delta))
	lean = lerpf(lean, clampf(-_yaw_rate * spd * 0.045, -0.6, 0.6), 1.0 - exp(-9.0 * delta))
	var exit := false
	if spd < STOP_SPEED and slope < deg_to_rad(6.0):
		_idle_t += delta
		exit = _idle_t > STOP_TIME
	else:
		_idle_t = 0.0
	return {"launch": launch, "exit": exit}


## Friction from the surface: loose slip-face sand is the fastest, the firmer
## windward slopes a little slower, gravel reg slower still, rock scrapes.
func _mu(n: Vector3) -> float:
	match surface:
		"rock":
			return MU["rock"]
		"pan":
			return MU["pan"]
	var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	var down := Vector2(n.x, n.z).normalized()
	var lee := down.dot(WIND_DIR) > 0.3 and slope > 20.0
	return MU["lee"] if lee else lerpf(MU["sand"], MU["windward"], smoothstep(2.0, 10.0, slope))


static func _turn_toward_n(from: Vector3, to: Vector3, n: Vector3, max_angle: float) -> Vector3:
	var a := from.signed_angle_to(to, n)
	return from.rotated(n, clampf(a, -max_angle, max_angle)).normalized()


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
