class_name AglsClipMix
extends SkeletonModifier3D
## A weighted mix of clips written as the base pose (UE: what a BlendSpace
## player / evaluator outputs): sources [[Animation, time (s), weight], ...],
## local rotations blended by weight (normalized quaternion accumulation,
## hemisphere-aligned) and the Hips position lerped. Inactive with no
## sources; placed right after the blend stack (AglsMan.finish_stack), so
## warping, inertia, layering and IK all work on it.

var sources: Array = []
## Mesh-space rotation additives over the mix (UE ApplyMeshSpaceAdditive on
## an AAT_RotationOffsetMeshSpace sequence): [[Animation, time (s), reference
## time (s; RefPoseType ABPT_LocalAnimFrame), alpha], ...]. Per bone the
## additive is the clip's component-space rotation at `time` times the
## inverse of the one at the reference time; it is laid on the base's
## component-space rotation scaled by alpha (slerp from identity), children
## keep their own.
var ms_additives: Array = []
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
	if sk == null or (sources.is_empty() and ms_additives.is_empty()):
		return
	var hips := sk.find_bone("Hips")
	# the Root is the player's root motion track (AnimationMixer root_motion_track:
	# never posed by the clips; UE: bForceRootLock on these sequences)
	var root := sk.find_bone("Root")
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
			if e[0] >= 0 and bi != root:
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
	for ad in ms_additives:
		_apply_ms_additive(sk, ad[0], float(ad[1]), float(ad[2]), float(ad[3]))


## The clip's component-space rotations at time t (bones without a track
## keep the skeleton's current local rotation).
func _clip_globals(sk: Skeleton3D, a: Animation, t: float) -> Array[Quaternion]:
	var tm := _track_map(a, sk)
	var n := sk.get_bone_count()
	var g: Array[Quaternion] = []
	g.resize(n)
	for bi in _order(sk):
		var l := sk.get_bone_pose_rotation(bi)
		if tm.has(bi) and (tm[bi] as Array)[0] >= 0:
			l = a.rotation_track_interpolate((tm[bi] as Array)[0], clampf(t, 0.0, a.length))
		var p := sk.get_bone_parent(bi)
		g[bi] = (g[p] * l) if p >= 0 else l
	return g


var _bone_order: Array[int] = []
func _order(sk: Skeleton3D) -> Array[int]:
	if _bone_order.is_empty():
		var done := {}
		while _bone_order.size() < sk.get_bone_count():
			for i in sk.get_bone_count():
				var p := sk.get_bone_parent(i)
				if not done.has(i) and (p < 0 or done.has(p)):
					_bone_order.append(i)
					done[i] = true
	return _bone_order


var _ref_cache := {}
func _apply_ms_additive(sk: Skeleton3D, a: Animation, t: float, ref_t: float, alpha: float) -> void:
	if a == null or alpha <= 1e-4:
		return
	var key := [a, ref_t]
	if not _ref_cache.has(key):
		_ref_cache[key] = _clip_globals(sk, a, ref_t)
	var ref: Array[Quaternion] = _ref_cache[key]
	var cur := _clip_globals(sk, a, t)
	var order := _order(sk)
	var n := sk.get_bone_count()
	# the base's component-space rotations, then each bone offset in that space
	var base_g: Array[Quaternion] = []
	base_g.resize(n)
	for bi in order:
		var p := sk.get_bone_parent(bi)
		base_g[bi] = (base_g[p] * sk.get_bone_pose_rotation(bi)) if p >= 0 else sk.get_bone_pose_rotation(bi)
	var out_g: Array[Quaternion] = []
	out_g.resize(n)
	for bi in order:
		var d := (cur[bi] * ref[bi].inverse()).normalized()
		out_g[bi] = (Quaternion.IDENTITY.slerp(d, alpha) * base_g[bi]).normalized()
	for bi in order:
		var p := sk.get_bone_parent(bi)
		sk.set_bone_pose_rotation(bi, ((out_g[p].inverse() * out_g[bi]) if p >= 0 else out_g[bi]).normalized())
