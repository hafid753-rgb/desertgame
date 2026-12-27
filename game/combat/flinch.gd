class_name Flinch
extends SkeletonModifier3D
## Additive hit reactions (plan step 3): the spine, chest and head recoil
## away from the blow on a damped spring
##     x'' + 2 zeta w0 x' + w0^2 x = 0      (x: lean angles, rad)
## kicked by each hit (x' += impulse in the hit's local direction), so light
## cuts read as short, directional flinches instead of the same full stagger
## clip every time. Three angles: pitch (front/back), roll (left/right), and the
## turn a blow gives that meets it beside its middle.

const W0 := 16.0            # rad/s: a firm, quick recovery
const ZETA := 0.45          # a little overshoot, like flesh
const MAX_ANGLE := 0.6
const BONES := [["spine", 0.4], ["chest", 0.35], ["head", 0.25]]

var x := Vector3.ZERO       # (pitch, roll, turn)
var v := Vector3.ZERO
var _ids: Array[int] = []


## Hit with direction `h_local` (enemy-local, from the blade's velocity) and
## strength k (impact strength / mass factor); `turn` -1..1 how it is turned.
func hit(h_local: Vector3, k: float, turn := 0.0) -> void:
	# the blow pushes the torso along it: forward-moving blade -> leans back
	v += Vector3(-h_local.z, h_local.x, turn) * k * 9.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# semi-implicit Euler, sub-stepped for stability
	var steps := 2
	var h := delta / steps
	for i in steps:
		var acc := -2.0 * ZETA * W0 * v - W0 * W0 * x
		v += acc * h
		x += v * h
	x = x.clamp(Vector3.ONE * -MAX_ANGLE, Vector3.ONE * MAX_ANGLE)
	if x.length() < 1e-4 and v.length() < 1e-3:
		return
	if _ids.is_empty():
		for b in BONES:
			_ids.append(sk.find_bone(String(b[0])))
	for i in BONES.size():
		var id := _ids[i]
		if id < 0:
			continue
		var w: float = BONES[i][1]
		var q := Quaternion(Vector3.UP, x.z * w) * Quaternion(Vector3.RIGHT, x.x * w) * Quaternion(Vector3.BACK, x.y * w)
		sk.set_bone_pose_rotation(id, sk.get_bone_pose_rotation(id) * q)
