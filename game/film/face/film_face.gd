class_name FilmFace
extends Node3D
## His face as the film's close-up sees it, moment by moment: every pore of it, the light under his skin, the film of pearl on his cheeks, his eyes, his lashes.
## at(seconds of the film) poses and lights it on the graphics card. The numbers come from tools/face_data.py; all are in the film's axes or the head's own centimetres.

const D := "res://game/film/data/face/"
const H := "res://game/film/face/"
const MANY := 12                     ## lamps at once
const LOOKS := 72                    ## places on them
const FPS := 24.0

var info: Dictionary
var rows: PackedFloat32Array
var now: PackedFloat32Array          ## this moment's row
var stars: PackedFloat32Array        ## the lights under his skin at this moment: twelve numbers each
var all_stars: PackedFloat32Array
var skin: Array[ShaderMaterial] = []
var eyes: Array[ShaderMaterial] = []
var hairs: Array[ShaderMaterial] = []
var wets: Array[ShaderMaterial] = []
var mats: Array[ShaderMaterial] = []
var even := Vector3.ZERO             ## light from all round, for what shines
var parity := 0
var head := Transform3D()            ## the head's own centimetres -> the world
var when := Vector4()                ## the two rows this moment lies between, how far; 1 = the film's own light on his eyes
var pic := {}
var rd: RenderingDevice
var sh: RID
var pipe: RID
var buf := {}
var img := {}
var sets := []
var ready_ := false
var there := false                   ## it is loaded


static func bytes(n: String) -> PackedByteArray:
	return FilmData.bytes(D + n)


static func picture(n: String) -> ImageTexture:
	return ImageTexture.create_from_image(FilmAhead.made(n, opened.bind(n, false)))


static func grey(n: String) -> ImageTexture:
	return ImageTexture.create_from_image(FilmAhead.made(n, opened.bind(n, true)))


## (any thread)
static func opened(n: String, one: bool) -> Image:
	var im := Image.new()
	im.load_webp_from_buffer(bytes(n + ".webp"))
	if one:
		im.convert(Image.FORMAT_R8)
	im.generate_mipmaps()
	if not one and im.get_format() == Image.FORMAT_RGB8:                                  # (as film_mesh.gd, image)
		im.convert(Image.FORMAT_RGBA8)
	return im


func col(n: String, i := 0) -> float:
	return now[int(info.col[n][0]) + i]


func col3(n: String, i := 0) -> Vector3:
	var o: int = int(info.col[n][0]) + i * 3
	return Vector3(now[o], now[o + 1], now[o + 2])


## where his head hangs on his neck, as in film_boy.gd
static func head_rest() -> Transform3D:
	var r: Dictionary = (JSON.parse_string(FilmData.text("res://game/film/data/boy/boy.json")) as Dictionary).head_rest
	var s: float = r.S
	return Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(r.T[0] - r.hb[0], r.T[2] - r.hb[2], -(r.T[1] - r.hb[1])))


