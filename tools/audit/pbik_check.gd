extends SceneTree
## AglsPBIK on the man: one hand to a goal 15 cm away, Pelvis / other hand /
## Foot_L pinned where they are (CMC_HandsIK_Global's set-up). Reports the
## reach error, pinned drift and bone-length change.
func _init() -> void:
	var man := (load("res://game/art/third_party/vitruvian/man_body.glb") as PackedScene).instantiate()
	root.add_child(man)
	var sk: Skeleton3D = man.find_children("*", "Skeleton3D", true, false)[0]
	sk.reset_bone_poses(); sk.force_update_all_bone_transforms()
	var B := func(n): return sk.find_bone(n)
	var eff := [B.call("RightHand"), B.call("Hips"), B.call("LeftHand"), B.call("LeftFoot")]
	var ik := AglsPBIK.new()
	ik.setup(sk, B.call("Hips"), eff)
	var g := {}
	for i in sk.get_bone_count():
		g[i] = sk.get_bone_global_pose(i)
	var goal: Transform3D = g[eff[0]]
	goal.origin += Vector3(0.0, 0.10, 0.11)
	var effs := [[eff[0], goal, 1.0, 1.0]]
	for k in range(1, 4):
		effs.append([eff[k], g[eff[k]], 1.0, 1.0])
	var out := ik.solve(g, effs)
	print("reach error %.2f cm" % [((out[eff[0]] as Transform3D).origin.distance_to(goal.origin)) * 100.0])
	for k in range(1, 4):
		print("pinned %s drift %.2f cm" % [sk.get_bone_name(eff[k]), (out[eff[k]] as Transform3D).origin.distance_to((g[eff[k]] as Transform3D).origin) * 100.0])
	var worst := 0.0
	for b in out:
		var p := sk.get_bone_parent(b)
		if out.has(p):
			var l0 := (g[b] as Transform3D).origin.distance_to((g[p] as Transform3D).origin)
			var l1 := (out[b] as Transform3D).origin.distance_to((out[p] as Transform3D).origin)
			worst = maxf(worst, absf(l1 - l0))
	print("worst bone length change %.2f cm, bodies %d" % [worst * 100.0, out.size()])
	quit()
