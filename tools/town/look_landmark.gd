extends SceneTree
## Pictures of a landmark's drawings: godot --path . -s tools/town/look_landmark.gd -- <out folder> <folder of .ruin files> <views.json> <names,with,commas> [near|far] [night] [fine]
## (fine: at twice the size and made smaller again, with the desktop game's bloom; best with --rendering-method forward_plus)
## views.json (written by tools/town/compare.py): {"name": {"eye": [x, y, z], "at": [x, y, z], "up": [x, y, z], "f": pixels, "cx": pixels, "cy": pixels, "size": [w, h]}}
var stage: Node3D
var fine := false
var look: GDScript                            # game/shooter/look/look.gd: read when the game's singletons are there, which it names

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	look = load("res://game/shooter/look/look.gd")
	var a := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	root.use_debanding = true
	stage = Node3D.new()
	root.add_child(stage)
	var which := a[4] if a.size() > 4 else "near"
	fine = a.has("fine")
	var lamps := Lamps.of(a[1])
	if lamps:
		stage.add_child(lamps.glow())
	for f in DirAccess.get_files_at(a[1]):
		if f.ends_with(".ruin") and (f.begins_with(which) or f.begins_with("both") or (which == "near" and f.begins_with("in"))):
			var b := RuinBlock.new()
			b.lamps = lamps
			stage.add_child(b)
			b.stand(a[1].path_join(f))
			for c in b.get_children():
				if c is GeometryInstance3D:
					c.visibility_range_end = 0.0
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[2]))
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.current = true
	var first := true
	for n: String in a[3].split(","):
		var v: Dictionary = views[n]
		_light(v)
		var wh := Vector2i(v["size"][0], v["size"][1])
		var near_ := 0.3
		var k: float = wh.y / float(v["high"])
		cam.set_frustum(near_ * wh.y / (v["f"] * k), Vector2(-near_ * v.get("cx", 0.0) / v["f"], near_ * v["cy"] / v["f"]), near_, 1500.0)
		cam.look_at_from_position(_v(v["eye"]), _v(v["at"]), _v(v["up"]))
		RenderingServer.render_loop_enabled = true
		if first:
			first = false
			root.size = Vector2i(320, 214)
			for i in 25:
				await process_frame
			OS.delay_msec(1500)
		root.size = wh * (2 if fine else 1)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if fine:
			img.resize(wh.x, wh.y, Image.INTERPOLATE_LANCZOS)
		img.save_png(a[0] + "/" + n + ".png")
		RenderingServer.render_loop_enabled = false
		print(n, ": triangles ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

var _lit: Node3D
func _light(v: Dictionary) -> void:
	if _lit:
		_lit.free()
	_lit = Node3D.new()
	stage.add_child(_lit)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	_lit.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.fog_enabled = v.get("fog", false)
	env.fog_mode = Environment.FOG_MODE_DEPTH
	look.light(sun, env)                                           # the game's own light and colours
	look.paint(env)
	env.glow_enabled = fine and env.glow_enabled
	sun.directional_shadow_max_distance = v.get("shade", 260)
	if v.has("sun") and not Lamps.lit:                                               # another hour: the sun of a photograph to compare with
		sun.rotation_degrees = Vector3(v["sun"][0], v["sun"][1], 0)
		if v["sun"][0] < -30:
			sun.light_color = Color(1.0, 0.95, 0.88)
		var z := sun.basis.z
		env.sky_rotation = Vector3(0, deg_to_rad(look.SKY_SUN) - atan2(z.x, -z.z), 0)
	if v.get("flat", false):                                       # the surfaces' own colours, without any light (to compare with standalone.py's file)
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
		env.adjustment_enabled = false
	root.debug_draw = Viewport.DEBUG_DRAW_UNSHADED if v.get("flat", false) else Viewport.DEBUG_DRAW_DISABLED
	var w := WorldEnvironment.new()
	w.environment = env
	_lit.add_child(w)
	var ground := MeshInstance3D.new()
	if v.get("ground", true):
		var p := PlaneMesh.new()
		p.size = Vector2(900, 900)
		ground.mesh = p
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.46, 0.38, 0.29)
		ground.material_override = m
		ground.position = Vector3(-440, v.get("floor", -0.9), -200)
	_lit.add_child(ground)
