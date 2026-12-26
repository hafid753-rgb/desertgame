class_name FilmScene
extends Node3D
## The film's last shot as a place: dunes, the boy with his sword, the moon and the meteors, and the film's lens and print.
## at(seconds of the film, step) sets everything for that moment. `opt` switches things off for measuring.

const D := "res://game/film/data/"
const SAND := Vector3(0.434, 0.283, 0.177)
const FALL := [0, 1.0, 2.5, 1.0, 5, 0.84, 9, 0.66, 16, 0.50, 30, 0.37, 60, 0.27, 150, 0.165, 400, 0.095, 1500, 0.055, 5000, 0.035]
const FALL_FACE := [0, 1.0, 1.2, 0.98, 3, 0.80, 6, 0.62, 12, 0.42, 30, 0.22, 100, 0.145, 400, 0.085, 1500, 0.048, 5000, 0.03, 9000, 0.03]      ## before the cut
const GUST := [[0, 9.5, 11, 12.5, 15, 18, 19.6, 21, 22.4, 24, 25.5], [0.5, 0.6, 0.9, 0.8, 0.75, 0.8, 1.0, 1.0, 1.35, 1.5, 1.4]]
const RUN := [[482.5, 496.5, 0.05, 0.06], [579.0, 593.0, 0.07, 0.22]]        ## a light runs down the blade: first and last frame, sheen left alone, share of the rest kept

## The shaders of all that is drawn. The engine hands a shader's many versions to the compiler, on all cores, as soon as it is read, and only who wants to draw with it waits:
## so they are read first of all, and the compiler is done, or far on, when the desert stands.
const SHADERS := ["film_sand", "film_lace", "film_height", "film_cloth", "film_skin", "film_hair", "film_metal", "film_rock", "film_mud", "film_stone", "film_plain", "film_bark", "film_leaf", "film_twig", "film_clay", "film_lit",
	"film_eye", "film_lash", "film_freckle", "film_chalk", "look/screen"]
const FACE_SHADERS := ["face/skin", "face/eye", "face/thread", "face/flesh", "face/wet"]
static var _read: Array[Shader] = []


static func ahead(face_too: bool) -> void:
	for n: String in SHADERS + (FACE_SHADERS if face_too else []):
		if ResourceLoader.exists("res://game/film/%s.gdshader" % n):
			_read.append(load("res://game/film/%s.gdshader" % n))


var opt := {}
const CUT := 304.5 / 24.0            ## here the film leaves his face and looks at him from behind

var boy: FilmBoy
var face: FilmFace                   ## his face from a hand's breadth away, until the cut
var close := false                   ## that is what is shown
var rig: FilmRig                     ## his bones, where he moves by himself (opt.live)
var live: FilmLive
var land: FilmLand
var look: FilmLook
var cam: Camera3D
var shade: FilmShade
var time := 0.0
var first := true
var follows := false                 ## (played:) he has just been seen from the front, the last lamp of that is still going out
var ends := true                     ## it goes dark at the end, as the film does
var gust_ := -1.0                    ## how hard sand blows; below 0: as in the film
var mica := Vector2(0.0, 1.4)        ## where the glitter in the sand is thickest
var _m := {}
var _sky: Dictionary
var _tabs: Dictionary
var _cloth: Dictionary
var _cam: PackedFloat32Array
var _awake := [-1, -1]
var _maps := {}
var _turn := 0


func on(k: String) -> float:
	return float(opt.get(k, "1"))


var jinn: Array = []                 ## what else stands on the sand (live/film_jinn.gd)
var stirs := PackedFloat32Array()    ## what goes through their smoke: his sword, and he himself (live/film_foes.gd)
var place: RefCounted = null         ## another land than the film's (live/film_place.gd)


## a thing of its own in the film's light: a shader of this folder, lit like the rest
func own(n: String, shader: String) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	if not _shaders.has(shader):
		_shaders[shader] = load("res://game/film/%s.gdshader" % shader)
	s.shader = _shaders[shader]
	if boy:
		s.set_shader_parameter("u_mask", boy.pic.mask)
	_m[n] = s
	return s


var _shaders := {}                   ## they are kept: with the last jinn its programs would go too, and the next one would halt the game while they are made again


## what houses and rocks are made of: 0 plaster, 1 dry stone, 2 sandstone, 3 its own colour
func solid(kind: int) -> ShaderMaterial:
	var n := "solid%d" % kind
	if not _m.has(n):
		var s := own(n, {0: "film_mud", 1: "film_stone", 2: "film_rock", 3: "film_plain", 4: "film_bark", 5: "film_clay", 7: "film_lit", 8: "film_leaf", 9: "film_twig"}[kind])          # (8, 9: twigs and leaves)
		s.set_shader_parameter("u_sky", on("sky"))
		_fall(s)
	return _m[n]


