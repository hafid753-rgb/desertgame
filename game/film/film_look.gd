class_name FilmLook
extends CompositorEffect
## The film's lens and its print, worked out on the graphics card after the desert is drawn: focus, the real sky with every
## star, meteors, blown sand, mica, the halo and bloom of the lens, the tone curve and the silver grain. Same numbers as the film.
## `time` is film time in seconds. The camera must see nothing where there is sky (viewport.transparent_bg = true).

const D := "res://game/film/data/"
const N_STAR := 8
const LOOK := ["keep", "blur", "lens", "air", "pool", "join", "disc", "sparks", "print", "grain", "freckle", "cut", "spread"]

const POWER := 1.02                 # the print of the close-up (tools/teaser/src/tone.py)
const SAT := 1.12
const TINT := Vector3(1.05, 0.95, 1.0)

var time := 0.0
var focus := 2.9                    # metres
var fstop := 2.0
var lens := 22.5                    # millimetres, on a film 36 wide
var exposure := 6.0
var fade := 1.0
var last := 0.0
var gust := 1.0
var blown := 1.0                    # sand in the air
var sky := 1.0
var grain := 0.0105
var gone := 1.0
var moon := 1.0
var lamps := 1.0                    # the meteors as lamps
var frame := 0
var keep := 14.0                    # how many pictures one is made of; 0: only itself
var later := 0.0                    # how much later than in the film the sword is drawn, seconds of the night
var looks_at := Vector2.ZERO        # where in its pixel this picture looks, in pixels from the middle
var looked_at := Vector2.ZERO       # and the one before
var turn_ := 0
var turn_n := 0
var land: FilmLand
var land_on := 0                    # which pair of the land's sheets is seen
var high_at := Vector2(-20.48, -20.48)
var mica_at := Vector2(0.0, 1.4)
var shutter := 0.5                  # share of a 24th of a second the film sees
var open_most := 9.0                # ... but no more than so much of the time between two pictures: at sixty a second half a 24th is longer than a whole picture lasts, and whatever moves would smear over itself
var step := 0.0                     # seconds since the last picture; 0 right after a cut: no smear
var after := false                  # the film itself, just after the cut: the last light on his face is still there
var close := false                  # the film's close-up: his face, the air behind him, the stars under his skin
var out := 1.0                      # how far the lens has drawn back from his face (0..1): the print changes with it
var dust := 0.0                     # how thick the air behind him is, and its colour on either side
var wall := [Vector3.ZERO, Vector3.ZERO]
var up := 1.0                       # the picture comes up from black
var dots := PackedFloat32Array()    # the lights under his skin: sixteen numbers each (look/freckle.glsl)
var smoke: FilmSmoke                # the jinn (film_smoke.gd)
var own := false                    # in play: the finished picture goes to `screen`, and what shows it adds the grain at the screen's own fineness (look/screen.gdshader). Else it goes back to the engine, as the films do
var full := Vector2i.ZERO           # ... and it may have more points than the one the engine draws: up to twice as many each way (look/keep.glsl)
var screen := Texture2DRD.new()
var speck := Texture2DRD.new()      # the grain itself
var stage := 0                      # 0: the finished picture; 1: before the print; 2: before the lens (for measuring)

var rd: RenderingDevice
var sh := {}
var pipe := {}
var buf := {}
var tex := {}
var linear: RID
var nearest: RID
var wrap: RID
var turned: RID
var ready_ := false
var lut_r := -1.0
var draw_pipe: RID
var dot_pipe: RID
var far_: RID                       # reads the close-up's sky, also its small copies
var sky_at := Vector4.ZERO
var dot_fb: RID
var dot_of: RID
var fb: RID
var fb_of: RID
var count := {}


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_prepare)


## how many times as many points each way the finished picture has as the drawn one (`drawn`: that one's width)
func finer() -> float:
	return maxf(full.x / drawn, 1.0) if own and drawn > 0.0 and keep > 1.0 else 1.0


var drawn := 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		screen.texture_rd_rid = RID()
		speck.texture_rd_rid = RID()
		if sheet.has("img"):
			rd.free_rid(sheet.img)
		for r in sh.values() + buf.values() + tex.values() + past[0].values() + past[1].values() + [linear, nearest, wrap, turned, far_]:
			if r is RID and r.is_valid():
				rd.free_rid(r)


func _samp(f: int, u: int, v: int) -> RID:
	var s := RDSamplerState.new()
	s.min_filter = f as RenderingDevice.SamplerFilter
	s.mag_filter = f as RenderingDevice.SamplerFilter
	s.repeat_u = u as RenderingDevice.SamplerRepeatMode
	s.repeat_v = v as RenderingDevice.SamplerRepeatMode
	return rd.sampler_create(s)


