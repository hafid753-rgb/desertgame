class_name BladeTracker
extends SkeletonModifier3D
## Runs LAST on the boy's skeleton, where the final pose (animation + IK)
## exists, every physics tick (the skeleton's modifiers run on the physics
## step, so sampling never depends on the rendered frame rate). It computes
##     P_world = T_skeleton * T_hand * T_weapon * P_local
## for the blade's base B and tip T, keeping the previous tick's for the
## sweep (BladeSweep) and a short history for the debug view.

var sword: Node3D           # the sword node, child of the hand attachment
var base_local := Vector3.ZERO
var tip_local := Vector3(0, 1, 0)
var b0 := Vector3.ZERO
var t0 := Vector3.ZERO
var b1 := Vector3.ZERO
var t1 := Vector3.ZERO
var valid := 0
var history: Array = []     # [[B, T], ...] newest last
var armed := false          # sweeping only while the attack is live
var exclude: Array = []
var _hits: Array = []
## First contact of the live blade with the world this swing (cleared when
## disarmed); "fresh" until the player has reacted to it.
var world_hit := {}
var _chest := Vector3.ZERO
var _hand := -1


## Contacts found since the last call (consumed).
func take_hits() -> Array:
	var h := _hits
	_hits = []
	return h


## Blade points from the sword's mesh bounds: the long axis is the blade,
## the tip at its far end, the base where the grip ends (~28 % from the
## pommel).
func calibrate(sword_node: Node3D) -> void:
	sword = sword_node
	var aabb := AABB()
	var first := true
	for mi in sword.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := sword.global_transform.affine_inverse() * m.global_transform
		var bb := xf * m.get_aabb()
		aabb = bb if first else aabb.merge(bb)
		first = false
	var ax := 1
	if aabb.size.x > aabb.size[ax]:
		ax = 0
	if aabb.size.z > aabb.size[ax]:
		ax = 2
	var lo := aabb.position
	var hi := aabb.end
	var centre := aabb.get_center()
	var a := centre
	var bpt := centre
	a[ax] = lo[ax]
	bpt[ax] = hi[ax]
	# which end is the tip: the thinner end of the blade is usually the far
	# one from the hand attachment origin
	if a.length() > bpt.length():
		var tmp := a
		a = bpt
		bpt = tmp
	base_local = a.lerp(bpt, 0.28)
	tip_local = bpt


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or sword == null or not sword.is_inside_tree():
		return
	# the skeleton can re-run its modifiers with no time elapsed (a forced
	# update): those are not new samples, and dividing by ~0 would invent
	# enormous blade speeds
	if _delta <= 1e-5:
		return
	var parent := sword.get_parent() as BoneAttachment3D
	var xf: Transform3D
	if parent:
		if _hand < 0 or sk.get_bone_name(_hand) != parent.bone_name:
			_hand = sk.find_bone(parent.bone_name)
		xf = sk.global_transform * sk.get_bone_global_pose(_hand) * sword.transform
	else:
		xf = sword.global_transform
	b0 = b1
	t0 = t1
	b1 = xf * base_local
	t1 = xf * tip_local
	_chest = sk.global_transform.origin + Vector3.UP * 1.1
	valid = mini(valid + 1, 2)
	history.append([b1, t1])
	if history.size() > 12:
		history.pop_front()
	if armed and valid >= 2:
		var space := sk.get_world_3d().direct_space_state
		_hits.append_array(BladeSweep.sweep(space, b0, t0, b1, t1, _delta, exclude, Combat.LAYER_WORLD))
		# the blade meeting the world (sand under a chop, a wall in the way):
		# the first contact of each live window, grip -> tip. A rising cut
		# that starts low scrapes the sand first (BoyBladeGround holds its
		# tip in it); that must not hide the wall it then strikes, so after
		# a ground contact the window still looks for a steep face
		if world_hit.is_empty():
			world_hit = _world_contact(space, _delta)
		elif world_hit.get("ground", false) and not world_hit.get("fresh", false):
			var c := _world_contact(space, _delta)
			if not c.is_empty() and not c["ground"]:
				world_hit = c
	elif not armed:
		world_hit = {}


## First world contact of the blade this tick: along the blade itself (a
## wall it is driven into) and along the tick's path of three points on it
## (s = 0.5, 0.75, 1: a chop coming down flat crosses the sand between two
## ticks without the blade's own line ever touching the surface).
func _world_contact(space: PhysicsDirectSpaceState3D, dt: float) -> Dictionary:
	# chest -> grip first: a lunge that carries the hands into a wall puts
	# the whole blade inside it, where no ray along the blade can see it
	var segs := [[_chest, b1, 0.3], [b1, t1, -1.0]]
	for sp in [1.0, 0.75, 0.5]:
		segs.append([b0.lerp(t0, sp), b1.lerp(t1, sp), sp])
	# every ray this tick: a face hit from behind (a ray starting inside the
	# sand meets its underside) is not a contact; a steep face beats the
	# ground (a rising cut whose tip is in the sand as it meets a wall
	# strikes the wall)
	var best := {}
	for seg in segs:
		var q := PhysicsRayQueryParameters3D.create(seg[0], seg[1], Combat.LAYER_WORLD)
		q.exclude = exclude
		var r := space.intersect_ray(q)
		if r.is_empty():
			continue
		var n: Vector3 = r["normal"]
		if n.dot((seg[1] as Vector3) - (seg[0] as Vector3)) > 0.0:
			continue
		var p: Vector3 = r["position"]
		var sv: float = seg[2]
		if sv < 0.0:
			sv = b1.distance_to(p) / maxf(b1.distance_to(t1), 1e-3)
		var v := (b1.lerp(t1, sv) - b0.lerp(t0, sv)) / maxf(dt, 1e-4)
		var ground := n.y > 0.55
		if not ground and not _stands_tall(space, p, n):
			# the edge of a low step or a ripple: the blade bites it as sand
			ground = true
			n = Vector3.UP
		var c := {"point": p, "normal": n, "s": sv, "v": v, "dir": (t1 - b1).normalized(), "fresh": true, "ground": ground}
		if not ground:
			return c
		if best.is_empty():
			best = c
	return best


## A wall rebounds the blade only if the face stands taller than a bite:
## probe the same face WALL_MIN above the contact.
const WALL_MIN := 0.15


func _stands_tall(space: PhysicsDirectSpaceState3D, p: Vector3, n: Vector3) -> bool:
	var flat := Vector3(n.x, 0.0, n.z)
	if flat.length() < 1e-3:
		return false
	flat = flat.normalized()
	var o := p + Vector3.UP * WALL_MIN + flat * 0.06
	var q := PhysicsRayQueryParameters3D.create(o, o - flat * 0.16, Combat.LAYER_WORLD)
	q.exclude = exclude
	return not space.intersect_ray(q).is_empty()


func ready_to_sweep() -> bool:
	return valid >= 2
