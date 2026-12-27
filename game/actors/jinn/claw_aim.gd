class_name ClawAim
extends SkeletonModifier3D
## The arm that rakes is drawn to the boy's blade in the last moment of its way,
## while he holds it up: the whole arm turns about the shoulder until the claws
## point at the nearest place of it (above his palm). The recording rakes where
## its own man stood: the claws went under the blade, a hand's breadth from it.

const ARM := ["upperarm.r", "lowerarm.r", "hand.r"]
const REACH := 1.25                    # the claws, past the hand (Jinn.LIMBS_ARMS)
const ON_BLADE := Vector2(0.50, 0.85)  # between here and here, from its pommel to its point
const MOST := 0.8                      # rad

var line: Array = []                   # the blade: [pommel, point] in the world
var share := 0.0
var _ids := PackedInt32Array()


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or share <= 0.001 or line.is_empty():
		return
	if _ids.is_empty():
		for b: String in ARM:
			_ids.append(sk.find_bone(b))
	if _ids.has(-1):
		return
	var from := sk.get_bone_global_pose(_ids[0])
	var elbow := sk.get_bone_global_pose(_ids[1]).origin
	var claws := elbow + (sk.get_bone_global_pose(_ids[2]).origin - elbow) * REACH
	var into := sk.global_transform.affine_inverse()
	var a: Vector3 = into * (line[0] as Vector3).lerp(line[1], ON_BLADE.x)
	var b: Vector3 = into * (line[0] as Vector3).lerp(line[1], ON_BLADE.y)
	var to := Geometry3D.get_closest_point_to_segment(claws, a, b)
	var is_ := (claws - from.origin).normalized()
	var should := (to - from.origin).normalized()
	var turn := is_.angle_to(should)
	if turn < 1e-3:
		return
	var q := Quaternion(is_.cross(should).normalized(), minf(turn, MOST) * share)
	sk.set_bone_global_pose(_ids[0], Transform3D(Basis(q) * from.basis, from.origin))
