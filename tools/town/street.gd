extends SceneTree
## Pictures of a finished house in its street, in the game's evening light:
## godot --path . -s tools/town/street.gd -- <out folder> <house, e.g. 3a>
## From left to right: enterable, shut, in ruins; across the street the `far` ones.
const SKY := "res://game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr"      # (as in shooter.gd)
const SKY_SUN := 216.0
const HOUSES := "res://game/shooter/town/houses/"
var stage: Node3D

func _initialize() -> void:
	_go()

func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var only := a[2].split(",") if a.size() > 2 else PackedStringArray()
	stage = Node3D.new()
	root.add_child(stage)
	_light()
	_ground()
	var tris := 0
	var t0 := Time.get_ticks_usec()
	for i in 3:
		var b := RuinBlock.new()
		b.name = ["Open", "Shut", "Ruin"][i]
		stage.add_child(b)
		b.position = Vector3((1 - i) * -16.0, 0, 8.0)
		var t := Time.get_ticks_usec()
		b.stand(HOUSES + a[1] + str(i) + "_" + ["open", "shut", "ruin"][i] + ".ruin")
		b.hang(5)
		print(b.name, " stands in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	for i in 3:
		var f := RuinBlock.new()
		stage.add_child(f)
		f.position = Vector3(i * 16.0 + 12.0, 0, -8.0)
		f.rotation.y = PI
		f.stand(HOUSES + a[1] + str(i) + "_far.ruin")
	for x: float in [-22.0, 10.0]:
		var pole: Array[Transform3D] = [Transform3D(Basis(), Vector3(x, 0, 3.0))]
		ZeinaProps.scatter(stage, "power_pole_a", pole)
	ZeinaProps.tree(stage, "street_tree", Transform3D(Basis(), Vector3(7.6, 0, 2.4)))
	var car := ZeinaProps.car("saloon", "white", "dusty", 3)
	stage.add_child(car)
	car.position = Vector3(-6.5, 0.0, -2.2)
	car.rotation.y = PI / 2
	var c := Camera3D.new()
	c.far = 900.0
	stage.add_child(c)
	c.current = true
	# (the open house's own corner is at (-16, 0.2, 8); u to +x, v to +z)
	var o := Vector3(-16, 0, 8)
	var views := {
		"1_street": [Vector3(-23.0, 1.7, -4.5), Vector3(-4, 2.6, 9.0), 68.0],
		"2_front": [o + Vector3(9.6, 1.7, -9.6), o + Vector3(5.6, 3.2, 0), 66.0],
		"3_yard": [o + Vector3(9.4, 1.65, -3.5), o + Vector3(4.6, 2.4, 1.0), 82.0],
		"4_shut": [Vector3(11.0, 1.7, -2.2), Vector3(5.6, 3.0, 8.0), 74.0],
		"5_ruin": [Vector3(26.0, 1.7, -2.6), Vector3(21.5, 3.0, 8.0), 74.0],
		"6_above": [Vector3(-34.0, 17.0, -13.0), Vector3(-3, 1.0, 11.0), 55.0],
		"7_salon": [o + Vector3(4.6, 1.85, 4.6), o + Vector3(0.8, 1.0, 0.6), 78.0],
		"8_family": [o + Vector3(11.4, 1.85, 11.4), o + Vector3(6.0, 1.0, 8.6), 78.0],
		"9_hall": [o + Vector3(6.25, 1.85, 0.6), o + Vector3(6.6, 1.2, 8.0), 78.0]}
	# (a heavy material is drawn without the sun until its own program is ready)
	root.size = Vector2i(320, 180)
	c.look_at_from_position(Vector3(-34, 17, -13), Vector3(-3, 1, 11))
	for i in 40:
		await process_frame
	OS.delay_msec(1500)
	root.size = Vector2i(1280, 720)
	for n: String in views:
		if not only.is_empty() and n.left(1) not in only:
			continue
		var v: Array = views[n]
		c.fov = v[2]
		c.look_at_from_position(v[0], v[1])
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0] + "/" + n + ".png")
		print(n, " triangles ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

func _ground() -> void:
	var g := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(400, 400)
	var m := RuinBlock.material("Drift")                  # (the same sand as lies against the walls)
	p.material = m
	g.mesh = p
	stage.add_child(g)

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
