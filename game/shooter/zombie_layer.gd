class_name ZombieLayer
extends SkeletonModifier3D
## What AGLS's zombie AnimBP lays over its matching (its compiled graph read by
## tools/agls/study/cdo_tree.py, its functions by kismet.py):
##  - ActionsAfterMotionMatch: near the enemy the attack loop, standing still
##    with the whole body, on the move from the waist up (mask AttackSequence,
##    65 %) with 45 % of it as a mesh-space additive; a single strike's montage
##    plays in that slot; Z_SpineLooking_Sweep turns the spine to the enemy by
##    the clips' Enable_SpineRotation;
##  - ApplyAddtivePosture: a frame of Z_PosturesVariations_Poses less Z_N_Pose,
##    each zombie its own, without the legs on the move; a jiggle when it
##    notices someone;
##  - ApplyHitReactionLayer: the small hits, by where the round came in;
##  - LookAt on neck_01 and head, at most 44 deg, each by half its alpha.
## Runs after the blend stack and the inertialization, before Foot Placement.

const FPS := 30.0
const LOOP := "Z_Attacking_IdleAttacksLoop_01"
const N_POSE := "Z_N_Pose"
const SWEEP := "Z_SpineLooking_Sweep"
const POSTURES := "Z_PosturesVariations_Poses"
const JIGGLE := "MM_Zombie_RandomJiggle_01"
const SIMPLE_RATIO := 0.65                           # AttackSimpleRatio
const SPINE := {"Spine": 0.6, "Chest": 0.6}          # blend mask AttackSequence: all above it 1
const NO_LEGS := {"Hips": 0.25, "LeftUpperLeg": 0.1, "RightUpperLeg": 0.1}      # AdditivePostureNoLegs: the lower legs 0
const LOOK_CLAMP := 44.0
const LOOK_SHARE := 0.5
## Z-Hit_Reaction_Locomotion_Forward / _Backward: [clip, left/right, up/down]
const HITS_FRONT := [["FR_Arm", -1, 1], ["FL_Arm", 1, 1], ["FU_Head", 0, 1], ["FD_Body", 0, 0], ["FD_Body", 0, -1], ["FR_Leg", -1, -1], ["FL_Leg", 1, -1]]
const HITS_BACK := [["BR_Arm", -1, 1], ["BL_Arm", 1, 1], ["BU_Head", 0, 1], ["BU_Head", 0, 0], ["FR_Leg", -1, -1], ["FL_Leg", 1, -1]]
const HIT_NONE := "Z-Hit_Reaction_None"

var core: AglsZombieCore
var data: AglsMMData
var stack: AglsBlendStack
## Set by the owner
var near := 0.0                  # NearEnemyAttackingAlpha
var speed := 0.0                 # m/s
var crawling := false
var look_at_point := Vector3.INF
var look_alpha := 0.0            # LookAtEnemyAlpha
var enemy_side := 0.5            # LookingSweepTime: 0 the enemy on one hand, 1 on the other
var posture := 0                 # AddtivePostureFrameIndex (0: none)
var posture_strength := 0.6
var jiggle := 0.0

var strike := ""                 # the single strike's montage in the attack slot
var strike_t := 0.0
var loop_t := 0.0
var attack := 0.0                # the attack pose's weight, smoothed
var _strike_rate := 1.0
var _strike_w := 0.0
var _idle := 0.0
var _posture_legs := 0.0
var _posture_w := 0.0
var _jig := 0.0
var _jig_t := 0.0
var _hits: Array = []            # [front, x, y, t, weight]
var _look := 0.0

var _n := 0
var _parent := PackedInt32Array()
var _ids := {}
var _mask := PackedFloat32Array()        # AttackSequence
var _legless := PackedFloat32Array()     # AdditivePostureNoLegs
var _ref := {}                           # clip:frame -> its mesh-space rotations
var _axis := {}                          # neck / head: the UE bone's Y axis in the Godot bone