func solids_() -> Array:
	var r := []
	for n: String in _m:
		if n.begins_with("solid"):
			r.append(_m[n])
	return r


## the shadows they throw, and what they take of the sky from the sand under them
func _dark_ones() -> void:
	var head := PackedFloat32Array()
	head.resize(64)
	var caps := PackedFloat32Array()
	var soft_ := PackedVector4Array()
	var n := 0
	for j in jinn:
		if n >= 7:
			break
		var c: PackedFloat32Array = j.shadows()
		for v: Vector4 in j.shades():
			if v.w > 0.02 and soft_.size() < 8:
				soft_.append(v)
		if c.is_empty() or (caps.size() + c.size()) / 8 > FilmBoy.INK:
			continue
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := -lo
		for i in range(0, c.size(), 4):
			var p := Vector3(c[i], c[i + 1], c[i + 2])
			lo = lo.min(p)
			hi = hi.max(p)
		var m := (lo + hi) * 0.5
		var o := (1 + n * 2) * 4
		head[o] = m.x
		head[o + 1] = m.y
		head[o + 2] = m.z
		head[o + 3] = (hi - m).length() + 0.25
		head[o + 4] = caps.size() / 8
		head[o + 5] = (caps.size() + c.size()) / 8
		caps.append_array(c)
		n += 1
	head[0] = n
	head[1] = 1.0 if look and look.smoke else 0.0                              # (smoke has no edge, nor has its shadow)
	if boy:
		boy.ink = head + caps
	if _m.has("sand"):
		var k := soft_.size()
		soft_.resize(8)
		_m.sand.set_shader_parameter("u_ink", soft_)
		_m.sand.set_shader_parameter("u_inks", k)


func build(camera: Camera3D, with_look := true) -> void:
	cam = camera
	_sky = JSON.parse_string(FilmData.text(D + "sky_sh.json"))
	_tabs = JSON.parse_string(FilmData.text(D + "brdf.json"))
	_cloth = JSON.parse_string(FilmData.text(D + "cloth.json"))
	_cam = FilmData.bytes(D + "cam_back.buf").to_float32_array()
	if on("terr") > 0.0:
		land = FilmLand.new()
		land.place = place
		add_child(land)
		land.build(mat("sand"), rows(_sky.irr, on("sky")), _maps.near[0], _maps.far[0])
		FilmClock.stage("  land")
	if on("boy") > 0.0:
		boy = FilmBoy.new()
		boy.land = land
		if opt.has("live"):
			rig = FilmRig.new()
			live = FilmLive.new(rig, land)
			boy.live = live
			FilmClock.stage("  rig and live")
		add_child(boy)
		_numbers()
		FilmClock.stage("  numbers")
		if on("face") > 0.0 and not face_later:
			_early()
			FilmClock.stage("  early")
		boy.dressed = opt.get("dressed", "0") == "1"
		boy.build(mat, float(opt.get("hair", "0.25")))
		FilmClock.stage("  boy")
		boy.edge = int(opt.get("edge", "2"))
		shade = FilmShade.new()
		shade.boy = boy
	if on("face") > 0.0:
		face = FilmFace.new()
		add_child(face)
		face.visible = false
		if not face_later:
			face.build(FilmMesh.load_tex(D + "skin_lut.tex", false))
			FilmClock.stage("  face")
	var co := Compositor.new()
	co.compositor_effects = ([shade] if shade else []) as Array[CompositorEffect]
	if with_look:
		look = FilmLook.new()
		if face and face.there:
			RenderingServer.call_on_render_thread(look.sky_there.bind(true))
		look.land = land
		if place:
			look.pond = place.pond
		look.stage = {"1": 1, "3": 2}.get(opt.get("look", "2"), 0)
		look.grain = 0.0105 * float(opt.get("grain", "1"))
		look.blown = float(opt.get("air", "1"))
		look.sky = float(opt.get("skydome", "1"))
		look.moon = on("moon")
		look.keep = float(opt.get("keep", "14"))
		look.shutter = float(opt.get("shutter", "0.5"))
		look.lamps = on("fire")
		if on("smoke") > 0.0:
			look.smoke = FilmSmoke.new()
			look.smoke.land = land
			FilmClock.stage("  look and smoke")
		co.compositor_effects = ([shade, look] if shade else [look]) as Array[CompositorEffect]
	cam.compositor = co


var face_later := false                                                            ## (before build:) face_there() brings it when it is wanted


## his face as the film's first shot sees it, and all that only this shot needs: loaded before it, let go after it (some 250 MB on the graphics card, 130 beside it)
func face_there(yes: bool) -> void:
	if face == null or yes == face.there or close:
		return
	if yes:
		_early()
		face.build(FilmMesh.load_tex(D + "skin_lut.tex", false))
	else:
		if boy:
			boy.drop_early()
		face.let_go()
	if look:
		RenderingServer.call_on_render_thread(look.sky_there.bind(yes))


