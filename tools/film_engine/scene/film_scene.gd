class_name FilmScene
extends Node3D
## The film's last shot as a place: dunes, the boy with his sword, the moon and the meteors, and the film's lens and print.
## at(seconds of the film, step) sets everything for that moment. `opt` switches things off for measuring.

const D := "res://game/film/data/"
const SAND := Vector3(0.434, 0.283, 0.177)
const FALL := [0, 1.0, 2.5, 1.0, 5, 0.84, 9, 0.66, 16, 0.50, 30, 0.37, 60, 0.27, 150, 0.165, 400, 0.095, 1500, 0.055, 5000, 0.035]
const GUST := [[0, 9.5, 11, 12.5, 15, 18, 19.6, 21, 22.4, 24, 25.5], [0.5, 0.6, 0.9, 0.8, 0.75, 0.8, 1.0, 1.0, 1.35, 1.5, 1.4]]
const RUN := [[482.5, 496.5, 0.05, 0.06], [579.0, 593.0, 0.07, 0.22]]        ## a light runs down the blade: first and last frame, sheen left alone, share of the rest kept

var opt := {}
var boy: FilmBoy
var look: FilmLook
var cam: Camera3D
var shade: FilmShade
var time := 0.0
var first := true
var _m := {}
var _sky: Dictionary
var _tabs: Dictionary
var _cloth: Dictionary
var _cam: PackedFloat32Array
var _awake := [-1, -1]
var _turn := 0


func on(k: String) -> float:
	return float(opt.get(k, "1"))


func build(camera: Camera3D, with_look := true) -> void:
	cam = camera
	_sky = JSON.parse_string(FileAccess.get_file_as_string(D + "sky_sh.json"))
	_tabs = JSON.parse_string(FileAccess.get_file_as_string(D + "brdf.json"))
	_cloth = JSON.parse_string(FileAccess.get_file_as_string(D + "cloth.json"))
	_cam = FileAccess.get_file_as_bytes(D + "cam_back.buf").to_float32_array()
	if on("terr") > 0.0:
		for n in ["terr_near", "terr_far_b"]:
			for m in FilmMesh.load_pack(D + n + ".hpack"):
				var i := MeshInstance3D.new()
				i.mesh = m
				i.material_override = mat("sand")
				i.lod_bias = 1000.0
				i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(i)
	if on("boy") > 0.0:
		boy = FilmBoy.new()
		add_child(boy)
		_numbers()
		boy.build(mat, float(opt.get("hair", "0.25")))
		boy.edge = int(opt.get("edge", "2"))
		shade = FilmShade.new()
		shade.boy = boy
	var co := Compositor.new()
	co.compositor_effects = ([shade] if shade else []) as Array[CompositorEffect]
	if with_look:
		look = FilmLook.new()
		look.stage = {"1": 1, "3": 2}.get(opt.get("look", "2"), 0)
		look.grain = 0.0105 * float(opt.get("grain", "1"))
		look.blown = float(opt.get("air", "1"))
		look.sky = float(opt.get("skydome", "1"))
		look.moon = on("moon")
		look.keep = float(opt.get("keep", "14"))
		look.shutter = float(opt.get("shutter", "0.5"))
		look.lamps = on("fire")
		co.compositor_effects = ([shade, look] if shade else [look]) as Array[CompositorEffect]
	cam.compositor = co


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
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(D + "boy/boy.json"))
	var wide := FilmNight.dirn(-140, 35)
	var a := PackedFloat32Array([wide.x, wide.y, wide.z, 0.4])
	for c in man.colour:
		a.append_array([c[0], c[1], c[2], 0.0])
	boy.table = a
	var t := PackedFloat32Array()
	t.resize(66 * 4)
	for i in 11:
		t[i] = FALL[i * 2]
		t[12 + i] = FALL[i * 2 + 1]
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


## the film's own camera at this moment
func film_camera(t: float) -> void:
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


