class_name PoseFade
extends SkeletonModifier3D
## Fades a group of modifiers in and out without popping. A pair: a SNAPSHOT
## node placed before the group copies the pose as it stands there, the BLEND
## node after it eases from that copy to the group's result by `weight`.
##
## Why not SkeletonModifier3D.influence: in this Godot (4.7) a partial
## influence blends against the pose from before ALL modifiers, so fading a
## late layer also strips the earlier ones (BoyInertia's offsets) for as long
## as it is partial, and they come back the frame the layer is switched off.

enum Mode { SNAPSHOT, BLEND }

var mode := Mode.SNAPSHOT
var partner: PoseFade             # the BLEND node keeps the SNAPSHOT's copy
var weight := 1.0                 # BLEND: 0 = the group off, 1 = fully on
var _rot: Array[Quaternion] = []
var _pos: PackedVector3Array = []


static func bracket(sk: Skeleton3D, first: Node, last: Node) -> PoseFade:
	var snap := PoseFade.new()
	snap.mode = Mode.SNAPSHOT
	snap.name = "FadeSnap_" + first.name
	var blend := PoseFade.new()
	blend.mode = Mode.BLEND
	blend.partner = snap
	blend.name = "FadeBlend_" + last.name
	sk.add_child(snap)
	sk.move_child(snap, first.get_index())
	sk.add_child(blend)
	sk.move_child(blend, last.get_index() + 1)
	return blend


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var n := sk.get_bone_count()
	if mode == Mode.SNAPSHOT:
		_rot.resize(n)
		_pos.resize(n)
		for i in n:
			_rot[i] = sk.get_bone_pose_rotation(i)
			_pos[i] = sk.get_bone_pose_position(i)
		return
	if partner == null or partner._rot.size() != n or weight >= 0.9999:
		return
	var w := clampf(weight, 0.0, 1.0)
	for i in n:
		var r := sk.get_bone_pose_rotation(i)
		var p := sk.get_bone_pose_position(i)
		var r0: Quaternion = partner._rot[i]
		var p0: Vector3 = partner._pos[i]
		if r != r0:
			sk.set_bone_pose_rotation(i, r0.slerp(r, w))
		if p != p0:
			sk.set_bone_pose_position(i, p0.lerp(p, w))