func _early() -> void:
	if on("rest") > 0.0 and FilmData.has(D + "early/early.json"):
		boy.load_early()


static func rows(a: Array, k: float) -> PackedVector3Array:
	var r := PackedVector3Array()
	for q in a:
		r.append(Vector3(q[0], q[1], q[2]) * k)
	return r


## radiance numbers -> irradiance / PI by the way a surface faces
static func soft(L: PackedVector3Array) -> PackedVector3Array:
	var k := [0.282095, 0.488603, 0.488603, 0.488603, 1.092548, 1.092548, 0.315392, 1.092548, 0.546274]
	var r := PackedVector3Array()
	for i in 9:
		r.append(L[i] * k[i] * (1.0 if i == 0 else 2.0 / 3.0 if i < 4 else 0.25))
	return r


static func lerp_table(x: float, a: Array, b: Array) -> float:
	for i in a.size() - 1:
		if x <= a[i + 1]:
			return lerpf(b[i], b[i + 1], clampf((x - a[i]) / (a[i + 1] - a[i]), 0.0, 1.0))
	return b[-1]


## what the tracer has to know about the sand and his clothes
func _numbers() -> void:
	var man: Dictionary = JSON.parse_string(FilmData.text(D + "boy/boy.json"))
	var wide := FilmNight.dirn(-140, 35)
	var a := PackedFloat32Array([wide.x, wide.y, wide.z, 0.4])
	for c in man.colour:
		a.append_array([c[0], c[1], c[2], 0.0])
	boy.table = a
	var t := PackedFloat32Array()
	t.resize(66 * 4)
	_falls(t, FALL)
	var k := 0
	for q in _tabs.sand:
		for r in q:
			for j in 4:
				t[24 + k] = r[j]
				k += 1
	var o := (128 - 65) * 4
	for p in 4:
		var n: String = ["daraa", "hawli", "serwal", "body"][p]
		t[o + p] = man.point_of[n] - man.parts[n].coarse[0]
		t[o + 4 + p] = man.back.get(n, 0)
	var up := rows(_sky.irr, 1.0)
	var e := up[0] + up[2] + up[6] * 2.0
	for j in 3:
		t[o + 8 + j] = e[j]
	boy.tail = t
	boy.sky_scale = 0.44 * on("sky")
	boy.sky_on = on("sky")
	boy.rays = int(opt.get("rays", "4"))
	boy.memory = float(opt.get("memory", "0.35"))


static func _falls(t: PackedFloat32Array, a: Array) -> void:
	for i in 11:
		t[i] = a[i * 2]
		t[12 + i] = a[i * 2 + 1]


## the film's own camera at this moment (behind: the one that sees him from there, however early it is)
func film_camera(t: float, behind := false) -> void:
	if face and face.there and t < CUT and not behind:
		face.read(t)
		face.lens(cam)
		if look:
			look.focus = face.col("lens", 1)
			look.fstop = face.col("lens", 2) if on("dof") > 0.0 else 1e5
			look.lens = face.col("lens")
		return
	var x := clampf(t * 24.0 - _cam[15], 0.0, _cam.size() / 16.0 - 1.001)
	var i := int(x)
	var f := x - i
	var g := func(k: int) -> float: return lerpf(_cam[i * 16 + k], _cam[i * 16 + 16 + k], f)
	var v := func(k: int) -> Vector3: return Vector3(g.call(k), g.call(k + 2), -g.call(k + 1))
	cam.global_transform = Transform3D(Basis(v.call(4), v.call(8), v.call(12)).orthonormalized(), v.call(0))
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 36.0 / g.call(3) * cam.near
	if look:
		look.focus = g.call(7)
		look.fstop = g.call(11)
		look.lens = g.call(3)


## he does what he does in the film at that moment, but clothes and hair have to find their own way
func act(t: float) -> void:
	rig.pose(rig.at_frame(t * 24.0))
	boy.hold = rig.sword_at(t * 24.0)
	live.wind = FilmWind.at(t)
	live.gauze = FilmWind.gauze(t)


var blink_ := -1.0                   ## (tests: lids closed this far)


