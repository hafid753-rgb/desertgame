class_name AglsPBIK
extends RefCounted
## Full Body IK (UE's PBIK node, "Full Body IK" in Control Rig) as AGLS's
## rigs use it (CMC_HandsIK_Global: Iterations 10, SubIterations 0;
## ALS_CrawlingFullBodyIK: Iterations 15, SubIterations 2; both MaxAngle 30,
## OverRelaxation 1.3, MassMultiplier 1, RootBehavior PrePull).
##
## PBIK's model (Epic's plugin, after Müller et al. 2020, "Detailed Rigid
## Body Simulation with Extended Position Based Dynamics", which its source
## cites): one rigid body per bone between the root and the effectors, with a
## position and a rotation, mass from the bone's length; ball joints pin each
## child's bone point to its parent body; effectors pin a body's bone point
## (and rotation) to the goal. Each iteration solves the joints, then the
## effector pins, as XPBD positional constraints between rigid bodies (a
## correction is split between translation and rotation by the bodies'
## generalised inverse masses), over-relaxed, each rotation step capped at
## MaxAngle. The root is pre-pulled by the strength-weighted mean of the
## effectors' deltas; then each effector's chain (ChainDepth bodies up, 0 =
## to the root) is pulled toward its goal, each body by its fraction of the
## distance along the chain from the root (PullChainAlpha 1), the pulls on a
## body averaged. A pinned effector (StrengthAlpha 1) is immovable to its
## joint (its inverse mass scales by 1 - strength). Bones are rebuilt from
## the bodies root to leaves (each child at its parent's joint point: no
## stretch). Not ported: bone settings (none set in AGLS), stretch. An
## algorithm port, not Epic's code; numbers will not match UE bit for bit.
##
## Works on skeleton-space global transforms of the bones from the root to
## each effector; returns the solved global transforms (bone -> Transform3D).

var iterations := 10
var sub_iterations := 0             # extra joint passes per iteration
var max_angle := deg_to_rad(30.0)
var over_relaxation := 1.3
var mass_multiplier := 1.0
var pre_pull_root := 1.0

var _bones: PackedInt32Array = []   # solver bones, parents first
var _parent := {}                   # bone -> solver parent (or -1)
var _children := {}                 # bone -> [solver children]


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


# body state (per solve)
var _c := {}        # bone -> body centre (Vector3)
var _q := {}        # bone -> body rotation (Quaternion)
var _im := {}       # bone -> inverse mass
var _ii := {}       # bone -> inverse inertia (isotropic)


func _rotate(b: int, w: Vector3) -> void:
	# q += 0.5 * (w, 0) * q, the step capped at MaxAngle
	var a := w.length()
	if a < 1e-9:
		return
	if a > max_angle:
		w *= max_angle / a
	var dq := Quaternion(w.x, w.y, w.z, 0.0) * (_q[b] as Quaternion)
	var q: Quaternion = _q[b]
	_q[b] = Quaternion(q.x + 0.5 * dq.x, q.y + 0.5 * dq.y, q.z + 0.5 * dq.z, q.w + 0.5 * dq.w).normalized()


## Generalised inverse mass of a body for a correction along n at lever r.
func _w(b: int, r: Vector3, n: Vector3) -> float:
	var rn := r.cross(n)
	return float(_im[b]) + rn.length_squared() * float(_ii[b])


## Applies impulse p at lever r (from the body's centre) to body b.
func _impulse(b: int, r: Vector3, p: Vector3) -> void:
	_c[b] = (_c[b] as Vector3) + p * float(_im[b])
	_rotate(b, r.cross(p) * float(_ii[b]))


