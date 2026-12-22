class_name AglsTrace
extends RefCounted
## UKismetSystemLibrary's Line/Sphere/CapsuleTraceSingle as Godot physics
## queries, for the AGLS climbing and traversal ports. Metres, Y up.
## A hit is a Dictionary shaped like FHitResult:
##   hit (bBlockingHit), location (shape centre at contact, "Location"),
##   impact (contact point, "ImpactPoint"), normal (surface normal, used for
##   both Normal and ImpactNormal), start_pen (bStartPenetrating),
##   trace_start, trace_end, collider.
## The dunes (group "sand") block only when `sand` is set: climbing reads
## walls and rocks; traversal and floor checks also land on the sand.

var body: CollisionObject3D
var mask := 1
var sand := false


func _init(p_body: CollisionObject3D) -> void:
	body = p_body


func _space() -> PhysicsDirectSpaceState3D:
	return body.get_world_3d().direct_space_state


func _miss(from: Vector3, to: Vector3) -> Dictionary:
	return {"hit": false, "location": to, "impact": to, "normal": Vector3.ZERO, "start_pen": false,
		"trace_start": from, "trace_end": to, "collider": null}


func _skip(c: Object) -> bool:
	return not sand and c is Node and (c as Node).is_in_group("sand")


func line(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, [body.get_rid()])
	q.hit_from_inside = true
	var h := _space().intersect_ray(q)
	if h.is_empty() or _skip(h["collider"]):
		return _miss(from, to)
	var pen: bool = (h["position"] as Vector3).is_equal_approx(from) and (h["normal"] as Vector3) == Vector3.ZERO
	return {"hit": true, "location": h["position"], "impact": h["position"], "normal": h["normal"], "start_pen": pen,
		"trace_start": from, "trace_end": to, "collider": h["collider"]}


func _sweep(shape: Shape3D, from: Vector3, to: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(basis, from)
	q.collision_mask = mask
	q.exclude = [body.get_rid()]
	# starting inside something: UE reports bStartPenetrating
	var over := _space().intersect_shape(q, 4)
	for o in over:
		if not _skip(o["collider"]):
			var info := _space().get_rest_info(q)
			var nrm: Vector3 = info.get("normal", Vector3.UP)
			return {"hit": true, "location": from, "impact": info.get("point", from), "normal": nrm, "start_pen": true,
				"trace_start": from, "trace_end": to, "collider": o["collider"]}
	q.motion = to - from
	var res := _space().cast_motion(q)
	if res[1] >= 1.0:
		return _miss(from, to)
	var at := from + (to - from) * res[1]
	var q2 := PhysicsShapeQueryParameters3D.new()
	q2.shape = shape
	q2.transform = Transform3D(basis, at)
	q2.collision_mask = mask
	q2.exclude = [body.get_rid()]
	var info := _space().get_rest_info(q2)
	# a sweep that stops exactly at the surface only touches it, and
	# get_rest_info finds nothing: look a hair further along the motion
	for extra in [0.001, 0.004]:
		if not info.is_empty():
			break
		q2.transform.origin = at + (to - from).normalized() * extra
		info = _space().get_rest_info(q2)
	if info.is_empty():
		return _miss(from, to)
	var col := instance_from_id(info["collider_id"])
	if _skip(col):
		return _miss(from, to)
	return {"hit": true, "location": from + (to - from) * res[0], "impact": info["point"], "normal": info["normal"],
		"start_pen": false, "trace_start": from, "trace_end": to, "collider": col}


func sphere(from: Vector3, to: Vector3, radius: float) -> Dictionary:
	var s := SphereShape3D.new()
	s.radius = radius
	return _sweep(s, from, to)


## UHelpfulFunctionsBPLibrary::FindGapBySphereTrace: a sphere trace that,
## when it starts inside something (the hit at the trace start), tries again
## from points further along (the half way point, then steps toward the end,
## then steps between the start and the half way point) until one hits
## from open space.
func find_gap_sphere(from: Vector3, to: Vector3, radius: float, max_iter := 6) -> Dictionary:
	var h := sphere(from, to, radius)
	if not h["hit"] or not _at_start(h):
		return h
	var mid := from.lerp(to, 0.5)
	h = sphere(mid, to, radius)
	if h["hit"] and not _at_start(h):
		return h
	if _at_start(h):
		for i in max_iter:
			h = sphere(mid.lerp(to, map_clamped(i, 0.0, max_iter, 0.1, 0.9)), to, radius)
			if h["hit"] and not _at_start(h):
				return h
	for i in max_iter:
		h = sphere(from.lerp(mid, map_clamped(i, 0.0, max_iter, 0.1, 0.9)), to, radius)
		if h["hit"] and not _at_start(h):
			return h
	return h


## EqualEqual_VectorVector(Location, TraceStart, 0.08 cm)
static func _at_start(h: Dictionary) -> bool:
	return h["hit"] and (h["location"] as Vector3).distance_to(h["trace_start"]) <= 0.0008


## UE capsules are upright, half height including the caps.
func capsule(from: Vector3, to: Vector3, radius: float, half_height: float) -> Dictionary:
	var c := CapsuleShape3D.new()
	c.radius = radius
	c.height = maxf(half_height * 2.0, radius * 2.0 + 0.001)
	return _sweep(c, from, to)


## UHelpfulFunctionsBPLibrary::CapsuleHaveRoom*: no overlap at that spot.
func capsule_has_room(center: Vector3, radius: float, half_height: float) -> bool:
	var c := CapsuleShape3D.new()
	c.radius = radius
	c.height = maxf(half_height * 2.0, radius * 2.0 + 0.001)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = mask
	q.exclude = [body.get_rid()]
	for o in _space().intersect_shape(q, 4):
		if not _skip(o["collider"]):
			return false
	return true


# --- UE math the ports lean on ------------------------------------------------

## UHelpfulFunctionsBPLibrary::NormalToVector: the flat direction INTO the
## surface (yaw of the normal turned 180 degrees).
static func normal_to_vector(n: Vector3) -> Vector3:
	var f := Vector3(-n.x, 0.0, -n.z)
	return f.normalized() if f.length() > 1e-5 else Vector3.FORWARD


## GetRightVector(MakeRotFromX(d)) for a level d (UE: Z up, left-handed).
static func right_of(d: Vector3) -> Vector3:
	var f := Vector3(d.x, 0.0, d.z)
	if f.length() < 1e-5:
		return Vector3.RIGHT
	return f.normalized().cross(Vector3.UP)


## A level basis looking along d (Godot: -Z forward).
static func face(d: Vector3) -> Basis:
	var f := Vector3(d.x, 0.0, d.z)
	if f.length() < 1e-5:
		return Basis.IDENTITY
	return Basis.looking_at(f.normalized(), Vector3.UP)


static func map_clamped(v: float, a: float, b: float, c: float, d: float) -> float:
	if is_equal_approx(a, b):
		return d if v >= b else c
	return lerpf(c, d, clampf((v - a) / (b - a), 0.0, 1.0))