## t: how far the film has got; night: how long the stars have been out (the film's own time, unless he does as he likes)
func at(t: float, dt: float, where_ := Vector2.ZERO, night := -1.0) -> void:
	time = t
	if land:
		land.seen_in(cam.get_viewport())
	if (face != null and face.there and night < 0.0 and t < CUT) != close:
		_cut()
	if close:
		_close(t, dt)
		return
	var after := (night < 0.0 or follows) and maxf(t, night) < 13.1                   # just after the cut
	if night < 0.0:
		night = t
	if land:
		land.follow(where_, not land.ready_, dt)
	var ks := on("sky")
	var env := rows(_sky.fit, ks)
	var irr := rows(_sky.irr, ks)
	var E := irr[0] + irr[2] + irr[6] * 2.0
	var md := FilmNight.dirn(60, 23)
	var mc := FilmNight.MOONC * FilmNight.MOONE * on("moon")
	E += mc * maxf(md.z, 0.0) / PI
	var dirs := [md, Vector3(0, 0, 1), Vector3(0, 0, 1)]
	var cols := [mc, Vector3.ZERO, Vector3.ZERO]
	var glow := Vector3.ZERO
	var up := Vector3.ZERO
	var tail_c := [Vector3.ZERO, Vector3.ZERO]
	var tail_d := [Vector3(0, 0, 1), Vector3(0, 0, 1)]
	var train_c := PackedVector3Array()
	train_c.resize(6)
	var train_d := PackedVector4Array()
	train_d.resize(6)
	var fire := PackedVector3Array()
	fire.resize(9)
	var lit := [false, false]
	if boy:
		boy.blink = FilmNight.blink(night) if blink_ < 0.0 else blink_
		boy.moon = Vector4(md.x, md.y, md.z, 1.0 if on("moon") > 0.0 else 0.0)
		boy.moonlight = mc
	var lamp := {}                                                                    # one that stands in the land, near him
	if place:
		var h := Vector2(where_.x + 0.029, where_.y - 0.434)
		lamp = place.lit(Vector3(h.x, h.y, land.height(h) + 0.75), dt, _awake[1] < 0 or not _burns(_awake[1], night))
	for i in FilmNight.EV.size() + int(after):
		var e: Dictionary = FilmNight.EV[i] if i < FilmNight.EV.size() else FilmNight.AFTER
		if on("fire") <= 0.0 or night < e.t - 0.4 or night > e.t + e.d + 0.45:
			continue
		var s := i % 2                                                                # no two meteors of one kind burn at once
		var d := FilmNight.path(e, FilmNight.prog(e, night))
		var c: Vector3 = FilmNight.colour(e, night) * (float(e.p) * FilmNight.power(e, night) * FilmNight.GAIN * float(e.get("share", 1.0)))
		glow += c
		up += c * maxf(d.z, 0.0) / PI
		var y := FilmNight.y9(d)
		for k in 9:
			fire[k] += c * y[k]
		if s == 1 and lamp.has("near"):                                                # (its place is taken: it only makes the haze glow)
			continue
		dirs[s + 1] = d
		cols[s + 1] = c
		var mid := Vector3.ZERO
		var parts := FilmNight.train(e, night)
		for q in 3:
			var w: Vector3 = parts[q][0]
			var o: Vector3 = parts[q][1]
			train_c[s * 3 + q] = w
			train_d[s * 3 + q] = Vector4(o.x, o.y, o.z, parts[q][2])
			tail_c[s] += w
			mid += o * w.y
		if mid.length() > 1e-9:
			tail_d[s] = mid.normalized()
		lit[s] = true
		if boy:
			boy.lamps[s] = Vector4(d.x, d.y, d.z, 1.0)
			boy.lamplight[s] = c
			boy.wide[s + 1] = float(e.soft) * 0.5
			if _awake[s] != i:
				boy.fresh[s + 1] = true
		_awake[s] = i
	for s in 2:
		if boy and not lit[s]:
			boy.lamps[s].w = 0.0
			boy.lamplight[s] = Vector3.ZERO
	var dirs2 := dirs
	var cols2 := cols
	if lamp.has("near"):
		var fl: Vector3 = place.FLAME
		dirs2 = [dirs[0], dirs[1], lamp.to]
		cols2 = [cols[0], cols[1], fl * minf(float(lamp.here), 1.2)]              # (his eye, and the film, would close a little for a fire right before him; and his blue would go white)
		cols[2] = fl * float(lamp.strong)
		up += cols2[2] * maxf((lamp.to as Vector3).z, 0.0) / PI
		if boy:
			var l: Vector3 = lamp.to
			boy.lamps[1] = Vector4(l.x, l.y, l.z, 1.0)
			boy.lamplight[1] = cols2[2] if float(lamp.here) > 1e-5 else fl * 1e-5
			boy.wide[2] = lamp.wide
			if not lamp_was:
				boy.fresh[2] = true
	lamp_was = lamp.has("near")
	if boy:
		boy.near_lamp = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		if lamp.has("near"):
			var l: Array = lamp.near
			boy.near_lamp = PackedFloat32Array([l[0].x, l[0].y, l[0].z, 1.0, l[2].x, l[2].y, l[2].z, l[6], l[1].x, l[1].y, l[1].z, l[3]])
	E += up
	var all := rows(_sky.up, ks)                                                      # (env only holds above the horizon; this one is dark below it)
	all[0] += SAND * E * 1.7725 * 0.8
	all[2] -= SAND * E * 1.53499 * 0.8
	if boy:
		var vp := cam.get_viewport()
		boy.screen = Vector2i(vp.get_visible_rect().size * vp.scaling_3d_scale)
		boy.eye = FilmBoy.to_film(cam.global_transform.origin)
		boy.zoom = cam.get_camera_projection().x.x
		boy.hero = where_
		_dark_ones()
		boy.at(t, dt)
	var sh := soft(all)
	if look and look.smoke:
		var by := Vector4.ZERO
		if lamp.has("near"):
			var l: Vector3 = lamp.near[0]
			by = Vector4(l.x, l.y, l.z, lamp.near[7] if lamp.near.size() > 7 else 1.0)
		look.smoke.feed(jinn, dt, dirs2, [cols2[0], cols2[1], cols[2] if lamp.has("near") else cols2[2]], [0.03, 0.02, 0.02], by, sh, stirs)
	for n: String in _m:
		var s: ShaderMaterial = _m[n]
		var land_ := n == "sand" or n.begins_with("solid")
		s.set_shader_parameter("u_lamp_c", PackedVector3Array(cols if land_ else cols2))
		s.set_shader_parameter("u_lamp_d", PackedVector3Array(dirs if land_ else dirs2))
		s.set_shader_parameter("u_tail_c", PackedVector3Array(tail_c))
		s.set_shader_parameter("u_tail_d", PackedVector3Array(tail_d))
		s.set_shader_parameter("u_train_c", train_c)
		s.set_shader_parameter("u_train_d", train_d)
		if n == "sand" or n.begins_with("solid"):
			s.set_shader_parameter("film_sh", irr)
			if place:
				s.set_shader_parameter("u_sky_L", env)
				var near := Vector4.ZERO
				var near_n := Vector4.ZERO
				var near_o := Vector4.ZERO
				if lamp.has("near"):
					var l: Array = lamp.near
					near = Vector4(l[0].x, l[0].y, l[0].z, 1.0)
					near_n = Vector4(l[1].x, l[1].y, l[1].z, l[3])
					near_o = Vector4(l[2].x, l[2].y, l[2].z, l[4])
				s.set_shader_parameter("u_by", near)
				s.set_shader_parameter("u_by_n", near_n)
				s.set_shader_parameter("u_by_o", near_o)
				if lamp.has("at"):
					s.set_shader_parameter("u_fire_p", lamp.at)
					s.set_shader_parameter("u_fire_n", lamp.way)
				s.set_shader_parameter("u_fires", (lamp.at as PackedVector4Array).size() if lamp.has("at") else 0)
				s.set_shader_parameter("u_turn", _turn)
			s.set_shader_parameter("u_haze", FilmNight.HAZE + glow * 0.0040)
			s.set_shader_parameter("u_fire", fire)
			s.set_shader_parameter("hero", FilmBoy.to_film(Vector3.ZERO) + Vector3(where_.x, where_.y, 0.0))
			if boy:
				s.set_shader_parameter("u_patch", boy.patch)
			continue
		s.set_shader_parameter("film_sh", sh)
		if _cloth.has(n):
			s.set_shader_parameter("u_hot", 1.0 if lamp.has("near") else 0.0)
		if n in ["steel", "brass", "leather"]:
			s.set_shader_parameter("u_run", _run(t * 24.0))
		elif n == "freckle":
			s.set_shader_parameter("u_time", night)
	if look:
		_nudge()
		look.land_on = land.on
		look.high_at = land.high_at()
		look.mica_at = mica
		look.time = night
		look.lamps = on("fire")
		look.blown = float(opt.get("air", "1"))
		look.after = after and on("fire") > 0.0
		look.step = 0.0 if first else dt
		first = false
		look.frame = int(night * 24.0 + 0.5)
		look.gust = lerp_table(t, GUST[0], GUST[1]) if gust_ < 0.0 else gust_
		look.fade = pow(1.0 - FilmNight.ss(24.42, 25.30, t), 1.8) if ends else 1.0
		look.last = (1.0 - FilmNight.ss(25.50, 26.12, t)) * (1.0 + 0.7 * FilmNight.ss(24.7, 25.4, t)) if ends else 0.0


