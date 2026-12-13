extends Node
## AglsHandsIK on the man: a fake ledge point 12 cm off the right hand's
## goal frame; after one skeleton update at alpha 0.9 the hand should have
## covered 90% of the way, Pelvis / left hand / left foot unmoved.
var sk: Skeleton3D
var ik: AglsHandsIK
var before := {}
var goal := Vector3.ZERO
var frames := 0

func _ready() -> void:
	var man := (load("res://game/art/third_party/vitruvian/man_body.glb") as PackedScene).instantiate()
	add_child(man)
	sk = man.find_children("*", "Skeleton3D", true, false)[0]
	ik = AglsHandsIK.new()
	sk.add_child(ik)
	get_tree().process_frame.connect(_tick)
	sk.skeleton_updated.connect(_after)

var last := {}
func _after() -> void:
	for n in ["RightHand", "LeftHand", "Hips", "LeftFoot"]:
		last[n] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin

func _tick() -> void:
	frames += 1
	# dirty the pose so the modifiers run this frame
	sk.set_bone_pose_rotation(0, sk.get_bone_pose_rotation(0))
	if frames == 2:
		for n in ["RightHand", "LeftHand", "Hips", "LeftFoot"]:
			before[n] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var h: Vector3 = before["RightHand"]
		goal = h + Vector3(0.0, 0.08, 0.09)
		# a ledge point whose hand goal (point - 7 cm up + normal x -7 cm) is `goal`
		var n := Vector3(0, 0, -1)
		var p := goal + Vector3.UP * 0.07 - AglsTrace.normal_to_vector(n) * -0.07
		ik.target_ledge = {"left": {"location": p, "normal": n}, "right": {"location": p, "normal": n}}
		ik.hand = 1
		ik.alpha = 0.9
	elif frames == 4:
		var h: Vector3 = last["RightHand"]
		var d0 := (before["RightHand"] as Vector3).distance_to(goal)
		print("goal %.1f cm away; after: %.2f cm away (alpha 0.9 -> %.2f expected)" % [d0 * 100.0, h.distance_to(goal) * 100.0, d0 * 10.0])
		for n in ["LeftHand", "Hips", "LeftFoot"]:
			var q: Vector3 = last[n]
			print("  %s moved %.2f cm" % [n, q.distance_to(before[n]) * 100.0])
		get_tree().quit()
