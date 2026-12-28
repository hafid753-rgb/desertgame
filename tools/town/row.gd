extends SceneTree
## Pictures of a row of trial houses (tools/town/row.py) in the game's afternoon light:
## godot --path . -s tools/town/row.gd -- <picture folder> <folder of the row> [views, comma] [state, e.g. far] [width x height]
## Views: street, back, above; f<n> the front of house n, d<n> its door, i<n> the same from inside its yard, or raw x,y,z,tx,ty,tz,fov with ; between them.
var stage: Node3D
var look: GDScript


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame                                  # (the game's singletons are there from now on)
	look = load("res://game/shooter/look/look.gd")
	var a := OS.get_cmdline_user_args()
	var state := a[3] if a.size() > 3 else ""
	stage = Node3D.new()
	root.add_child(stage)
	_light()
	_ground()
	var at := FileAccess.get_file_as_string(a[1] + "/row.txt").split_floats(" ")
	var info := {}
	var total := 0
	for f in DirAccess.get_files_at(a[1]):
		if not f.ends_with(".ruin") or (state != "" and not f.ends_with(state + ".ruin")):
			continue
		var b := RuinBlock.new()
		b.apart = true
		stage.add_child(b)
		b.stand(a[1] + "/" + f)
		b.hang(5)
		var box := AABB()
		for c in b.get_children():
			if c is MeshInstance3D and c.name == "Wall":
				box = (c as MeshInstance3D).get_aabb()
		for s: Dictionary in b.head["surfaces"]:
			total += int(s["nt"])
		info[int(f.left(2))] = box
	print("triangles in the files: ", total)
	var c := Camera3D.new()
	c.far = 900.0
	stage.add_child(c)
	c.current = true
	var size := (a[4] if a.size() > 4 else "1280x720").split("x")
	root.size = Vector2i(320, 180)
	root.msaa_3d = Viewport.MSAA_4X                      # (the game: FSR2 or MSAA)
	c.look_at_from_position(Vector3(-10, 14, -24), Vector3(60, 0, 8))
	for i in 25:
		await process_frame
	OS.delay_msec(1200)                                  # (a heavy material is drawn without the sun until its own program is ready)
	root.size = Vector2i(int(size[0]), int(size[1]))
	for n: String in a[2].split(";"):
		var e := Vector3.ZERO
		var t := Vector3.ZERO
		c.fov = 60.0
		if n == "street":
			e = Vector3(at[0] - 9.0, 1.7, -9.5)
			t = Vector3(at[0] + 34.0, 3.0, 1.0)
		elif n == "back":
			e = Vector3(at[at.size() - 1] + 20.0, 1.7, -9.5)
			t = Vector3(at[at.size() - 1] - 26.0, 3.0, 1.0)
		elif n == "above":
			e = Vector3(at[0] - 14.0, 17.0, -24.0)
			t = Vector3(at[0] + 36.0, 0.0, 6.0)
		elif n.contains(","):
			var q := n.split_floats(",")
			e = Vector3(q[0], q[1], q[2])
			t = Vector3(q[3], q[4], q[5])
			c.fov = q[6]
		else:
			var k := int(n.substr(1))
			var b: AABB = info[k]
			var x := b.position.x + b.size.x * 0.5
			match n.left(1):
				"f":
					e = Vector3(x + b.size.x * 0.32, 1.7, b.position.z - 10.5)
					t = Vector3(x, minf(b.size.y * 0.40, 4.2), b.position.z + 3.0)
					c.fov = 58.0
				"d":
					e = Vector3(x - 1.5, 1.7, b.position.z - 4.5)
					t = Vector3(x + 0.5, 1.7, b.position.z)
				"i":
					e = Vector3(x + b.size.x * 0.25, 1.7, b.position.z + 0.9)
					t = Vector3(x - 1.5, 2.6, b.position.z + 8.0)
					c.fov = 84.0
		c.look_at_from_position(e, t)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0] + "/" + n.replace(",", "_").left(40) + ".png")
		print(n, " triangles ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()


func _ground() -> void:
	var g := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(700, 700)
	p.material = RuinBlock.material("Drift")              # (the same sand as lies against the walls)
	g.mesh = p
	stage.add_child(g)


func _light() -> void:                                    # the game's own (game/shooter/look/look.gd)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	stage.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	look.afternoon(sun, env)
	look.paint(env)
	env.glow_enabled = false
	var w := WorldEnvironment.new()
	w.environment = env
	stage.add_child(w)