var lamp_was := false


## does this meteor still light anything?
func _burns(i: int, night: float) -> bool:
	if i >= FilmNight.EV.size():
		return night < 13.1
	var e: Dictionary = FilmNight.EV[i]
	return night > e.t - 0.4 and night < e.t + e.d + 0.45


func _cut() -> void:
	close = not close
	first = true
	face.visible = close
	if boy:
		if boy.early:
			boy.show_close(close)
			_other_light()
		else:
			boy.visible = not close
	if look:
		look.close = close
		look.exposure = 4.0 if close else 6.0
		for s in face.mats:
			s.set_shader_parameter("u_finer", -0.8 - log(look.finer()) / log(2.0) if look.keep > 1.0 else 0.0)


## what stands still while his face is shown, and what does after the cut
func _other_light() -> void:
	_falls(boy.tail, FALL_FACE if close else FALL)
	boy.sky_scale = (0.22 if close else 0.44) * on("sky")
	boy.memory = 0.12 if close else float(opt.get("memory", "0.35"))                 # (his lamps come and go fast there)
	for n: String in _m:
		var s: ShaderMaterial = _m[n]
		s.set_shader_parameter("film_lamp", Vector3.ZERO if close else Vector3(0.40, 0.60, 1.0) * 0.11 * 0.883 * on("fill"))
		s.set_shader_parameter("film_lamp_dir", FilmNight.dirn(-140, 35))
		if n == "sand":
			_fall(s, FALL_FACE if close else FALL)
			s.set_shader_parameter("u_close", close)
			s.set_shader_parameter("u_sky", (0.5 if close else 1.0) * on("sky"))
			s.set_shader_parameter("u_moon", FilmNight.MOONC * FilmNight.MOONE * on("moon"))
		elif close:
			var none := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
			s.set_shader_parameter("u_tail_c", none)
			none.resize(6)
			s.set_shader_parameter("u_train_c", none)


