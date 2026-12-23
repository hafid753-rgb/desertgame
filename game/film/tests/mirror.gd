extends Node
## Test: the game's own boy (BoyModel) plays a clip, the film's boy does the same on the film's dune. Runs inside the game's project.
## clip=Roll at=0,0.25,0.5 (parts of the clip, one picture each)   or   run=1 to=2 fps=30 (moving)   view=azimuth,height,metres,millimetres  out=PREFIX  w=  armed=1  both=1 (the game's boy beside him)
const WIDE := 2.384
var A := {"look": "2", "live": "1", "hair": "0.25", "keep": "14", "rays": "3"}
var vp: SubViewport
var cam: Camera3D
var scene: FilmScene
var boy: BoyModel
var mirror: FilmMirror


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var q := a.split("=", true, 1)
		if q.size() == 2:
			A[q[0]] = q[1]
	vp = SubViewport.new()
	var w := int(A.get("w", "960"))
	vp.size = Vector2i(w, int(round(w / float(A.get("wide", WIDE)) / 2.0)) * 2)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.use_hdr_2d = true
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
	scene.ends = false
	vp.add_child(scene)
	scene.build(cam)
	scene.film_camera(20.0)
	scene.live.from = "start_612"
	boy = BoyModel.new()
	add_child(boy)
	boy.build({})
	boy.visible = false
	boy.foot_plant = false
	boy.set_armed(A.get("armed", "1") == "1", true)
	mirror = FilmMirror.new(scene.rig, boy)
	print("blade along ", mirror.blade_axis, " edge ", mirror.edge_axis)
	# where he stands: on the crest, facing north like the film's boy
	var home := Vector2(0.029, -0.434)
	var g := scene.land.height(home)
	mirror.shift = Vector3(home.x, home.y, g)
	boy.rotation.y = PI
	var clip := str(A.get("clip", "HeavyIdle"))
	var n := 0
	if A.get("run", "0") == "1":
		var fps := float(A.get("fps", "30"))
		boy.anim.play(clip)
		var every := int(A.get("every", "1"))
		var from := float(A.get("from", "0"))
		for i in int(float(A.get("to", "2")) * fps):
			await _step(1.0 / fps, i / fps >= from - 0.3)
			if i / fps >= from and i % every == 0:
				_save(n)
				n += 1
	else:
		var len_ := boy.anim.get_animation(clip).length
		for p in str(A.get("at", "0")).split_floats(","):
			boy.anim.play(clip)
			boy.anim.seek(p * len_, true)
			boy.anim.pause()
			if n == 0:                                                    # let the cloth fall
				for k in int(A.get("settle", "40")):
					await _step(1.0 / 30.0, false)
			for k in int(A.get("wait", "10")):
				await _step(1.0 / 30.0, k >= int(A.get("wait", "10")) - 7)
			_save(n)
			n += 1
	print("done ", n)
	get_tree().quit()


func _look() -> void:
	var v := str(A.get("view", "180,8,3.2,30")).split_floats(",")
	var r := mirror.rig
	var p: Vector3 = r.X[r.ix.spine02] * Vector3(1, 1, 0.55) + Vector3(0, 0, 0.45 * mirror.shift.z)
	var az := deg_to_rad(v[0])
	var up := deg_to_rad(v[1])
	var d := Vector3(sin(az) * cos(up), -cos(az) * cos(up), sin(up))           # 0: from in front (north), + from his left
	var at_ := p + d * v[2]
	at_.z = maxf(at_.z, scene.land.height(Vector2(at_.x, at_.y)) + 0.15)
	cam.global_transform = Transform3D(Basis(), FilmBoy.from_film(at_)).looking_at(FilmBoy.from_film(p), Vector3.UP)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 36.0 / v[3] * cam.near
	scene.look.focus = at_.distance_to(p)
	scene.look.fstop = 4.0
	scene.look.lens = v[3]


var night := 31.0


func _step(dt: float, draw: bool) -> void:
	await get_tree().process_frame                                       # (the skeleton has its new pose now)
	night += dt
	mirror.pose()
	scene.boy.hold = mirror.hold
	scene.live.share = 1.0
	scene.live.wind = FilmWind.WAY * (1.4 * FilmWind.sway(night))
	scene.live.gauze = 1.8 * FilmWind.sway_gauze(night)
	_look()
	scene.at(25.5, dt, Vector2.ZERO, night)
	scene.look.fade = 1.0
	scene.boy.every = 1 if draw else 24
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw


func _save(n: int) -> void:
	var im := vp.get_texture().get_image()
	var o := FileAccess.open(str(A.get("out", "user://mirror")) + "_%04d.raw" % n, FileAccess.WRITE)
	o.store_32(im.get_width())
	o.store_32(im.get_height())
	o.store_32(im.get_format())
	o.store_buffer(im.get_data())
	o.close()
	print("picture ", n)
