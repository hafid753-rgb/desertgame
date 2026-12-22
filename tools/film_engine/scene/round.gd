extends Node
## Tool: the desert as it looks from where the sword is, one side of a cube a run, for what steel mirrors (tools/round.py folds the six into round.tex).
##   round.tscn -- face=0 dbg=0 out=/path        (dbg 0: light by moon and sky, 4: how much the sand has darkened with distance, 5: which way it faces)

func _ready() -> void:
	var A := {}
	for a in OS.get_cmdline_user_args():
		var q := a.split("=")
		if q.size() == 2:
			A[q[0]] = q[1]
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.use_hdr_2d = true
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.near = 0.05
	cam.far = 9000.0
	cam.fov = 90.0
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	cam.environment = env
	RenderingServer.global_shader_parameter_set("film_dbg", int(A.get("dbg", "0")))
	var scene := FilmScene.new()
	scene.opt = {"boy": "0", "fire": "0"}
	vp.add_child(scene)
	scene.build(cam, false)
	scene.mat("sand").set_shader_parameter("u_air", 0.0)
	scene.at(477.0 / 24.0, 1.0 / 24.0)
	var d: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][int(A.face)]
	cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(-0.35, 0.5, -0.2)).looking_at(Vector3(-0.35, 0.5, -0.2) + d, Vector3(0, 0, -1) if absf(d.y) > 0.5 else Vector3.UP)
	for i in 2:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	var o := FileAccess.open(A.out + ".raw", FileAccess.WRITE)
	o.store_32(im.get_width())
	o.store_32(im.get_height())
	o.store_32(im.get_format())
	o.store_buffer(im.get_data())
	o.close()
	get_tree().quit()
