extends Node
## Swing lab: the boy's attacks as the game plays them (animate(): clip
## timing, inertialization, swing weight, the off hand on the grip), one model
## per moment of the swing, side view, plus a blade-trace line.
##   godot --path . --resolution 1900x700 res://tools/swing_lab.tscn -- combo=0 out=<dir>
##   combo = 0/1/2 (light chain), 3 = heavy; moments=0.2,0.4 ; dist=<camera m> ; yaw=<deg>

var MOMENTS: Array = [0.15, 0.3, 0.4, 0.48, 0.56, 0.7, 0.9]


func _ready() -> void:
	var out := "user://shots"
	var combo := 0
	var yaw := 90.0
	var dist := 21.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("combo="):
			combo = int(a.substr(6))
		elif a.begins_with("yaw="):
			yaw = float(a.substr(4))
		elif a.begins_with("moments="):
			MOMENTS = []
			for v in a.substr(8).split(","):
				MOMENTS.append(float(v))
		elif a.begins_with("dist="):
			dist = float(a.substr(5))
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(30), 0)
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.8, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.76, 0.7)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	# sand underfoot (the blade's ground constraint needs a floor)
	var fl := StaticBody3D.new()
	fl.collision_layer = Combat.LAYER_WORLD
	var fcs := CollisionShape3D.new()
	var fbx := BoxShape3D.new()
	fbx.size = Vector3(80, 1, 80)
	fcs.shape = fbx
	fcs.position = Vector3(0, -0.5, 0)
	fl.add_child(fcs)
	var fmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	fmi.mesh = pm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.85, 0.62, 0.42)
	fmi.material_override = fmat
	fl.add_child(fmi)
	root.add_child(fl)
	var heavy := combo == 3
	var models: Array[BoyModel] = []
	var x := -float(MOMENTS.size() - 1) * 0.5 * 2.0
	for m_t in MOMENTS:
		var body := Node3D.new()
		body.add_to_group("player")
		root.add_child(body)
		body.position = Vector3(x, 0, 0)
		body.rotation.y = deg_to_rad(yaw)
		var m := BoyModel.new()
		body.add_child(m)
		m.build()
		m.set_armed(true, true)
		models.append(m)
		var lbl := Label3D.new()
		lbl.text = "t %.2f" % m_t
		lbl.font_size = 34
		lbl.modulate = Color.BLACK
		lbl.position = Vector3(x, 2.2, 0)
		root.add_child(lbl)
		x += 2.0
	var dt := 1.0 / 60.0
	var dur := 1.35 if heavy else 0.9
	# idle a moment (the off hand takes the grip), then run each model's swing
	# up to its moment
	for f in 30:
		for m in models:
			m.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
	var tt := 0.0
	while tt < dur * MOMENTS[-1]:
		tt += dt
		for i in models.size():
			if tt / dur <= MOMENTS[i]:
				models[i].animate(dt, {"state": "HEAVY" if heavy else "ATTACK", "t": tt / dur, "combo": combo, "windup_frac": 0.26 if heavy else 0.36, "active_frac": 0.42 if heavy else 0.54})
		await get_tree().physics_frame
	var cam := Camera3D.new()
	cam.fov = 34
	root.add_child(cam)
	cam.position = Vector3(0, 1.0, dist)
	cam.look_at(Vector3(0, 0.9, 0))
	cam.current = true
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	var name := "swing_%d_%d.png" % [combo, int(yaw)]
	get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("saved ", out.path_join(name))
	get_tree().quit()
