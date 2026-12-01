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
const MAX_SPEED := 42.0          # safety cap; drag sets the real terminal speed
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


# --- Hover mode (journey): the takouba levitates ~0.5 m above the sand -----------
##
## The board is a point mass m held off the ground by a levitation field that
## acts along the ground normal n, like a spring-damper on the ride height h
## (normal distance from the sand to the board):
##
##     F_lev / m = s(h) * max(0,  w^2 (h0 - h)  -  2 z w (v.n))
##     s(h)      = 1 - smoothstep(H_FADE0, H_FADE1, h)      field fades out
##
## w = 2 pi f (f = HOVER_HZ) is the natural frequency, z the damping ratio.
## On flat sand the equilibrium is h* = h0 - g/w^2, so h0 = RIDE + g/w^2 makes
## the board settle at RIDE (0.5 m). max(0, ...) means the field can only
## push: over a crest the ground falls away faster than gravity pulls the
## board down, h grows past the fade band and the board flies ballistically.
## No special launch rule, and landings are the field catching the board.
##
## Total acceleration (v is the full 3D velocity):
##
##     a = g  +  (F_lev/m) n                         gravity + field
##           - mu_c (F_lev/m) t^                     cushion drag (load-scaled)
##           - c |v| v                                air drag
##           + a_grip                                 keel grip / carving
##           + a_thrust                               the glowing blade's push
##
## Downhill acceleration is not scripted: the field pushes along n, and on a
## slope n leans downhill, so (F_lev/m) n has a horizontal part ~ g tan(theta).
##
## Carving: the board has a heading h^ (in the tangent plane). The keel can
## supply at most a_max = mu_lat * F_lev/m of sideways acceleration, so the
## tightest turn at speed v has radius R = v^2 / a_max (turns widen with
## speed, the BotW/Journey feel). Within that budget the tangential velocity
## is rotated toward h^ (energy kept: a real carve); anything beyond it is a
## skid, scrubbed with loss. Lean for the pose: tan(phi) = a_lat / (F_lev/m).
##
## Braking digs the blade: the ride height target drops to BRAKE_RIDE and the
## blade drags in the sand (mu_brake) once it is that low.
## Integrated with semi-implicit Euler in HOVER_SUBSTEPS substeps (the field
## is stiff: w dt must stay well below 1).

const RIDE := 0.5
const HOVER_HZ := 1.5
const HOVER_ZETA := 0.42
const H_FADE0 := 1.0
const H_FADE1 := 1.6
const MU_CUSHION := 0.018        # air cushion: much slicker than sand contact
const MU_LAT := 1.1              # keel grip (g's of sideways pull per g of load)
const MU_BRAKE := 0.6
const BRAKE_RIDE := 0.16
const HOVER_DRAG := 0.0045       # terminal ~28 m/s on a 30 deg slip face
const THRUST := 2.6              # m/s^2, the blade's push on flats
const THRUST_MAX := 7.0          # thrust fades out by this speed
const HOVER_SUBSTEPS := 4
const JUMP_DV := 5.5

var v3 := Vector3.ZERO           # full 3D board velocity (hover mode)

# --- Board attitude (the blade lies on the sand; flies by physics) -----------
# Grounded: the levitation field's restoring torque is a rotational spring-
# damper toward the sand plane with the nose along the heading:
#   alpha = wn^2 * e - 2 zeta wn * w        (e: axis*angle to the target)
# Airborne: a free rigid body. Torques per unit inertia:
#   weathervane  alpha = Cwv |v|^2 (f x v^)   (the flat blade turns its nose
#                into the airflow; grows with dynamic pressure ~ v^2)
#   rider        alpha = Kr (u x n_ground)    (he levels it for the landing)
#   damping      alpha = -c w
# and the angular velocity it leaves a crest with is kept (angular momentum).
var board := Basis.IDENTITY      # world attitude: x right, y blade normal, -z nose
var board_w := Vector3.ZERO      # angular velocity (rad/s, world)
const BOARD_HZ := 3.0
const BOARD_ZETA := 0.8
const WEATHERVANE := 0.16        # (rad/s^2) per (m/s)^2 per rad: wn = 4 rad/s at 10 m/s
const RIDER_LEVEL := 5.0         # rad/s^2 per rad
const AIR_ANG_DAMP := 1.4        # 1/s

# --- Boost (the takouba's magic, player-activated, with a cooldown) --------
# A thrust along the blade's nose: 14 m/s^2 (~1.4 g, a sports car's launch)
# for 2.2 s. Nothing caps the speed but physics: air drag c v^2 (c = HOVER_DRAG)
# already takes 4.9 m/s^2 at 33 m/s (120 km/h); on flat sand the boost alone
# would settle at sqrt(14 / c) ~ 56 m/s, so it ends long before that.
const BOOST_ACCEL := 14.0
const BOOST_TIME := 2.2
const BOOST_COOLDOWN := 9.0
var boost_t := 0.0
var boost_cd := 0.0


