extends SceneTree
## AGLS's overlay pose sheets, frame by frame: how far the hands' IK bones are
## from the hands themselves, where the weapon bone points, and the curves that
## say who holds what. godot --headless --path . -s tools/audit/hold_check.gd -- clip=agls_pistol/ALS_Props_Pistol_Default_1H_Poses
func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("clip="):
			continue
		var clip := a.trim_prefix("clip=")
		var gh := (load(AglsLibrary.SETS["agls_rifle"]) as PackedScene).instantiate()
		var sk: Skeleton3D = gh.find_children("*", "Skeleton3D", true, false)[0]
		var an := AglsLibrary.library(clip.get_slice("/", 0)).get_animation(clip.get_slice("/", 1))
		print(clip, " ", an.length)
		for f in int(round(an.length * 30.0)):
			var t := f / 30.0
			sk.reset_bone_poses()
			for i in an.get_track_count():
				var b := sk.find_bone(String(an.track_get_path(i)).get_slice(":", 1))
				if b >= 0 and an.track_get_type(i) == Animation.TYPE_ROTATION_3D:
					sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(i, t))
				elif b >= 0 and an.track_get_type(i) == Animation.TYPE_POSITION_3D:
					sk.set_bone_pose_position(b, an.position_track_interpolate(i, t) * sk.motion_scale)
			var g := {}
			for n in ["RightHand", "LeftHand", "ik_hand_r", "ik_hand_l", "ik_hand_gun", "Hips", "UpperChest"]:
				g[n] = sk.get_bone_global_pose(sk.find_bone(n)).orthonormalized()
			var z: Vector3 = (g["ik_hand_gun"] as Transform3D).basis.z
			var s := "%2d R %.1f cm  L %.1f cm  gun-R %.1f  points yaw %.0f pitch %.0f | " % [f, 100.0 * g["RightHand"].origin.distance_to(g["ik_hand_r"].origin), 100.0 * g["LeftHand"].origin.distance_to(g["ik_hand_l"].origin),
				100.0 * g["ik_hand_gun"].origin.distance_to(g["RightHand"].origin), rad_to_deg(atan2(z.x, z.z)), rad_to_deg(asin(clampf(z.y, -1, 1)))]
			for c in ["Enable_HandIK_L", "Enable_HandIK_R", "Enable_SpineRotation", "Layering_Arm_L", "Layering_Arm_L_Add", "Layering_Arm_R", "Layering_Arm_R_Add", "Layering_Hand_L", "Layering_Hand_R", "Layering_Spine_Add", "Layering_Legs"]:
				s += "%s %.2f " % [c.replace("Layering_", "").replace("Enable_", ""), AglsLibrary.curve_at(clip, c, f)]
			print(s)
		gh.free()
	quit()
