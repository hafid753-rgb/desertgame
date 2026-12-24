extends Node
## Test: one or more of the game's jinn on the film's dune, beside the boy as he stands at the film's end. Runs inside the game's project.
## who="dx,dy,scale[,yaw[,mode]];..." (film metres from him, yaw in degrees; scale under 0.5: the small one with eight legs, mode 0 stands 1 walks 2 crouches 3 leaps)  clip=Unarmed_Idle at=0.3   form=1 torn=0 shock=0 ember=0   night=20.0
## view=azimuth,height,metres,millimetres[,look up by]  aim=0 (the first jinn; -1 the boy)  settle=2.5  lead=10  out=PREFIX w=  run=SECONDS fps=24 (moving)
const WIDE := 2.384
const K := FilmMirror.K
var A := {"look": "2", "hair": "0.25", "keep": "14", "rays": "4", "face": "0"}
var vp: SubViewport
var cam: Camera3D
var scene: FilmScene
var js := []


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
	get_viewport().disable_3d = true
	FilmLand.points = float(A.get("points", "8"))
	FilmLand.waves = float(A.get("waves", "4"))
	scene = FilmScene.new()
	scene.opt = A
	scene.ends = false
	vp.add_child(scene)
	scene.build(cam)
	if scene.boy:
		scene.boy.hair_less = str(A.get("less", "1")) == "1"
	if A.has("dbg"):
		scene.show_only(int(A.dbg))
	var t := float(A.get("f", "585")) / 24.0
	scene.film_camera(t, true)
	var him := Vector2(0.029, -0.434)
	if A.has("probe"):                                                          # how high the sand lies, for choosing a place (x to the west, y to the south)
		var v := str(A.probe).split(",")
		var q := FileAccess.open(str(A.out) + ".high", FileAccess.WRITE)
		var step_ := float(v[4])
		var nx := int((float(v[1]) - float(v[0])) / step_)
		var ny := int((float(v[3]) - float(v[2])) / step_)
		q.store_32(nx)
		q.store_32(ny)
		for y in ny:
			for x in nx:
				q.store_float(scene.land.height(Vector2(float(v[0]) + x * step_, float(v[2]) + y * step_)))
		q.close()
		get_tree().quit()
		return
	if A.has("there"):                                                          # everything somewhere else than on the crest (the boy stays there)
		var q := str(A.there).split(",")
		him = Vector2(float(q[0]), float(q[1]))
	var up := Vector3(0, 0, -FilmGround.UP * K)
	for q: String in str(A.get("who", "0.4,-3.0,1.0")).split(";"):
		var v := q.split(",")
		if float(v[2]) < 0.5:
			_spider(him, v, up)
			continue
		var j := Jinn.new()
		j.visual_scale = float(v[2])
		j.ai_enabled = false
		var x := him.x + float(v[0])
		var y := him.y + float(v[1])
		j.position = Vector3(x / K, (scene.land.height(Vector2(x, y)) - up.z) / K, -y / K)
		add_child(j)
		j.set_physics_process(false)
		var way := Vector2(him.x - x, him.y - y)                                 # it faces him
		j.rotation.y = atan2(-way.x, way.y) + (deg_to_rad(float(v[3])) if v.size() > 3 else 0.0)
		j.reset_physics_interpolation()
		var f: Node3D = load("res://game/film/live/film_jinn.gd").new(j, scene, up)
		scene.add_child(f)
		scene.jinn.append(f)
		js.append([j, f, v[4] if v.size() > 4 else "", float(v[5]) if v.size() > 5 else 0.3])
	await get_tree().physics_frame
	if A.has("cut"):                                                            # the track of the ridden sword across the picture, laid in short pieces as in play: "dx,dy,heading,pieces,width,depth,beside"
		var v := str(A.cut).split(",")
		var a := him + Vector2(float(v[0]), float(v[1]))
		var w_ := deg_to_rad(float(v[2]))
		for i in int(v[3]):
			var b := a + Vector2(sin(w_), -cos(w_)) * 0.135
			scene.land.trough(a, b, float(v[4]), float(v[5]), float(v[6]))
			w_ += 0.018
			a = b
	var clip := str(A.get("clip", "ink/InkStand"))
	for q in js:
		if q[0] is InkCrawler:
			continue
		var an: AnimationPlayer = q[0]._anim
		if q.size() > 2 and str(q[2]) != "":                                     # who="dx,dy,scale,yaw,clip,seconds": each in its own pose
			an.play("ink/Ink" + str(q[2]), 0.0)
			an.speed_scale = 0.0
			an.seek(float(q[3]), true)
			continue
		an.play(clip, 0.0)
		an.speed_scale = 0.0
		an.seek(an.get_animation(clip).length * float(A.get("at", "0.3")), true)
	var night := float(A.get("night", "20.0"))
	var fps := float(A.get("fps", "24"))
	var still := not A.has("run")
	var lead := int(A.get("lead", "10"))
	var settle := int(float(A.get("settle", "2.5")) * fps)
	var total := settle + lead + 1 if still else settle + int(float(A.run) * fps)
	var n := 0
	var out := 0
	var wind := FilmWind.WAY * float(A.get("wind", "2.6"))
	for i in total:
		await get_tree().physics_frame
		await get_tree().physics_frame
		for q in js:
			var f: Node3D = q[1]
			f.wind = wind
			f.watched = Vector3(him.x, him.y, scene.land.height(him) + 1.2)
			if A.has("ember"):
				f.ember = float(A.ember)
				f._claw = float(A.ember)
			f.step(1.0 / fps)
			if still:
				f.formed = float(A.get("form", "1"))
				f.torn = float(A.get("torn", "0"))
				f.shock = float(A.get("shock", "0"))
				f._show()
		if still and i == settle and A.has("feet"):
			for q in js:
				var f: Node3D = q[1]
				if f.get("low"):
					continue
				print("FEET %s: body %.2f lower; " % [q[2], f._sinks], " ".join(["foot.l", "toes.l", "foot.r", "toes.r"].map(func(b: String) -> String: return "%s %.2f" % [b, f.at(b).z - scene.land.height(Vector2(f.at(b).x, f.at(b).y))])))
		if still and i < settle:
			continue
		_lens(him)
		scene.at(t, 1.0 / fps, him - Vector2(0.029, -0.434), night if still else night + (i - settle) / fps)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not still or i == total - 1:
			var im := vp.get_texture().get_image()
			var o := FileAccess.open(str(A.out) + "_%04d.raw" % out, FileAccess.WRITE)
			o.store_32(im.get_width())
			o.store_32(im.get_height())
			o.store_32(im.get_format())
			o.store_buffer(im.get_data())
			o.close()
			out += 1
		n += 1
	var tri := func() -> float: return vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6
	var all: float = tri.call()
	if A.has("count"):
		var was := all
		for l in scene.land.near_.size() + 1:
			for q: Variant in (scene.land.near_[l] if l < scene.land.near_.size() else scene.land.far_):
				if q == null:
					continue
				var m: MeshInstance3D = q
				m.position.y -= 1e6
				m.scale = Vector3.ZERO
				m.layers = 0
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var now: float = tri.call()
			print("sheet %d: %.3f million" % [l, was - now])
			was = now
	scene.land.visible = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	print("done, %.2f million triangles, %.2f of them ground" % [all, all - float(tri.call())])
	get_tree().quit()


