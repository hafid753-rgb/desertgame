class_name BoyFootPlant
extends SkeletonModifier3D
## Foot planting on uneven ground (Guerrilla's Horizon Zero Dawn traversal
## talk; Ubisoft's GDC 2016 "Fitting the World"): the ANIMATION decides when a
## foot is planted (it is near the ground in the clip), the CODE decides
## where: a ray from knee height finds the sand under each foot, the foot
## target moves up or down to it, and the pelvis drops by the deeper of the
## two so the downhill leg can reach. Runs after the clip and before the
## TwoBoneIK3D that solves the legs to these targets.

const ANKLE_H := 0.087          # ankle above the sole in the bind pose (m)
const MAX_ADJUST := 0.4
const SMOOTH := 14.0

var model: Node3D
var targets: Array[Node3D] = []     # [left foot, right foot] IK targets
var poles: Array[Node3D] = []       # [left knee, right knee] IK poles
var _bones := {}
var _off := [0.0, 0.0]
var _pelvis := 0.0
var debug := {}


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for k in ["LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg", "Hips"]:
		_bones[k] = sk.find_bone(k)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null or targets.size() < 2 or int(_bones.get("Hips", -1)) < 0:
		return
	var space := sk.get_world_3d().direct_space_state
	var root_y := model.global_position.y
	var up := Vector3.UP
	var feet := ["LeftFoot", "RightFoot"]
	var knees := ["LeftLowerLeg", "RightLowerLeg"]
	var want := [0.0, 0.0]
	var world_feet: Array[Vector3] = []
	var plant_w := [0.0, 0.0]
	for i in 2:
		var fb: int = _bones[feet[i]]
		var foot := sk.global_transform * sk.get_bone_global_pose(fb).origin
		world_feet.append(foot)
		# planted in the clip: the ankle is near its standing height
		var h := foot.y - root_y - ANKLE_H
		plant_w[i] = 1.0 - smoothstep(0.03, 0.16, h)
		var q := PhysicsRayQueryParameters3D.create(foot + up * 0.55, foot - up * 0.7, Combat.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			want[i] = clampf((hit["position"] as Vector3).y - root_y, -MAX_ADJUST, MAX_ADJUST)
	var k := 1.0 - exp(-SMOOTH * delta)
	for i in 2:
		_off[i] = lerpf(_off[i], want[i] * plant_w[i], k)
	# the pelvis drops by the deeper foot (never rises: the capsule holds it)
	_pelvis = lerpf(_pelvis, minf(0.0, minf(_off[0], _off[1])), k)
	var hb: int = _bones["Hips"]
	var down_local := sk.global_basis.inverse() * Vector3(0, _pelvis, 0)
	sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + down_local)
	for i in 2:
		targets[i].global_position = world_feet[i] + up * (_off[i] + _pelvis * (1.0 - plant_w[i]))
		var kb: int = _bones[knees[i]]
		if kb >= 0 and poles.size() == 2:
			var knee := sk.global_transform * sk.get_bone_global_pose(kb).origin
			poles[i].global_position = knee + model.global_basis * Vector3(0, 0, -0.6) + up * _pelvis
	debug = {"off_l": _off[0], "off_r": _off[1], "pelvis": _pelvis}
