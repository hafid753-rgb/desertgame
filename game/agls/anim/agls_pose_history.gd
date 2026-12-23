class_name AglsPoseHistory
extends RefCounted
## The pose channels of the motion matching query (UE PoseSearch pose
## history): bone positions, velocities and orientations of the output pose
## in the root's frame (Godot body space: the model node, -Z forward, m).
## UE bone names map to the humanoid profile. Orientation channels (heading,
## bone_rot) read the UE bone's axes: Godot's retarget carries global pose
## deltas over rest, so UE axes(t) = R_godot(t) * R_godot_rest^-1 * UE rest
## axes (runtime.json ue_rest, from the AGLS skeleton).

const MAP := {"foot_l": "LeftFoot", "foot_r": "RightFoot", "pelvis": "Hips",
	"hand_l": "LeftHand", "hand_r": "RightHand"}

var data: AglsMMData           # whose schemas ask (the player's if not set)
var _prev := {}
var _local_axes := {}     # ue bone -> [Vector3 x3] in the Godot bone's rest frame
var pose := {"pos": {}, "vel": {}, "axes": {}}


## `to_body` maps skeleton space to body space (model.global_transform^-1 * skel.global_transform).
func update(dt: float, sk: Skeleton3D, to_body: Transform3D) -> Dictionary:
	var ps := {"root": Vector3.ZERO}
	var vs := {}
	var ax := {}
	var rest: Dictionary = (data if data else AglsMMData.get_data()).runtime.get("ue_rest", {})
	for ue in MAP:
		var bi := sk.find_bone(MAP[ue])
		if bi < 0:
			continue
		var g := to_body * global_pose(sk, bi)
		ps[ue] = g.origin
		if _prev.has(ue) and dt > 0.0:
			vs[ue] = (g.origin - _prev[ue]) / dt
		else:
			vs[ue] = Vector3.ZERO
		_prev[ue] = g.origin
		if rest.has(ue):
			if not _local_axes.has(ue):
				var r := (to_body.basis * AglsLibrary.ue_rest(MAP[ue]).basis).orthonormalized()
				var la := []
				for a in rest[ue]:
					la.append(r.inverse() * Vector3(a[0], a[1], a[2]))
				_local_axes[ue] = la
			var gb := g.basis.orthonormalized()
			ax[ue] = [gb * _local_axes[ue][0], gb * _local_axes[ue][1], gb * _local_axes[ue][2]]
	pose = {"pos": ps, "vel": vs, "axes": ax}
	return pose


## Global (skeleton-space) pose composed from the local poses: valid whenever
## the local poses are (the cached global pose may be stale mid-frame).
static func global_pose(sk: Skeleton3D, bi: int) -> Transform3D:
	var t := Transform3D(Basis(sk.get_bone_pose_rotation(bi)).scaled(sk.get_bone_pose_scale(bi)), sk.get_bone_pose_position(bi))
	var p := sk.get_bone_parent(bi)
	while p >= 0:
		t = Transform3D(Basis(sk.get_bone_pose_rotation(p)).scaled(sk.get_bone_pose_scale(p)), sk.get_bone_pose_position(p)) * t
		p = sk.get_bone_parent(p)
	return t


func reset() -> void:
	_prev.clear()
