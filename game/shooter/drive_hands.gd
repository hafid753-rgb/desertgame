class_name DriveHands
extends SkeletonModifier3D
## His hands on the steering wheel. AGLS's driving pose (the last frame of
## ALSv2_Entering_PickupVehicle) holds them in the air where its own truck's
## wheel is; here they are put on ours and go round with it: an arm IK over the
## pose, the hands keep the clip's own turn relative to the rim.
var model: BoyModel
var car: DrivenPickup
var amount := 0.0
var _ids := {}


func _ready() -> void:
	var sk := get_skeleton()
	for s in ["Left", "Right"]:
		for b in ["UpperArm", "LowerArm", "Hand"]:
			_ids[s + b] = sk.find_bone(s + b)


## ALSv2_DivingAdditive over the seated pose (ApplyAdditive, local space, against
## the clip's first frame), stronger on rough ground and in bends than at rest.
var sway_t := 0.0
var _sway := {}
func _apply_sway(sk: Skeleton3D, w: float, d: float) -> void:
	var a := model.anim.get_animation(AglsVehicle.SWAY) if model.anim.has_animation(AglsVehicle.SWAY) else null
	if a == null or w <= 0.001:
		return
	if _sway.is_empty():
		for i in a.get_track_count():
			if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				var b := sk.find_bone(String(a.track_get_path(i).get_concatenated_subnames()))
				if b >= 0:
					_sway[b] = [i, a.rotation_track_interpolate(i, 0.0).inverse()]
	sway_t = fposmod(sway_t + d, a.length)
	for b in _sway:
		var q: Quaternion = (_sway[b][1] as Quaternion) * a.rotation_track_interpolate(_sway[b][0], sway_t)
		sk.set_bone_pose_rotation(b, (sk.get_bone_pose_rotation(b) * Quaternion.IDENTITY.slerp(q.normalized(), w)).normalized())


func _process_modification_with_delta(d: float) -> void:
	if car == null or amount <= 0.001 or not is_instance_valid(car):
		return
	var sk := get_skeleton()
	_apply_sway(sk, amount * clampf(car.linear_velocity.length() / 6.0, 0.15, 1.0), d)
	var g := sk.global_transform
	var inv := g.affine_inverse()
	var turn := car.rim_turn()
	var axis := (car.global_basis * car.rim_axis()).normalized()
	for s in ["Left", "Right"]:
		var side := -1.0 if s == "Left" else 1.0
		var hand := (g * sk.get_bone_global_pose(_ids[s + "Hand"])).orthonormalized()
		var rim := car.rim_point(side)
		# the wrist sits behind and under the rim: the palm is on it
		var back := hand.basis.y.normalized() * -0.085
		var spun := Quaternion(axis, turn)
		var want := rim.origin + spun * back
		var at := hand.origin.lerp(want, amount)
		BoyLimbIK._solve(sk, _ids[s + "UpperArm"], _ids[s + "LowerArm"], _ids[s + "Hand"], inv * at, Vector3.INF)
		var b := Basis(Quaternion.IDENTITY.slerp(spun, amount)) * hand.basis
		var parent := sk.get_bone_parent(_ids[s + "Hand"])
		var pg := (g * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(_ids[s + "Hand"], (pg.inverse() * b.orthonormalized().get_rotation_quaternion()).normalized())
