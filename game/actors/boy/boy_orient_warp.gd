class_name BoyOrientWarp
extends SkeletonModifier3D
## Orientation warping (UE5's Orientation Warping, after Bungie's and
## Naughty Dog's directional locomotion): locked on, he faces the target but
## moves any way. The clip set has forward gaits and side steps (and the
## forward walk plays backward for a retreat); BoyModel._gait picks the clip
## nearest the travel direction and leaves a residual angle delta (|delta| <=
## ~50 deg). Here the legs take up the residual: the pelvis turns by delta
## about the vertical, so the clip's feet step along the real travel, and the
## spine turns back by -delta over its three joints (0.45 / 0.35 / 0.20), so
## the chest, the arms and the sword stay square to the target. Runs FIRST,
## before BoyInertia, so a clip switch (the residual jumps by ~90 deg) is
## carried by the same inertialized transition as the clip itself.

const SPINE_SHARE := [["Spine", 0.45], ["Chest", 0.35], ["UpperChest", 0.20]]

## Residual (rad, + = travel to his right of where he faces), set by BoyModel.
var delta := 0.0
var model: Node3D
var _ids := {}


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or absf(delta) < 1e-4:
		return
	if _ids.is_empty():
		for n in ["Hips", "Spine", "Chest", "UpperChest"]:
			_ids[n] = sk.find_bone(n)
	# world up in the skeleton's frame; a turn toward his right is clockwise
	# seen from above (negative about +Y)
	var up := (sk.global_basis.inverse() * Vector3.UP).normalized()
	_turn(sk, _ids["Hips"], up, -delta)
	for s in SPINE_SHARE:
		_turn(sk, _ids[s[0]], up, delta * float(s[1]))


## Rotate bone i about the skeleton-space axis (a global turn).
static func _turn(sk: Skeleton3D, i: int, axis: Vector3, angle: float) -> void:
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i, (pg.inverse() * Quaternion(axis, angle) * g).normalized())
