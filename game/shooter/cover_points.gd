class_name CoverPoints
extends Node3D
## Cover for the raiders, after AGLS's split (EnvQueryGenerator_NavCoverPoints
## + EQS tests): points are generated once along the walls, then each query
## scores them against the threat. Written for Godot; nothing is copied.
##
## Generation: every collision box of the ruins (BoxShape3D under the world's
## StaticBody3Ds) gets points along its four vertical faces, one per 1.3 m,
## 0.55 m out from the face; points inside another wall are dropped. Each
## point keeps the face normal and the wall height there (low < 1.35 m:
## crouch behind it; high: step out at the end to shoot).
## Query: protected (the wall is between the point and the threat, and the
## threat's line to a crouched chest is blocked), in range, free, reachable
## (a straight walk with no wall in the way, the AGLS CheckPath test), then
## scored by distance to the asker and to the preferred range.

const STEP := 1.3
const OUT := 0.55
const LOW := 1.35

var points: Array = []      # Dictionary: pos, normal, height, taken_by
var terrain_height: Callable


func scan(nodes: Array, center: Vector3, radius: float) -> void:
	points.clear()
	var space := get_world_3d().direct_space_state
	for n in nodes:
		if not (n is StaticBody3D):
			continue
		for c in (n as Node).get_children():
			if not (c is CollisionShape3D) or not ((c as CollisionShape3D).shape is BoxShape3D):
				continue
			var cs := c as CollisionShape3D
			var xf := (n as Node3D).global_transform * cs.transform
			if Vector2(xf.origin.x - center.x, xf.origin.z - center.z).length() > radius + 6.0:
				continue
			var size := (cs.shape as BoxShape3D).size
			var top := xf.origin.y + size.y * 0.5
			for f in [[Vector3.RIGHT, size.x, size.z], [Vector3.LEFT, size.x, size.z], [Vector3.BACK, size.z, size.x], [Vector3.FORWARD, size.z, size.x]]:
				var ln: Vector3 = f[0]
				var depth: float = f[1]
				var span: float = f[2]
				var nrm := (xf.basis * ln).normalized()
				nrm.y = 0.0
				nrm = nrm.normalized()
				var along := Vector3.UP.cross(nrm).normalized()
				var count := int(floor(span / STEP))
				if count < 1:
					continue
				for k in count:
					var s := (k + 0.5) / count - 0.5
					var p := xf.origin + nrm * (depth * 0.5 + OUT) + along * (s * span)
					var gy := _ground_y(space, p)
					p.y = gy
					var h := top - gy
					if h < 0.9 or h > 6.0:
						continue
					if Vector2(p.x - center.x, p.z - center.z).length() > radius:
						continue
					if _inside_wall(space, p + Vector3.UP * 0.6):
						continue
					points.append({"pos": p, "normal": nrm, "height": h, "taken_by": null})


## The sand under a point (the terrain's own height, not a roof above it).
func _ground_y(_space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	if terrain_height.is_valid():
		return float(terrain_height.call(p.x, p.z))
	return p.y


func _inside_wall(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.3
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = 1
	for r in space.intersect_shape(q, 8):
		var col = r["collider"]
		if col is StaticBody3D and not (col as Node).is_in_group("sand"):
			return true
	return false


## AAGLS_HumanAI_CharacterBase::FindCoverFast, ported: from a spot, a trace
## toward the wall 20 cm above the ground (70 cm reach), the wall's height
## by a trace down from 1.4 m above it, and its width: traces 30 cm to each
## side must find the wall too. Returns {} or {height, impact, normal}.
func find_cover_fast(at: Vector3, toward_wall: Vector3, reach: float = 0.70, ground_offset: float = 0.20) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var start := at + Vector3.UP * ground_offset
	var h := _ray(space, start, start + toward_wall.normalized() * reach)
	if h.is_empty():
		return {}
	var n: Vector3 = h["normal"]
	var into := AglsCover.normal_to_vector(n)
	var top_start := (h["position"] as Vector3) + into * 0.05 + Vector3.UP * 1.40
	var top := _ray(space, top_start, top_start - Vector3.UP * 1.45)
	if top.is_empty() or (top["position"] as Vector3).distance_to(top_start) < 0.001:
		return {}
	for side in [0.30, -0.30]:
		var w0: Vector3 = (top["position"] as Vector3) - Vector3.UP * 0.05 + AglsCover.right_of(n) * side
		var wh := _ray(space, w0 + into * -0.25, w0 + into * 0.10)
		if wh.is_empty():
			return {}
	return {"height": (top["position"] as Vector3).y - at.y, "impact": top["position"], "normal": n}


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collision_mask = 1
	var h := space.intersect_ray(q)
	if h.is_empty() or (h["collider"] as Node).is_in_group("sand"):
		return {}
	return h


func is_low(cp: Dictionary) -> bool:
	return float(cp["height"]) < LOW


## The best free cover for `who` against `threat`, or {} if none qualifies.
func query(who: Node3D, threat: Vector3, prefer_range: float = 16.0, max_move: float = 22.0, exclude: Array = []) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := who.global_position
	var best := {}
	var best_s := INF
	for cp in points:
		if cp["taken_by"] != null and cp["taken_by"] != who and is_instance_valid(cp["taken_by"]):
			continue
		if exclude.has(cp):
			continue
		var p: Vector3 = cp["pos"]
		var to_threat := threat - p
		var d_threat := Vector2(to_threat.x, to_threat.z).length()
		if d_threat < 6.0 or d_threat > 40.0:
			continue
		var d_me := from.distance_to(p)
		if d_me > max_move:
			continue
		var nrm: Vector3 = cp["normal"]
		var facing := nrm.dot(Vector3(to_threat.x, 0, to_threat.z).normalized())
		if facing > -0.45:
			continue    # the wall is not between us
		# the threat cannot see a crouched chest here
		var q := PhysicsRayQueryParameters3D.create(threat + Vector3.UP * 1.5, p + Vector3.UP * 0.8)
		q.exclude = [who.get_rid()]
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(p) > 2.2:
			continue
		# reachable on foot in a straight line (knee-high ray)
		var w := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, p + Vector3.UP * 0.5)
		w.exclude = [who.get_rid()]
		w.collision_mask = 1
		var wh := space.intersect_ray(w)
		if not wh.is_empty() and (wh["position"] as Vector3).distance_to(p) > 0.9:
			continue
		# AGLS FindCoverFast: a real wall there, low enough to shoot over or
		# with an end to step out from
		if not cp.has("fast"):
			cp["fast"] = find_cover_fast(p, -nrm)
		if (cp["fast"] as Dictionary).is_empty():
			continue
		var s := d_me * 1.0 + absf(d_threat - prefer_range) * 0.6 + facing * 2.0
		if s < best_s:
			best_s = s
			best = cp
	return best


func claim(cp: Dictionary, who: Node) -> void:
	for p in points:
		if p["taken_by"] == who:
			p["taken_by"] = null
	if not cp.is_empty():
		cp["taken_by"] = who
