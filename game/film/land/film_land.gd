class_name FilmLand
extends Node3D
## The film's desert, drawn up on the graphics card from its height function: rings out to the horizon, and two fine sheets of sand that
## follow him (1.15 and 2.3 cm a square), with ripples and footprints. Where he is far from the middle of the rings, and their squares would be
## large round him, four wide sheets (9, 18, 37 and 74 cm a square, out to 47, 94, 188 and 377 m) go with him too, so that the ground is as fine
## everywhere as it was in the film round the film's place. Nothing of it is stored; land.buf only holds its random numbers.
## All numbers are in the film's axes: x west, y south, z up.

const DIR := "res://game/film/data/"
const COLS := 3904
const RINGS := 1345
const CELLS := 1024                  ## squares along one side of a sheet
const TILE := 64
const CELL := 0.0115
const SQUARES := [1.0, 2.0, 8.0, 16.0, 32.0, 64.0]             ## the squares of the sheets, in CELLs: two fine ones, four wide ones
const WIDE := 4
const STEP := CELL * 2.0 * TILE      ## the sheets move in steps this long, so every corner of a square keeps its place in the world
const AROUND := Vector4(-9.8, -4.9, 19.6, 14.7)      ## the ground the light-tracing knows, as it lies when the sheets' middle is at HOME
const HOME := Vector2(0.0, STEP * 2.0)
const HIGH := Vector2i(512, 512)                       ## how high the bare ground stands, every 8 cm: for sand in the air and mica
const HIGH_AT := Vector2(-20.48, -20.48)
const HIGH_CELL := 0.08

var ready_ := false
var mid := HOME
var reach := CELL * CELLS                             ## how far the wider sheet goes from the middle
var pic := {}
var where := {}                                       ## set of the land's own things for other shaders, by shader; see bind()
var on := 0                                           ## which of the two pairs of sheets is seen
var mat: ShaderMaterial
var him := Vector2.ZERO
var prints: Array[Array] = []                         ## his footsteps: x, y, cos, sin, depth, foot; a trough: from x, y, to x, y, depth, 0, width, how high the sand lies beside it, 1 if it goes on from the last one
var late: Array = []                                  ## feet that sank in while the next sheets were already being made
var stamped := false
var rd: RenderingDevice
var sh := {}
var pipe := {}
var img := {}
var buf := {}
var sets := {}
var todo: Array[Callable] = []
var busy := false
var next_mid := HOME
var near_: Array[Array] = [[], [], [], [], [], []]
var far_: Array[MeshInstance3D] = []
var tab: PackedByteArray
var radii: PackedFloat32Array


func build(material: ShaderMaterial, sky: PackedVector3Array, near_map: Texture2D, far_map: Texture2D) -> void:
	mat = material
	tab = FilmData.bytes(DIR + "land.buf")
	radii = tab.slice(tab.size() - RINGS * 4).to_float32_array()
	for n in ["far_h", "far_n", "h00", "h01", "h10", "h11", "n00", "n01", "n10", "n11", "ground0", "ground1", "sky0", "sky1", "high0", "high1"]:
		pic[n] = Texture2DRD.new()
	pic.wide_h = Texture2DArrayRD.new()
	pic.wide_n = Texture2DArrayRD.new()
	rd = RenderingServer.get_rendering_device()
	_tiles()
	var s := PackedFloat32Array()
	for v in sky:
		s.append_array([v.x, v.y, v.z, 0.0])
	RenderingServer.call_on_render_thread(_prepare.bind(s, near_map, far_map))
	mat.set_shader_parameter("u_rings", pic.far_h)
	mat.set_shader_parameter("u_rings_n", pic.far_n)
	mat.set_shader_parameter("u_wide_h", pic.wide_h)
	mat.set_shader_parameter("u_wide_n", pic.wide_n)
	_tell_wide()
	_show(0, HOME)


# ---------------------------------------------------------------- what is drawn
func _tiles() -> void:
	var m := _tile(1)
	fine_ = m
	var one := func(tile: Vector4) -> MeshInstance3D:
		var i := MeshInstance3D.new()
		i.mesh = m
		i.material_override = mat
		i.lod_bias = 1000.0
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		i.set_instance_shader_parameter("u_tile", tile)
		add_child(i)
		return i
	for l in 2 + WIDE:
		for y in CELLS / TILE:
			for x in CELLS / TILE:
				if l == 1 and x >= 4 and x < 12 and y >= 4 and y < 12:
					continue
				near_[l].append([one.call(Vector4(x * TILE, y * TILE, l, 0)), x, y])
	for a in COLS / TILE:
		for r in (RINGS - 1) / TILE:
			var i: MeshInstance3D = one.call(Vector4(r * TILE, a * TILE, 2 + WIDE, 0))
			var box := AABB()
			for q in 5:
				var w := TAU * (a * TILE + q * TILE / 4.0) / COLS
				for k: float in [radii[r * TILE], radii[(r + 1) * TILE] * 1.0004]:
					var p := Vector3(k * cos(w), 0.0, -k * sin(w))
					box = AABB(p, Vector3.ZERO) if q == 0 and k == radii[r * TILE] else box.expand(p)
			box.position.y = -45.0
			box.size.y = 90.0
			i.custom_aabb = box
			i.set_meta("box", box)
			far_.append(i)


