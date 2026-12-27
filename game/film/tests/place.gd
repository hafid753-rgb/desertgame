extends Node
## Test: the game's journey in the film's light, without the boy.  place=x,z (journey metres: what lies where the film has its crest)   eye=x,y,up  to=x,y,up (film metres; up: over
## the sand there)  mm=28  night=20  w=960  lead=8  dbg=N  out=PREFIX
const WIDE := 2.384
var A := {"look": "2", "keep": "14", "face": "0", "boy": "0", "place": "10,403", "eye": "0,4,2.2", "to": "-20,-160,8", "mm": "28", "w": "960"}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var q := a.split("=", true, 1)
		if q.size() == 2:
			A[q[0]] = q[1]
	var vp := SubViewport.new()
	var w := int(A.w)
	vp.size = Vector2i(w, int(round(w / float(A.get("wide", WIDE)) / 2.0)) * 2)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.use_hdr_2d = true
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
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
	var scene := FilmScene.new()
	scene.opt = A
	scene.ends = false
	var q := str(A.place).split(",")
	var t0 := Time.get_ticks_msec()
	scene.place = load("res://game/film/live/film_place.gd").new(float(q[0]), float(q[1]))
	scene.place.build(self, A.has("bare"))
	print("built in %d ms" % (Time.get_ticks_msec() - t0))
	print("memory: %d MB" % (OS.get_static_memory_usage() >> 20))
	await scene.place.measure(self)
	print("measured; memory: %d MB, on the card %d MB" % [OS.get_static_memory_usage() >> 20, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) >> 20])
	vp.add_child(scene)
	scene.build(cam)
	await scene.place.show_in(scene)
	if A.has("dbg"):
		scene.show_only(int(A.dbg))
	scene.land.exact = true
	var e := str(A.eye).split(",")
	var o := str(A.to).split(",")
	var a := Vector2(float(e[0]), float(e[1]))
	var b := Vector2(float(o[0]), float(o[1]))
	var from := FilmBoy.from_film(Vector3(a.x, a.y, scene.land.height(a) + float(e[2])))
	var to := FilmBoy.from_film(Vector3(b.x, b.y, scene.land.height(b) + float(o[2])))
	cam.look_at_from_position(from, to)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 36.0 / float(A.mm) * cam.near
	scene.look.focus = float(A.get("focus", "60"))
	scene.look.fstop = float(A.get("fstop", "8"))
	scene.look.lens = float(A.mm)
	print("scene is there; memory: %d MB, on the card %d MB" % [OS.get_static_memory_usage() >> 20, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) >> 20])
	var night := float(A.get("night", "20"))
	var lead := int(A.get("lead", "8"))
	for i in lead:
		scene.at(575.0 / 24.0, 1.0 / 24.0, a, night)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	var f := FileAccess.open(str(A.out) + "_0000.raw", FileAccess.WRITE)
	f.store_32(im.get_width())
	f.store_32(im.get_height())
	f.store_32(im.get_format())
	f.store_buffer(im.get_data())
	f.close()
	print("done, %.2f million triangles, %d ms in all" % [vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6, Time.get_ticks_msec() - t0])
	get_tree().quit()
