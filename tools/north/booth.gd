extends Node3D
## North's photo booth: the character alone in the game's late light, from fixed
## views. godot --path . --rendering-method forward_plus res://tools/north/booth.tscn -- out=/tmp/n [glb=res://...] [views=0,1,2]
const VIEWS := [[0.0, 0.95, 4.6, 25.0], [0.65, 0.95, 4.6, 25.0], [PI, 0.95, 4.6, 25.0], [PI * 0.5, 0.95, 4.6, 25.0],
	[0.0, 1.66, 1.0, 25.0], [0.7, 1.66, 1.0, 25.0], [0.25, 1.3, 2.0, 25.0], [PI - 0.5, 1.3, 2.0, 25.0], [0.4, 0.45, 2.2, 25.0],
	[0.25, 1.70, 0.62, 25.0], [0.35, 0.62, 0.9, 25.0], [-0.9, 0.86, 1.2, 25.0], [0.9, 0.86, 1.2, 25.0], [2.2, 0.86, 1.2, 25.0],
	[1.3, 1.36, 1.2, 25.0], [-1.3, 1.36, 1.2, 25.0], [1.5, 0.86, 1.0, 22.0], [-1.5, 0.86, 1.0, 22.0]]

func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var actor: Node3D = (load(arg.get("glb", "res://game/art/survivor/NorthRig.glb")) as PackedScene).instantiate()
	add_child(actor)
	var scav := load("res://game/art/survivor/scav_finish.gd") as GDScript
	(scav if scav.is_him(actor) else load("res://game/art/survivor/finish.gd") as GDScript).apply(actor)
	if arg.has("parts"):                                             # every mesh in a flat colour of its own, to see what is what
		var hue := 0.0
		for m: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
			for k in m.mesh.get_surface_count():
				var flat := StandardMaterial3D.new()
				flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				flat.cull_mode = BaseMaterial3D.CULL_DISABLED
				flat.albedo_color = Color.from_hsv(fmod(hue, 1.0), 0.9, 0.95 if k % 2 == 0 else 0.6)
				print("PART %s %d %s" % [m.name, k, flat.albedo_color.to_html(false)])
				m.set_surface_override_material(k, flat)
				hue += 0.13
	if arg.has("blink"):
		for l in scav.lids(actor):
			(l[0] as MeshInstance3D).set_blend_shape_value(l[1], float(arg["blink"]))
	# arms down from the bind pose
	var sk: Skeleton3D = actor.find_children("*", "Skeleton3D", true, false)[0]
	for s in [["LeftUpperArm", -1.0], ["RightUpperArm", 1.0]]:
		var i := sk.find_bone(s[0])
		var g := sk.get_bone_global_pose(i).basis
		var pg := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis
		sk.set_bone_pose_rotation(i, (pg.inverse() * Basis(Vector3.BACK, deg_to_rad(68.0) * s[1]) * g).get_rotation_quaternion())
	# and the soles on the floor
	for n in ["LeftFoot", "RightFoot"]:
		var i := sk.find_bone(n)
		var g := sk.get_bone_global_pose(i).basis
		var pg := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis
		sk.set_bone_pose_rotation(i, (pg.inverse() * Basis(Vector3.RIGHT, deg_to_rad(float(arg.get("sole", "30")))) * g).get_rotation_quaternion())
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8a8378")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8c8d8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l in [[Vector3(-2.2, 2.6, 2.6), Color("ffe2bd"), 1.5, true], [Vector3(2.4, 1.6, -2.0), Color("ffc98c"), 0.7, false]]:
		var d := DirectionalLight3D.new()
		add_child(d)
		d.light_color = l[1]
		d.light_energy = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 9
		d.position = l[0]
		d.look_at(Vector3.UP * 1.0)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	(fl.mesh as PlaneMesh).size = Vector2(12, 12)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("9a8468")
	fl.material_override = fm
	add_child(fl)
	var cam := Camera3D.new()
	cam.near = 0.03
	add_child(cam)
	cam.current = true
	get_viewport().msaa_3d = Viewport.MSAA_4X
	if arg.has("turn"):                     # one turn, full length and then close, as numbered frames
		for k in int(arg["turn"]):
			var t := float(k) / float(arg["turn"])
			var close := smoothstep(0.0, 1.0, clampf((t - 0.62) / 0.14, 0.0, 1.0))
			actor.rotation.y = t * TAU / 0.62 if t < 0.62 else 0.55 * sin((t - 0.62) / 0.38 * TAU)
			cam.fov = 25.0
			var h := lerpf(0.93, 1.50, close)
			cam.position = Vector3(0, h + 0.03, lerpf(4.7, 1.75, close))
			cam.look_at(Vector3.UP * h)
			for n in 2:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s_%04d.jpg" % [arg.get("out", "/tmp/n"), k], 0.95)
		get_tree().quit()
		return
	var pick := Array(String(arg.get("views", "0,1,2,3,4,5,6,7,8")).split(",")).map(func(x): return int(x))
	for i in pick:
		var v: Array = VIEWS[i]
		actor.rotation.y = v[0]
		cam.fov = v[3]
		cam.position = Vector3(0, v[1] + 0.03, v[2])
		cam.look_at(Vector3.UP * v[1])
		for n in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%d.jpg" % [arg.get("out", "/tmp/n"), i], 0.93)
	get_tree().quit()