func setup(sk: Skeleton3D) -> void:
	_n = sk.get_bone_count()
	_parent.resize(_n)
	_mask.resize(_n)
	_legless.resize(_n)
	for i in _n:
		_parent[i] = sk.get_bone_parent(i)
		_ids[sk.get_bone_name(i)] = i
	for i in _n:
		var nm := sk.get_bone_name(i)
		var up := _under(i, "Spine")
		_mask[i] = float(SPINE.get(nm, 1.0 if up else 0.0))
		_legless[i] = float(NO_LEGS.get(nm, 1.0 if up else 0.0))
	var rest: Dictionary = data.runtime.get("ue_rest", {})
	for p in [["Neck", "neck_01"], ["Head", "head"]]:
		if rest.has(p[1]):
			# the exported axes are in the body's space (-Z forward), the skeleton's rest faces +Z
			var y: Array = rest[p[1]][1]
			_axis[p[0]] = AglsLibrary.ue_rest(p[0]).basis.orthonormalized().inverse() * (Vector3(-float(y[0]), float(y[1]), -float(y[2])))


func _under(b: int, name_: String) -> bool:
	while b >= 0:
		if b == int(_ids.get(name_, -2)):
			return true
		b = _parent[b]
	return false


## A strike (ZAM_Attacking_*): blends in and out over 0.2 s.
func play_strike(clip: String, rate: float) -> void:
	strike = clip
	strike_t = 0.0
	_strike_rate = rate


func stop_strike() -> void:
	if strike != "":
		strike_t = maxf(strike_t, _length(strike) - 0.2 * _strike_rate)


func hit(front: bool, x: float, y: float) -> void:
	_hits.append([front, clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0), 0.0, 0.0])
	if _hits.size() > 3:
		_hits.pop_front()


func _length(clip: String) -> float:
	return float(data.clip(clip).get("length", 0.0))


## A clip's own curve in the attack slot (the strike over the loop).
func slot_curve(name_: String) -> float:
	return lerpf(data.curve(LOOP, name_, loop_t), data.curve(strike, name_, strike_t) if strike != "" else 0.0, _strike_w)


func _tick(dt: float) -> void:
	loop_t = fmod(loop_t + dt, maxf(_length(LOOP), 0.1))
	if strike != "":
		strike_t += dt * _strike_rate
		var left := (_length(strike) - strike_t) / _strike_rate
		_strike_w = clampf(minf(strike_t / _strike_rate, left) / 0.2, 0.0, 1.0)
		if left <= 0.0:
			strike = ""
			_strike_w = 0.0
	# AttackingBlendAlpha (interp 8), AttackingIdleWeight by speed (6 up, 10 down)
	var want := 1.0 if strike != "" else near
	attack = _interp(attack, want, dt, 8.0)
	var still := clampf(remap(speed, 0.05, 0.15, 1.0, 0.0), 0.0, 1.0) if not crawling else 0.0
	_idle = _interp(_idle, still, dt, 6.0 if still > _idle else 10.0)
	var moving := clampf(remap(speed, 0.2, 1.0, 0.0, 1.0), 0.0, 1.0)
	_posture_legs = _interp(_posture_legs, moving, dt, 8.0 if moving > _posture_legs else 4.0)
	_posture_w = _interp(_posture_w, posture_strength if posture > 0 and strike == "" and not crawling and core.montage.is_empty() else 0.0, dt, 10.0)
	_jig = _interp(_jig, jiggle * 0.5, dt, 10.0 if jiggle > 0.5 else 8.0)
	_jig_t = fmod(_jig_t + dt, maxf(_length(JIGGLE), 0.1))
	_look = _interp(_look, look_alpha if core.montage.is_empty() else 0.0, dt, 10.0)
	for i in range(_hits.size() - 1, -1, -1):
		var h: Array = _hits[i]
		h[3] = float(h[3]) + dt
		var t := float(h[3])
		h[4] = clampf(minf(t / 0.05, (0.70 - t) / 0.20), 0.0, 1.0)
		if t >= 0.70:
			_hits.remove_at(i)


