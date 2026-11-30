class_name BladeSweep
extends RefCounted
## Continuous blade collision between two physics ticks (docs/COMBAT_PLAN.md
## step 2). The blade is the segment base B -> tip T. Between the poses at
## t-1 and t it is interpolated as a rigid motion: the base slides linearly,
## the direction d = (T - B)/|T - B| turns by quaternion slerp (no Euler
## flips), so a fast rotating cut sweeps its true arc. The step is divided
##     N = ceil(max(dx / EPS, dtheta / THETA_MAX))
## (dx = the largest point displacement, the tip's; dtheta = acos(d0 . d1))
## and at every sub-step SEGMENTS overlapping capsules along the blade are
## tested against hurtboxes. A ray from the grip to the contact rejects hits
## through walls. Returns one entry per hurtbox touched:
##     {hurtbox, point, s (0 base .. 1 tip), v (blade velocity there)}.

const EPS := 0.07                       # m between samples
const THETA_MAX := deg_to_rad(7.0)
const SEGMENTS := 4
const RADIUS := 0.05
const MAX_N := 24

static var _shape := CapsuleShape3D.new()
static var _query := PhysicsShapeQueryParameters3D.new()


static func subdivisions(b0: Vector3, t0: Vector3, b1: Vector3, t1: Vector3) -> int:
	var d0 := (t0 - b0).normalized()
	var d1 := (t1 - b1).normalized()
	var dtheta := acos(clampf(d0.dot(d1), -1.0, 1.0))
	var dx := maxf(b0.distance_to(b1), t0.distance_to(t1))
	return clampi(int(ceil(maxf(dx / EPS, dtheta / THETA_MAX))), 1, MAX_N)


## Blade pose at fraction k in [0, 1] between the two ticks: [B, T].
static func pose_at(b0: Vector3, t0: Vector3, b1: Vector3, t1: Vector3, k: float) -> Array:
	var l0 := b0.distance_to(t0)
	var l1 := b1.distance_to(t1)
	var d0 := (t0 - b0) / maxf(l0, 1e-5)
	var d1 := (t1 - b1) / maxf(l1, 1e-5)
	var q := Quaternion(d0, d1) if d0.dot(d1) > -0.9999 else Quaternion(d0.cross(Vector3.UP).normalized(), PI)
	var d := Quaternion.IDENTITY.slerp(q, k) * d0
	var b := b0.lerp(b1, k)
	return [b, b + d * lerpf(l0, l1, k)]


static func sweep(space: PhysicsDirectSpaceState3D, b0: Vector3, t0: Vector3, b1: Vector3, t1: Vector3,
		dt: float, exclude: Array = [], world_mask: int = 1, wall_from: Vector3 = Vector3.INF, radius: float = RADIUS) -> Array:
	var out: Array = []
	var seen := {}
	var n := subdivisions(b0, t0, b1, t1)
	_query.shape = _shape
	_query.collide_with_areas = true
	_query.collide_with_bodies = false
	_query.collision_mask = Combat.LAYER_HURTBOX
	_query.exclude = exclude
	var prev := pose_at(b0, t0, b1, t1, 0.0)
	for step in range(1, n + 1):
		var k := float(step) / n
		var pose := pose_at(b0, t0, b1, t1, k)
		var b: Vector3 = pose[0]
		var t: Vector3 = pose[1]
		var seg_len := b.distance_to(t) / SEGMENTS
		_shape.radius = radius
		_shape.height = seg_len + 2.0 * radius + 0.02     # overlap neighbours
		var dir := (t - b).normalized()
		var x := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var basis := Basis(x, dir, x.cross(dir))
		for sgi in SEGMENTS:
			var s_mid := (float(sgi) + 0.5) / SEGMENTS
			var c := b.lerp(t, s_mid)
			_query.transform = Transform3D(basis, c)
			for r in space.intersect_shape(_query, 8):
				var hb := r["collider"] as Hurtbox
				if hb == null or seen.has(hb):
					continue
				# contact: the closest point on this blade segment to the hurtbox
				var hc := hb.global_position
				var a0 := b.lerp(t, float(sgi) / SEGMENTS)
				var a1 := b.lerp(t, float(sgi + 1) / SEGMENTS)
				var u := clampf((hc - a0).dot(a1 - a0) / maxf((a1 - a0).length_squared(), 1e-6), 0.0, 1.0)
				var point := a0.lerp(a1, u)
				var s := (float(sgi) + u) / SEGMENTS
				# no hits through walls: the grip (or, for a limb, the attacker's
				# body) must see the contact
				var grip := b if wall_from == Vector3.INF else wall_from
				var ray := PhysicsRayQueryParameters3D.create(grip, point, world_mask)
				if not space.intersect_ray(ray).is_empty():
					continue
				var pb: Vector3 = prev[0]
				var pt: Vector3 = prev[1]
				var v := (point - pb.lerp(pt, s)) / maxf(dt / n, 1e-5)
				seen[hb] = true
				out.append({"hurtbox": hb, "point": point, "s": s, "v": v})
		prev = pose
	return out
