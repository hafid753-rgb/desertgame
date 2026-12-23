extends Node3D
## AGLS's own poses on our man, nothing layered on top: what a clip frame really looks like.
## godot --path . res://tools/audit/pose_sheet.tscn -- out=/tmp/ps clips=agls_rifle/ALS_Props_Rifle_AK-47_Poses@0|0.04|0.3 [views=25,90] [prop=ak|res://x.glb|none]
## One jpg per pose and view: out_NN_V.jpg, and the list on stdout.
func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var glb: String = arg.get("glb", "res://game/art/survivor/Scavenger.glb")
	var actor: Node3D = (load(glb) as PackedScene).instantiate()
	add_child(actor)
	var scav := load("res://game/art/survivor/scav_finish.gd") as GDScript
	if scav.is_him(actor):
		scav.apply(actor)
	var sk: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0]
	if NorthJoints.fits(sk):
		var nj := NorthJoints.new()
		nj.setup(sk)
		sk.add_child(nj)
	var prop: Node3D = null
	match arg.get("prop", "ak"):
		"none":
			pass
		"ak":
			prop = Rifle.new()
		_:
			prop = (load(arg["prop"]) as PackedScene).instantiate()
	var socket := AglsRifleLayer.socket_relative(arg.get("socket", "hand_RifleSocket")) if prop and arg.get("socket", "") != "gun" else Transform3D.IDENTITY
	if prop:
		add_child(prop)
	# socket=gun: the prop rides the clip's own weapon bone (ik_hand_gun in the
	# right hand), as AGLS holds a pistol (VB RHS_ik_hand_gun)
	var ghost: Skeleton3D = null
	if arg.get("socket", "") == "gun":
		var gh := (load(AglsLibrary.SETS["agls_rifle"]) as PackedScene).instantiate()
		gh.visible = false
		add_child(gh)
		ghost = gh.find_children("*", "Skeleton3D", true, false)[0]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a9b4bd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.light_energy = 0.9
	sun.position = Vector3(-1.5, 3, 2.5)
	sun.look_at(Vector3.UP)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	(fl.mesh as PlaneMesh).size = Vector2(9, 9)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("8c8f86")
	fl.material_override = fm
	add_child(fl)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = float(arg.get("fov", "26"))
	cam.make_current()
	var views := []
	for v in String(arg.get("views", "25,90")).split(","):
		views.append(deg_to_rad(float(v)))
	var n := 0
	for c in String(arg.get("clips", "")).split(",", false):
		var name_ := c.get_slice("@", 0)
		var lib := AglsLibrary.library(name_.get_slice("/", 0))
		var clip := name_.get_slice("/", 1)
		if not lib.has_animation(clip):
			print("POSE missing ", name_)
			continue
		var a := lib.get_animation(clip)
		var times := c.get_slice("@", 1).split("|") if c.contains("@") else PackedStringArray(["0"])
		for t in times:
			var tt := AglsLibrary.pose_time(name_, float(t)) if not t.ends_with("%") else a.length * float(t) / 100.0
			sk.reset_bone_poses()
			for i in a.get_track_count():
				var b := sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
				if b < 0:
					continue
				if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
					sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, tt))
				elif a.track_get_type(i) == Animation.TYPE_POSITION_3D and sk.get_bone_name(b) == "Hips":
					sk.set_bone_pose_position(b, a.position_track_interpolate(i, tt) * sk.motion_scale)
			if ghost:
				ghost.reset_bone_poses()
				for i in a.get_track_count():
					var b := ghost.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
					if b >= 0 and a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
						ghost.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, tt))
					elif b >= 0 and a.track_get_type(i) == Animation.TYPE_POSITION_3D:
						ghost.set_bone_pose_position(b, a.position_track_interpolate(i, tt) * ghost.motion_scale)
				socket = ghost.get_bone_global_pose(ghost.find_bone("RightHand")).orthonormalized().affine_inverse() * ghost.get_bone_global_pose(ghost.find_bone("ik_hand_gun")).orthonormalized()
			await get_tree().process_frame
			if arg.has("measure"):      # where the joints are from his head, cm: x to his left, y forward, z up (AGLS's numbers read alike)
				var hd := sk.get_bone_global_pose(sk.find_bone("Head")).origin
				var line := "POSE %s @%s head %.1f" % [clip, t, hd.y * 100.0]
				for bn in ["Neck", "UpperChest", "RightUpperArm", "LeftUpperArm", "RightLowerArm", "LeftLowerArm", "RightHand", "LeftHand", "Hips"]:
					var o := (sk.get_bone_global_pose(sk.find_bone(bn)).origin - hd) * 100.0
					line += "  %s (%.1f %.1f %.1f)" % [bn, o.x, o.z, o.y]
				print(line)
			if prop:
				prop.global_transform = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))).orthonormalized() * socket
			for v in views.size():
				var h := float(arg.get("h", "1.0"))
				cam.position = Vector3(sin(views[v]), 0, cos(views[v])) * float(arg.get("dist", "4.6")) + Vector3.UP * (h + 0.1)
				cam.look_at(Vector3.UP * h)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("%s_%02d_%d.jpg" % [arg.get("out", "/tmp/ps"), n, v], 0.92)
			print("POSE %02d %s t=%.3f of %.3f" % [n, name_, tt, a.length])
			n += 1
	get_tree().quit()