func _picture(path: String) -> RID:            # width, height, channels, half floats
	var b := FilmData.bytes(path)
	var f := RDTextureFormat.new()
	f.width = b.decode_u32(0)
	f.height = b.decode_u32(4)
	f.format = {1: RenderingDevice.DATA_FORMAT_R16_SFLOAT, 2: RenderingDevice.DATA_FORMAT_R16G16_SFLOAT, 4: RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT}[b.decode_u32(8)]
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	return rd.texture_create(f, RDTextureView.new(), [b.slice(12)])


func _numbers(name: String, each: int) -> void:
	var b := FilmData.bytes(D + name + ".buf")
	buf[name] = rd.storage_buffer_create(b.size(), b)
	count[name] = b.size() / 4 / each
	if name in ["pour", "sparks"]:
		late_[name] = b.to_float32_array()


func _prepare() -> void:
	if rd == null:
		return
	for n in LOOK:
		sh[n] = FilmPipes.shader("look/" + n)
		if not (sh[n] as RID).is_valid():
			return
		if n in FilmPipes.LOOK:
			pipe[n] = FilmPipes.pipe("look/" + n)
	linear = _samp(RenderingDevice.SAMPLER_FILTER_LINEAR, RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE, RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	nearest = _samp(RenderingDevice.SAMPLER_FILTER_NEAREST, RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE, RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	wrap = _samp(RenderingDevice.SAMPLER_FILTER_LINEAR, RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT, RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT)
	turned = _samp(RenderingDevice.SAMPLER_FILTER_LINEAR, RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT, RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	_numbers("stars", 8)
	_numbers("stars_face", 8)
	_numbers("ev_curve", 4)
	_numbers("noise", 4096)
	_numbers("sparks", 12)
	_numbers("mica", 8)
	_numbers("pour", 12)
	_numbers("chart", 8)
	for q: Array in [["know", 16 * 84], ["know_too", 16 * 84], ["dots", 64 * 96], ["spray", 48 * FilmSpray.GRAINS], ["puffs", 16 + 48 * FilmSpray.PUFFS], ["cut", 64 * CUTS]]:
		buf[q[0]] = rd.storage_buffer_create(q[1])
		rd.buffer_clear(buf[q[0]], 0, q[1])
	tex.noise = _picture(D + "wind_n.tex")
	tex.grain = _picture(D + "grain.tex")
	speck.texture_rd_rid = tex.grain
	var s := FilmData.bytes(D + "sky.rgbe")
	var f := RDTextureFormat.new()
	f.width = 8192
	f.height = s.size() / 4 / 8192
	f.format = RenderingDevice.DATA_FORMAT_E5B9G9R9_UFLOAT_PACK32
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	tex.sky = rd.texture_create(f, RDTextureView.new(), [s])
	var fs := RDSamplerState.new()
	fs.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	fs.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	fs.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	fs.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	fs.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	far_ = rd.sampler_create(fs)
	f = RDTextureFormat.new()
	f.width = 256
	f.height = 16
	f.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	tex.lut = rd.texture_create(f, RDTextureView.new())
	ready_ = true


## the sky behind his face, for the close-up alone (24 MB)
func sky_there(yes: bool) -> void:
	if rd == null or yes == tex.has("sky_face"):
		return
	if not yes:
		var old: RID = tex.sky_face
		tex.erase("sky_face")
		rd.free_rid(old)
		return
	var s := FilmData.bytes(D + "sky_face.rgbe")                                       # width, height, how many ever smaller copies, where it lies (degrees); then all of them
	var f := RDTextureFormat.new()
	f.width = s.decode_u32(0)
	f.height = s.decode_u32(4)
	f.mipmaps = s.decode_u32(8)
	f.format = RenderingDevice.DATA_FORMAT_E5B9G9R9_UFLOAT_PACK32
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	tex.sky_face = rd.texture_create(f, RDTextureView.new(), [s.slice(28)])
	sky_at = Vector4(deg_to_rad(s.decode_float(12)), deg_to_rad(s.decode_float(16)), deg_to_rad(s.decode_float(20)), deg_to_rad(s.decode_float(24)))


func _u(type: int, at: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at
	for i in ids:
		u.add_id(i)
	return u


func _b(at: int, id: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, at, [id])


func _t(at: int, id: RID, s: RID = RID()) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, at, [s if s.is_valid() else linear, id])


func _i(at: int, id: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_IMAGE, at, [id])


func _run(n: String, us: Array, size: Vector2i, push := PackedFloat32Array()) -> void:
	FilmClock.mark(rd, n + (" %d" % int(push[0]) if push.size() > 0 else ""))
	var s := UniformSetCacheRD.get_cache(sh[n], 0, us)
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe[n])
	rd.compute_list_bind_uniform_set(cl, s, 0)
	if push.size() > 0:
		rd.compute_list_set_push_constant(cl, push.to_byte_array(), push.size() * 4)
	for k in FilmClock.times():
		rd.compute_list_dispatch(cl, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		if FilmClock.times() > 1:
			rd.compute_list_add_barrier(cl)
	rd.compute_list_end()


func _made(b: RenderSceneBuffersRD, n: String, size: Vector2i, format := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT) -> RID:
	if not b.has_texture("film", n):
		b.create_texture("film", n, format,
			RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT,
			RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	return b.get_texture_slice("film", n, 0, 0, 1, 1)


var sheet := {}                     # the finished picture in play

func _sheet(size: Vector2i) -> RID:
	if sheet.get("size") != size:
		var was: RID = sheet.get("img", RID())
		var t := RDTextureFormat.new()
		t.width = size.x
		t.height = size.y
		t.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
		t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		sheet = {img = rd.texture_create(t, RDTextureView.new()), size = size}
		screen.texture_rd_rid = sheet.img
		if was.is_valid():
			rd.free_rid(was)
	return sheet.img


## the finished picture as it is, for tests
func finished() -> Image:
	return Image.create_from_data(sheet.size.x, sheet.size.y, false, Image.FORMAT_RGBAH, rd.texture_get_data(sheet.img, 0))


## What the averaging keeps from one picture to the next is not the engine's, which forgets everything when the picture gets finer or coarser: so that is not seen as a jerk.
var past: Array[Dictionary] = [{}, {}]

func _past(i: int, size: Vector2i) -> Dictionary:
	var p := past[i]
	if p.get("size") != size:
		for n: String in ["keep", "many", "top", "low"]:
			if p.has(n):
				rd.free_rid(p[n])
			var t := RDTextureFormat.new()
			t.width = size.x
			t.height = size.y
			t.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
			t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
			p[n] = rd.texture_create(t, RDTextureView.new())
		p.size = size
	return p


var late_ := {}


## the sand that runs off the blade and the pieces of the great meteor wait until he takes the sword
func wait(seconds: float) -> void:
	later = seconds
	RenderingServer.call_on_render_thread(func():
		for q: Array in [["pour", 3], ["sparks", 0]]:
			var v: PackedFloat32Array = late_[q[0]].duplicate()
			for i in range(q[1], v.size(), 12):
				v[i] += seconds
			var by := v.to_byte_array()
			rd.buffer_update(buf[q[0]], 0, by.size(), by))


var moments := 15                   # at how many moments of the open shutter a fast thing is looked at (more for pictures that may take their time)
var smear := 1.0                    # how long a smear may be: 1: forty pixels of a picture 1920 wide
var spray := 0                      # how many grains fly (live/film_spray.gd)


## new grains into their places, and all the clouds of dust there are
func flies(parts: Array, most: int, puffs: PackedByteArray) -> void:
	spray = most
	RenderingServer.call_on_render_thread(func():
		if not buf.has("spray"):
			return
		for q: Array in parts:
			rd.buffer_update(buf.spray, q[0], (q[1] as PackedByteArray).size(), q[1])
		rd.buffer_update(buf.puffs, 0, puffs.size(), puffs))


const CUTS := 256
var cut_ := 0                       # at how many moments the way of a swung blade is known (live/film_cut.gd)
var cut_pipe: RID


## the way of a swung blade: moment by moment, look/cut.glsl
func cut(way: PackedByteArray, many: int) -> void:
	cut_ = mini(many, CUTS)
	RenderingServer.call_on_render_thread(func():
		if buf.has("cut") and way.size() > 0:
			rd.buffer_update(buf.cut, 0, mini(way.size(), 64 * CUTS), way))


## another meteor in place of one that is gone: how its colour and strength go (1024 moments, 240 a second)
func learn(i: int) -> void:
	var e: Dictionary = FilmNight.EV[i]
	var v := PackedFloat32Array()
	v.resize(4096)
	for k in mini(1024, int((e.d + 0.7) * 240.0)):
		var t: float = e.t - 0.1 + k / 240.0
		var c := FilmNight.colour(e, t)
		v[k * 4] = c.x
		v[k * 4 + 1] = c.y
		v[k * 4 + 2] = c.z
		v[k * 4 + 3] = FilmNight.power(e, t)
	RenderingServer.call_on_render_thread(func(): rd.buffer_update(buf.ev_curve, i * 16384, 16384, v.to_byte_array()))


static func _f(v: Vector3) -> Vector3:        # engine axes -> film axes
	return Vector3(v.x, -v.z, v.y)


## the widest disc the lens may make of a point, in pixels
func widest(w: int) -> float:
	return clampf(48.0 * w / 1920.0, 16.0, 48.0) if close else 16.0


func _know(size: Vector2i, sd: RenderSceneData) -> float:
	var U := PackedFloat32Array()
	U.resize(336)
	var put := func(i: int, a: float, b: float, c: float, d: float) -> void:
		U[i * 4] = a
		U[i * 4 + 1] = b
		U[i * 4 + 2] = c
		U[i * 4 + 3] = d
	var v3 := func(i: int, v: Vector3, d: float) -> void:
		U[i * 4] = v.x
		U[i * 4 + 1] = v.y
		U[i * 4 + 2] = v.z
		U[i * 4 + 3] = d
	var pr := sd.get_cam_projection()
	var xf := sd.get_cam_transform()
	var foc := pr.x.x * size.x / 2.0
	var r := lens * lens / (fstop * maxf(focus * 1000.0 - lens, 1.0)) / 36.0 * size.x / 2.0
	put.call(0, size.x, size.y, foc, size.x / 1440.0)
	v3.call(1, _f(xf.origin), time)
	v3.call(2, _f(xf.basis.x), pr.w.z)
	v3.call(3, _f(xf.basis.y), pr.z.z)
	v3.call(4, _f(xf.basis.z), exposure)
	put.call(5, r, focus, fade, last)
	put.call(6, gust, frame, blown, sky)
	v3.call(7, FilmNight.dirn(60, 23), 0.0)
	v3.call(8, FilmNight.MOONC * FilmNight.MOONE * moon, 0.0)
	for i in FilmNight.EV.size():
		var e: Dictionary = FilmNight.EV[i]
		var o := 9 + i * 7
		var p := FilmNight.power(e, time)
		var c := FilmNight.colour(e, time)
		var on: bool = lamps > 0.0 and e.t - 0.05 < time and time < e.t + e.d + 0.45
		put.call(o, e.t, e.d, e.p, 1.0 if e.has("great") else 0.0)
		put.call(o + 1, e.a.x, e.a.y, e.b.x, e.b.y)
		var via: Vector2 = e.get("via", Vector2.ZERO)
		put.call(o + 2, via.x, via.y, 1.0 if e.has("via") else 0.0, 0.0)
		v3.call(o + 3, FilmNight.path(e, FilmNight.prog(e, time)), 1.0 if on and p > 1e-3 else 0.0)
		v3.call(o + 4, c * e.p * p * FilmNight.GAIN, 0.0)
		if after and i == 1:                                          # (this one sleeps then: its place is free)
			var a := FilmNight.AFTER
			var q := FilmNight.power(a, time)
			v3.call(o + 3, FilmNight.path(a, FilmNight.prog(a, time)), 1.0 if q > 1e-3 else 0.0)
			v3.call(o + 4, (a.c as Vector3) * (float(a.p) * float(a.share) * q * FilmNight.GAIN), 0.0)
		v3.call(o + 5, FilmNight.path(e, FilmNight.prog(e, minf(time, e.t + e.d))), p * e.p * FilmNight.GAIN if on else 0.0)
		v3.call(o + 6, c, 0.0)
	put.call(58, high_at.x, high_at.y, mica_at.x, mica_at.y)
	var a := out if close else 1.0
	v3.call(64, wall[0], dust if close else 0.0)
	v3.call(65, wall[1], 1.0 if close else 0.0)
	put.call(66, 0.040 * a, 0.34 * a, lerpf(0.16, 0.22, a), lerpf(0.11, 0.12, a))
	put.call(67, lerpf(POWER, 1.12, a), lerpf(SAT, 1.20, a), 5.0 if close else 4.2, up)
	var l := lerpf(0.0035, 0.003, a) if close else 0.003
	if close:
		v3.call(68, TINT * l, 1.0 - l)
	else:
		v3.call(68, Vector3(1.0, 0.98, 1.04) * (l * (0.12 + 0.88 * fade)), 1.0 - l)
	put.call(69, sky_at.x if close else 0.0, sky_at.y if close else TAU, sky_at.z if close else PI * 0.5, sky_at.w if close else deg_to_rad(94.0))
	put.call(70, widest(size.x), r * maxf(focus * 1000.0 - lens, 1.0) / (focus * 1000.0), 0, 0)
	var win: Vector4 = land.window() if land else Vector4.ZERO
	put.call(71, win.x, win.y, win.z, win.w)
	put.call(72, pond.x, pond.y, pond.z, pond.w if _pond_seen(xf, pr) else 0.0)
	for i in 6:
		var w: Vector4 = rings[i]
		var old := time - w.z
		put.call(73 + i, w.x, w.y, old, w.w if old >= 0.0 and old < 6.0 else 0.0)
	var here := [_f(xf.origin), foc, _f(xf.basis.x), _f(xf.basis.y), time]
	if _was.is_empty():
		_was = here
	var step_: float = time - _was[4]
	v3.call(79, _was[0], _was[1])
	v3.call(80, _was[2], 1.0 / step_ if step_ > 1e-3 and step_ < 0.12 and (here[0] as Vector3).distance_to(_was[0]) < 6.0 else 0.0)
	v3.call(81, _was[3], 0.0)
	_was = here
	var by := U.to_byte_array()
	rd.buffer_update(buf.know, 0, by.size(), by)
	known = U
	return r


var known := PackedFloat32Array()

## the same for the finished picture, k times as large as the drawn one: only what is reckoned in its points is another -> k
func _know_too(big: Vector2i, k: float) -> float:
	var U := known
	U[0] = big.x
	U[1] = big.y
	U[2] *= k
	U[3] = big.x / 1440.0
	U[20] *= k
	U[280] = widest(big.x)
	U[281] *= k
	U[319] *= k
	var by := U.to_byte_array()
	rd.buffer_update(buf.know_too, 0, by.size(), by)
	return k


var _was := []                      # where the lens stood one picture ago, how long it was, which way were right and up


var pond := Vector4.ZERO            # standing water: middle, how high it stands, how far from there it may reach (live/film_place.gd)
var rings := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]          # on it: where, when, how strong
var ring_ := 0
var wet_ := false                   # it is in this picture


## something stepped into the water there
func ring(p: Vector2, how: float) -> void:
	rings[ring_] = Vector4(p.x, p.y, time, how)
	ring_ = (ring_ + 1) % 6


## far off, behind the lens, or the lens lower than the water: no need to ask every pixel
func _pond_seen(xf: Transform3D, pr: Projection) -> bool:
	var to := Vector3(pond.x, pond.z, -pond.y) - xf.origin
	var far := to.length()
	wet_ = pond.w > 0.0 and xf.origin.y > pond.z and far < 700.0 and (far < pond.w * 1.5 or -xf.basis.z.dot(to / far) > cos(minf(atan(sqrt(1.0 / (pr.x.x * pr.x.x) + 1.0 / (pr.y.y * pr.y.y))) + asin(pond.w / far), PI)))
	return wet_


func _render_callback(_type: int, data: RenderData) -> void:
	if not ready_:
		return
	var b := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if b == null:
		return
	var size := b.get_internal_size()
	if size.x < 8 or size.y < 8:
		return
	var r := _know(size, data.get_render_scene_data())
	var K := _b(0, buf.know)
	var big := full if own and stage == 0 and keep > 1.0 and full.x > size.x else size          # how large the finished picture is
	var KB := K                                                                                  # and what a step has to know that works on it
	if big != size:
		r *= _know_too(big, float(big.x) / size.x)
		KB = _b(0, buf.know_too)
	var high: RID = land.img["high%d" % land_on] if land else tex.noise           # (no land: nothing lies there, and nothing is asked)
	var colour := b.get_color_layer(0)
	var depth := b.get_depth_layer(0)
	if close and dots.size() > 0:
		var db := dots.to_byte_array()
		rd.buffer_update(buf.dots, 0, db.size(), db)
	if absf(lut_r - r) > 0.01:
		lut_r = r
		_run("disc", [KB, _i(1, tex.lut)], Vector2i(256, 16))
	var ts := Vector2i(ceili(size.x / 8.0), ceili(size.y / 8.0))
	var h := size / 2
	var tile := _made(b, "tile", ts)
	var air := _made(b, "air", h)
	var img := _made(b, "img", big)
	var geo := colour
	var vel := b.get_velocity_layer(0)
	var glass := _made(b, "glass", size) if wet_ else _made(b, "glass0", Vector2i(8, 8))
	if wet_ and stage != 2:
		var pool := _made(b, "pool", size)
		var way := _made(b, "way", size)
		var by := looks_at - looked_at
		_run("pool", [K, _t(1, colour, nearest), _t(2, depth, nearest), _t(3, vel, nearest), _t(4, tex.sky, turned), _i(5, pool), _t(6, tex.noise, wrap), _b(7, land.buf["horizon%d" % land_on] if land else buf.know), _i(8, glass), _i(9, way)],
			size, PackedFloat32Array([looks_at.x, looks_at.y, by.x, by.y, turn_n, 0, 0, 0]))
		geo = pool
		vel = way
	if smoke and not close and stage != 2:
		var s := smoke.over(self, b, size, K, geo, depth, vel)
		depth = s[0]
		vel = s[1]
		geo = s[2]
	if stage != 2:                                    # the lens works on each single picture, in which every point has one distance; the averaging after it smooths edges and blur alike
		var soft := _made(b, "soft", size)
		_run("lens", [K, _t(1, geo, nearest), _t(2, depth, nearest), _t(3, air, nearest), _i(4, tile)], ts, PackedFloat32Array([0, 0, 0, 0]))
		if close:
			var tile2 := _made(b, "tile2", ts)
			_run("lens", [K, _t(1, geo, nearest), _t(2, depth, nearest), _t(3, tile, nearest), _i(4, tile2)], ts, PackedFloat32Array([2, 0, 0, 0]))
			tile = tile2
		_run("lens", [K, _t(1, geo, nearest), _t(2, depth, nearest), _t(3, tile, nearest), _i(4, soft)], size, PackedFloat32Array([1, turn_n if keep > 1.0 else 0, 32 if keep > 1.0 else 72, 0]))
		geo = soft
		turn_n = (turn_n + 1) % 64
	var reach := _made(b, "reach", size)
	_run("lens", [K, _t(1, vel, nearest), _t(2, depth, nearest), _t(3, tile, nearest), _i(4, reach)], size, PackedFloat32Array([3, 0, 1 if stage != 2 else 0, 0]))
	if keep > 1.0:
		var had: bool = not (past[turn_] as Dictionary).is_empty()
		var old := past[turn_] if had else _past(turn_, big)
		turn_ = 1 - turn_
		var now := _past(turn_, big)
		_run("keep", [K, _t(1, geo, nearest), _t(2, reach, nearest), _t(4, old.keep), _t(5, old.many, nearest), _i(6, now.keep), _i(7, now.many),
			_t(8, old.top), _t(9, old.low), _i(10, now.top), _i(11, now.low)], big,
			PackedFloat32Array([looks_at.x, looks_at.y, looked_at.x, looked_at.y, 0.0 if had and step > 1e-5 else 1.0, keep * big.x / size.x, 1.25, 0.0]))
		geo = now.keep
	if stage == 2:
		_run("print", _stack(K, geo, [geo, geo, geo, geo, geo, geo, geo, geo, geo], colour), size, PackedFloat32Array([9, 0, 0, 0, size.x, size.y, 0, 0]))
		return
	if shutter > 0.0 and step > 1e-5:
		var sq := maxi(8, int(20.0 * smear * size.x / 1920.0))
		var vs := Vector2i(ceili(size.x / float(sq)), ceili(size.y / float(sq)))
		var d := looks_at - looked_at
		var push := PackedFloat32Array([0, minf(shutter / 24.0 / step, open_most), float(sq), sq, d.x, d.y, float(moments), 0])
		var va := _made(b, "va", vs)
		var vb := _made(b, "vb", vs)
		var bl := _made(b, "blur", size)
		var fine := geo
		if big != size:
			geo = _made(b, "small", size)
			_run("spread", [_t(1, fine), _t(2, fine), _t(4, fine), _i(5, geo)], size, PackedFloat32Array([0, sq, size.x, size.y]))
		_run("blur", [K, _t(1, geo, nearest), _t(2, reach, nearest), _t(4, air, nearest), _i(5, va)], vs, push)
		push[0] = 1
		_run("blur", [K, _t(1, geo, nearest), _t(2, reach, nearest), _t(4, va, nearest), _i(5, vb)], vs, push)
		push[0] = 2
		_run("blur", [K, _t(1, geo, nearest), _t(2, reach, nearest), _t(4, vb, nearest), _i(5, bl)], size, push)
		geo = bl
		if big != size:
			geo = _made(b, "mixed", big)
			_run("spread", [_t(1, fine, nearest), _t(2, bl), _t(4, vb), _i(5, geo)], big, PackedFloat32Array([1, sq, size.x, size.y]))
	_run("air", [K, _t(1, depth, nearest), _t(2, high), _t(3, tex.noise, wrap), _i(4, air), _b(5, buf.puffs), _b(6, land.buf["horizon%d" % land_on] if land else buf.know)], h)
	_run("join", [KB, _t(1, geo, nearest), _t(2, depth, nearest), _t(3, air), _t(4, tex.sky_face if close else tex.sky, far_ if close else turned), _i(5, img), _t(6, tex.noise, wrap), _b(7, land.buf["horizon%d" % land_on] if land else buf.know)], big)
	_points(img, geo, air, depth, KB, high, glass)
	if stage == 1:
		_run("print", _stack(K, img, [tile, tile, tile, tile, tile, tile, tile, tile, tile], colour), size, PackedFloat32Array([9, 0, 0, 0, size.x, size.y, 0, 0]))
		return
	_print(b, size, K, img, colour, _dots(b, big, KB, depth, air) if close else [], big, KB)
	FilmClock.mark(rd, "rest")


func _points(img: RID, geo: RID, air: RID, depth: RID, K: RDUniform, high: RID, glass: RID) -> void:
	if fb_of != img or not rd.framebuffer_is_valid(fb):
		fb = rd.framebuffer_create([img])
		fb_of = img
	if not draw_pipe.is_valid():
		var at := RDPipelineColorBlendStateAttachment.new()
		at.enable_blend = true
		at.src_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		at.dst_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		at.src_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ZERO
		at.dst_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		var bl := RDPipelineColorBlendState.new()
		bl.attachments = [at]
		draw_pipe = rd.render_pipeline_create(sh.sparks, rd.framebuffer_get_format(fb), RenderingDevice.INVALID_ID, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
			RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), bl)
	var jobs := []
	if sky > 0.0:
		jobs.append(["stars_face", 0, 0, count.stars_face] if close else ["stars", 0, 0, count.stars])
	for i in FilmNight.EV.size():
		var e: Dictionary = FilmNight.EV[i]
		var big: bool = e.has("great")
		if lamps > 0.0 and time > e.t - 0.02 and time < e.t + e.d + (2.6 if big else 1.0):
			jobs.append(["stars", 1, i, 2600 if big else 1500])
			if big:
				jobs.append(["sparks", 2, i, count.sparks * 90])
	if wet_ and not close:                                       # and once more in the water
		for j: Array in jobs.duplicate():
			if j[1] == 0:                                        # (stars; what a meteor does there are its glints in the ripples, look/pool.glsl)
				jobs.append(j + [1])
	if blown > 0.0:
		jobs.append(["mica", 3, 0, count.mica])
	if not close and time - later > 18.95 and time - later < 22.2:
		jobs.append(["pour", 4, 0, count.pour * 6])
	if not close and spray > 0:
		jobs.append(["spray", 4, 1, spray * 6])
	if not close and last > 0.0 and time > 23.45:
		jobs.append(["chart", 5, 0, count.chart])
	FilmClock.mark(rd, "points")
	var dl := rd.draw_list_begin(fb)
	rd.draw_list_bind_render_pipeline(dl, draw_pipe)
	for j in jobs:
		var s := UniformSetCacheRD.get_cache(sh.sparks, 0, [K, _b(1, buf[j[0]]), _b(2, buf.ev_curve), _b(3, buf.noise), _t(4, depth, nearest), _t(5, high), _t(6, geo, nearest), _t(7, air), _t(8, tex.lut), _b(9, land.buf["horizon%d" % land_on] if land else buf.know), _t(10, tex.noise, wrap), _t(11, glass, nearest)])
		rd.draw_list_bind_uniform_set(dl, s, 0)
		var pc := PackedFloat32Array([j[1], j[2], j[3], j[4] if j.size() > 4 else 0]).to_byte_array()
		rd.draw_list_set_push_constant(dl, pc, pc.size())
		rd.draw_list_draw(dl, false, j[3], 6)
	if cut_ > 1 and not close:
		if not cut_pipe.is_valid():
			var a := RDPipelineColorBlendStateAttachment.new()
			a.enable_blend = true
			a.src_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
			a.dst_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
			a.src_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ZERO
			a.dst_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
			var add := RDPipelineColorBlendState.new()
			add.attachments = [a]
			cut_pipe = rd.render_pipeline_create(sh.cut, rd.framebuffer_get_format(fb), RenderingDevice.INVALID_ID, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
				RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), add)
		rd.draw_list_bind_render_pipeline(dl, cut_pipe)
		rd.draw_list_bind_uniform_set(dl, UniformSetCacheRD.get_cache(sh.cut, 0, [K, _b(1, buf.cut), _t(4, depth, nearest), _t(7, air)]), 0)
		rd.draw_list_draw(dl, false, cut_ - 1, 12)                                      # (the veil, and the tip's line)
	rd.draw_list_end()


## his own stars, in a picture of their own; and that picture made soft, twice
func _dots(b: RenderSceneBuffersRD, size: Vector2i, K: RDUniform, depth: RID, air: RID) -> Array:
	var t := _made(b, "dots", size)
	if dot_of != t or not rd.framebuffer_is_valid(dot_fb):
		dot_fb = rd.framebuffer_create([t])
		dot_of = t
	if not dot_pipe.is_valid():
		var a := RDPipelineColorBlendStateAttachment.new()
		a.enable_blend = true
		a.src_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		a.dst_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		a.src_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ZERO
		a.dst_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
		var bl := RDPipelineColorBlendState.new()
		bl.attachments = [a]
		dot_pipe = rd.render_pipeline_create(sh.freckle, rd.framebuffer_get_format(dot_fb), RenderingDevice.INVALID_ID, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
			RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), bl)
	FilmClock.mark(rd, "his stars")
	var dl := rd.draw_list_begin(dot_fb, RenderingDevice.DRAW_CLEAR_COLOR_ALL, PackedColorArray([Color(0, 0, 0, 0)]))
	if dots.size() > 0:
		rd.draw_list_bind_render_pipeline(dl, dot_pipe)
		rd.draw_list_bind_uniform_set(dl, UniformSetCacheRD.get_cache(sh.freckle, 0, [K, _b(1, buf.dots), _t(2, depth, nearest), _t(3, air)]), 0)
		rd.draw_list_draw(dl, false, dots.size() / 16, 6)
	rd.draw_list_end()
	var h := Vector2i(ceili(size.x / 2.0), ceili(size.y / 2.0))
	var s := _half(b, K, t, t, "dots_h", h, 30.0)              # (as bright as the film lets them be before their shine is spread)
	var k := size.x / 1440.0
	return [t, _soft(b, K, t, s, "dots_1", h, _sg(2.6 * k, 2.0)), _soft(b, K, t, s, "dots_2", h, _sg(7.0 * k, 2.0))]


