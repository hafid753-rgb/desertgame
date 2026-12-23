extends Node3D
## Contact sheet of the district's props and trees: godot … tools/zeina/sheet.tscn -- out=/tmp/s.jpg [only=palm,tyre] [cell=2.4] [cols=10] [h=0.6]
func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var list := []
	for n: String in ZeinaProps.names():
		var ok := not arg.has("only")
		for o in String(arg.get("only", "")).split(",", false):
			ok = ok or n.begins_with(o)
		if ok:
			list.append(n)
	list.sort()
	var cell := float(arg.get("cell", "2.4"))
	var cols := int(arg.get("cols", "12"))
	var rows := ceili(list.size() / float(cols))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fb0bd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c4d2e0")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.light_color = Color("ffe3c0")
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80
	sun.rotation_degrees = Vector3(-42, -38, 0)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	(fl.mesh as PlaneMesh).size = Vector2(400, 400)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("9c8a72")
	fl.material_override = fm
	add_child(fl)
	if arg.has("cars"):
		list.clear()
		var k := 0
		for c in String(arg["cars"]).split(",", false):
			var q := c.split(":")
			var n := ZeinaProps.car(q[0], q[1], q[2], k + 3)
			n.position = Vector3((k % cols - (cols - 1) * 0.5) * cell, 0, (k / cols) * cell * 0.62)
			n.rotation.y = deg_to_rad(float(arg.get("yaw", "-35")))
			add_child(n)
			k += 1
		rows = ceili(k / float(cols) * 0.62)
	for i in list.size():
		var me := ZeinaProps.mesh(list[i])
		var n := MeshInstance3D.new()
		n.mesh = me
		add_child(n)
		var size := me.get_aabb().size
		var k := minf(1.0, cell * 0.8 / maxf(maxf(size.x, size.z), size.y * 0.8)) if not arg.has("true") else 1.0
		if maxf(size.x, maxf(size.y, size.z)) < cell * 0.3 and not arg.has("true"):
			k = cell * 0.55 / maxf(size.x, maxf(size.y, size.z))
		n.scale = Vector3.ONE * k
		n.position = Vector3((i % cols - (cols - 1) * 0.5) * cell, 0, (i / cols) * cell * 1.15)
		var l := Label3D.new()
		l.text = list[i]
		l.pixel_size = cell * 0.0016
		l.font_size = 64
		l.modulate = Color.BLACK
		l.outline_size = 0
		l.position = n.position + Vector3(0, 0.02, cell * 0.52)
		l.rotation.x = -PI / 2
		add_child(l)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = float(arg.get("fov", "24"))
	var w := cols * cell
	var d: float = w * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) / (float(get_viewport().size.x) / get_viewport().size.y) * 1.05
	var mid := Vector3(0, float(arg.get("h", "0.2")) * cell, (rows - 1) * cell * 0.55)
	cam.position = mid + Vector3(0, sin(deg_to_rad(float(arg.get("pitch", "38")))), cos(deg_to_rad(float(arg.get("pitch", "38"))))) * maxf(d, rows * cell * 1.9)
	cam.look_at(mid)
	cam.make_current()
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(arg.get("out", "/tmp/s.jpg"), 0.92)
	print("SHEET ", list.size())
	get_tree().quit()