func build(lut: Texture2D) -> void:
	there = true
	info = JSON.parse_string(bytes("face.json").get_string_from_utf8())
	rows = bytes("frames.buf").to_float32_array()
	all_stars = bytes("stars.buf").to_float32_array()
	now = rows.slice(0, int(info.row))
	_rest = head_rest()
	for n in ["place0", "place1", "facing", "light", "see0", "see1", "see2"]:
		pic[n] = Texture2DRD.new()
	for n in ["face", "head"]:
		var s := _mat("skin", skin)
		s.set_shader_parameter("u_colour", picture(n + "_colour"))
		s.set_shader_parameter("u_gloss", grey(n + "_gloss"))
		s.set_shader_parameter("u_slope", grey(n + "_slope"))
		s.set_shader_parameter("u_lut", lut)
		s.set_shader_parameter("u_per", float(info.cm_per_uv))
		_add(_skin(n), s)
	var e: Dictionary = info.eye
	var iris := picture("iris")
	var white := picture("sclera")
	var ball := _ball(float(e.R), float(e.cc), float(e.phiL))
	var fell := FilmMesh.load_tex(D + "eyelight.tex", false)
	for k in 2:                                                                       # his left, his right
		var s := _mat("eye", eyes)
		var p := "R" if k == 1 else ""
		s.set_shader_parameter("u_ball", Vector4(e[p + "R"], e[p + "zl"], e[p + "cc"], e[p + "phiL"]))
		var m: Array = e["Rc" if k == 1 else "L"]
		s.set_shader_parameter("u_mid", Vector3(m[0], m[1], m[2]))
		s.set_shader_parameter("u_rim", _v(e.rim[k]))
		s.set_shader_parameter("u_hot", _v(e.hot))
		s.set_shader_parameter("u_low", _v(e.low[k]))
		var em := PackedVector4Array()
		for q in e.emb:
			em.append(Vector4(q[0], q[1], q[2], q[3]))
		s.set_shader_parameter("u_emb", em)
		s.set_shader_parameter("u_phase", 1.2 if k == 0 else 0.0)
		s.set_shader_parameter("u_fell", fell)
		s.set_shader_parameter("u_side", k)
		s.set_shader_parameter("u_iris_det", iris)
		s.set_shader_parameter("u_white_det", white)
		s.set_shader_parameter("u_root", float(info.tears[k].root))
		_add(ball, s)
	for k in 2:
		var s := _mat("thread", hairs)
		s.set_shader_parameter("u_dark", Vector3(0.0045, 0.0035, 0.0030) if k == 0 else Vector3(0.0075, 0.0050, 0.0038))
		s.set_shader_parameter("u_f0", 0.036 if k == 0 else 0.0375)
		s.set_shader_parameter("u_a2", 0.0134 if k == 0 else 0.0225)
		_add(_threads(k == 1), s)
	_add(_flesh(), _mat("flesh", wets))
	for t in info.tears:
		var s := _mat("wet", wets)
		s.set_shader_parameter("u_root", float(t.root))
		_add(_strip(int(t.first)), s)
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_prepare)


## its shot is over: 200 MB of it are given back (build brings it again)
func let_go() -> void:
	there = false
	ready_ = false
	for c in get_children():
		c.queue_free()
	for l: Array in [skin, eyes, hairs, wets, mats]:
		l.clear()
	rows = PackedFloat32Array()
	all_stars = PackedFloat32Array()
	pic = {}
	sets = []
	var old := buf.values() + img.values()
	buf = {}
	img = {}
	for i in 3:                                                                     # (first what shows them goes, then they do)
		await get_tree().process_frame
	RenderingServer.call_on_render_thread(func() -> void:
		for r: RID in old:
			rd.free_rid(r))


var _kept := {}                      ## its shaders stay: the graphics card has made them ready once, and that takes longest
var _rest := Transform3D()


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _mat(n: String, into: Array[ShaderMaterial]) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	if not _kept.has(n):
		_kept[n] = load(H + n + ".gdshader")
	s.shader = _kept[n]
	for k: String in pic:
		s.set_shader_parameter("u_" + k, pic[k])
	into.append(s)
	mats.append(s)
	return s


func _add(m: ArrayMesh, s: ShaderMaterial) -> void:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = s
	i.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	i.lod_bias = 1000.0
	add_child(i)


func _skin(n: String) -> ArrayMesh:                                                    # place on the pictures; number of the point; the film of pearl: which of its colours, how it lies, how much; triangles
	var b := bytes(n + ".mesh")
	var k := b.decode_u32(4)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	v.resize(k)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = b.slice(12, 12 + k * 8).to_vector2_array()
	var id := b.slice(12 + k * 8, 12 + k * 12).to_float32_array()
	var u := PackedVector2Array()
	u.resize(k)
	var hue := b.slice(12 + k * 12, 12 + k * 16).to_float32_array()
	for i in k:
		u[i] = Vector2(id[i], hue[i])
	a[Mesh.ARRAY_TEX_UV2] = u
	a[Mesh.ARRAY_CUSTOM0] = b.slice(12 + k * 16, 12 + k * 32).to_float32_array()
	a[Mesh.ARRAY_INDEX] = b.slice(12 + k * 32).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