func _stack(K: RDUniform, img: RID, t: Array, out: RID, more := []) -> Array:
	var a := [K, _t(1, img, nearest)]
	for i in 9:
		a.append(_t(2 + i, t[i]))
	a.append(_i(11, out))
	for i in 3:
		a.append(_t(12 + i, more[i] if more.size() > 0 else t[0]))
	return a


func _soft(b: RenderSceneBuffersRD, K: RDUniform, img: RID, src: RID, n: String, size: Vector2i, sigma: float) -> RID:
	var a := _made(b, n + "_a", size)
	var c := _made(b, n + "_b", size)
	_run("print", _stack(K, img, [src, src, src, src, src, src, src, src, src], a), size, PackedFloat32Array([1, sigma, 1, 0, size.x, size.y, 0, 0]))
	_run("print", _stack(K, img, [a, a, a, a, a, a, a, a, a], c), size, PackedFloat32Array([1, sigma, 0, 1, size.x, size.y, 0, 0]))
	return c


func _half(b: RenderSceneBuffersRD, K: RDUniform, img: RID, src: RID, n: String, size: Vector2i, most := 65000.0) -> RID:
	var a := _made(b, n, size)
	_run("print", _stack(K, img, [src, src, src, src, src, src, src, src, src], a), size, PackedFloat32Array([4, 0, 0, 0, size.x, size.y, most, 0]))
	return a


