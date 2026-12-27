extends SceneTree
## Pictures of a landmark's drawings: godot --path . -s tools/town/look_landmark.gd -- <out folder> <folder of .ruin files> <views.json> <names,with,commas> [near|far]
## views.json (written by tools/town/compare.py): {"name": {"eye": [x, y, z], "at": [x, y, z], "up": [x, y, z], "f": pixels, "cx": pixels, "cy": pixels, "size": [w, h]}}
const Look := preload("res://tools/town/look.gd")
var stage: Node3D

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	stage = Node3D.new()
	root.add_child(stage)
	var which := a[4] if a.size() > 4 else "near"
	for f in DirAccess.get_files_at(a[1]):
		if f.ends_with(".ruin") and (f.begins_with(which) or f.begins_with("both") or (which == "near" and f.begins_with("in"))):
			var b := RuinBlock.new()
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
		root.size = wh
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0] + "/" + n + ".png")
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
	var s: Array = v.get("sun", [-18, -129])
	sun.rotation_degrees = Vector3(s[0], s[1], 0)
	sun.light_color = Color(1.0, 0.86, 0.68) if s[0] > -30 else Color(1.0, 0.95, 0.88)
	sun.light_energy = 3.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = v.get("shade", 260)
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_lit.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load(Look.SKY)
	env.sky.sky_material = pano
	var z := sun.basis.z
	env.sky_rotation = Vector3(0, deg_to_rad(Look.SKY_SUN) - atan2(z.x, -z.z), 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	if v.get("fog", false):
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = Color(0.80, 0.68, 0.53)
		env.fog_sun_scatter = 0.22
		env.fog_aerial_perspective = 0.45
		env.fog_depth_begin = 18
		env.fog_depth_end = 620
		env.fog_depth_curve = 1.15
		env.fog_density = 0.90
		env.fog_sky_affect = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.92
	env.tonemap_white = 8.0
	if v.get("flat", false):                                       # the surfaces' own colours, without any light (to compare with standalone.py's file)
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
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