func _lens(him: Vector2) -> void:
	var v := str(A.get("view", "20,6,4.2,35")).split(",")
	var k := int(A.get("aim", "0"))
	var p := Vector3(him.x, him.y, scene.land.height(him) + 0.9)
	if k >= 0:
		var f: Node3D = js[k][1]
		p = f._feet + Vector3(0, 0, 0.62 * f.size)
	var az := deg_to_rad(float(v[0]))
	var up := deg_to_rad(float(v[1]))
	var back := Vector3(-sin(az) * cos(up), cos(az) * cos(up), sin(up))
	var at := p + back * float(v[2])
	at.z = maxf(at.z, scene.land.height(Vector2(at.x, at.y)) + 0.25)
	back = (at - p).normalized()
	var b := FilmBoy.from_film(back)
	var r := Vector3.UP.cross(b).normalized()
	cam.global_transform = Transform3D(Basis(r, b.cross(r), b) * Basis(Vector3.RIGHT, deg_to_rad(float(v[4]) if v.size() > 4 else 0.0)), FilmBoy.from_film(at))
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 36.0 / float(v[3]) * cam.near
	scene.look.focus = at.distance_to(p)
	scene.look.fstop = float(A.get("fstop", "2.8"))
	scene.look.lens = float(v[3])


func _spider(him: Vector2, v: PackedStringArray, up: Vector3) -> void:
	var j: InkCrawler = load("res://game/film/live/film_foes.gd").Spider.new()
	var ground := FilmGround.new(scene.land)
	j.sand = ground
	var x := him.x + float(v[0])
	var y := him.y + float(v[1])
	j.position = Vector3(x, 0, -y) / K
	j.position.y = ground.height(j.position.x, j.position.z) + InkCrawler.BODY_H
	var way := Vector2(him.x - x, him.y - y)                                     # it faces him
	j.rotation.y = atan2(-way.x, way.y) + (deg_to_rad(float(v[3])) if v.size() > 3 else 0.0)
	add_child(j)
	j.set_physics_process(false)
	j.place(j.global_position)
	var mode := int(v[4]) if v.size() > 4 else 0
	var go := -j.global_basis.z
	for i in 60:
		if mode == 1:
			j._vel = go * 2.0
			j.global_position += j._vel / 60.0
		elif mode == 2:
			j.mode = InkCrawler.C.CROUCH
			j._crouch = 1.0
		if mode == 3 and i > 40:
			if i == 41:
				j.mode = InkCrawler.C.LEAP
			j.global_position += (go * 3.0 + Vector3.UP * 1.6) / 60.0
		else:
			j._settle_body(1.0 / 60.0)
		j._legs(1.0 / 60.0)
	j.reset_physics_interpolation()
	var f: Node3D = load("res://game/film/live/film_crawler.gd").new(j, scene, up)
	scene.add_child(f)
	scene.jinn.append(f)
	js.append([j, f])
	tree_exiting.connect(ground.free)