## sigma wanted at full size -> sigma to use on a picture 1/n the size (what shrinking and stretching blur by themselves is taken off)
static func _sg(s: float, n: float) -> float:
	return sqrt(maxf(s * s - n * n * 0.25, 0.04 * n * n)) / n


func _print(b: RenderSceneBuffersRD, size: Vector2i, K: RDUniform, whole: RID, colour: RID, his: Array, big: Vector2i, KB: RDUniform) -> void:
	var img := whole
	if big != size:                                                  # (what shines and glows round things is soft: worked out from the picture made small)
		img = _made(b, "img_small", size)
		_run("spread", [_t(1, whole), _t(2, whole), _t(4, whole), _i(5, img)], size, PackedFloat32Array([0, 0, size.x, size.y]))
	var k := size.x / 1440.0
	var S := [size]
	for i in 5:
		S.append(Vector2i(ceili(S[i].x / 2.0), ceili(S[i].y / 2.0)))
	var q := _made(b, "warm", S[2])
	var no := [q, q, q, q, q, q, q, q, q]
	no.fill(img)
	_run("print", _stack(K, img, no, q), S[2], PackedFloat32Array([0, 0, 0, 0, S[2].x, S[2].y, 0, 0]))
	var warm := _soft(b, K, img, q, "warm", S[2], _sg(14.0 * k, 4.0))
	var hs := _made(b, "hs", S[1])
	_run("print", _stack(K, img, [warm] + no.slice(1), hs), S[1], PackedFloat32Array([2, 0, 0, 0, S[1].x, S[1].y, 0, 0]))
	var h2 := _half(b, K, img, hs, "hs2", S[2])
	var h3 := _half(b, K, img, h2, "hs3", S[3])
	var halo := [_soft(b, K, img, hs, "h1", S[1], _sg(2.6 * k, 2.0)), _soft(b, K, img, h2, "h2", S[2], _sg(7.0 * k, 4.0)), _soft(b, K, img, h3, "h3", S[3], _sg(20.0 * k, 8.0))]
	var b1 := _made(b, "b1", S[1])
	_run("print", _stack(K, img, [warm] + halo + no.slice(4), b1), S[1], PackedFloat32Array([3, 0, 0, 0, S[1].x, S[1].y, 0, 0]))
	var b2 := _half(b, K, img, b1, "b2", S[2])
	var b3 := _half(b, K, img, b2, "b3", S[3])
	var b4 := _half(b, K, img, b3, "b4", S[4])
	var b5 := _half(b, K, img, b4, "b5", S[5])
	var gl := [_soft(b, K, img, b1, "g1", S[1], _sg(2.2 * k, 2.0)), _soft(b, K, img, b2, "g2", S[2], _sg(6.0 * k, 4.0)), _soft(b, K, img, b3, "g3", S[3], _sg(16.0 * k, 8.0)), _soft(b, K, img, b4, "g4", S[4], _sg(44.0 * k, 16.0)), _soft(b, K, img, b5, "g5", S[5], _sg(110.0 * k, 32.0))]
	var fin := _sheet(big) if own else _made(b, "fin", size)
	_run("print", _stack(KB, whole, [warm] + halo + gl, fin, his), big, PackedFloat32Array([5, 0, 0, 0, big.x, big.y, 0, 0]))
	if own:
		return
	var x := (frame * 197 + 31) % 512
	var y := (frame * 331 + 77) % 512
	_run("grain", [K, _t(1, fin, nearest), _t(2, tex.grain, nearest), _i(3, colour)], size, PackedFloat32Array([grain, x, y, gone]))