static func coat(ph: float, R: float, cc: float, lim: float) -> float:                 # the wet surface of an eye: how far out, by the angle from the middle of the pupil
	var sp := cc * sin(ph)
	var x := clampf((cc * cos(ph) + sqrt(maxf(0.64 - sp * sp, 0.0)) - R) / 0.0055, -40.0, 40.0)
	return R + 0.0055 * log(1.0 + exp(x)) - 0.0015 * exp(-pow((ph - lim) / 0.05, 2.0))


func _ball(R: float, cc: float, lim: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var N := 128
	var ph := []
	for i in 24:
		ph.append(lim * 0.86 * (i + 0.02) / 24.0)
	for i in 28:
		ph.append(lim * lerpf(0.86, 1.25, i / 28.0))
	for i in 31:
		ph.append(lerpf(lim * 1.25, deg_to_rad(110.0), i / 30.0))
	for p: float in ph:
		var r := coat(p, R, cc, lim)
		for j in N:
			var a := TAU * j / N
			var q := Vector3(sin(p) * cos(a), sin(p) * sin(a), cos(p))
			v.append(q * r)
			n.append(q)
	for i in ph.size() - 1:
		for j in N:
			var a := i * N + j
			var b := i * N + (j + 1) % N
			ix.append_array([a, b, a + N, b, b + N, a + N])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _threads(brow: bool) -> ArrayMesh:                                                # each point twice: its number and that of the skin it grows from; its neighbours along the hair, how thick
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c := PackedFloat32Array()
	var ix := PackedInt32Array()
	for s: Dictionary in info.strands:
		if (int(s.kind) == 2) != brow:
			continue
		var k := int(s.long)
		for i in int(s.many):
			var o := int(s.first) + i * k
			for j in k:
				var u := float(j) / (k - 1)
				var r: float = [0.0056 * (1.0 - 0.90 * pow(u, 1.5)), 0.0031 * (1.0 - 0.90 * pow(u, 1.5)), 0.0033 * (1.0 - 0.85 * pow(u, 1.8))][int(s.kind)]
				var e := v.size()
				for q in 2:
					v.append(Vector3.ZERO)
					uv.append(Vector2(q * 2 - 1, u))
					u2.append(Vector2(o + j, s.root[i]))
					c.append_array([o + maxi(j - 1, 0), o + mini(j + 1, k - 1), r, 0.0])
				if j < k - 1:
					ix.append_array([e, e + 1, e + 2, e + 1, e + 3, e + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_CUSTOM0] = c
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _flesh() -> ArrayMesh:                                                           # place, way it faces, where on the cushion, the skin it borrows its light from, which kind
	var b := bytes("flesh.mesh")
	var k := b.decode_u32(4)
	var q := b.slice(12, 12 + k * 44).to_float32_array()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedFloat32Array()
	for i in k:
		var o := i * 11
		v.append(Vector3(q[o], q[o + 1], q[o + 2]))
		n.append(Vector3(q[o + 3], q[o + 4], q[o + 5]))
		c.append_array([q[o + 6], q[o + 7], q[o + 8], q[o + 10]])
		u.append(Vector2(q[o + 9], 0.0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV2] = u
	a[Mesh.ARRAY_CUSTOM0] = c
	a[Mesh.ARRAY_INDEX] = b.slice(12 + k * 44).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _strip(first: int) -> ArrayMesh:
	var v := PackedVector3Array()
	v.resize(420)
	var u := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in 420:
		u.append(Vector2(i, first))
	for i in 59:
		for j in 6:
			var a := i * 7 + j
			ix.append_array([a, a + 1, a + 7, a + 1, a + 8, a + 7])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV2] = u
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ---------------------------------------------------------------- on the graphics card
func _image(n: String, f: int) -> void:
	var t := RDTextureFormat.new()
	t.width = 2048
	t.height = ceili(float(info.all) / 2048.0)
	t.format = f as RenderingDevice.DataFormat
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	img[n] = rd.texture_create(t, RDTextureView.new())
	rd.texture_clear(img[n], Color(0, 0, 0, 0), 0, 1, 0, 1)
	(pic[n] as Texture2DRD).texture_rd_rid = img[n]


func _prepare() -> void:
	if rd == null:
		return
	sh = FilmPipes.shader("face/face")
	if not sh.is_valid():
		return
	pipe = FilmPipes.pipe("face/face")
	for n in ["mean", "shape", "near", "ref", "light", "open"]:
		var b := bytes(n + ".buf")
		if b.size() % 4 != 0:
			b.resize((b.size() / 4 + 1) * 4)
		buf[n] = rd.storage_buffer_create(b.size(), b)
	for q: Array in [["now", (32 + int(info.parts) * 3 + MANY * int(info.shares)) * 4], ["P", int(info.all) * 16], ["E", int(info.lit) * 64]]:
		buf[q[0]] = rd.storage_buffer_create(q[1])
		rd.buffer_clear(buf[q[0]], 0, q[1])
	for n in ["place0", "place1"]:
		_image(n, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	for n in ["facing", "light", "see0", "see1", "see2"]:
		_image(n, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for i in 2:
		var us := []
		for n in ["mean", "shape", "near", "ref", "light", "open", "now", "P", "E"]:
			us.append(FilmBoy._uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, us.size(), [buf[n]]))
		for n in ["place%d" % i, "facing", "light", "see0", "see1", "see2"]:
			us.append(FilmBoy._uni(RenderingDevice.UNIFORM_TYPE_IMAGE, us.size(), [img[n]]))
		sets.append(rd.uniform_set_create(us, sh, 0))
	ready_ = true


## how he is, how he is lit and where the lens stands, at t seconds of the film
func read(t: float) -> void:
	var x := clampf(t * FPS - float(info.first), 0.0, float(info.rows) - 1.001)
	var i := int(x)
	var f := x - i
	when = Vector4(i, i + 1, f, 1.0)
	var n := int(info.row)
	var a := rows.slice(i * n, i * n + n)
	if f > 1e-4:
		var b := rows.slice(i * n + n, i * n + 2 * n)
		for k in n:
			a[k] += (b[k] - a[k]) * f
	now = a
	var m := int(info.stars) * 12
	stars = all_stars.slice(i * m, i * m + m)
	if f > 1e-4:
		var c := all_stars.slice(i * m + m, i * m + 2 * m)
		for k in m:
			stars[k] += (c[k] - stars[k]) * f
	var o: int = int(info.col.head_R[0])
	head = FilmBoy.film_xf(now, o)
	head.basis = head.basis.orthonormalized()
	head = head * _rest


## the film's lens at this moment (after read)
func lens(cam: Camera3D) -> void:
	var o: int = int(info.col.cam_R[0])
	var ax := []
	for k in 3:
		ax.append(FilmBoy.from_film(Vector3(now[o + k], now[o + 3 + k], now[o + 6 + k])))
	cam.global_transform = Transform3D(Basis(ax[0], ax[1], ax[2]).orthonormalized(), FilmBoy.from_film(col3("cam_c")))
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 36.0 / col("lens") * cam.near


## the lights under his skin as look/freckle.glsl wants them, for a picture w pixels wide: how far each one moves while the film's shutter is open is worked out here
func dots(t: float, w: float) -> PackedFloat32Array:
	var n := int(info.stars)
	var r := PackedFloat32Array()
	r.resize(n * 16)
	var at_ := []
	for q: float in [t - 0.25 / FPS, t + 0.25 / FPS]:
		var x := clampf(q * FPS - float(info.first), 0.0, float(info.rows) - 1.001)
		var i := int(x)
		var f := x - i
		var a := i * int(info.row)
		var b := a + int(info.row)
		var g := func(k: int) -> float: return rows[a + k] + (rows[b + k] - rows[a + k]) * f
		var c := Vector3(g.call(0), g.call(1), g.call(2))
		var ax := [Vector3(g.call(3), g.call(6), g.call(9)), Vector3(g.call(4), g.call(7), g.call(10)), Vector3(g.call(5), g.call(8), g.call(11))]
		var fo: float = g.call(12) / 36.0 * w
		var p := PackedVector2Array()
		for k in n:
			var o := (i * n + k) * 12
			var o2 := o + n * 12
			var v := Vector3(lerpf(all_stars[o], all_stars[o2], f), lerpf(all_stars[o + 1], all_stars[o2 + 1], f), lerpf(all_stars[o + 2], all_stars[o2 + 2], f)) - c
			var z := maxf(-v.dot(ax[2]), 0.01)
			p.append(Vector2(v.dot(ax[0]), -v.dot(ax[1])) / z * fo)
		at_.append(p)
	for k in n:
		var o := k * 12
		var e := k * 16
		for j in 11:
			r[e + j] = stars[o + j]
		var m: Vector2 = at_[1][k] - at_[0][k]
		r[e + 12] = m.x
		r[e + 13] = m.y
	return r


## after read() and with the lens in its place
func at(t: float, cam: Transform3D) -> void:
	parity = 1 - parity
	for c in get_children():
		(c as Node3D).transform.origin = Vector3(0.001 if parity == 1 else -0.001, 0, 0)
	var vb := cam.basis.orthonormalized().inverse()
	# the lamps, strongest first
	var o: int = int(info.col.lamps[0])
	var pick := []
	for i in int(info.slots):
		var c := Vector3(now[o + i * 8 + 3], now[o + i * 8 + 4], now[o + i * 8 + 5])
		var e := maxf(c.x, maxf(c.y, c.z))
		if e > 4e-4:
			pick.append([e, i, c])
	pick.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	pick = pick.slice(0, MANY)
	var ld := PackedVector4Array()
	var lc := PackedVector4Array()
	var qd := PackedVector4Array()
	var qc := PackedVector4Array()
	var gpu := now.slice(int(info.col.weight[0]), int(info.col.weight[0]) + 32)
	gpu.append_array(now.slice(int(info.col.light[0]), int(info.col.light[0]) + int(info.parts) * 3))
	var ns := int(info.shares)
	for k in pick.size():
		var i: int = pick[k][1]
		var c: Vector3 = pick[k][2]
		var d := (vb * FilmBoy.from_film(Vector3(now[o + i * 8], now[o + i * 8 + 1], now[o + i * 8 + 2]))).normalized()
		var h: float = now[o + i * 8 + 6]
		var kind := roundi(now[o + i * 8 + 7])
		ld.append(Vector4(d.x, d.y, d.z, h))
		lc.append(Vector4(c.x, c.y, c.z, kind))
		gpu.append_array(now.slice(int(info.col.share[0]) + i * ns, int(info.col.share[0]) + i * ns + ns))
		var a := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var b := d.cross(a)
		var many := 1 if h < 0.12 else 4 if h < 0.3 else 7
		var r := tan(h * (0.6 if many == 4 else 0.756))
		var s := h * (1.0 if many == 1 else 0.5 if many == 4 else 0.378)
		for j in many:
			if qd.size() >= LOOKS:
				break
			var p := d
			if many == 4 or (many == 7 and j > 0):
				var w := TAU * j / (4.0 if many == 4 else 6.0) + 0.4
				p = (d + (a * cos(w) + b * sin(w)) * r).normalized()
			qd.append(Vector4(p.x, p.y, p.z, s * s / 8.0))
			qc.append(Vector4(c.x / many, c.y / many, c.z / many, k + (100 if kind == 3 else 0)))
	var want := (32 + int(info.parts) * 3 + MANY * ns)
	var used := qd.size()
	gpu.resize(want)
	qd.resize(LOOKS)
	qc.resize(LOOKS)
	var many_ := ld.size()
	ld.resize(MANY)
	lc.resize(MANY)
	for s in mats:
		s.set_shader_parameter("u_head%d" % parity, Projection(head))
		s.set_shader_parameter("u_looks", used)
		s.set_shader_parameter("u_look_d", qd)
		s.set_shader_parameter("u_look_c", qc)
	for s in skin:
		s.set_shader_parameter("u_pearl_a", col3("A"))
		s.set_shader_parameter("u_pearl_b", col3("B"))
		s.set_shader_parameter("u_even", even)
	var lens_at := head.affine_inverse() * cam.origin
	var ed := PackedVector4Array()
	var ec := PackedVector3Array()
	var eo: int = int(info.col.env[0])
	for i in 5:
		var q := eo + i * 7
		var d := (vb * FilmBoy.from_film(Vector3(now[q], now[q + 1], now[q + 2]))).normalized()
		ed.append(Vector4(d.x, d.y, d.z, now[q + 6]))
		ec.append(Vector3(now[q + 3], now[q + 4], now[q + 5]))
	for k in 2:
		var s := eyes[k]
		var n := "eye_%s_" % ["L", "R"][k]
		s.set_shader_parameter("u_turn%d" % parity, Vector2(col(n + "turn"), col(n + "turn", 1)))
		s.set_shader_parameter("u_pupil", col("eye"))
		var ir := PackedVector3Array()
		for i in 7:
			ir.append(col3(n + "iris", i))
		s.set_shader_parameter("u_iris", ir)
		s.set_shader_parameter("u_base", col3(n + "pupil"))
		s.set_shader_parameter("u_limb", col3(n + "limb"))
		s.set_shader_parameter("u_white", PackedVector3Array([col3(n + "white"), col3(n + "white", 1)]))
		s.set_shader_parameter("u_red", Vector4(col("eye", 2), col("eye", 3), col("eye", 4), col("eye", 1)))
		s.set_shader_parameter("u_time", t)
		var l: int = int(info.col[n + "lid"][0])
		s.set_shader_parameter("u_lid_x", Vector2(now[l], now[l + 1]))
		s.set_shader_parameter("u_up", now.slice(l + 2, l + 26))
		s.set_shader_parameter("u_lo", now.slice(l + 26, l + 50))
		s.set_shader_parameter("u_key", col3("eye_key"))
		s.set_shader_parameter("u_env_d", ed)
		s.set_shader_parameter("u_env_c", ec)
		var ga := PackedVector3Array()
		var gc := PackedVector3Array()
		for i in 8:
			ga.append(col3(n + "glint", i * 2))
			gc.append(col3(n + "glint", i * 2 + 1))
		s.set_shader_parameter("u_glint_at", ga)
		s.set_shader_parameter("u_glint_c", gc)
		s.set_shader_parameter("u_fall", col3("eye_E"))
		s.set_shader_parameter("u_when", when)
		s.set_shader_parameter("u_cam", lens_at)
		s.set_shader_parameter("u_many", many_)
		s.set_shader_parameter("u_lamps_d", ld)
		s.set_shader_parameter("u_lamps_c", lc)
	RenderingServer.call_on_render_thread(_work.bind(gpu.to_byte_array(), parity, many_))


func _work(by: PackedByteArray, par: int, many: int) -> void:
	if not ready_:
		return
	rd.buffer_update(buf.now, 0, by.size(), by)
	FilmClock.mark(rd, "face")
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe)
	rd.compute_list_bind_uniform_set(cl, sets[par], 0)
	for q: Array in [[0, int(info.all)], [1, int(info.lit)], [2, int(info.points)]]:
		var push := PackedInt32Array([q[0], q[1], int(info.all), int(info.shapes), int(info.parts), int(info.shares), many]).to_byte_array()
		push.append_array(PackedFloat32Array([float(info.step)]).to_byte_array())
		rd.compute_list_set_push_constant(cl, push, 32)
		rd.compute_list_dispatch(cl, ceili(q[1] / 64.0), 1, 1)
		rd.compute_list_add_barrier(cl)
	rd.compute_list_end()