## UE FInterpTo
static func _interp(a: float, b: float, dt: float, k: float) -> float:
	return b if absf(b - a) < 1e-4 else a + (b - a) * clampf(dt * k, 0.0, 1.0)


# --- poses: arrays of rotations by bone index ---

func _locals(sk: Skeleton3D, clip: String, t: float) -> Array[Quaternion]:
	var a := AglsBlendStack.anim_of(clip, data)
	var out: Array[Quaternion] = []
	out.resize(_n)
	var m := stack._track_map(a, sk)
	var at := clampf(t, 0.0, a.length)
	for b in _n:
		var rt := m[b * 2 + 1]
		out[b] = a.rotation_track_interpolate(rt, at) if rt >= 0 else sk.get_bone_rest(b).basis.get_rotation_quaternion()
	return out


func _globals(l: Array[Quaternion]) -> Array[Quaternion]:
	var g: Array[Quaternion] = []
	g.resize(_n)
	for b in _n:
		var p := _parent[b]
		g[b] = (g[p] * l[b]) if p >= 0 else l[b]
	return g


func _to_locals(g: Array[Quaternion]) -> Array[Quaternion]:
	var l: Array[Quaternion] = []
	l.resize(_n)
	for b in _n:
		var p := _parent[b]
		l[b] = (g[p].inverse() * g[b]).normalized() if p >= 0 else g[b]
	return l


func _reference(sk: Skeleton3D, clip: String, t: float) -> Array[Quaternion]:
	var k := "%s:%.3f" % [clip, t]
	if not _ref.has(k):
		_ref[k] = _globals(_locals(sk, clip, t))
	return _ref[k]


## A mesh-space additive: `cur` less `ref`, by `w` (and a mask), onto `g`.
func _add(g: Array[Quaternion], cur: Array[Quaternion], ref: Array[Quaternion], w: float, mask := PackedFloat32Array(), full := 0.0) -> void:
	for b in _n:
		var k := w if mask.is_empty() else w * lerpf(mask[b], 1.0, full)
		if k <= 1e-4:
			continue
		var d := (cur[b] * ref[b].inverse()).normalized()
		g[b] = (Quaternion.IDENTITY.slerp(d, k) * g[b]).normalized()


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or core == null or _n == 0:
		return
	if dt > 0.0:
		_tick(dt)
	var hips := int(_ids["Hips"])
	var l: Array[Quaternion] = []
	l.resize(_n)
	for b in _n:
		l[b] = sk.get_bone_pose_rotation(b)
	if attack > 1e-3:
		_attack(sk, l, hips)
	var g := _globals(l)
	var touched := false
	var turn := attack * slot_curve("enable_spinerotation") * (0.0 if crawling else 1.0)
	if turn > 1e-3:
		_add(g, _globals(_locals(sk, SWEEP, enemy_side)), _reference(sk, SWEEP, 0.5), turn)
		touched = true
	if _posture_w > 1e-3:
		_add(g, _reference(sk, POSTURES, float(posture) / FPS), _reference(sk, N_POSE, 0.0), _posture_w, _legless, 1.0 - _posture_legs)
		touched = true
	if _jig > 1e-3:
		_add(g, _globals(_locals(sk, JIGGLE, _jig_t)), _reference(sk, JIGGLE, 0.0), _jig)
		touched = true
	for h in _hits:
		_hit_pose(sk, g, h)
		touched = true
	if touched:
		l = _to_locals(g)
	for b in _n:
		sk.set_bone_pose_rotation(b, l[b])
	if _look > 1e-3 and look_at_point != Vector3.INF:
		_look_at(sk, "Neck")
		_look_at(sk, "Head")