func try_boost() -> bool:
	if boost_cd > 0.0:
		return false
	boost_t = BOOST_TIME
	boost_cd = BOOST_COOLDOWN
	return true


func boosting() -> bool:
	return boost_t > 0.0
var ride := RIDE                 # current ride height (h)
var hover_load := 1.0            # F_lev / (m g), for the pose and the FX
var airborne := false


func hover_start(initial_vel: Vector3, facing: Vector3) -> void:
	v3 = Vector3(initial_vel.x, 0.0, initial_vel.z)
	var f := Vector3(facing.x, 0, facing.z)
	heading = v3.normalized() if v3.length() > 0.6 else f.normalized()
	if heading.length() < 0.5:
		heading = Vector3.FORWARD
	ride = RIDE
	airborne = false
	compression = 0.5
	vel = Vector3(v3.x, 0, v3.z)
	vy = 0.0
	board = _board_target(Vector3.UP)
	board_w = Vector3.ZERO


static func _axis_angle(q: Quaternion) -> Vector3:
	q = q.normalized()
	if q.w < 0.0:
		q = -q
	var s := sqrt(maxf(0.0, 1.0 - q.w * q.w))
	if s < 1e-5:
		return Vector3.ZERO
	return Vector3(q.x, q.y, q.z) / s * (2.0 * acos(clampf(q.w, -1.0, 1.0)))


## The attitude the sand asks for: blade normal = sand normal, nose = heading
## projected onto the sand plane.
func _board_target(n: Vector3) -> Basis:
	var fwd := (heading - n * heading.dot(n)).normalized()
	if fwd.length() < 0.5:
		fwd = Vector3.FORWARD
	var z := -fwd
	var x := n.cross(z).normalized()
	return Basis(x, n, z).orthonormalized()


func _board_step(n: Vector3, dt: float) -> void:
	var alpha := Vector3.ZERO
	if not airborne:
		var e := _axis_angle((_board_target(n) * board.inverse()).get_rotation_quaternion())
		var wn := TAU * BOARD_HZ
		alpha = e * wn * wn - board_w * 2.0 * BOARD_ZETA * wn
	else:
		var f := -board.z
		var spd := v3.length()
		if spd > 0.5:
			var vh := v3 / spd
			var c := f.cross(vh)
			alpha += c * WEATHERVANE * spd * spd
		alpha += board.y.cross(n) * RIDER_LEVEL
		# yaw follows the heading the rider holds (he twists the blade)
		var hf := Vector3(f.x, 0, f.z).normalized()
		if hf.length() > 0.5:
			alpha += Vector3.UP * hf.signed_angle_to(heading, Vector3.UP) * RIDER_LEVEL
		alpha -= board_w * AIR_ANG_DAMP
	board_w += alpha * dt
	var wl := board_w.length()
	if wl > 1e-5:
		board = Basis(board_w / wl, wl * dt) * board
	board = board.orthonormalized()