## the rest of him, the sword and the sand before the cut: his lamps come from tools/early_light.py
func _rest(t: float, dt: float) -> void:
	boy.read_early(t)
	var of := func(n: String, many: int) -> Array:                                  # directions, colours, widths
		var d := PackedVector3Array()
		var c := PackedVector3Array()
		var h := []
		for i in many:
			var l := boy.lamp_of(n, i)
			d.append(l[0])
			c.append(l[1])
			h.append(l[2])
		return [d, c, h]
	var cloth: Array = of.call("cloth", 3)
	var rest: Array = of.call("rest", 3)
	var caps: Array = of.call("caps", 6)
	var sharp: Array = of.call("sharp", 2)
	var sand: Array = of.call("sand", 3)
	var soft_: int = 0                                                              # the softest lamp that is none of the three: it reaches his hair
	var fill := [Vector3(0, 0, 1), Vector3.ZERO, 0.75]
	for i in 6:
		if caps[2][i] > 0.7 and caps[1][i].length() > 0.0:
			fill[0] = (fill[0] * fill[1].length() + caps[0][i] * caps[1][i].length()).normalized() if soft_ > 0 else caps[0][i]
			fill[1] += caps[1][i]
			soft_ += 1
	var caps_d: Array[Vector4] = []                                                 # as the sword mirrors them
	var caps_c := PackedVector3Array()
	for i in 6:
		var h: float = caps[2][i]
		var e: Vector3 = caps[1][i] / (TAU * (1.0 - cos(h))) if h > 0.0 else Vector3.ZERO
		caps_d.append(Vector4(caps[0][i].x, caps[0][i].y, caps[0][i].z, h))
		caps_c.append(e)
	boy.hair_l = []
	for i in 3:
		boy.hair_l.append(Vector4(rest[0][i].x, rest[0][i].y, rest[0][i].z, 1.0 + rest[2][i]))
	boy.hair_l.append(Vector4(fill[0].x, fill[0].y, fill[0].z, 1.0 + float(fill[2])))
	boy.moon = Vector4(sand[0][0].x, sand[0][0].y, sand[0][0].z, 1.0)
	boy.moonlight = sand[1][0]
	boy.wide = Vector3(sand[2][0], maxf(sand[2][1], 0.01), maxf(sand[2][2], 0.01))
	for s in 2:
		var d: Vector3 = sand[0][s + 1]
		boy.lamps[s] = Vector4(d.x, d.y, d.z, 1.0 if sand[1][s + 1].length() > 1e-5 else 0.0)
		boy.lamplight[s] = sand[1][s + 1]
	var vp := cam.get_viewport()
	boy.screen = Vector2i(vp.get_visible_rect().size * vp.scaling_3d_scale)
	boy.eye = FilmBoy.to_film(cam.global_transform.origin)
	boy.zoom = cam.get_camera_projection().x.x
	boy.hero = Vector2.ZERO
	boy.blink = 0.0
	boy.at(t, dt)
	var fire := PackedVector3Array()
	fire.resize(9)
	for i in [1, 2]:
		var y := FilmNight.y9(sand[0][i])
		for k in 9:
			fire[k] += sand[1][i] * y[k]
	var sh_cloth := boy.numbers("sh_cloth", 9)
	var sh_rest := boy.numbers("sh_rest", 9)
	for n: String in _m:
		var s: ShaderMaterial = _m[n]
		var on_cloth := n in ["daraa", "hawli", "serwal"]
		var metal := n in ["steel", "brass", "leather"]
		var use: Array = cloth if on_cloth else sand if n == "sand" else rest
		s.set_shader_parameter("u_lamp_d", use[0] if not metal else PackedVector3Array([sharp[0][0], sharp[0][1], sharp[0][1]]))
		s.set_shader_parameter("u_lamp_c", use[1] if not metal else PackedVector3Array([sharp[1][0], sharp[1][1], Vector3.ZERO]))
		if n == "sand":
			s.set_shader_parameter("film_sh", rows(_sky.irr, 0.5 * on("sky")))
			s.set_shader_parameter("u_haze", FilmNight.HAZE + boy.numbers("haze", 1)[0])
			s.set_shader_parameter("u_fire", fire)
			s.set_shader_parameter("u_moon", sand[1][0])
			s.set_shader_parameter("u_far_c", boy.numbers("far", 3))
			s.set_shader_parameter("u_far_moon", FilmNight.dirn(60, 23))
			s.set_shader_parameter("hero", Vector3.ZERO)
			s.set_shader_parameter("u_patch", boy.patch)
			continue
		s.set_shader_parameter("film_sh", sh_cloth if on_cloth else sh_rest)
		if n == "hawli":
			s.set_shader_parameter("u_short", float(boy.early.tail) if t * 24.0 < float(boy.early.tail_from) - 0.5 else 100.0)
		elif n == "hair":
			s.set_shader_parameter("film_lamp", fill[1])
			s.set_shader_parameter("film_lamp_dir", fill[0])
			s.set_shader_parameter("u_wide_l", Vector4(rest[2][0], rest[2][1], rest[2][2], fill[2]))
		elif metal:
			s.set_shader_parameter("u_run", Vector4(0, 0, 0.05, 1))
			s.set_shader_parameter("u_seen_c", sand[1])
			s.set_shader_parameter("u_caps_d", caps_d)
			s.set_shader_parameter("u_caps_c", caps_c)
			s.set_shader_parameter("u_wide_d", rest[0])
			s.set_shader_parameter("u_wide_c", rest[1])