## a piece of ground, TILE squares across; every: only one corner in so many
func _tile(every: int) -> ArrayMesh:
	var n := TILE / every
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			v.append(Vector3(i * every, 0, j * every))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			ix.append_array([a, a + n + 2, a + 1, a, a + n + 1, a + n + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


var fine_: ArrayMesh
var plain_: ArrayMesh


## in a small picture the far dunes need only a quarter of their triangles
func plain(yes: bool) -> void:
	if yes and plain_ == null:
		plain_ = _tile(2)
	for i in far_:
		i.mesh = plain_ if yes else fine_
	for l in range(2, 2 + WIDE):
		for t in near_[l]:
			(t[0] as MeshInstance3D).mesh = plain_ if yes else fine_
	mat.set_shader_parameter("u_plain", yes)


func _show(k: int, m: Vector2) -> void:
	on = k
	mid = m
	for l in 2:
		var c := CELL * (l + 1)
		var o := m - Vector2.ONE * (CELLS / 2.0 * c)
		mat.set_shader_parameter("u_sheet%d" % l, pic["h%d%d" % [k, l]])
		mat.set_shader_parameter("u_sheet%d_n" % l, pic["n%d%d" % [k, l]])
		mat.set_shader_parameter("u_win%d" % l, Vector4(o.x, o.y, c, CELLS))
		for t in near_[l]:
			var a := o + Vector2(t[1], t[2]) * (TILE * c)
			(t[0] as MeshInstance3D).custom_aabb = AABB(Vector3(a.x, -60.0, -a.y - TILE * c), Vector3(TILE * c, 120.0, TILE * c))
	mat.set_shader_parameter("u_mid", Vector3(m.x, m.y, reach))
	_uncover()


## what lies wholly under a finer sheet is not drawn
func _uncover() -> void:
	var under := func(b: AABB, m: Vector2, far: float) -> bool:
		return maxf(maxf(absf(b.position.x - m.x), absf(b.end.x - m.x)), maxf(absf(-b.position.z - m.y), absf(-b.end.z - m.y))) <= far
	for l in range(2, 2 + WIDE):
		for t in near_[l]:
			var i: MeshInstance3D = t[0]
			i.visible = wide and not under.call(i.custom_aabb, mid if l == 2 else wide_mid[l - 3], reach - 1.4 if l == 2 else _cell(l - 1) * CELLS / 2.0 - 13.0 * _cell(l))
	for i in far_:
		i.visible = not under.call(i.get_meta("box"), wide_mid[WIDE - 1] if wide else mid, _cell(1 + WIDE) * CELLS / 2.0 - 24.0 if wide else reach - 1.2)


# ---------------------------------------------------------------- the wide sheets
const WIDE_FROM := 45.0                               ## so far from the middle of the rings they come in
var wide := false                                     ## they are seen
var wide_on := [0, 0, 0, 0]                           ## which of the two of each is seen
var wide_mid := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var wide_made := [false, false, false, false]
var wide_l := -1                                      ## the one that is being drawn up, and for where
var wide_next := Vector2.ZERO
var wide_todo: Array[Callable] = []
var wide_owed := 0.0


static func _cell(l: int) -> float:
	return CELL * (SQUARES[l] as float)


func _follow_wide(all: bool, dt: float) -> void:
	if him.length() < (WIDE_FROM - 8.0 if wide else WIDE_FROM):
		if wide:
			wide = false
			wide_made = [false, false, false, false]
			wide_l = -1
			wide_todo.clear()
			_show_wide()
		return
	var off := (him - wide_mid[0] as Vector2).abs()
	var per := 60.0 * clampf(going.length() / 6.0, 1.0, 3.0)                       # pieces a second
	var n := 1000 if all or (maxf(off.x, off.y) > 30.0 if wide else him.length() > WIDE_FROM + 15.0) else mini(int(wide_owed + per * dt), 8)
	wide_owed = fmod(wide_owed + per * dt, 1.0)
	while n > 0:
		n -= 1
		if wide_l < 0:
			for l in range(1 + WIDE, 1, -1):
				var step := _cell(l) * TILE                           # (every corner keeps its place in the world)
				var want := (him / step).round() * step
				var d: Vector2 = (him - wide_mid[l - 2]).abs()
				if not wide_made[l - 2] or maxf(d.x, d.y) > step * 0.8 and want != wide_mid[l - 2]:
					wide_l = l
					wide_next = want
					var k: int = 1 - wide_on[l - 2]
					for y in range(0, CELLS + 1, 128):
						wide_todo.append(_make.bind(k, l, Rect2i(0, y, CELLS + 1, mini(128, CELLS + 1 - y)), 6, want))
					for what: int in [7, 3]:
						for y in range(0, CELLS + 1, 512):
							wide_todo.append(_make.bind(k, l, Rect2i(0, y, CELLS + 1, mini(512, CELLS + 1 - y)), what, want))
					break
			if wide_l < 0:
				return
		RenderingServer.call_on_render_thread(wide_todo.pop_front())
		if wide_todo.is_empty():
			wide_on[wide_l - 2] = 1 - wide_on[wide_l - 2]
			wide_mid[wide_l - 2] = wide_next
			wide_made[wide_l - 2] = true
			wide_l = -1
			if not wide_made.has(false):
				wide = true
				_show_wide()


func _show_wide() -> void:
	_tell_wide()
	for l in range(2, 2 + WIDE):
		var c := _cell(l)
		var o: Vector2 = wide_mid[l - 2] - Vector2.ONE * (CELLS / 2.0 * c)
		for t in near_[l]:
			var q := o + Vector2(t[1], t[2]) * (TILE * c)
			(t[0] as MeshInstance3D).custom_aabb = AABB(Vector3(q.x, -60.0, -q.y - TILE * c), Vector3(TILE * c, 120.0, TILE * c))
	_uncover()


## the shaders hear where the wide sheets lie
func _tell_wide() -> void:
	var win := PackedVector4Array()
	var m := PackedVector4Array()
	for l in range(2, 2 + WIDE):
		var c := _cell(l)
		var at_: Vector2 = wide_mid[l - 2]
		win.append(Vector4(at_.x - CELLS / 2.0 * c, at_.y - CELLS / 2.0 * c, c, CELLS))
		m.append(Vector4(at_.x, at_.y, CELLS / 2.0 * c if wide else 0.0, l - 2 + WIDE * wide_on[l - 2]))
	mat.set_shader_parameter("u_wide_win", win)
	mat.set_shader_parameter("u_wide_mid", m)
	var a := PackedFloat32Array()
	for v: Vector4 in win + m:
		a.append_array([v.x, v.y, v.z, v.w])
	RenderingServer.call_on_render_thread(func() -> void: rd.buffer_update(buf.wide, 0, a.size() * 4, a.to_byte_array()))


## the ground the light-tracing knows: corner x, y, size
func window() -> Vector4:
	return AROUND + Vector4(mid.x - HOME.x, mid.y - HOME.y, 0, 0)


## corner of the map that sand in the air goes by
func high_at() -> Vector2:
	return HIGH_AT + mid - HOME


# ---------------------------------------------------------------- on the graphics card
func _image(n: String, size: Vector2i, f: int, layers := 1) -> void:
	var t := RDTextureFormat.new()
	t.width = size.x
	t.height = size.y
	if layers > 1:
		t.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
		t.array_layers = layers
	t.format = f as RenderingDevice.DataFormat
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	img[n] = rd.texture_create(t, RDTextureView.new())
	pic[n].texture_rd_rid = img[n]


static func uni(type: int, at_: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at_
	for i in ids:
		u.add_id(i)
	return u


func _samp(linear: bool, wrap: bool) -> RID:
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR if linear else RenderingDevice.SAMPLER_FILTER_NEAREST
	s.mag_filter = s.min_filter
	s.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT if wrap else RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	return rd.sampler_create(s)


func _prepare(sky: PackedFloat32Array, near_map: Texture2D, far_map: Texture2D) -> void:
	for n in ["make", "around"]:
		var f: RDShaderFile = load("res://game/film/land/%s.glsl" % n)
		sh[n] = rd.shader_create_from_spirv(f.get_spirv())
		if not (sh[n] as RID).is_valid():
			push_error("film land: %s did not compile" % n)
			return
		pipe[n] = rd.compute_pipeline_create(sh[n])
	_image("far_h", Vector2i(COLS, RINGS), RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	_image("far_n", Vector2i(COLS, RINGS), RenderingDevice.DATA_FORMAT_R16G16_SFLOAT)
	_image("wide_h", Vector2i.ONE * (CELLS + 1), RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, 2 * WIDE)
	_image("wide_n", Vector2i.ONE * (CELLS + 1), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, 2 * WIDE)
	for i in 2 * WIDE:                                                        # (each of them on its own, to be drawn into)
		for n: String in ["h", "n"]:
			img["%s%d%d" % [n, i / WIDE, 2 + i % WIDE]] = rd.texture_create_shared_from_slice(RDTextureView.new(), img["wide_" + n], i, 0)
	for k in 2:
		for l in 2:
			_image("h%d%d" % [k, l], Vector2i.ONE * (CELLS + 1), RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
			_image("n%d%d" % [k, l], Vector2i.ONE * (CELLS + 1), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
		_image("ground%d" % k, Vector2i(640, 480), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
		_image("sky%d" % k, Vector2i(640, 480), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
		_image("high%d" % k, HIGH, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
		buf["horizon%d" % k] = rd.storage_buffer_create(720 * 4 + 320 * 240 * 16)
	buf.tab = rd.storage_buffer_create(tab.size(), tab)
	var by := sky.to_byte_array()
	buf.sky = rd.storage_buffer_create(by.size(), by)
	const T := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	const B := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	const I := RenderingDevice.UNIFORM_TYPE_IMAGE
	sets.tab = rd.uniform_set_create([uni(B, 0, [buf.tab])], sh.make, 0)
	near_s = _samp(false, false)
	buf.wide = rd.storage_buffer_create(32 * WIDE)
	for k in 2:
		buf["where%d" % k] = rd.storage_buffer_create(48 + RINGS * 4)
		for l in 2 + WIDE:
			sets["make%d%d" % [k, l]] = rd.uniform_set_create([uni(I, 0, [img.far_h]), uni(I, 1, [img.far_n]), uni(I, 2, [img["h%d%d" % [k, l]]]), uni(I, 3, [img["n%d%d" % [k, l]]])], sh.make, 1)
		sets["land%d" % k] = bind(sh.around, 1, k)
		sets["around%d" % k] = rd.uniform_set_create([uni(I, 0, [img["ground%d" % k]]), uni(I, 1, [img["sky%d" % k]]), uni(B, 2, [buf["horizon%d" % k]]), uni(T, 3, [_samp(true, false), RenderingServer.texture_get_rd_texture(near_map.get_rid())]), uni(T, 4, [_samp(true, true), RenderingServer.texture_get_rd_texture(far_map.get_rid())]), uni(B, 5, [buf.sky]), uni(I, 6, [img["high%d" % k]])], sh.around, 0)


var near_s: RID


## the land for another shader (where.glslinc): its set number `at_`, for the pair of sheets k
func bind(shader: RID, at_: int, k: int) -> RID:
	const T := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	return rd.uniform_set_create([uni(T, 0, [near_s, img["h%d0" % k]]), uni(T, 1, [near_s, img["h%d1" % k]]), uni(T, 2, [near_s, img.far_h]), uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [buf["where%d" % k]]),
		uni(T, 4, [near_s, img.wide_h]), uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 5, [buf.wide])], shader, at_)


func _make(k: int, l: int, at_: Rect2i, what: int, m: Vector2, a := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])) -> void:
	var c := _cell(l)
	var p := PackedInt32Array([at_.position.x, at_.position.y, at_.size.x, at_.size.y]).to_byte_array()
	p.append_array(PackedFloat32Array([m.x - CELLS / 2.0 * c, m.y - CELLS / 2.0 * c, c, 0]).to_byte_array())
	p.append_array(a.to_byte_array())
	p.append_array(PackedInt32Array([what, CELLS + 1, 0, 0]).to_byte_array())
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe.make)
	rd.compute_list_bind_uniform_set(cl, sets.tab, 0)
	rd.compute_list_bind_uniform_set(cl, sets["make%d%d" % [k, l]], 1)
	rd.compute_list_set_push_constant(cl, p, p.size())
	rd.compute_list_dispatch(cl, ceili(at_.size.x / 8.0), ceili(at_.size.y / 8.0), 1)
	rd.compute_list_end()


func _around(k: int, what: int, size: Vector2i, win: Vector4, at_: Vector2, row := 0) -> void:
	var h := height(at_)
	var p := PackedFloat32Array([win.x, win.y, win.z, win.w, at_.x, at_.y, h + 0.6, height(Vector2(win.x + win.z / 2.0, win.y + win.w / 2.0))]).to_byte_array()
	p.append_array(PackedInt32Array([what, row, 0, 0]).to_byte_array())
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe.around)
	rd.compute_list_bind_uniform_set(cl, sets["around%d" % k], 0)
	rd.compute_list_bind_uniform_set(cl, sets["land%d" % k], 1)
	rd.compute_list_set_push_constant(cl, p, p.size())
	rd.compute_list_dispatch(cl, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()


func _place(k: int, m: Vector2) -> void:
	var a := PackedFloat32Array()
	for l in 2:
		var c := CELL * (l + 1)
		a.append_array([m.x - CELLS / 2.0 * c, m.y - CELLS / 2.0 * c, c, CELLS])
	a.append_array([m.x, m.y, reach, 0])
	a.append_array(radii)
	var by := a.to_byte_array()
	rd.buffer_update(buf["where%d" % k], 0, by.size(), by)


## the work of a new pair of sheets, cut into pieces that fit between two pictures
func _plan(k: int, m: Vector2, first: bool, at_: Vector2) -> void:
	const N := CELLS + 1
	if first:
		for y in range(0, RINGS, 96):
			todo.append(_make.bind(0, 0, Rect2i(0, y, COLS, mini(96, RINGS - y)), 0, m))
		todo.append(_make.bind(0, 0, Rect2i(0, 0, COLS, RINGS), 1, m))
	todo.append(_place.bind(k, m))
	for l in 2:
		for y in range(0, N, 128):
			todo.append(_make.bind(k, l, Rect2i(0, y, N, mini(128, N - y)), 2, m))
	todo.append(_stamp.bind(k, m))                       # (gets the footprints there are when its turn comes)
	for l in 2:
		todo.append(_make.bind(k, l, Rect2i(0, 0, N, N), 3, m))
	var win := AROUND + Vector4(m.x - HOME.x, m.y - HOME.y, 0, 0)
	for y in range(0, 480, 160):
		todo.append(_around.bind(k, 0, Vector2i(640, 160), win, at_, y))
	for y in range(0, 240, 24):
		todo.append(_around.bind(k, 1, Vector2i(320, 24), win, at_, y))
	todo.append(_around.bind(k, 3, HIGH, Vector4(HIGH_AT.x + m.x - HOME.x, HIGH_AT.y + m.y - HOME.y, HIGH_CELL, 0), at_))
	todo.append(_around.bind(k, 2, Vector2i(8, 90), win, at_))


func _stamp(k: int, m: Vector2, all: Array) -> void:
	for p: Array in all:
		_press(k, m, p, p[4])


## one footprint (or a little more of it) into a pair of sheets
func _press(k: int, m: Vector2, p: Array, deep: float) -> void:
	if p[5] == 0.0:
		for l in 2:
			var r := _trough_box(m, l, p)
			if r.size.x > 0 and r.size.y > 0:
				_make(k, l, r, 5, m, PackedFloat32Array([p[0], p[1], p[2], p[3], p[6], p[4], p[7], p[8]]))
		return
	for l in 2:
		var r := _box(m, l, Vector2(p[0], p[1]), 0.31)
		if r.size.x > 0 and r.size.y > 0:
			_make(k, l, r, 4, m, PackedFloat32Array([p[0], p[1], p[2], p[3], deep, p[5], 0, 0]))


func _box(m: Vector2, l: int, p: Vector2, r: float) -> Rect2i:
	var c := CELL * (l + 1)
	var o := (p - m) / c + Vector2.ONE * (CELLS / 2.0)
	return Rect2i(floori(o.x - r / c), floori(o.y - r / c), ceili(2.0 * r / c) + 1, ceili(2.0 * r / c) + 1).intersection(Rect2i(0, 0, CELLS + 1, CELLS + 1))


func _trough_box(m: Vector2, l: int, p: Array) -> Rect2i:
	var c := (Vector2(p[0], p[1]) + Vector2(p[2], p[3])) * 0.5
	return _box(m, l, c, Vector2(p[0], p[1]).distance_to(c) + (p[6] as float) * 0.9 + 0.02)


## sand pushed aside from one place to another (they may be the same): where he rolled, slid or came down
func trough(from: Vector2, to: Vector2, width: float, deep: float, beside: float) -> void:
	var goes_on: bool = not prints.is_empty() and prints[-1][5] == 0.0 and Vector2(prints[-1][2], prints[-1][3]).distance_to(from) < 0.005 and from.distance_to(to) > 0.005
	var p := [from.x, from.y, to.x, to.y, deep, 0.0, width, beside, 1.0 if goes_on else 0.0]
	prints.append(p)
	if prints.size() > 400:
		prints.pop_front()
	if rd == null:
		return
	RenderingServer.call_on_render_thread(_dig.bind(on, mid, p))
	if busy and stamped:
		late.append([p, 0.0])


func _dig(k: int, m: Vector2, p: Array) -> void:
	_press(k, m, p, 0.0)
	for l in 2:
		var r := _trough_box(m, l, p).grow(2).intersection(Rect2i(0, 0, CELLS + 1, CELLS + 1))
		if r.size.x > 0 and r.size.y > 0:
			_make(k, l, r, 3, m)


## a new footprint, not pressed yet: where, how it is turned, which foot (1 left, -1 right)
func new_print(at_: Vector2, heading: float, foot: float) -> Array:
	var p := [at_.x, at_.y, cos(heading), sin(heading), 0.0, foot]
	prints.append(p)
	if prints.size() > 400:
		prints.pop_front()
	return p


## his foot sinks in, `deep` more than so far
func press(p: Array, deep: float) -> void:
	p[4] += deep
	if rd == null:
		return
	RenderingServer.call_on_render_thread(_sink.bind(on, mid, p.duplicate(), deep))
	if busy and stamped:
		late.append([p.duplicate(), deep])


func _sink(k: int, m: Vector2, p: Array, deep: float) -> void:
	_press(k, m, p, deep)
	for l in 2:
		var r := _box(m, l, Vector2(p[0], p[1]), 0.34)
		if r.size.x > 0 and r.size.y > 0:
			_make(k, l, r, 3, m)


## no footprints any more: the sheets are drawn up again where he is, a piece at a time
func clear() -> void:
	prints.clear()
	late.clear()
	bare = true


var bare := false
const PIECES := 37.0                                 ## the work of a new pair of sheets comes in so many pieces, see _plan
var going := Vector2.ZERO                             ## how he moves (metres a second), evened out
var owed := 0.0                                       ## pieces that are due


## call once a picture with where he is; `all`: do everything now, however long it takes
func follow(p: Vector2, all := false, dt := 1.0 / 60.0) -> void:
	var v := (p - him) / maxf(dt, 1e-3)
	going = going.lerp(v, 1.0 - exp(-dt / 0.12)) if ready_ and v.length() < 40.0 else Vector2.ZERO       # (faster than that he is somewhere else all at once)
	him = p
	var per := 60.0 * clampf(going.length() / 3.0, 1.0, 3.0)                       # pieces a second
	var to := p + going * (1.5 * PIECES / per)                                       # where he is halfway through the time the next pair is seen
	if not ready_ and not busy:
		busy = true
		next_mid = HOME + ((p / STEP).round() * STEP if p.length() > 0.8 else Vector2.ZERO)
		_plan(0, next_mid, true, p)
	elif ready_ and not busy:
		var want := HOME + (to / STEP).round() * STEP
		var d := (to + HOME - mid).abs()
		if (maxf(d.x, d.y) > STEP * 0.8 and want != mid) or bare:
			bare = false
			busy = true
			owed = 0.0
			next_mid = want
			_plan(1 - on, next_mid, false, to)
	if busy:
		var off := (p + HOME - mid).abs()
		owed += per * dt
		var n := todo.size() if all or ready_ and maxf(off.x, off.y) > 8.0 else mini(int(owed), 8)       # (at once where there would be no fine sand under him)
		owed -= minf(n, owed)
		while n > 0 and not todo.is_empty():
			var job: Callable = todo.pop_front()
			if job.get_method() == "_stamp":
				stamped = true
				var a := job.get_bound_arguments()
				job = _stamp.bind(a[0], a[1], prints.duplicate(true))
			RenderingServer.call_on_render_thread(job)
			n -= 1
		if todo.is_empty():
			busy = false
			var k := 1 - on if ready_ else 0
			for q: Array in late:
				RenderingServer.call_on_render_thread(_dig.bind(k, next_mid, q[0]) if q[0][5] == 0.0 else _sink.bind(k, next_mid, q[0], q[1]))
			late.clear()
			stamped = false
			_show(k, next_mid)
			ready_ = true
	if ready_:
		_follow_wide(all, dt)


# ---------------------------------------------------------------- the same shape for feet, clothes and lenses (the processor's side)
var _perm: PackedInt32Array
var _dir: PackedVector2Array


func _noise(x: float, y: float) -> float:
	var i := floori(x)
	var j := floori(y)
	var u := x - i
	var v := y - j
	var a := u * u * u * (u * (6.0 * u - 15.0) + 10.0)
	var b := v * v * v * (v * (6.0 * v - 15.0) + 10.0)
	var p0 := _perm[i & 4095]
	var p1 := _perm[(i + 1) & 4095]
	return 1.5 * lerpf(lerpf(_dir[(p0 + j) & 4095].dot(Vector2(u, v)), _dir[(p1 + j) & 4095].dot(Vector2(u - 1.0, v)), a), lerpf(_dir[(p0 + j + 1) & 4095].dot(Vector2(u, v - 1.0)), _dir[(p1 + j + 1) & 4095].dot(Vector2(u - 1.0, v - 1.0)), a), b)


static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _smax(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
	return b * (1.0 - h) + a * h + k * h * (1.0 - h)


static func _sp(x: float, k: float) -> float:
	var t := x / k
	return k * (maxf(t, 0.0) + log(1.0 + exp(-absf(t))))


func _ridges(x: float, y: float, lam: float, H: float, seed_: float, wander: float, gentle: float, steep: float, r: float) -> float:
	var s := seed_ * 17.3
	var p := TAU * y / (lam * 2.3) + s
	var q := TAU * y / (lam * 0.97) + 2.1 * s
	var u := x / lam + 0.24 * sin(p) + 0.11 * sin(q) + wander * _noise(x / (lam * 2.6) + s, y / (lam * 3.1) - s)
	var dd := 0.24 * cos(p) + 0.253 * cos(q)
	var o := -1e9
	for i in range(-1, 2):
		var kk := floorf(u + 0.5) + i
		var e := (u - kk) * lam + lam * 0.22 * _noise(kk * 7.7 + s, y / (lam * 1.4))
		var h := H * (0.62 + 0.55 * _noise(kk * 3.1 + s, y / (lam * 1.7) + s) + 0.16 * _noise(kk * 5.9 - s, y / (lam * 0.6)))
		var lee := _ss(-0.28, 0.28, dd + 0.35 * _noise(kk * 2.3, y / lam))
		var k := tan(deg_to_rad(gentle + (steep - gentle) * lee)) if e > 0.0 else tan(deg_to_rad(steep - (steep - gentle) * lee))
		o = maxf(o, h - k * (sqrt(e * e + r * r) - r))
	return o


const KNOWN := 8.0                      ## what is known of the land lies in squares of so many metres ...
const KNOWN_PER := 4                         ## ... with so many heights a metre
const KNOWN_SIDE := 35                       ## (one height before a square and two after it: a curve is laid through them)
var exact := false                     ## always what the formula says (for films made with it before there were squares)
var alone := false                     ## every square on the spot instead of beside the game: a run is then the same each time
var _known := {}
var _asked := {}
var _came := []
var _door := Mutex.new()


## the bare shape (no ripples, no footprints). Near the film's place as the formula says it; farther out from the squares that are known
func height(p: Vector2) -> float:
	if exact or p.x * p.x + p.y * p.y < 37.0:
		return formula(p)
	var tx := floori(p.x / KNOWN)
	var ty := floori(p.y / KNOWN)
	var a: PackedFloat32Array = _known.get(Vector2i(tx, ty), NOTHING)
	if a.is_empty():
		_door.lock()
		if not _asked.has(Vector2i(tx, ty)):
			_asked[Vector2i(tx, ty)] = -1
		_door.unlock()
		return formula(p)
	var u := (p.x - tx * KNOWN) * KNOWN_PER
	var v := (p.y - ty * KNOWN) * KNOWN_PER
	var i := mini(int(u), KNOWN_SIDE - 4)
	var j := mini(int(v), KNOWN_SIDE - 4)
	u -= i
	v -= j
	var u0 := u * (-0.5 + u * (1.0 - 0.5 * u))
	var u1 := 1.0 + u * u * (1.5 * u - 2.5)
	var u2 := u * (0.5 + u * (2.0 - 1.5 * u))
	var u3 := u * u * (0.5 * u - 0.5)
	var k := j * KNOWN_SIDE + i
	return (v * (-0.5 + v * (1.0 - 0.5 * v))) * (u0 * a[k] + u1 * a[k + 1] + u2 * a[k + 2] + u3 * a[k + 3]) \
		+ (1.0 + v * v * (1.5 * v - 2.5)) * (u0 * a[k + KNOWN_SIDE] + u1 * a[k + KNOWN_SIDE + 1] + u2 * a[k + KNOWN_SIDE + 2] + u3 * a[k + KNOWN_SIDE + 3]) \
		+ (v * (0.5 + v * (2.0 - 1.5 * v))) * (u0 * a[k + 2 * KNOWN_SIDE] + u1 * a[k + 2 * KNOWN_SIDE + 1] + u2 * a[k + 2 * KNOWN_SIDE + 2] + u3 * a[k + 2 * KNOWN_SIDE + 3]) \
		+ (v * v * (0.5 * v - 0.5)) * (u0 * a[k + 3 * KNOWN_SIDE] + u1 * a[k + 3 * KNOWN_SIDE + 1] + u2 * a[k + 3 * KNOWN_SIDE + 2] + u3 * a[k + 3 * KNOWN_SIDE + 3])


const NOTHING: PackedFloat32Array = []


func _square(t: Vector2i) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(KNOWN_SIDE * KNOWN_SIDE)
	for j in KNOWN_SIDE:
		for i in KNOWN_SIDE:
			a[j * KNOWN_SIDE + i] = formula(Vector2(t.x * KNOWN + (i - 1.0) / KNOWN_PER, t.y * KNOWN + (j - 1.0) / KNOWN_PER))
	return a


## once a step: what others have worked out meanwhile is taken in, and what was asked for, or lies where he will be soon, is given to them
func learn(at: Vector2, going := Vector2.ZERO) -> void:
	if exact:
		return
	for ahead: Vector2 in [at, at + going * 0.7, at + going * 1.4]:
		var m := Vector2i(roundi(ahead.x / KNOWN), roundi(ahead.y / KNOWN))      # (the four squares round the nearest corner)
		for q: Vector2i in [m, m - Vector2i(1, 0), m - Vector2i(0, 1), m - Vector2i(1, 1)]:
			if not _asked.has(q):
				_asked[q] = -1
	if _perm.is_empty():
		formula(Vector2(100, 100))
	_door.lock()
	for c: Array in _came:
		_known[c[0]] = c[1]
	var all := _came.size()
	_came.clear()
	_door.unlock()
	for q: Vector2i in _asked.keys():
		if _asked[q] == -1:
			if alone:
				_known[q] = _square(q)
				_asked[q] = -2
			else:
				_asked[q] = WorkerThreadPool.add_task(_beside.bind(q), false, "land")
		elif all > 0 and _asked[q] >= 0 and _known.has(q):
			WorkerThreadPool.wait_for_task_completion(_asked[q])                  # (it is done: this only gives back what it held)
			_asked[q] = -2
	if _known.size() > 500:                                                      # what lies far behind him is forgotten
		for q: Vector2i in _known.keys():
			if ((Vector2(q) + Vector2(0.5, 0.5)) * KNOWN).distance_to(at) > 70.0:
				_known.erase(q)
				_asked.erase(q)


func _beside(q: Vector2i) -> void:
	var a := _square(q)
	_door.lock()
	_came.append([q, a])
	_door.unlock()


## nobody may still be at work when the land goes
func rest() -> void:
	for q: Vector2i in _asked:
		if _asked[q] >= 0:
			WorkerThreadPool.wait_for_task_completion(_asked[q])
	_asked.clear()
	_came.clear()
	_known.clear()


## what the formula says
func formula(p: Vector2) -> float:
	if _perm.is_empty():
		_dir = tab.slice(16384, 16384 + 32768).to_vector2_array()
		_perm = tab.slice(0, 16384).to_int32_array()
	var x := p.x
	var y := p.y
	var l := sqrt(x * x + 25.0) - 5.0
	var a := maxf(x - 1.25, 0.0)
	var b := maxf(-x - 1.35, 0.0)
	var cx := clampf(x, -30.0, 30.0)
	var yc := y + 0.0150 * l * l / (1.0 + l / 60.0) - (0.10 * sin(cx * 0.23) + 0.018 * cx * sin(cx * 0.05))
	var h := -0.24 * _sp(-yc, 0.25) - 0.36 * _sp(-yc - 1.0, 0.35) - 0.085 * _sp(yc, 0.35) - 0.055 * _sp(yc - 5.0, 2.0) + 0.012 * sin(cx * 0.8 + 0.4) + 0.25 * 0.69314718056 * 0.24 + 0.35 * 0.69314718056 * 0.085
	h -= 0.0032 * l * l / (1.0 + l / 45.0) + 0.105 * pow(a, 1.45) / (1.0 + a / 14.0) + 0.060 * pow(b, 1.45) / (1.0 + b / 14.0)
	var far := p.length()
	if far < 6.0:
		return h
	var so := _ss(-10.0, 60.0, y)
	var w := _ss(18.0, 95.0, Vector2(x * 0.8, y + 6.0).length()) * (1.0 - so * (0.62 - 0.30 * _ss(500.0, 1500.0, far)))
	var s := -17.0
	if w > 0.0:
		var sy := y - 40.0
		var c0 := _ridges(x, sy, 205.0, 30.0, 1.0, 0.55, 15.0, 31.0, 0.8)
		var c1 := _ridges(x * 0.94 + sy * 0.34 + 60.0, sy * 0.94 - x * 0.34, 78.0, 10.0, 2.0, 0.45, 13.0, 30.0, 0.5) + 0.35 * maxf(c0, 0.0)
		var c2 := _ridges(x * 0.86 - sy * 0.5, sy * 0.86 + x * 0.5, 29.0, 2.6, 3.0, 0.4, 11.0, 26.0, 0.3)
		var z := _smax(_smax(c0, 1.6 * _noise(x / 130.0, sy / 160.0) + 0.7 * _noise(x / 47.0, sy / 53.0), 7.0), c1, 4.0)
		s += w * (z + 0.55 * maxf(_smax(c2, 0.0, 1.2), 0.0) * _ss(-2.0, 6.0, z))
	var f := _ss(6.0, 16.0, far)
	return _smax(h, s, 2.5) * f + h * (1.0 - f)


func facing(p: Vector2, d := 0.08) -> Vector3:
	return Vector3(height(p - Vector2(d, 0)) - height(p + Vector2(d, 0)), height(p - Vector2(0, d)) - height(p + Vector2(0, d)), 2.0 * d).normalized()