func at(t: float, dt: float) -> void:
	time = t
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
		boy.moon = Vector4(md.x, md.y, md.z, 1.0 if on("moon") > 0.0 else 0.0)
		boy.moonlight = mc
	for i in FilmNight.EV.size():
		var e: Dictionary = FilmNight.EV[i]
		if on("fire") <= 0.0 or t < e.t - 0.4 or t > e.t + e.d + 0.45:
			continue
		var s := i % 2                                                                # no two meteors of one kind burn at once
		var d := FilmNight.path(e, FilmNight.prog(e, t))
		var c: Vector3 = FilmNight.colour(e, t) * (float(e.p) * FilmNight.power(e, t) * FilmNight.GAIN)
		dirs[s + 1] = d
		cols[s + 1] = c
		glow += c
		var mid := Vector3.ZERO
		var parts := FilmNight.train(e, t)
		for q in 3:
			var w: Vector3 = parts[q][0]
			var o: Vector3 = parts[q][1]
			train_c[s * 3 + q] = w
			train_d[s * 3 + q] = Vector4(o.x, o.y, o.z, parts[q][2])
			tail_c[s] += w
			mid += o * w.y
		if mid.length() > 1e-9:
			tail_d[s] = mid.normalized()
		up += c * maxf(d.z, 0.0) / PI
		var y := FilmNight.y9(d)
		for k in 9:
			fire[k] += c * y[k]
		lit[s] = true
		if boy:
			boy.lamps[s] = Vector4(d.x, d.y, d.z, 1.0)
			boy.lamplight[s] = c
			if _awake[s] != i:
				boy.fresh[s + 1] = true
		_awake[s] = i
	for s in 2:
		if boy and not lit[s]:
			boy.lamps[s].w = 0.0
			boy.lamplight[s] = Vector3.ZERO
	E += up
	var all := rows(_sky.up, ks)                                                      # (env only holds above the horizon; this one is dark below it)
	all[0] += SAND * E * 1.7725 * 0.8
	all[2] -= SAND * E * 1.53499 * 0.8
	if boy:
		var vp := cam.get_viewport()
		boy.screen = Vector2i(vp.get_visible_rect().size * vp.scaling_3d_scale)
		boy.eye = FilmBoy.to_film(cam.global_transform.origin)
		boy.at(t, dt)
	var sh := soft(all)
	for n: String in _m:
		var s: ShaderMaterial = _m[n]
		s.set_shader_parameter("u_lamp_c", PackedVector3Array(cols))
		s.set_shader_parameter("u_lamp_d", PackedVector3Array(dirs))
		s.set_shader_parameter("u_tail_c", PackedVector3Array(tail_c))
		s.set_shader_parameter("u_tail_d", PackedVector3Array(tail_d))
		s.set_shader_parameter("u_train_c", train_c)
		s.set_shader_parameter("u_train_d", train_d)
		if n == "sand":
			s.set_shader_parameter("film_sh", irr)
			s.set_shader_parameter("u_haze", FilmNight.HAZE + glow * 0.0040)
			s.set_shader_parameter("u_fire", fire)
			continue
		s.set_shader_parameter("film_sh", sh)
		if n in ["steel", "brass", "leather"]:
			s.set_shader_parameter("u_run", _run(t * 24.0))
	if look:
		_nudge()
		look.time = t
		look.step = 0.0 if first else dt
		first = false
		look.frame = int(t * 24.0 + 0.5)
		look.gust = lerp_table(t, GUST[0], GUST[1])
		look.fade = pow(1.0 - FilmNight.ss(24.42, 25.30, t), 1.8)
		look.last = (1.0 - FilmNight.ss(25.50, 26.12, t)) * (1.0 + 0.7 * FilmNight.ss(24.7, 25.4, t))


## each picture looks through its pixels at another spot (Halton's row), so that a few of them together see what the film's rays see
func _nudge() -> void:
	look.looked_at = look.looks_at
	look.looks_at = Vector2.ZERO
	if look.keep > 1.0:
		_turn = _turn % 16 + 1
		look.looks_at = Vector2(_halton(_turn, 2) - 0.5, _halton(_turn, 3) - 0.5)
	var px := cam.size / float(cam.get_viewport().get_visible_rect().size.x)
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


static func _fall(s: ShaderMaterial) -> void:
	var fr := PackedFloat32Array()
	var fv := PackedFloat32Array()
	for i in 11:
		fr.append(FALL[i * 2])
		fv.append(FALL[i * 2 + 1])
	s.set_shader_parameter("u_fall_r", fr)
	s.set_shader_parameter("u_fall_v", fv)


func mat(n: String) -> ShaderMaterial:
	if _m.has(n):
		return _m[n]
	var s := ShaderMaterial.new()
	var kind := "sand" if n == "sand" else "cloth" if n in ["daraa", "hawli", "serwal"] else "metal" if n in ["steel", "brass", "leather"] else "hair" if n == "hair" else "skin"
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
		"hair":
			pass                                                                    # (film_boy gives it what it needs)
	_m[n] = s
	return s