## the film's first shot
func _close(t: float, dt: float) -> void:
	face.read(t)
	face.at(t, cam.global_transform)
	if boy and boy.early:
		_rest(t, dt)
	if look:
		_nudge()
		look.land_on = land.on if land else 0
		if land:
			land.follow(Vector2.ZERO, not land.ready_)
			look.high_at = land.high_at()
		look.time = t
		look.after = false
		look.step = 0.0 if first else dt
		first = false
		look.frame = int(t * 24.0 + 0.5)
		look.gust = lerp_table(t, GUST[0], GUST[1])
		look.fade = 1.0
		look.last = 0.0
		look.lamps = 0.0
		look.blown = FilmNight.ss(10.5, 11.7, t) * float(opt.get("air", "1"))
		look.out = FilmNight.ss(10.2, 12.2, t)
		look.dust = 1.0 - FilmNight.ss(9.9, 11.3, t)
		look.wall = [face.col3("wall"), face.col3("wall", 1)]
		look.up = FilmNight.ss(0.0, 0.55, t)
		look.dots = face.dots(t, cam.get_viewport().get_visible_rect().size.x * cam.get_viewport().scaling_3d_scale * look.finer())


## each picture looks through its pixels at another spot (Halton's row), so that a few of them together see what the film's rays see
func _nudge() -> void:
	look.looked_at = look.looks_at
	look.looks_at = Vector2.ZERO
	if look.keep > 1.0:
		_turn = _turn % (16 if look.finer() < 1.01 else 64) + 1
		look.looks_at = Vector2(_halton(_turn, 2) - 0.5, _halton(_turn, 3) - 0.5)
	var vp := cam.get_viewport()
	var px := cam.size / (vp.get_visible_rect().size.x * vp.scaling_3d_scale)
	cam.frustum_offset = Vector2(look.looks_at.x, -look.looks_at.y) * px


static func _halton(i: int, b: int) -> float:
	var f := 1.0
	var r := 0.0
	while i > 0:
		f /= b
		r += f * (i % b)
		i /= b
	return r


static func _run(f: float) -> Vector4:
	for r in RUN:
		var b := FilmNight.ss(r[0] - 2.0, r[0], f) * (1.0 - FilmNight.ss(r[1], r[1] + 2.0, f))
		if b > 0.0:
			return Vector4(-0.10 + 1.16 * (f - r[0]) / (r[1] - r[0]), b, r[2], r[3])
	return Vector4(0, 0, 0.05, 1)


