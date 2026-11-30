class_name Ballistic
extends RefCounted
## The Nasnas moves only by hopping (docs/JINN_PLAN.md), so every hop is
## exact projectile motion. For a launch angle theta above the horizontal, a
## horizontal distance d and a height change dh (landing minus takeoff):
##   v0^2 = g d^2 / (2 cos^2(theta) (d tan(theta) - dh))
##   t    = d / (v0 cos(theta))
## The landing point is known at takeoff: its shadow on the sand is the
## telegraph, and the crouch time before launch is the anticipation.

const G := 9.81


## Launch velocity to land exactly on `to`, or Vector3.ZERO if unreachable at
## this angle (target too high for theta).
static func launch(from: Vector3, to: Vector3, theta: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var d := flat.length()
	if d < 1e-3:
		return Vector3(0, sqrt(2.0 * G * maxf(to.y - from.y, 0.3)), 0)
	var dh := to.y - from.y
	var denom := 2.0 * pow(cos(theta), 2.0) * (d * tan(theta) - dh)
	if denom <= 0.0:
		return Vector3.ZERO
	var v0 := sqrt(G * d * d / denom)
	var dir := flat / d
	return dir * v0 * cos(theta) + Vector3.UP * v0 * sin(theta)


static func flight_time(from: Vector3, to: Vector3, theta: float) -> float:
	var v := launch(from, to, theta)
	var vh := Vector2(v.x, v.z).length()
	if vh < 1e-4:
		return 2.0 * v.y / G
	return Vector2(to.x - from.x, to.z - from.z).length() / vh


## Position along the hop after time t.
static func at(from: Vector3, v: Vector3, t: float) -> Vector3:
	return from + v * t + Vector3(0, -0.5 * G * t * t, 0)
