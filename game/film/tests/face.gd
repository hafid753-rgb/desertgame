extends Node
## His close-up alone, to be laid beside the film's own pictures (tools/face_cmp.py).
##   face.tscn -- f=72,96 w=960 dbg=0 out=/path

var A := {"f": "72", "w": "960", "dbg": "0", "out": "/tmp/face"}
var vp: SubViewport
var cam: Camera3D
var face: FilmFace


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var q := a.split("=")
		if q.size() == 2:
			A[q[0]] = q[1]
	var t0 := Time.get_ticks_msec()
	vp = SubViewport.new()
	var w := int(A.w)
	vp.size = Vector2i(w, int(round(w / 2.384 / 2.0)) * 2)
	vp.use_hdr_2d = true
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = int(A.get("msaa", "0")) as Viewport.MSAA
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.near = 0.05
	cam.far = 9000.0
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	cam.environment = env
	face = FilmFace.new()
	vp.add_child(face)
	face.build(FilmMesh.load_tex("res://game/film/data/skin_lut.tex", false))
	for m in face.mats:
		m.set_shader_parameter("film_dbg", int(A.dbg))
	if A.has("only"):                                          # only=wets: that part alone
		for c in face.get_children():
			(c as Node3D).visible = (c as MeshInstance3D).material_override in face.get(A.only)
	print("built %d ms" % (Time.get_ticks_msec() - t0))
	for n: String in A.f.split(","):
		var f := float(n)
		for i in 2:
			_at(f)
			await RenderingServer.frame_post_draw
		_at(f)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		var o := FileAccess.open(str(A.out) + "_%04d.raw" % roundi(f), FileAccess.WRITE)
		o.store_32(im.get_width())
		o.store_32(im.get_height())
		o.store_32(im.get_format())
		o.store_buffer(im.get_data())
		o.close()
		print("frame %d drawn, %d ms" % [roundi(f), Time.get_ticks_msec() - t0])
	get_tree().quit()


func _at(f: float) -> void:
	face.read(f / 24.0)
	face.lens(cam)
	face.at(f / 24.0, cam.global_transform)