# ---------------------------------------------------------------- what things are made of
static func pairs(a: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for q in a:
		r.append(Vector2(q[0], q[1]))
	return r


static func fours(a: Array) -> Array:
	var r := []
	for q in a:
		r.append(Vector4(q[0], q[1], q[2], q[3]))
	return r


static func _fall(s: ShaderMaterial, a := FALL) -> void:
	var fr := PackedFloat32Array()
	var fv := PackedFloat32Array()
	for i in 11:
		fr.append(a[i * 2])
		fv.append(a[i * 2 + 1])
	s.set_shader_parameter("u_fall_r", fr)
	s.set_shader_parameter("u_fall_v", fv)


## for tests: one part of the light alone (film_common.gdshaderinc says which)
func show_only(what: int) -> void:
	for s: ShaderMaterial in _m.values() + (face.mats if face else []):
		s.set_shader_parameter("film_dbg", what)


func mat(n: String) -> ShaderMaterial:
	if _m.has(n):
		return _m[n]
	var s := ShaderMaterial.new()
	var kind := "sand" if n == "sand" else "cloth" if n in ["daraa", "hawli", "serwal"] else "metal" if n in ["steel", "brass", "leather"] else "hair" if n == "hair" else "eye" if n == "eye" else "lash" if n in ["lash", "brow"] else "freckle" if n == "freckle" else "skin"
	s.shader = load("res://game/film/film_%s.gdshader" % kind)
	s.set_shader_parameter("film_lamp", Vector3(0.40, 0.60, 1.0) * 0.11 * 0.883 * on("fill"))
	s.set_shader_parameter("film_lamp_dir", FilmNight.dirn(-140, 35))
	match kind:
		"sand":
			_fall(s)
			var ts := []
			var so := PackedVector2Array()
			for q in _tabs.sand:
				ts.append_array(fours(q))
			for q in _tabs.sand_soft:
				so.append_array(pairs(q))
			s.set_shader_parameter("u_tab_s", ts)
			s.set_shader_parameter("u_soft_s", so)
			for q in ["near", "far"]:
				var tx := []
				for k in 4:
					tx.append(FilmMesh.load_tex(D + "desert_%s_%d.tex" % [q, k], false))
				s.set_shader_parameter("u_" + q, tx)
				_maps[q] = tx
			s.set_shader_parameter("u_moon", FilmNight.MOONC * FilmNight.MOONE * on("moon"))
			s.set_shader_parameter("u_sky", on("sky"))
			s.set_shader_parameter("u_near_s", PackedFloat32Array(_tabs.sand_near))
		"cloth":
			var c := "hawli" if n == "hawli" else "daraa"
			s.set_shader_parameter("u_tab", fours(_tabs[c]))
			s.set_shader_parameter("u_soft", pairs(_tabs[c + "_soft"]))
			var m: Dictionary = _cloth[n]
			s.set_shader_parameter("u_rect", Vector4(m.rect[0], m.rect[1], m.rect[2], m.rect[3]))
			s.set_shader_parameter("u_velvet_w", m.velvet)
			s.set_shader_parameter("u_velvet_tint", Vector3(m.tint[0], m.tint[1], m.tint[2]))
			s.set_shader_parameter("u_through", m.through)
			for q in ["slope", "colour", "metal"]:
				s.set_shader_parameter("u_" + q + "_map", FilmMesh.load_tex(D + "%s_%s.tex" % [n, q]))
		"metal":
			s.set_shader_parameter("u_kind", ["steel", "brass", "leather"].find(n))
			s.set_shader_parameter("u_marks", FilmMesh.load_tex(D + "marks.tex"))
			s.set_shader_parameter("u_blade", FilmMesh.load_tex(D + "blade.tex"))
		"skin":
			s.set_shader_parameter("u_soft", pairs(_tabs.skin_soft if n == "bodyskin" else _tabs.head_soft))
			s.set_shader_parameter("u_lut", FilmMesh.load_tex(D + "skin_lut.tex", false))
			if n == "bodyskin":
				s.set_shader_parameter("u_dry", Vector2(1.0, 1e6))
			else:
				s.set_shader_parameter("u_painted", true)
				s.set_shader_parameter("u_colour_map", FilmMesh.load_tex(D + n + ".tex"))
				s.set_shader_parameter("u_face", 1.0 if n == "skin_face" else 0.0)
		"lash":
			if n == "brow":
				s.set_shader_parameter("u_base", Vector3(0.016, 0.0115, 0.009))
		"hair", "eye", "freckle":
			pass                                                                    # (film_boy gives it what it needs)
	_m[n] = s
	return s
