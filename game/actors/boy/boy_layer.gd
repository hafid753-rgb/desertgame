class_name BoyLayer
extends SkeletonModifier3D
## A layer over the clips that may be in force only in part (`share` 0..1).
##
## The engine's own `influence` does not do that for these layers
## (Skeleton3D::_process_modifiers, Godot 4.7.2). It blends from what a bone
## had before the LAST time the layer set it: of a layer that turns the hips
## five times, four turns stayed whole until it was switched off, and went in
## one step. And a bone that was set to what it already had keeps its mark: the
## next layer that is not in full force puts it back to that old pose, even one
## that is switched off. In the leap off his sword his whole trunk stood still
## for one step and his hand jumped by 12 cm. So `influence` stays 1 here, and
## the pose under the layer is remembered and blended with what it made of it.

## How much of the layer is seen.
var share := 1.0


## The bones it moves.
func _moves(_sk: Skeleton3D) -> Array:
	return []


## What it does to them.
func _layer(_dt: float) -> void:
	pass


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or share >= 1.0:
		_layer(dt)
		return
	var at := _moves(sk)
	var turned: Array[Quaternion] = []
	var stood: Array[Vector3] = []
	for b: int in at:
		turned.append(sk.get_bone_pose_rotation(b) if b >= 0 else Quaternion.IDENTITY)
		stood.append(sk.get_bone_pose_position(b) if b >= 0 else Vector3.ZERO)
	_layer(dt)
	for k in at.size():
		var b: int = at[k]
		if b < 0:
			continue
		sk.set_bone_pose_rotation(b, turned[k].slerp(sk.get_bone_pose_rotation(b), share).normalized())
		var p := sk.get_bone_pose_position(b)
		if p != stood[k]:
			sk.set_bone_pose_position(b, stood[k].lerp(p, share))
