class_name AglsClipMix
extends SkeletonModifier3D
## A weighted mix of clips written as the base pose (UE: what a BlendSpace
## player / evaluator outputs): sources [[Animation, time (s), weight], ...],
## local rotations blended by weight (normalized quaternion accumulation,
## hemisphere-aligned) and the Hips position lerped. Inactive with no
## sources; placed right after the blend stack (AglsMan.finish_stack), so
## warping, inertia, layering and IK all work on it.

var sources: Array = []
var _tracks := {}      # Animation -> {bone index: [rot track, pos track]}


func _track_map(a: Animation, sk: Skeleton3D) -> Dictionary:
	if _tracks.has(a):
		return _tracks[a]
	var m := {}
	for i in a.get_track_count():
		var bi := sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
		if bi < 0:
			continue
		var e: Array = m.get(bi, [-1, -1])
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				e[0] = i
			Animation.TYPE_POSITION_3D:
				e[1] = i
		m[bi] = e
	_tracks[a] = m
	return m


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or sources.is_empty():
		return
	var hips := sk.find_bone("Hips")
	var n := sk.get_bone_count()
	var acc: Array[Quaternion] = []
	acc.resize(n)
	var wsum := PackedFloat32Array()
	wsum.resize(n)
	var hip_p := Vector3.ZERO
	var hip_w := 0.0
	for s in sources:
		var a: Animation = s[0]
		var w: float = s[2]
		if a == null or w <= 1e-5:
			continue
		var t := clampf(float(s[1]), 0.0, a.length)
		var tm := _track_map(a, sk)
		for bi in tm:
			var e: Array = tm[bi]
			if e[0] >= 0:
				var q := a.rotation_track_interpolate(e[0], t)
				if wsum[bi] > 0.0 and acc[bi].dot(q) < 0.0:
					q = -q
				acc[bi] = (acc[bi] if wsum[bi] > 0.0 else Quaternion(0, 0, 0, 0)) + q * w
				wsum[bi] += w
			if bi == hips and e[1] >= 0:
				hip_p += a.position_track_interpolate(e[1], t) * sk.motion_scale * w
				hip_w += w
	for bi in n:
		if wsum[bi] > 0.0:
			sk.set_bone_pose_rotation(bi, acc[bi].normalized())
	if hip_w > 0.0:
		sk.set_bone_pose_position(hips, hip_p / hip_w)
