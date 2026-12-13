class_name AglsPBIK
extends RefCounted
## Full Body IK (UE's PBIK node, "Full Body IK" in Control Rig) as AGLS's
## rigs use it (CMC_HandsIK_Global: Iterations 10, SubIterations 0,
## MaxAngle 30, OverRelaxation 1.3, MassMultiplier 1, PrePullRoot alphas 1,
## effectors with PositionAlpha / RotationAlpha / StrengthAlpha /
## PullChainAlpha 1, root Pelvis). An algorithm port of the solver's
## structure (bodies per bone, mass from bone length, pre-pull of the root
## toward the effectors, pull of each effector's chain, then iterations of
## effector pins and parent-child joint constraints with over-relaxation and
## a per-iteration rotation cap), not a copy of Epic's code; numbers will not
## match UE bit for bit.
##
## Works on skeleton-space global transforms of the bones from the root to
## each effector; returns the solved global transforms (bone -> Transform3D).

var iterations := 10
var max_angle := deg_to_rad(30.0)
var over_relaxation := 1.3
var mass_multiplier := 1.0
var pre_pull_root := 1.0

var _bones: PackedInt32Array = []   # solver bones, parents first
var _parent := {}                   # bone -> solver parent (or -1)
var _children := {}                 # bone -> [solver children]
var _len := {}                      # bone -> length to its first solver child


## Builds the body set: every bone on the path from `root` to each effector.
func setup(sk: Skeleton3D, root: int, effector_bones: Array) -> void:
	var set := {root: true}
	for e in effector_bones:
		var b: int = e
		while b >= 0 and b != root:
			set[b] = true
			b = sk.get_bone_parent(b)
	_bones = PackedInt32Array()
	for i in sk.get_bone_count():
		if set.has(i):
			_bones.append(i)
	_parent.clear()
	_children.clear()
	for b in _bones:
		var p := sk.get_bone_parent(b)
		_parent[b] = p if set.has(p) and b != root else -1
		_children[b] = []
	for b in _bones:
		if _parent[b] >= 0:
			(_children[_parent[b]] as Array).append(b)


## g: bone -> global Transform3D (input pose). effectors: [[bone, Transform3D
## goal, position alpha, rotation alpha]]. Returns bone -> solved Transform3D.
func solve(g: Dictionary, effectors: Array) -> Dictionary:
	var pos := {}
	var rot := {}
	var inv_m := {}
	for b in _bones:
		pos[b] = (g[b] as Transform3D).origin
		rot[b] = (g[b] as Transform3D).basis.get_rotation_quaternion()
	for b in _bones:
		var l := 0.0
		for c in _children[b]:
			l = maxf(l, (pos[c] as Vector3).distance_to(pos[b]))
		_len[b] = l
		inv_m[b] = 1.0 / maxf(l * 100.0 * mass_multiplier, 1.0)
	# rest offsets of each child in its parent's frame (the input pose's)
	var off := {}
	for b in _bones:
		if _parent[b] >= 0:
			var p: int = _parent[b]
			off[b] = (rot[p] as Quaternion).inverse() * ((pos[b] as Vector3) - (pos[p] as Vector3))
	var root: int = _bones[0]
	# pre-pull: the root moves by the mean of the effectors' position deltas
	if pre_pull_root > 0.0 and not effectors.is_empty():
		var mean := Vector3.ZERO
		for e in effectors:
			mean += ((e[1] as Transform3D).origin - (pos[e[0]] as Vector3)) * float(e[2])
		mean /= effectors.size()
		for b in _bones:
			pos[b] = (pos[b] as Vector3) + mean * pre_pull_root
	var rest_len := {}
	for b in _bones:
		if _parent[b] >= 0:
			rest_len[b] = (pos[b] as Vector3).distance_to(pos[_parent[b]])
	var pinned := {}
	for e in effectors:
		pinned[e[0]] = e
	var start_pos := pos.duplicate()
	var start_rot := rot.duplicate()
	for _it in iterations:
		# effector pins (StrengthAlpha / PositionAlpha 1: pinned outright)
		for e in effectors:
			pos[e[0]] = (pos[e[0]] as Vector3).lerp((e[1] as Transform3D).origin, clampf(float(e[2]), 0.0, 1.0))
		# joint constraints as position-based distance constraints, leaves to
		# root then root to leaves, the correction split by inverse mass
		# (pinned effectors are immovable), over-relaxed
		for pass_i in 2:
			for j in _bones.size():
				var b: int = _bones[_bones.size() - 1 - j] if pass_i == 0 else _bones[j]
				var p: int = _parent[b]
				if p < 0:
					continue
				var d: Vector3 = (pos[b] as Vector3) - (pos[p] as Vector3)
				var l := d.length()
				if l < 1e-6:
					continue
				var wb: float = 0.0 if pinned.has(b) else inv_m[b]
				var wp: float = 0.0 if pinned.has(p) else inv_m[p]
				if wb + wp <= 0.0:
					continue
				var c := (l - float(rest_len[b])) / (wb + wp) * over_relaxation
				var n := d / l
				pos[b] = (pos[b] as Vector3) - n * c * wb
				pos[p] = (pos[p] as Vector3) + n * c * wp
	# rotations: each bone turned by the swing taking its input direction (to
	# its first solver child) onto the solved one, capped at max_angle per
	# iteration in total; effectors take their goal rotation
	# rotations root to leaves, each bone aimed from where FK puts it (its
	# parent's turned offset) at its children's solved positions, so the
	# reconstruction errors don't add up along a chain
	var fk := {}
	for b in _bones:
		var pb: int = _parent[b]
		if pb >= 0:
			fk[b] = (fk[pb] as Vector3) + ((rot[pb] as Quaternion) * (g_rel(start_rot[pb], start_pos[b], start_pos[pb])))
		else:
			fk[b] = pos[b]
		var kids: Array = _children[b]
		if not kids.is_empty():
			# the rotation that best carries every solver child's input offset
			# onto its solved one (iterated mean swing; exact for one child)
			var r := Quaternion.IDENTITY
			for _k in 4:
				var axis_sum := Vector3.ZERO
				var wsum := 0.0
				for c in kids:
					var from: Vector3 = r * ((start_pos[c] as Vector3) - (start_pos[b] as Vector3))
					var to: Vector3 = (pos[c] as Vector3) - (fk[b] as Vector3)
					if from.length() < 1e-6 or to.length() < 1e-6:
						continue
					var ax := from.cross(to)
					if ax.length() > 1e-9:
						axis_sum += ax.normalized() * from.angle_to(to)
					wsum += 1.0
				if wsum <= 0.0 or axis_sum.length() < 1e-7:
					break
				var mean := axis_sum / wsum
				r = (Quaternion(mean.normalized(), minf(mean.length(), max_angle * iterations)) * r).normalized()
			rot[b] = (r * (rot[b] as Quaternion)).normalized()
		if pinned.has(b):
			var e: Array = pinned[b]
			rot[b] = (rot[b] as Quaternion).slerp((e[1] as Transform3D).basis.get_rotation_quaternion(), clampf(float(e[3]), 0.0, 1.0))
	var out := {}
	for b in _bones:
		out[b] = Transform3D(Basis(rot[b] as Quaternion), fk[b])
	return out


## A child's offset in its parent's frame (input pose).
static func g_rel(parent_rot: Quaternion, child_pos: Vector3, parent_pos: Vector3) -> Vector3:
	return parent_rot.inverse() * (child_pos - parent_pos)
