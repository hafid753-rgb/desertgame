class_name BoyFootKeep
extends BoyLayer
## A planted foot lies flat on the sand.
##
## Measured (CPU skinning of the sole vertices, idle): the soles stood 28-30
## deg toe-up with the heels 1.4-2.6 cm in the sand. The foot bone itself was
## within 4-14 deg of its rest, but the retargeted souls-like clips and this
## body's skin bind disagree at the ankle, and the stand-tall layer (knees
## straightened from the clips' crouch, the foot a child of the shin through
## the leg IK) adds to it. So the foot is constrained by the MESH, not by the
## clip: the foot's skinning transform S = G_pose * B_bind (bind space ->
## world) maps the modelled sole (flat, toe along +Z) onto the sand. For a
## planted foot only S's heading is kept:
##   f = flat(S * Z)                    the sole's heading on the ground
##   T = tilt(UP -> n) * frame(f, UP)   level, then laid on the slope's normal
##   S' = slerp(S, T, w)                w: how planted the foot is in the clip
##   G' = S' * B^-1
## A foot in the air (w -> 0) keeps the clip's swing, heel-off and toe-off.
## Foot IK in production rigs does the same (a "foot roll" target aligned to
## the ground under a planted foot). Runs right after the leg IK, only while
## BoyFootPlant is active (the board and the flute seat pose the feet).
##
## Another body can be drawn over the same bones (the film's boy). His soles are
## level where the skeleton rests: laid by the bind of this mesh he stood, ran and
## rode on the balls of his feet, the heels 3 cm in the air. (`level_at_rest`)

## Steepest slope the sole follows (rad).
const MAX_TILT := 0.45

var plant: BoyFootPlant
var model: Node3D
## Last frame's correction per foot (deg), for tests.
var correction := [0.0, 0.0]
var _feet := [-1, -1]
var _hips := -1
## A standing foot's natural toe-out (rad) and how firmly the planted foot
## takes the hips' heading.
const TOE_OUT := deg_to_rad(8.0)
const HEADING_ALIGN := 1.0
var _bind: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
## On the sword his soles lie on the blade's flat instead (set by BoyModel):
## the front foot turned towards the nose, the back one nearly across.
var on_board := false
var board_up := Vector3.UP
var board_nose := Vector3.FORWARD
const BOARD_TURN := [deg_to_rad(62.0), deg_to_rad(80.0)]
var _ready_binds := false
var level_at_rest := false:
	set(on):
		level_at_rest = on
		_ready_binds = false
var _toe := [-1, -1]


func _find_binds(sk: Skeleton3D) -> void:
	_feet = [sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")]
	_hips = sk.find_bone("Hips")
	if level_at_rest:
		_toe = [sk.find_bone("LeftToes"), sk.find_bone("RightToes")]
		for i in 2:
			_bind[i] = sk.get_bone_global_rest(_feet[i]).basis.get_rotation_quaternion().inverse()
		_ready_binds = true
		return
	var found := 0
	for mi in sk.find_children("*", "MeshInstance3D", true, false):
		var skin := (mi as MeshInstance3D).skin
		if skin == null:
			continue
		for b in skin.get_bind_count():
			var nm := skin.get_bind_name(b)
			var bone := sk.find_bone(nm) if nm != "" else skin.get_bind_bone(b)
			for i in 2:
				if bone == _feet[i]:
					_bind[i] = skin.get_bind_pose(b).basis.get_rotation_quaternion()
					found += 1
		if found >= 2:
			break
	_ready_binds = found >= 2


func _moves(_sk: Skeleton3D) -> Array:
	return _feet + _toe if level_at_rest else _feet


func _layer(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or plant == null or model == null:
		return
	if not _ready_binds:
		_find_binds(sk)
		if not _ready_binds:
			return
	var skq := sk.global_basis.get_rotation_quaternion()
	for i in 2:
		var fb: int = _feet[i]
		var w := 1.0 if on_board else float(plant.planted[i]) * smoothstep(0.0, 1.0, plant.say)
		correction[i] = 0.0
		if fb < 0 or w <= 0.001:
			continue
		var g := skq * sk.get_bone_global_pose(fb).basis.get_rotation_quaternion()
		var s := (g * _bind[i]).normalized()
		if level_at_rest and _toe[i] >= 0:
			# and his toes lie as his sole does (the recordings bend them up to 35 deg)
			sk.set_bone_pose_rotation(_toe[i], sk.get_bone_pose_rotation(_toe[i]).slerp(sk.get_bone_rest(_toe[i]).basis.get_rotation_quaternion(), clampf(w, 0.0, 1.0)))
		if on_board:
			# his chest is to the right of the way he goes
			var fb_dir := board_nose.rotated(board_up, -BOARD_TURN[i])
			fb_dir = (fb_dir - board_up * fb_dir.dot(board_up)).normalized()
			var flat_q := Basis(board_up.cross(fb_dir).normalized(), board_up, fb_dir).get_rotation_quaternion()
			var gb := (flat_q * _bind[i].inverse()).normalized()
			var pq := skq * sk.get_bone_global_pose(sk.get_bone_parent(fb)).basis.get_rotation_quaternion()
			correction[i] = rad_to_deg(s.angle_to(flat_q))
			sk.set_bone_pose_rotation(fb, (pq.inverse() * gb).normalized())
			continue
		var f := s * Vector3(0, 0, 1)
		f.y = 0.0
		if f.length() < 1e-3:
			continue
		f = f.normalized()
		# a planted foot points where his hips pointed when it came down (the
		# legs turn with the hips, BoyOrientWarp included), toes out a little;
		# the clip and the lock left it up to ~45 deg off (duck feet, sideways
		# feet). While he turns over it the sole stays as it was set down
		var hq := skq * sk.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
		var hf := hq * Vector3(0, 0, 1)
		hf.y = 0.0
		if hf.length() > 1e-3:
			var want_f := hf.normalized().rotated(Vector3.UP, (TOE_OUT if i == 0 else -TOE_OUT) - float(plant.turned_over[i]))
			f = f.slerp(want_f, HEADING_ALIGN).normalized()
		var level := Basis(Vector3.UP.cross(f).normalized(), Vector3.UP, f).get_rotation_quaternion()
		var n: Vector3 = plant.ground_n[i]
		var tilt := Quaternion.IDENTITY
		if n.dot(Vector3.UP) < 0.9999:
			var ang := minf(acos(clampf(n.dot(Vector3.UP), -1.0, 1.0)), MAX_TILT)
			tilt = Quaternion(Vector3.UP.cross(n).normalized(), ang)
		var t := (tilt * level).normalized()
		var s2 := s.slerp(t, clampf(w, 0.0, 1.0))
		correction[i] = rad_to_deg(s.angle_to(s2))
		var g2 := (s2 * _bind[i].inverse()).normalized()
		var parent := sk.get_bone_parent(fb)
		var pg := skq * sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(fb, (pg.inverse() * g2).normalized())
