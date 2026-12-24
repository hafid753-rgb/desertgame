extends "res://game/journey/journey.gd"
## Photographs ruins by themselves on a flat ground in the level's light.
##   … res://tools/ruins/look.tscn -- ruin=/tmp/a.ruin[,…] out=/tmp/a cam=x,y,z,tx,ty,tz,fov[/…] [names=a,b] [plain]
var eye: Camera3D


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	_build_environment()
	var light: Object = (load("res://game/shooter/shooter.gd") as GDScript)
	_light_like(light)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	g.material_override = preload("res://game/shooter/zeina_dress.gd").ground(2)
	g.position.y = float(arg.get("ground", "0"))
	add_child(g)
	for f in String(arg["ruin"]).split(","):
		var t := Time.get_ticks_msec()
		var b := RuinBlock.new()
		add_child(b)
		b.stand(f)
		for i in b.doors.size():
			b.doors[i].stand([0.0, 0.55, 1.0, 0.8, 0.3][i % 5] if b.doors[i].kind != "wardrobe" else float(i % 2), i * 7 + 1)
		print("LOOK %s stands after %d ms" % [f, Time.get_ticks_msec() - t])
	eye = Camera3D.new()
	eye.near = 0.05
	eye.far = 2600.0
	add_child(eye)
	for i in 4:
		await get_tree().process_frame
	var names := String(arg.get("names", "")).split(",", false)
	var k := 0
	for c in String(arg["cam"]).split("/", false):
		var v := c.split_floats(",")
		eye.global_position = Vector3(v[0], v[1], v[2])
		eye.look_at(Vector3(v[3], v[4], v[5]), Vector3.BACK if absf(v[0] - v[3]) + absf(v[2] - v[5]) < 0.01 else Vector3.UP)
		eye.fov = v[6] if v.size() > 6 else 60.0
		var t := Time.get_ticks_msec()
		RenderingServer.render_loop_enabled = true
		for i in int(arg.get("warm", "3")):
			await RenderingServer.frame_post_draw
		var n: String = names[k] if k < names.size() else str(k)
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [arg.get("out", "/tmp/r"), n], 0.93)
		RenderingServer.render_loop_enabled = false
		print("LOOK %s %d ms" % [n, Time.get_ticks_msec() - t])
		k += 1
	print("LOOK done")
	get_tree().quit()


## The street's own light: shooter.gd's _zeina_light on this scene's sun and sky.
func _light_like(_s: Object) -> void:
	sun.rotation_degrees = Vector3(-18, -129, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 3.1
	sun.light_angular_distance = 0.6
	sun.shadow_blur = 0.8
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.20
	sun.directional_shadow_split_3 = 0.45
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr")
	env.sky.sky_material = pano
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	var to_sun := sun.global_basis.z
	env.sky_rotation = Vector3(0, deg_to_rad(216.0) - atan2(to_sun.x, -to_sun.z), 0)
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.92
	env.tonemap_white = 8.0
	env.fog_light_color = Color(0.80, 0.68, 0.53)
	env.fog_sun_scatter = 0.22
	env.fog_aerial_perspective = 0.45
	env.fog_depth_begin = 18
	env.fog_depth_end = 620
	env.fog_depth_curve = 1.15
	env.fog_density = 0.90
	env.fog_sky_affect = 0.30
	env.volumetric_fog_enabled = false
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssil_intensity = 0.9
	env.ssr_enabled = false
	env.glow_hdr_threshold = 1.2
	env.glow_intensity = 0.35
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.10
