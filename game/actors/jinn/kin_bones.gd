class_name KinBones
extends SkeletonModifier3D
## Per-bone scale and hip offset on top of the animation, for jinn built on
## the boy's skeleton (KinModel): the Nasnas's missing arm and leg collapse
## into the shoulder and hip (scale ~0, so the sleeve and trouser leg fold
## away with them), one eye goes out; the Ghul's forearms lengthen (the hand
## takes the inverse scale so the claws keep their size). Runs after the
## clip, before the leg IK.

var scales := {}          # bone name -> Vector3 multiplier
var hips_offset := Vector3.ZERO   # skeleton space (humanoid: +X = character's left)
var _ids := {}


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in scales:
		if not _ids.has(n):
			_ids[n] = sk.find_bone(n)
		var b: int = _ids[n]
		if b >= 0:
			sk.set_bone_pose_scale(b, sk.get_bone_pose_scale(b) * (scales[n] as Vector3))
	if hips_offset != Vector3.ZERO:
		if not _ids.has("Hips"):
			_ids["Hips"] = sk.find_bone("Hips")
		var h: int = _ids["Hips"]
		if h >= 0:
			sk.set_bone_pose_position(h, sk.get_bone_pose_position(h) + hips_offset)
