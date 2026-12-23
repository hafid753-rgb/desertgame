extends Node
## Renders film moments in the engine, to be laid beside the film's own pictures.
##   match.tscn -- f=440 [to=470 step=1] w=1920 dbg=0 out=/path        one file a frame: out.raw, or out_0440.raw ...

var A := {"f": "440", "w": "1920", "dbg": "0", "out": "/tmp/match", "wait": "6", "rays": "48", "look": "0", "grain": "0"}
var vp: SubViewport
var scene: FilmScene
var cam: Camera3D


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
	scene = FilmScene.new()
	scene.opt = A
	vp.add_child(scene)
	scene.build(cam, A.look != "0")
	scene.show_only(int(A.dbg))
	print("built %d ms" % (Time.get_ticks_msec() - t0))
	scene.blink_ = float(A.get("lids", "-1"))
	var step := float(A.get("step", "1"))
	if scene.live:
		scene.live.share = float(A.get("share", "1"))
		scene.live.from = A.get("from", "")
	var many: PackedStringArray = str(A.f).split(",")             # f=34,72,112: moments far apart, one after the other
	for n in many:
		var f := float(n)
		var to := float(A.get("to", n))
		_look(f)
		for i in int(A.wait):                                     # let the light gather
			if scene.live:
				scene.act(f / 24.0)
			scene.at(f / 24.0, 0.35 / 64.0 if not scene.live else 1e-6)
			await RenderingServer.frame_post_draw
			print("  light %d: %d ms" % [i, Time.get_ticks_msec() - t0])
		if scene.look and many.size() > 1:
			scene.first = true
		var lead := int(A.get("lead", "0"))                        # pictures drawn before the first one kept, so that it has a past: at the film's own speed, or (still=1) with time standing still
		for i in range(lead, 0, -1):
			var g := f if A.has("still") else f - i * step
			_look(g)
			if scene.live:
				scene.act(g / 24.0)
			scene.at(g / 24.0, step / 24.0)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		while f <= to + 1e-4:
			_look(f)
			if scene.live:
				scene.act(f / 24.0)
			scene.at(f / 24.0, step / 24.0)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if absf(f - roundf(f)) < 1e-3:                        # pictures in between only feed the averaging, as they do on a faster screen
				_save(A.out + (".raw" if many.size() < 2 and to <= f and not A.has("to") else "_%04d.raw" % roundi(f)))
				print("frame %d drawn, %d ms" % [roundi(f), Time.get_ticks_msec() - t0])
			f += step
	for n in A.get("read", "").split(",", false):
		scene.boy.read(n, func(b: PackedByteArray):
			var o := FileAccess.open(A.out + "." + n, FileAccess.WRITE)
			o.store_buffer(b)
			o.close())
	await RenderingServer.frame_post_draw
	FilmClock.tell()
	get_tree().quit()


## the film's own lens, or (view=az,up,metres,millimetres) one that looks at his face: az 0 from the front, + from his left; the same numbers go to tools/front_ref.py
func _look(f: float) -> void:
	scene.film_camera(f / 24.0)
	if not A.has("view"):
		return
	var v: PackedStringArray = str(A.view).split(",")
	var i := clampi(roundi(f) - int(scene.boy.man.first), 0, int(scene.boy.man.last) - int(scene.boy.man.first))
	var h: Transform3D = scene.boy.head_xf([i, i, i, i], PackedFloat32Array([0.0, 1.0, 0.0, 0.0]))
	var at_ := h * Vector3(0.0, float(v[4]) if v.size() > 4 else 1.0, 3.0)
	var fw := h.basis.z.normalized()
	var a := atan2(fw.x, fw.z) + deg_to_rad(float(v[0]))
	var up := deg_to_rad(float(v[1]))
	var back := Vector3(sin(a) * cos(up), sin(up), cos(a) * cos(up))
	var right := Vector3.UP.cross(back).normalized()
	cam.global_transform = Transform3D(Basis(right, back.cross(right), back), at_ + back * float(v[2]))
	cam.size = 36.0 / float(v[3]) * cam.near
	if scene.look:
		scene.look.focus = float(v[2]) - 0.05
		scene.look.fstop = 8.0
		scene.look.lens = float(v[3])
	if not told:
		told = true
		var c := FilmBoy.to_film(cam.global_transform.origin)
		print("lens at ", c, " right ", FilmBoy.to_film(right), " up ", FilmBoy.to_film(back.cross(right)), " back ", FilmBoy.to_film(back))


var told := false


func _save(path: String) -> void:
	var im := vp.get_texture().get_image()
	var o := FileAccess.open(path, FileAccess.WRITE)
	o.store_32(im.get_width())
	o.store_32(im.get_height())
	o.store_32(im.get_format())
	o.store_buffer(im.get_data())
	o.close()