## p: board position; ground_y: sand height under it; n: sand normal.
## Returns {"pos": new position, "impact": closing speed when the field
## catches a falling board (0 otherwise), "exit": bool}.
func hover_step(p: Vector3, ground_y: float, n: Vector3, dir: Vector3, brake: bool, jump: bool, delta: float) -> Dictionary:
	braking = brake
	n = n.normalized()
	var w := TAU * HOVER_HZ
	var target := BRAKE_RIDE if brake else RIDE
	var h0 := target + G / (w * w)
	var before := heading
	var impact := 0.0
	var was_air := airborne
	var mu_ground := _mu(n)
	var dt := delta / HOVER_SUBSTEPS
	boost_t = maxf(0.0, boost_t - delta)
	boost_cd = maxf(0.0, boost_cd - delta)
	if jump and not airborne:
		v3 += n * JUMP_DV
	for _i in HOVER_SUBSTEPS:
		# normal ride height (ground treated as a plane for this substep)
		var h := (p.y - ground_y) * n.y
		var hdot := v3.dot(n)
		var s := 1.0 - smoothstep(H_FADE0, H_FADE1, h)
		var f := s * maxf(0.0, w * w * (h0 - h) - 2.0 * HOVER_ZETA * w * hdot)
		hover_load = f / G
		var a := Vector3(0, -G, 0) + n * f
		var vt := v3 - n * v3.dot(n)
		var spd := vt.length()
		if spd > 0.001:
			var mu := MU_CUSHION + (MU_BRAKE + mu_ground if brake and h < BRAKE_RIDE + 0.12 else 0.0)
			a -= vt / spd * mu * f
		a -= v3 * HOVER_DRAG * v3.length()
		# heading: steered by the stick within the tangent plane
		# lift the horizontal heading straight up onto the sand plane (the
		# exact inverse of flattening it below). Projecting along the normal
		# instead shrank the downhill component every substep and pinned the
		# board across steep faces: it could not be steered down the fall line.
		var hd := _lift(heading, n)
		if dir.length() > 0.15:
			var want := (dir - n * dir.dot(n)).normalized()
			var rate := TURN_RATE * lerpf(1.0, 0.6, clampf(spd / MAX_SPEED, 0.0, 1.0)) * dir.length()
			hd = _turn_toward_n(hd, want, n, rate * dt)
		elif spd > 0.8 and f > 0.5:
			hd = _turn_toward_n(hd, vt / spd, n, 1.2 * dt)
		# keel: rotate the tangential velocity toward the heading within the
		# grip budget (a carve keeps its energy), scrub the rest (a skid)
		if spd > 0.05 and f > 0.2:
			var sgn := 1.0 if vt.dot(hd) >= 0.0 else -1.0
			var goal := hd * sgn
			var ang := (vt / spd).signed_angle_to(goal, n)
			var max_ang := MU_LAT * f / spd * dt        # omega = a_max / v
			var turn := clampf(ang, -max_ang, max_ang)
			vt = vt.rotated(n, turn)
			var rest := ang - turn
			if absf(rest) > 0.001:
				# skid: the part the keel could not carve loses speed
				vt *= maxf(0.0, 1.0 - absf(sin(rest)) * 3.0 * dt)
			v3 = vt + n * v3.dot(n)
		# the blade's push on flat sand and gentle rises
		if dir.length() > 0.5 and f > 0.2 and spd < THRUST_MAX and dir.normalized().dot(Vector3(hd.x, 0, hd.z).normalized()) > 0.3:
			a += hd * THRUST * (1.0 - spd / THRUST_MAX)
		if boost_t > 0.0:
			a += -board.z * BOOST_ACCEL       # along the nose: up a rise, down a face
		v3 += a * dt
		if v3.length() > MAX_SPEED:
			v3 = v3.normalized() * MAX_SPEED
		p += v3 * dt
		# never sink into the sand: a hard floor at the blade
		var h2 := (p.y - ground_y) * n.y
		if h2 < 0.08:
			var into := -v3.dot(n)
			if into > 0.0:
				impact = maxf(impact, into)
				v3 += n * into
			p.y = ground_y + 0.08 / maxf(n.y, 0.2)
		heading = Vector3(hd.x, 0, hd.z).normalized() if Vector3(hd.x, 0, hd.z).length() > 0.01 else heading
		_board_step(n, dt)
	ride = (p.y - ground_y) * n.y
	airborne = ride > H_FADE0 + 0.1
	if was_air and not airborne:
		impact = maxf(impact, -v3.dot(n))
	vel = Vector3(v3.x, 0, v3.z)
	vy = v3.y
	var spd2 := vel.length()
	_yaw_rate = lerpf(_yaw_rate, before.signed_angle_to(heading, Vector3.UP) / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	curvature = absf(_yaw_rate) / maxf(spd2, 0.5)
	# pose: crouch with load (the field compressing), lean = atan(a_lat / load)
	var a_lat := _yaw_rate * spd2
	compression = lerpf(compression, clampf(0.25 + (hover_load - 1.0) * 0.35 + (0.3 if brake else 0.0) + (0.25 if airborne else 0.0), 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	lean = lerpf(lean, clampf(-atan2(a_lat, G * maxf(hover_load, 0.3)), -0.7, 0.7), 1.0 - exp(-9.0 * delta))
	var exit := false
	if spd2 < STOP_SPEED and not airborne and n.y > cos(deg_to_rad(6.0)) and dir.length() < 0.2:
		_idle_t += delta
		exit = _idle_t > STOP_TIME * 2.0
	else:
		_idle_t = 0.0
	return {"pos": p, "impact": impact if was_air or impact > 0.0 else 0.0, "exit": exit}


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


## Horizontal direction -> the tangent direction on the plane with normal n
## that has the same horizontal heading.
static func _lift(h: Vector3, n: Vector3) -> Vector3:
	var hz := Vector3(h.x, 0, h.z)
	if n.y < 0.05 or hz.length() < 0.0001:
		return (h - n * h.dot(n)).normalized()
	hz.y = -(n.x * hz.x + n.z * hz.z) / n.y
	return hz.normalized()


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
