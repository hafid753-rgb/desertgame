extends SceneTree
## Audit: in AGLS's crawling clips, how far the IK bones the crawl rig reads
## (ik_foot_l/r, ik_hand_l; VB ik_*_Offset / VB ik_hand_l_ground) are from
## the FK bones (foot_l/r, hand_l). Run headless with --script.

func _gl(sk: Skeleton3D, a: Animation, b: int, t: float, sc: float) -> Transform3D:
	var local := sk.get_bone_rest(b)
	var path := NodePath("%GeneralSkeleton:" + sk.get_bone_name(b))
	var rt := a.find_track(path, Animation.TYPE_ROTATION_3D)
	var pt := a.find_track(path, Animation.TYPE_POSITION_3D)
	if rt >= 0:
		local.basis = Basis(a.rotation_track_interpolate(rt, t))
	if pt >= 0:
		local.origin = a.position_track_interpolate(pt, t) * sc
	var p := sk.get_bone_parent(b)
	return local if p < 0 else _gl(sk, a, p, t, sc) * local

func _init() -> void:
	var src := (load("res://game/art/third_party/agls/agls_mmdb_crawling.glb") as PackedScene).instantiate()
	var sk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var sc := sk.motion_scale
	var pairs := [["ik_foot_l", "LeftFoot"], ["ik_foot_r", "RightFoot"], ["ik_hand_l", "LeftHand"], ["ik_hand_r", "RightHand"]]
	for p in pairs:
		print(p, " ids ", sk.find_bone(p[0]), " ", sk.find_bone(p[1]))
	var worst := {}
	var n := 0
	for an in ap.get_animation_list():
		var a := ap.get_animation(an)
		var line := an
		for p in pairs:
			var ik := sk.find_bone(p[0]); var fk := sk.find_bone(p[1])
			if ik < 0 or fk < 0: continue
			var has := a.find_track(NodePath("%GeneralSkeleton:" + p[0]), Animation.TYPE_POSITION_3D) >= 0 or a.find_track(NodePath("%GeneralSkeleton:" + p[0]), Animation.TYPE_ROTATION_3D) >= 0
			var mx := 0.0
			var t := 0.0
			while t <= a.length:
				mx = maxf(mx, _gl(sk, a, ik, t, sc).origin.distance_to(_gl(sk, a, fk, t, sc).origin))
				t += 0.1
			line += "  %s %s %.1fcm" % [p[0], "trk" if has else "rest", mx * 100.0]
			worst[p[0]] = maxf(worst.get(p[0], 0.0), mx)
		n += 1
		if n <= 12: print(line)
	print("clips ", n, " worst ", worst)
	quit()
