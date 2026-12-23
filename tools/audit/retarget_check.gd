extends SceneTree
## Retarget fidelity: the same AGLS clip frame on the AGLS skeleton (truth)
## and on the man. Prints each limb segment's direction error in degrees.

const SEGS := [["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Neck", "Head"],
	["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"], ["RightUpperArm", "RightLowerArm"], ["RightLowerArm", "RightHand"],
	["LeftShoulder", "LeftUpperArm"], ["RightShoulder", "RightUpperArm"],
	["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"], ["LeftFoot", "LeftToes"],
	["RightUpperLeg", "RightLowerLeg"], ["RightLowerLeg", "RightFoot"], ["RightFoot", "RightToes"]]

func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0]

func _dirs(sk: Skeleton3D) -> Dictionary:
	var d := {}
	for s in SEGS:
		var a := sk.find_bone(s[0]); var b := sk.find_bone(s[1])
		if a < 0 or b < 0:
			continue
		d[s[0] + ">" + s[1]] = (sk.get_bone_global_pose(b).origin - sk.get_bone_global_pose(a).origin).normalized()
	return d

func _pose(sk: Skeleton3D, a: Animation, t: float) -> void:
	sk.reset_bone_poses()
	for i in a.get_track_count():
		var p := String(a.track_get_path(i))
		var bn := p.get_slice(":", 1)
		var bi := sk.find_bone(bn)
		if bi < 0:
			continue
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(i, t))
			Animation.TYPE_POSITION_3D:
				if bn == "Hips":
					pass
	sk.force_update_all_bone_transforms()

func _init() -> void:
	var srcpath := "res://game/art/third_party/agls/agls_loco.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("glb="):
			srcpath = "res://game/art/third_party/agls/" + a.trim_prefix("glb=")
	var src := (load(srcpath) as PackedScene).instantiate()
	var manpath := "res://game/art/third_party/vitruvian/man_body.glb"
	for x in OS.get_cmdline_user_args():
		if x.begins_with("man="):
			manpath = x.trim_prefix("man=")
	var man := (load(manpath) as PackedScene).instantiate()
	root.add_child(src); root.add_child(man)
	var ss := _skel(src); var ms := _skel(man)
	print("rest compare (no anim):")
	ss.reset_bone_poses(); ms.reset_bone_poses(); ss.force_update_all_bone_transforms(); ms.force_update_all_bone_transforms()
	var rs := _dirs(ss); var rm := _dirs(ms)
	for k in rs:
		if rm.has(k):
			print("  %-28s %6.1f deg" % [k, rad_to_deg(rs[k].angle_to(rm[k]))])
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var clips := Array(OS.get_cmdline_user_args()).filter(func(x): return not x.begins_with("glb=") and not x.begins_with("man="))
	if clips.is_empty():
		clips = ["MM_Neutral_Run_Loop_F", "MM_Neutral_Stand_Idle_Loop", "ALS_N_Pose"]
	for c in clips:
		if not ap.has_animation(c):
			print("missing ", c); continue
		var a := ap.get_animation(c)
		for t in [0.0, a.length * 0.5]:
			_pose(ss, a, t); _pose(ms, a, t)
			var ds := _dirs(ss); var dm := _dirs(ms)
			var tot := 0.0; var worst := ""; var wv := 0.0
			var line := ""
			for k in ds:
				if not dm.has(k): continue
				var e := rad_to_deg(ds[k].angle_to(dm[k]))
				tot += e
				line += "\n    %-28s %6.1f" % [k, e]
				if e > wv: wv = e; worst = k
			print("%s t=%.2f mean %.1f deg, worst %s %.1f%s" % [c, t, tot / ds.size(), worst, wv, line])
	quit()
