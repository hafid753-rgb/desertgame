extends SceneTree
## Pictures of a finished piece: godot --path . -s tools/town/look.gd -- <out folder> <piece, e.g. 2_0> <views.json> [names,with,commas]
## views.json: {"name": [[eye x, height over the ground, z], [at x, height, z], fov]}
const SKY := "res://game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr"      # (as in shooter.gd)
const SKY_SUN := 216.0
var stage: Node3D
var piece: TownPiece

func _initialize() -> void:
	_go()

func _y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -20, z))
	var hit := stage.get_world_3d().direct_space_state.intersect_ray(q)
	while hit and not hit["collider"].is_in_group("sand"):
		q.exclude = q.exclude + [hit["rid"]]
		hit = stage.get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else 0.0

func _go() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	stage = Node3D.new()
	root.add_child(stage)
	_light()
	piece = TownPiece.open(a[1])
	stage.add_child(piece)
	var c := Camera3D.new()
	c.far = 1500.0
	stage.add_child(c)
	c.current = true
	await physics_frame
	await physics_frame
	var views: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[2]))
	var first := true
	for n: String in views:
		if a.size() > 3 and n not in a[3].split(","):
			continue
		var v: Array = views[n]
		var e := Vector3(v[0][0], _y(v[0][0], v[0][2]) + v[0][1], v[0][2])
		var t := Vector3(v[1][0], _y(v[1][0], v[1][2]) + v[1][1], v[1][2])
		c.fov = v[2]
		c.look_at_from_position(e, t)
		var t0 := Time.get_ticks_msec()
		var worst := 0
		while true:
			var t1 := Time.get_ticks_msec()
			if piece.walk(e):
				break
			worst = maxi(worst, Time.get_ticks_msec() - t1)
			await process_frame
		RenderingServer.render_loop_enabled = true
		if first:                       # (a heavy material is drawn without the sun until its own program is ready)
			first = false
			root.size = Vector2i(320, 180)
			for i in 25:
				await process_frame
			OS.delay_msec(1500)
			root.size = Vector2i(1280, 720)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0] + "/" + n + ".png")
		RenderingServer.render_loop_enabled = false
		print(n, ": triangles ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " video MB ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6), " blocks up in ", t1_(t0), " ms, longest ", worst)
	quit()

func t1_(t0: int) -> int:
	return Time.get_ticks_msec() - t0

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18, -129, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 3.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_max_distance = 90
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	stage.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load(SKY)
	env.sky.sky_material = pano
	var s := sun.global_basis.z
	env.sky_rotation = Vector3(0, deg_to_rad(SKY_SUN) - atan2(s.x, -s.z), 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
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
	var w := WorldEnvironment.new()
	w.environment = env
	stage.add_child(w)
