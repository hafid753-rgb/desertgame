class_name Rankine
extends RefCounted
## The Zawba'a's body is a dust devil, so its motion is a Rankine vortex
## (docs/JINN_PLAN.md): solid-body rotation inside the core radius R, a free
## (irrotational) vortex outside, for circulation Gamma:
##   v_theta(r) = Gamma r / (2 pi R^2)   r <= R
##   v_theta(r) = Gamma / (2 pi r)       r >  R
## The peak tangential speed is at r = R: v_max = Gamma / (2 pi R).
## Near the ground friction slows the swirl, so air (and sand) spirals
## INWARD in a thin boundary layer and rises in the core (the updraft);
## grains flung out of the core fall out ballistically. Particles in the
## shader use exactly these formulas. (The Zawba'a enemy was dropped by the
## owner; the field stays as a tested utility for ambient dust devils.)

static func v_theta(r: float, gamma: float, core: float) -> float:
	if r <= core:
		return gamma * r / (TAU * core * core)
	return gamma / (TAU * maxf(r, 1e-4))


## Full velocity at a point relative to the vortex axis (y up).
##  inflow: radial speed toward the axis near the ground (boundary layer)
##  updraft: vertical speed inside the core
static func velocity(rel: Vector3, gamma: float, core: float, inflow: float, updraft: float, layer_h: float) -> Vector3:
	var d := Vector2(rel.x, rel.z)
	var r := d.length()
	if r < 1e-4:
		return Vector3(0, updraft, 0)
	var radial := d / r
	var tangential := Vector2(-radial.y, radial.x)
	var vt := v_theta(r, gamma, core)
	var ground := 1.0 - smoothstep(0.0, layer_h, rel.y)
	var vr := -inflow * ground * minf(1.0, r / core)
	var vy := updraft * exp(-(r * r) / (core * core))
	var h := tangential * vt + radial * vr
	return Vector3(h.x, vy, h.y)
