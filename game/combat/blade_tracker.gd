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
	valid = mini(valid + 1, 2)
	history.append([b1, t1])
	if history.size() > 12:
		history.pop_front()
	if armed and valid >= 2:
		_hits.append_array(BladeSweep.sweep(sk.get_world_3d().direct_space_state, b0, t0, b1, t1, _delta, exclude, Combat.LAYER_WORLD))


func ready_to_sweep() -> bool:
	return valid >= 2
