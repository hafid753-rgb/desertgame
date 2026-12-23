extends Node3D
## AGLS's get-in, get-out and driving poses on our man, in and beside our own
## pickup: is the seat, the wheel and the door where his hands and hips go?
## godot --path . res://tools/audit/seat_check.tscn -- out=/tmp/seat clip=Entering_PickupVehicle_OtherRoot at=0,0.6,1.2,2,3,4.23 seat=0.135,0.46,-0.36 start=-0.085,0,-1.553 [cams=-150,30]
func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var v3 := func(k: String, d: Vector3) -> Vector3:
		if not arg.has(k):
			return d
		var q := String(arg[k]).split(",")
		return Vector3(float(q[0]), float(q[1]), float(q[2]))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fb0bd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d4dde6")
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-42, 200, 0)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	(fl.mesh as PlaneMesh).size = Vector2(60, 60)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("9c8a72")
	fl.material_override = fm
	add_child(fl)
	var car := ZeinaProps.car("pickup", arg.get("paint", "white"), "clean", 3)
	add_child(car)
	var door := car.find_child("car_pickup_door_l", true, false) as Node3D
	if arg.has("nobody"):
		for n in car.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).transparency = 0.6
	var man: Node3D = (load("res://game/art/survivor/Scavenger.glb") as PackedScene).instantiate()
	add_child(man)
	(load("res://game/art/survivor/scav_finish.gd") as GDScript).apply(man)
	var sk: Skeleton3D = man.find_children("*", "Skeleton3D", true, false)[0]
	if NorthJoints.fits(sk):
		var nj := NorthJoints.new()
		nj.setup(sk)
		sk.add_child(nj)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = float(arg.get("fov", "34"))
	cam.near = 0.02
	cam.make_current()
	var clip := "ALSv2_" + String(arg.get("clip", "Entering_PickupVehicle_OtherRoot"))
	var an := AglsLibrary.library("agls_vehicle").get_animation(clip)
	var start: Vector3 = v3.call("start", Vector3(-0.085, 0, -1.553))
	var seat: Vector3 = v3.call("seat", Vector3(0.135, 0.46, -0.36))
	var out := clip.contains("Exiting")
	var n := 0
	for t in String(arg.get("at", "0,1,2,3,4.23")).split_floats(","):
		sk.reset_bone_poses()
		for i in an.get_track_count():
			var b := sk.find_bone(String(an.track_get_path(i)).get_slice(":", 1))
			if b < 0:
				continue
			if an.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, an.rotation_track_interpolate(i, t))
			elif an.track_get_type(i) == Animation.TYPE_POSITION_3D and sk.get_bone_name(b) == "Hips":
				sk.set_bone_pose_position(b, an.position_track_interpolate(i, t) * sk.motion_scale)
		var cv := {}
		for c in ["Extract_Root-Loc_X", "Extract_Root-Loc_Y", "Extract_Root-Loc_Z", "Extract_Root-Rot_Yaw", "Modify_Overlay_Transform"]:
			cv[c] = AglsLibrary.curve_ci("agls_vehicle/" + clip, c.to_lower(), t * 30.0)
		var a := {"p": seat if out else start, "y": 90.0 if out else 0.0}
		var b2 := {"p": start if out else seat, "y": 0.0 if out else 90.0}
		# the start's own frame: forward takes curve Y, sideways X (ExtractedTransformsInterpolation)
		var yaw0 := deg_to_rad(a["y"])
		var fr := Basis(Vector3.UP, yaw0)
		var la: Vector3 = fr.inverse() * (a["p"] as Vector3)
		var lb: Vector3 = fr.inverse() * (b2["p"] as Vector3)
		var l := Vector3(lerpf(la.x, lb.x, cv["Extract_Root-Loc_X"]), lerpf(la.y, lb.y, cv["Extract_Root-Loc_Z"]), lerpf(la.z, lb.z, cv["Extract_Root-Loc_Y"]))
		man.transform = Transform3D(Basis(Vector3.UP, lerp_angle(yaw0, deg_to_rad(b2["y"]), cv["Extract_Root-Rot_Yaw"])), fr * l)
		door.rotation.y = deg_to_rad(50.0 * float(cv["Modify_Overlay_Transform"])) * float(arg.get("doorsign", "1"))
		await get_tree().process_frame
		await get_tree().process_frame
		var s := "SEAT t %.2f root %s door %.0f " % [t, man.position.snapped(Vector3.ONE * 0.01), rad_to_deg(door.rotation.y)]
		for bn in ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftLowerLeg"]:
			s += "%s %s  " % [bn, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bn))).origin.snapped(Vector3.ONE * 0.01)]
		print(s)
		var k := 0
		for c in String(arg.get("cams", "-150:1.6:4.2,-90:1.3:3.6")).split(","):
			var q := c.split(":")
			var az := deg_to_rad(float(q[0]))
			var look: Vector3 = v3.call("look", Vector3(0.1, 1.0, -0.7))
			cam.position = look + Vector3(cos(az), 0, sin(az)) * float(q[2]) + Vector3.UP * (float(q[1]) - look.y)
			cam.look_at(look)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s_%02d_%d.jpg" % [arg.get("out", "/tmp/seat"), n, k], 0.92)
			k += 1
		n += 1
	get_tree().quit()