## TwoWayBlend_5 / _4 and LayeredBoneBlend_1 of ActionsAfterMotionMatch.
func _attack(sk: Skeleton3D, l: Array[Quaternion], hips: int) -> void:
	var loop_l := _locals(sk, LOOP, loop_t)
	var slot := loop_l
	if _strike_w > 1e-3:
		var s := _locals(sk, strike, strike_t)
		slot = loop_l.duplicate()
		for b in _n:
			slot[b] = loop_l[b].slerp(s[b], _strike_w)
	var out := l.duplicate()
	if _idle < 0.999:
		var g := _globals(l)
		var a := _globals(slot)
		var ref := _reference(sk, LOOP, 0.0)
		if _strike_w > 1e-3:
			var np := _reference(sk, N_POSE, 0.0)
			ref = ref.duplicate()
			for b in _n:
				ref[b] = ref[b].slerp(np[b], _strike_w)
		for b in _n:
			var k := _mask[b] * SIMPLE_RATIO
			if k > 0.0:
				g[b] = g[b].slerp(a[b], k)
		_add(g, a, ref, 1.0 - SIMPLE_RATIO + 0.1)
		out = _to_locals(g)
	if _idle > 1e-3:
		for b in _n:
			out[b] = out[b].slerp(loop_l[b], _idle)
		var clip := AglsBlendStack.anim_of(LOOP, data)
		var pt := stack._track_map(clip, sk)[hips * 2]
		if pt >= 0:
			var hp := clip.position_track_interpolate(pt, clampf(loop_t, 0.0, clip.length)) * sk.motion_scale
			sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips).lerp(hp, attack * _idle))
	for b in _n:
		l[b] = l[b].slerp(out[b], attack)


## The hit blend spaces: the samples about (x, y), weighted by nearness.
func _hit_pose(sk: Skeleton3D, g: Array[Quaternion], h: Array) -> void:
	var w := float(h[4])
	if w <= 1e-3:
		return
	var rows: Array = HITS_FRONT if h[0] else HITS_BACK
	var at := Vector2(h[1], h[2])
	var ws := {}
	var tot := 0.0
	for r in rows:
		var k := maxf(0.0, 1.0 - Vector2(r[1], r[2]).distance_to(at))
		if k > 0.0:
			ws[r[0]] = float(ws.get(r[0], 0.0)) + k
			tot += k
	if tot <= 0.0:
		ws = {rows[3][0]: 1.0}
		tot = 1.0
	for c in ws:
		var clip := "Z-Hit_Reaction_" + String(c)
		var ref := HIT_NONE if not String(c).ends_with("Leg") else "Z-Hit_Reaction_FU_Head"
		_add(g, _globals(_locals(sk, clip, float(h[3]))), _reference(sk, ref, 0.0), w * float(ws[c]) / tot)


## UE FAnimNode_LookAt: the bone's Y axis towards the point, LookAtClamp from
## where the pose has it.
func _look_at(sk: Skeleton3D, bone: String) -> void:
	if not _axis.has(bone):
		return
	var b := int(_ids[bone])
	var gp := AglsPoseHistory.global_pose(sk, b)
	var to := (sk.global_transform.affine_inverse() * look_at_point - gp.origin)
	if to.length_squared() < 1e-4:
		return
	var cur := (gp.basis.orthonormalized() * (_axis[bone] as Vector3)).normalized()
	var ang := cur.angle_to(to)
	if ang < 1e-3:
		return
	var ax := cur.cross(to)
	if ax.length_squared() < 1e-9:
		return
	var turn := Quaternion(ax.normalized(), minf(ang, deg_to_rad(LOOK_CLAMP)) * _look * LOOK_SHARE)
	var p := _parent[b]
	var pq := AglsPoseHistory.global_pose(sk, p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(b, (pq.inverse() * turn * gp.basis.get_rotation_quaternion()).normalized())