## g: bone -> global Transform3D (input pose). effectors: [[bone, Transform3D
## goal, position alpha, rotation alpha(, strength alpha)]]. Position /
## rotation alpha blend the goal from the input pose to the target; strength
## alpha (default 1) is how hard the effector pulls: 0 leaves the bone free
## (UE FPBIKEffector StrengthAlpha); chain depth (default 0: to the root).
## Returns bone -> solved Transform3D.
func solve(g: Dictionary, effectors: Array) -> Dictionary:
	_c.clear()
	_q.clear()
	_im.clear()
	_ii.clear()
	var p_in := {}
	var off_self := {}      # bone point in its own body's frame
	var off_par := {}       # child bone point in its parent body's frame
	for b in _bones:
		p_in[b] = (g[b] as Transform3D).origin
		_q[b] = (g[b] as Transform3D).basis.get_rotation_quaternion()
	for b in _bones:
		var kids: Array = _children[b]
		var end: Vector3 = p_in[b]
		var l := 0.0
		if not kids.is_empty():
			end = Vector3.ZERO
			for c in kids:
				end += p_in[c]
				l = maxf(l, (p_in[c] as Vector3).distance_to(p_in[b]))
			end /= kids.size()
		_c[b] = ((p_in[b] as Vector3) + end) * 0.5
		var m := maxf(l * 100.0, 1.0) * mass_multiplier
		_im[b] = 1.0 / m
		_ii[b] = 1.0 / (m * maxf(l * l, 0.01) / 12.0)
	for b in _bones:
		off_self[b] = (_q[b] as Quaternion).inverse() * ((p_in[b] as Vector3) - (_c[b] as Vector3))
		var pb: int = _parent[b]
		if pb >= 0:
			off_par[b] = (_q[pb] as Quaternion).inverse() * ((p_in[b] as Vector3) - (_c[pb] as Vector3))
	# goals (position / rotation blended from the input by their alphas)
	var goals := []
	for e in effectors:
		var b: int = e[0]
		var gt: Transform3D = e[1]
		goals.append([b, (p_in[b] as Vector3).lerp(gt.origin, clampf(float(e[2]), 0.0, 1.0)),
			(_q[b] as Quaternion).slerp(gt.basis.get_rotation_quaternion(), clampf(float(e[3]), 0.0, 1.0)),
			clampf(float(e[4]) if e.size() > 4 else 1.0, 0.0, 1.0), int(e[5]) if e.size() > 5 else 0])
	# pre-pull: the root body by the strength-weighted mean of the deltas
	var root: int = _bones[0]
	if pre_pull_root > 0.0 and not goals.is_empty():
		var mean := Vector3.ZERO
		var ws := 0.0
		for gl in goals:
			mean += ((gl[1] as Vector3) - (p_in[gl[0]] as Vector3)) * float(gl[3])
			ws += float(gl[3])
		if ws > 1e-6:
			_c[root] = (_c[root] as Vector3) + mean / ws * pre_pull_root
	# pull chains
	var pull := {}
	for gl in goals:
		var s: float = gl[3]
		if s <= 1e-4:
			continue
		var chain := []
		var x: int = gl[0]
		while x >= 0:
			chain.append(x)
			if int(gl[4]) > 0 and chain.size() >= int(gl[4]):
				break
			x = _parent[x]
		var total := 0.0
		for i in range(chain.size() - 1):
			total += (p_in[chain[i]] as Vector3).distance_to(p_in[chain[i + 1]])
		if total < 1e-6:
			continue
		var delta: Vector3 = (gl[1] as Vector3) - (p_in[gl[0]] as Vector3)
		var from_top := 0.0
		for i in range(chain.size() - 1, -1, -1):
			if i < chain.size() - 1:
				from_top += (p_in[chain[i]] as Vector3).distance_to(p_in[chain[i + 1]])
			var b: int = chain[i]
			if b == root:
				continue
			var acc: Array = pull.get(b, [Vector3.ZERO, 0])
			acc[0] += delta * (from_top / total) * s
			acc[1] += 1
			pull[b] = acc
	for b in pull:
		_c[b] = (_c[b] as Vector3) + (pull[b][0] as Vector3) / float(pull[b][1])
	# pinned effectors hold against their joints
	for gl in goals:
		_im[gl[0]] = float(_im[gl[0]]) * (1.0 - float(gl[3]))
		_ii[gl[0]] = float(_ii[gl[0]]) * (1.0 - float(gl[3]))
	for _it in iterations:
		for si in 2 * (1 + sub_iterations):
			# joints root to leaves, then leaves to root
			for j in _bones.size():
				var b: int = _bones[j] if si % 2 == 0 else _bones[_bones.size() - 1 - j]
				var pa: int = _parent[b]
				if pa < 0:
					continue
				var ra := (_q[pa] as Quaternion) * (off_par[b] as Vector3)
				var rb := (_q[b] as Quaternion) * (off_self[b] as Vector3)
				var corr := ((_c[b] as Vector3) + rb) - ((_c[pa] as Vector3) + ra)
				var cl := corr.length()
				if cl < 1e-7:
					continue
				var n := corr / cl
				var wsum := _w(pa, ra, n) + _w(b, rb, n)
				if wsum < 1e-9:
					continue
				var imp := corr / wsum * over_relaxation
				_impulse(pa, ra, imp)
				_impulse(b, rb, -imp)
		for gl in goals:
			var b: int = gl[0]
			var s: float = gl[3]
			if s <= 1e-4:
				continue
			# the body's rotation and bone point onto the goal, by strength
			_q[b] = (_q[b] as Quaternion).slerp(gl[2], s)
			var r := (_q[b] as Quaternion) * (off_self[b] as Vector3)
			_c[b] = (_c[b] as Vector3).lerp((gl[1] as Vector3) - r, s)
	# bones from the bodies, root to leaves: rotation = the body's, position
	# = the parent body's joint point
	var out := {}
	for b in _bones:
		var pa: int = _parent[b]
		var p: Vector3
		if pa < 0:
			p = (_c[b] as Vector3) + (_q[b] as Quaternion) * (off_self[b] as Vector3)
		else:
			# from the parent bone's solved point (no stretch)
			p = (out[pa] as Transform3D).origin + (_q[pa] as Quaternion) * ((off_par[b] as Vector3) - (off_self[pa] as Vector3))
		out[b] = Transform3D(Basis(_q[b] as Quaternion), p)
	return out


## A child's offset in its parent's frame (input pose).
static func g_rel(parent_rot: Quaternion, child_pos: Vector3, parent_pos: Vector3) -> Vector3:
	return parent_rot.inverse() * (child_pos - parent_pos)
