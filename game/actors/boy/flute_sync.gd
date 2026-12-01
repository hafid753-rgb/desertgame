class_name FluteSync
extends SkeletonModifier3D
## Runs LAST on the boy's skeleton (after the hip drop and the arm IK), where
## the final pose exists: it lays the flute from the lips through the middle
## of both closed hands, so the instrument is always in his hands and at his
## mouth whatever the IK settled on.

var flute_rig: Node   # BoyFlute
var _ids := {}


func _bone(sk: Skeleton3D, n: String) -> Transform3D:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return sk.global_transform * sk.get_bone_global_pose(_ids[n])


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or flute_rig == null:
		return
	var fr = flute_rig
	var head := _bone(sk, "Head")
	var hb := head.basis.orthonormalized()
	var f: Vector3 = (hb * fr._f_axis).normalized()
	var u: Vector3 = (hb * fr._u_axis).normalized()
	var mouth: Vector3 = head.origin + u * 0.05 + f * 0.115
	var fists: Array[Vector3] = []
	for n in ["LeftHand", "RightHand"]:
		var h := _bone(sk, n)
		# the middle of the closed hand: along the hand bone, a little toward the palm
		fists.append(h.origin + h.basis.orthonormalized().y * 0.055)
	var mid := (fists[0] + fists[1]) * 0.5
	var d := (mid - mouth).normalized()
	if d.length() < 0.5:
		return
	var x := d.cross(f).normalized()
	if x.length() < 0.1:
		x = d.cross(Vector3.UP).normalized()
	var fl: Node3D = fr.flute
	fl.global_transform = Transform3D(Basis(x, d, x.cross(d)), mouth + d * fr.LENGTH * 0.5)
