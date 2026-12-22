class_name FilmBoy
extends Node3D
## The boy as the film has him, alive on the graphics card: cloth, skin and hair are posed there, and light is traced to him there.
## Call at(seconds, step) once a frame. The data and all light are in the film's axes (x west, y south, z up); what is drawn is in the engine's.

const D := "res://game/film/data/boy/"
const FPS := 24.0
const STEPS := ["pose", "refine", "normal", "fit", "trace", "shade", "mask", "guide", "hair"]
const ORDER := ["know", "keys", "coarse", "place", "facing", "csr_start", "csr_i", "csr_w", "ring_start", "ring", "lift", "skin", "tris", "boxes_", "points", "got", "near", "point_of", "la", "lb", "head_i", "head_w", "horizon"]
const PATCH := 64                    ## squares of sand round him, that he shades from the sky

var rays := 4                        ## looks round from every point, each frame
var edge := 2                        ## looks towards every lamp from every pixel, each frame
var wide := Vector3(0.015, 0.027, 0.027)      ## half the width of each lamp, in radians
var screen := Vector2i.ZERO          ## size of the picture that is drawn
var patch := Vector3(0, 0, 2.4)      ## middle of the shaded sand and half its size
var memory := 0.35                   ## seconds of looks a point remembers
var eye := Vector3(0, 3, 1)           ## where he is looked at from
var sky_scale := 0.44
var sky_on := 1.0
var moon := Vector4(0, 0, 1, 0)      ## direction, on
var moonlight := Vector3.ZERO
var lamps := [Vector4(0, 0, 1, 0), Vector4(0, 0, 1, 0)]
var lamplight := [Vector3.ZERO, Vector3.ZERO]
var fresh := [true, false, false]    ## forget what was seen: everything, first meteor, second meteor
var table := PackedFloat32Array()    ## K[57..62]: the wide lamp, colours of what light bounces off
var tail := PackedFloat32Array()     ## K[65..130]: how the sand gives light back
var man: Dictionary
var ready_ := false
var frame := 0
var parity := 0
var sword: Node3D
var parts: Array[MeshInstance3D] = []
var hair_m: ShaderMaterial
var sword_m: Array[ShaderMaterial] = []

var pic := {}                        # pictures the shaders read
var rd: RenderingDevice
var sh := {}
var pipe := {}
var buf := {}
var img := {}
var sets := {}
var keys: PackedByteArray
var guides: PackedByteArray
var boxes: PackedFloat32Array
var bones: PackedFloat32Array
var swords: PackedFloat32Array
var heads: PackedFloat32Array
var guide_s: PackedFloat32Array
var slot := [-1, -1, -1, -1]
var size_ := Vector2i(2048, 101)
var strands := 0
var ground_: ImageTexture
var sky_: ImageTexture
var sand_: ImageTexture
var round_map_: ImageTexture
var round_n_: ImageTexture


static func bytes(n: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(D + n + ".buf")


## mat: Callable(name) -> ShaderMaterial, for daraa, hawli, serwal, bodyskin, skin_face, skin_head, steel, brass, leather, hair
func build(mat: Callable, keep := 0.25) -> void:
	man = JSON.parse_string(FileAccess.get_file_as_string(D + "boy.json"))
	keys = bytes("keys")
	guides = bytes("guides")
	boxes = bytes("boxes").to_float32_array()
	bones = bytes("bones").to_float32_array()
	swords = bytes("sword").to_float32_array()
	heads = bytes("head").to_float32_array()
	guide_s = bytes("guides_s").to_float32_array()
	size_.y = ceili(man.fine / 2048.0)
	ground_ = FilmMesh.load_tex(D + "ground.tex", false)
	sky_ = FilmMesh.load_tex("res://game/film/data/sky_world.tex")
	sand_ = FilmMesh.load_tex("res://game/film/data/desert_near_0.tex", false)
	round_map_ = FilmMesh.load_tex("res://game/film/data/round.tex")
	round_n_ = FilmMesh.load_tex("res://game/film/data/round_n.tex", false)
	for n in ["place0", "place1", "facing", "front", "back", "lean0", "lean1", "hair_soft", "hair_lamp", "sword_sees", "his_shade", "mask", "glow"]:
		pic[n] = Texture2DRD.new()
	var open_ := bytes("head_open").to_float32_array()
	var curve := bytes("head_curve").to_float32_array()
	for n: Array in [["daraa", "daraa"], ["hawli", "hawli"], ["serwal", "serwal"], ["body", "bodyskin"], ["skin_face", "skin_face"], ["skin_head", "skin_head"]]:
		_part(_load(D + n[0] + ".mesh", open_ if n[0].begins_with("skin") else PackedFloat32Array(), int(man.parts.head.fine[0]), curve), mat.call(n[1]), ["place0", "place1", "facing", "front", "back", "mask"] + (["glow"] if n[0].begins_with("skin") else []))
	hair_m = mat.call("hair")
	_part(_hair(keep), hair_m, ["lean0", "lean1", "hair_soft", "hair_lamp"])
	hair_m.set_shader_parameter("u_widen", pow(1.0 / keep, 0.95))
	hair_m.set_shader_parameter("u_lobes", _lobes())
	_eight()
	sword = Node3D.new()
	add_child(sword)
	for n in ["steel", "brass", "leather"]:
		var m := MeshInstance3D.new()
		m.mesh = FilmMesh.load_mesh(D + "sword_%s.bin" % n)
		var s: ShaderMaterial = mat.call(n)
		s.set_shader_parameter("u_mask", pic.mask)
		s.set_shader_parameter("u_sword_sees", pic.sword_sees)
		m.material_override = s
		m.lod_bias = 1000.0
		sword.add_child(m)
		sword_m.append(s)
	for n in ["his_shade", "mask"]:
		(mat.call("sand") as ShaderMaterial).set_shader_parameter("u_" + n, pic[n])
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_prepare)


func _part(m: ArrayMesh, s: ShaderMaterial, reads: Array) -> void:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = s
	i.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	i.lod_bias = 1000.0
	add_child(i)
	parts.append(i)
	for n in reads:
		s.set_shader_parameter("u_" + n, pic[n])


static func _load(path: String, spare: PackedFloat32Array, first: int, curve: PackedFloat32Array) -> ArrayMesh:         # pattern (uv), number of the point, triangles; head: how open to the sky under the hair, how round
	var b := FileAccess.get_file_as_bytes(path)
	var n := b.decode_u32(4)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	v.resize(n)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = b.slice(12, 12 + n * 8).to_vector2_array()
	var id := b.slice(12 + n * 8, 12 + n * 12).to_float32_array()
	var u := PackedVector2Array()
	u.resize(n)
	for i in n:
		u[i] = Vector2(id[i], spare[int(id[i]) - first] if spare.size() > 0 else 0.0)
	a[Mesh.ARRAY_TEX_UV2] = u
	if spare.size() > 0:
		var k := PackedColorArray()
		k.resize(n)
		for i in n:
			k[i] = Color(curve[int(id[i]) - first], 0.0, 0.0)
		a[Mesh.ARRAY_COLOR] = k
	a[Mesh.ARRAY_INDEX] = b.slice(12 + n * 12).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## strands as ribbons that turn to the lens: rest place in the head's own centimetres, how it runs, which lock leads it and how far along
## what one hair sends on, 24 rows of 25 angles round it; the last column holds the sum, for light from everywhere
func _lobes() -> ImageTexture:
	var a := bytes("hair_lobes").to_float32_array()
	var o := PackedFloat32Array()
	for y in 24:
		var sum := Vector3.ZERO
		for x in 25:
			for c in 4:
				o.append(a[(y * 25 + x) * 4 + c])
			if y >= 12:
				var i := ((y - 12) * 25 + x) * 4
				var k := (y * 25 + x) * 4
				sum += (Vector3.ONE * a[i] + Vector3(a[i + 1], a[i + 2], a[i + 3]) + Vector3(a[k], a[k + 1], a[k + 2])) * (TAU / 24.0 * (0.5 if x == 0 or x == 24 else 1.0))
		o.append_array([sum.x, sum.y, sum.z, 0.0])
	var im := Image.create_from_data(26, 24, false, Image.FORMAT_RGBAF, o.to_byte_array())
	im.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(im)


func _hair(keep: float) -> ArrayMesh:
	var b := bytes("hair")
	var n := b.decode_u32(0)
	var k := b.decode_u32(4)
	var p := b.slice(12, 12 + n * k * 16).to_float32_array()
	var d := b.slice(12 + n * k * 16, 12 + n * k * 28).to_float32_array()
	var g := b.slice(12 + n * k * 28).to_float32_array()
	n = mini(n, int(60000 * keep))
	strands = n
	var v := PackedVector3Array()
	var c := PackedFloat32Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	v.resize(n * k * 2)
	c.resize(n * k * 8)
	uv.resize(n * k * 2)
	ix.resize(n * (k - 1) * 6)
	var w := 0
	for i in n:
		for j in k:
			var o := i * k + j
			for s in 2:
				var e := o * 2 + s
				v[e] = Vector3(p[o * 4], p[o * 4 + 1], p[o * 4 + 2])
				c[e * 4] = d[o * 3]
				c[e * 4 + 1] = d[o * 3 + 1]
				c[e * 4 + 2] = d[o * 3 + 2]
				c[e * 4 + 3] = p[o * 4 + 3] * (1.0 if s == 1 else -1.0)
				uv[e] = Vector2(g[o * 2], g[o * 2 + 1])
			if j < k - 1:
				var e := o * 2
				ix[w] = e
				ix[w + 1] = e + 1
				ix[w + 2] = e + 2
				ix[w + 3] = e + 1
				ix[w + 4] = e + 3
				ix[w + 5] = e + 2
				w += 6
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_CUSTOM0] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


# ---------------------------------------------------------------- on the graphics card
func _image(n: String, size: Vector2i, f: int) -> void:
	var t := RDTextureFormat.new()
	t.width = size.x
	t.height = size.y
	t.format = f as RenderingDevice.DataFormat
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	img[n] = rd.texture_create(t, RDTextureView.new())
	rd.texture_clear(img[n], Color(0, 0, 0, 0), 0, 1, 0, 1)
	(pic[n] as Texture2DRD).texture_rd_rid = img[n]


static func _uni(type: int, at_: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at_
	for i in ids:
		u.add_id(i)
	return u


func _samp(rep: int) -> RID:
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.repeat_u = rep as RenderingDevice.SamplerRepeatMode
	return rd.sampler_create(s)


func _prepare() -> void:
	for n in STEPS:
		var f: RDShaderFile = load("res://game/film/boy/%s.glsl" % n)
		sh[n] = rd.shader_create_from_spirv(f.get_spirv())
		if not (sh[n] as RID).is_valid():
			push_error("film boy: %s did not compile" % n)
			return
		pipe[n] = rd.compute_pipeline_create(sh[n])
	var np := int(man.points)
	for q: Array in [["know", 16 * 160], ["keys", int(man.coarse) * 32], ["coarse", int(man.coarse) * 16], ["place", int(man.fine) * 16], ["facing", int(man.fine) * 16], ["boxes_", (2 << int(man.depth)) * 32],
			["got", np * 80], ["la", np * 16], ["lb", np * 16], ["guide", int(man.guides[0]) * int(man.guides[1]) * 32], ["hair_now", 16 * 22], ["shade", (PATCH * PATCH * 2 + 4096 * 3 + 64 * 3) * 16], ["lens", 16 * 16]]:
		buf[q[0]] = rd.storage_buffer_create(q[1])
	for n in ["csr_start", "csr_i", "csr_w", "ring_start", "ring", "lift", "skin", "tris", "points", "near", "point_of", "head_i", "head_w", "horizon", "hair_see"]:
		var b := bytes(n)
		buf[n] = rd.storage_buffer_create(b.size(), b)
	for i in 2:
		_image("place%d" % i, size_, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
		_image("lean%d" % i, Vector2i(int(man.guides[0]), int(man.guides[1])), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for n in ["facing", "front", "back"]:
		_image(n, size_, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for n in ["hair_soft", "hair_lamp"]:
		_image(n, Vector2i(2048, ceili(strands * 10 / 2048.0)), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_image("sword_sees", Vector2i(128, 96), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_image("his_shade", Vector2i(PATCH, PATCH), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	var all := []
	for i in ORDER.size():
		all.append(_uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, i, [buf[ORDER[i]]]))
	for n in STEPS.slice(0, 7):
		sets[n] = rd.uniform_set_create(all, sh[n], 0)
	near_ = _nearest()
	edge_ = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	var wrap := _samp(RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT)
	const T := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	const B := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	const I := RenderingDevice.UNIFORM_TYPE_IMAGE
	var rs := RenderingServer
	sets.trace1 = rd.uniform_set_create([_uni(T, 0, [wrap, rs.texture_get_rd_texture(sky_.get_rid())]), _uni(T, 1, [edge_, rs.texture_get_rd_texture(ground_.get_rid())]),
		_uni(T, 2, [edge_, rs.texture_get_rd_texture(sand_.get_rid())]), _uni(I, 4, [img.his_shade]), _uni(B, 5, [buf.shade]), _uni(I, 6, [img.sword_sees]), _uni(T, 7, [wrap, rs.texture_get_rd_texture(round_map_.get_rid())]), _uni(T, 3, [wrap, rs.texture_get_rd_texture(round_n_.get_rid())])], sh.trace, 1)
	for i in 2:
		sets["shade%d" % i] = rd.uniform_set_create([_uni(I, 0, [img["place%d" % i]]), _uni(I, 1, [img.facing]), _uni(I, 2, [img.front]), _uni(I, 3, [img.back])], sh.shade, 1)
		sets["guide%d" % i] = rd.uniform_set_create([_uni(B, 0, [buf.guide]), _uni(I, 1, [img["lean%d" % i]])], sh.guide, 0)
	var vb := FileAccess.get_file_as_bytes(D + "hair_vol.bin")
	var f := RDTextureFormat.new()
	f.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	f.width = vb.decode_u32(0)
	f.height = vb.decode_u32(4)
	f.depth = vb.decode_u32(8)
	f.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	vol = rd.texture_create(f, RDTextureView.new(), [vb.slice(28)])
	var h := vb.decode_float(24)
	vol_ = PackedFloat32Array([vb.decode_float(12), vb.decode_float(16), vb.decode_float(20), 0, f.width * h, f.height * h, f.depth * h, 0])
	sets.hair = rd.uniform_set_create([_uni(B, 0, [buf.hair_see]), _uni(B, 1, [buf.hair_now]), _uni(B, 2, [buf.shade]), _uni(I, 3, [img.hair_soft]), _uni(I, 4, [img.hair_lamp])], sh.hair, 0)
	ready_ = true


var vol_ := PackedFloat32Array()
var vol: RID
var edge_: RID
var near_: RID
var mask_: RID
var glow_: RID
var mask_size := Vector2i.ZERO
var head_rows := PackedFloat32Array()


func _nearest() -> RID:
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	return rd.sampler_create(s)


## the picture the shadows are written to, as large as what is drawn (made before drawing starts, or the materials have nothing to hold on to)
func _fit_mask(size: Vector2i) -> void:
	if size == mask_size or size.x < 8:
		return
	var old := mask_
	var t := RDTextureFormat.new()
	t.width = size.x
	t.height = size.y
	t.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	mask_ = rd.texture_create(t, RDTextureView.new())
	rd.texture_clear(mask_, Color(1, 1, 1, 1), 0, 1, 0, 1)
	(pic.mask as Texture2DRD).texture_rd_rid = mask_
	var old_g := glow_
	glow_ = rd.texture_create(t, RDTextureView.new())
	rd.texture_clear(glow_, Color(0, 0, 0, 0), 0, 1, 0, 1)
	(pic.glow as Texture2DRD).texture_rd_rid = glow_
	mask_size = size
	for o: RID in [old, old_g]:
		if o.is_valid():
			rd.free_rid(o)


## which lamps reach every pixel; called by FilmShade as soon as the depth of the picture is known
func mask(data: RenderData) -> void:
	var b := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var size := b.get_internal_size()
	if head_rows.is_empty() or size != mask_size:
		return
	var sd := data.get_render_scene_data()
	var pr := sd.get_cam_projection()
	var xf := sd.get_cam_transform()
	var a := PackedFloat32Array([size.x, size.y, pr.x.x, pr.y.y, pr.z.x, pr.z.y, pr.w.z, pr.z.z])
	for v: Vector3 in [xf.basis.x, xf.basis.y, xf.basis.z]:
		a.append_array([v.x, -v.z, v.y, 0.0])
	a.append_array([xf.origin.x, -xf.origin.z, xf.origin.y, edge])
	a.append_array(head_rows)
	a.append_array(vol_)
	var by := a.to_byte_array()
	rd.buffer_update(buf.lens, 0, by.size(), by)
	var one := UniformSetCacheRD.get_cache(sh.mask, 1, [_uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [near_, b.get_depth_layer(0)]), _uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [mask_]),
		_uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [edge_, vol]), _uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [buf.lens]), _uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 4, [glow_])])
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe.mask)
	rd.compute_list_bind_uniform_set(cl, sets.mask, 0)
	rd.compute_list_bind_uniform_set(cl, one, 1)
	rd.compute_list_dispatch(cl, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()


static func film_xf(m: PackedFloat32Array, o := 0) -> Transform3D:      # a turn (rows) and a place in the film's axes -> the same in the engine's, for things built in the engine's
	var c: Array[Vector3] = []
	for k in 3:
		c.append(Vector3(m[o + k], m[o + 6 + k], -m[o + 3 + k]))
	return Transform3D(Basis(c[0], c[2], -c[1]), Vector3(m[o + 9], m[o + 11], -m[o + 10]))


static func curve(f: float) -> PackedFloat32Array:                      # weights of four neighbouring moments
	if f < 1e-5:
		return PackedFloat32Array([0.0, 1.0, 0.0, 0.0])
	return PackedFloat32Array([-0.5 * f + f * f - 0.5 * f * f * f, 1.0 - 2.5 * f * f + 1.5 * f * f * f, 0.5 * f + 2.0 * f * f - 1.5 * f * f * f, -0.5 * f * f + 0.5 * f * f * f])


func rigid(data: PackedFloat32Array, i: Array, w: PackedFloat32Array) -> Transform3D:
	var m := PackedFloat32Array()
	m.resize(12)
	for j in 12:
		for q in 4:
			m[j] += data[i[q] * 12 + j] * w[q]
	var t := film_xf(m)
	t.basis = t.basis.orthonormalized()
	return t


## the head's own centimetres -> the world
func head_xf(i: Array, w: PackedFloat32Array) -> Transform3D:
	var r: Dictionary = man.head_rest
	var s: float = r.S
	return rigid(heads, i, w) * Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(r.T[0] - r.hb[0], r.T[2] - r.hb[2], -(r.T[1] - r.hb[1])))


static func to_film(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.z, v.y)


static func from_film(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)


## nine colours of light all round, as they look from axes turned by b (its columns are the new axes, in the film's)
var share := PackedFloat32Array()   ## 8 x 8 directions over an octahedron: how much of the whole round each stands for


func _eight() -> void:
	for y in 8:
		for x in 8:
			var w := 0.0
			for j in 16:
				var u := Vector2((x + (j % 4 + 0.5) / 4.0) / 4.0 - 1.0, (y + (floorf(j / 4.0) + 0.5) / 4.0) / 4.0 - 1.0)
				var p := Vector3(u.x, u.y, 1.0 - absf(u.x) - absf(u.y))
				if p.z < 0.0:                                                         # (folded over, it is as far from the middle as before)
					p = Vector3(1.0 - absf(u.y), 1.0 - absf(u.x), p.z)
				w += pow(p.length(), -3.0) / 256.0 / (4.0 * PI)
			share.append(w)


func at(t: float, dt: float) -> void:
	var n: int = int(man.last) - int(man.first)
	var x := clampf(t * FPS - float(man.first), 0.0, float(n))
	var i := mini(int(x + 1e-4), n)
	var f := maxf(x - i, 0.0)
	var at_ := [clampi(i - 1, 0, n), i, clampi(i + 1, 0, n), clampi(i + 2, 0, n)]
	var w := curve(f)
	parity = 1 - parity
	frame += 1
	for p in parts:
		p.transform.origin = Vector3(0.001 if parity == 1 else -0.001, 0, 0)       # tells the shaders which of the two pictures is now, and so how fast every thread moves
	sword.transform = rigid(swords, at_, w)
	var hx := head_xf(at_, w)
	hair_m.set_shader_parameter("u_head%d" % parity, Projection(hx))
	var kn := PackedFloat32Array()
	kn.resize(51 * 4)
	for q in 4:
		kn[q] = at_[q] % 4
		kn[4 + q] = w[q]
	var c := [man.coarse, man.play, man.fine, man.points, man.depth, man.tris, man.parts.head.fine[0], man.parts.low.fine[0]]
	for q in 8:
		kn[8 + q] = c[q]
	for q in 4:
		for p in 8:
			for a in 3:
				kn[(4 + q * 8 + p) * 4 + a] = boxes[(at_[q] * 8 + p) * 3 + a]
	for j in 60:
		var v := 0.0
		for q in 4:
			v += bones[at_[q] * 60 + j] * w[q]
		kn[36 * 4 + j] = v
	kn.append_array([moon.x, moon.y, moon.z, moon.w])
	for q in 2:
		kn.append_array([lamps[q].x, lamps[q].y, lamps[q].z, lamps[q].w])
	kn.append_array([moonlight.x, moonlight.y, moonlight.z, wide.x])
	for q in 2:
		kn.append_array([lamplight[q].x, lamplight[q].y, lamplight[q].z, wide[q + 1]])
	kn.append_array(table)
	kn.append_array([sky_scale, rays, frame, maxf(memory / maxf(dt, 1e-4), 1.0), 1.0 if fresh[0] else 0.0, 1.0 if fresh[1] else 0.0, 1.0 if fresh[2] else 0.0, sky_on])
	kn.append_array(tail)
	var so := to_film(sword.transform.origin)
	var sz := to_film(sword.transform.basis.y).normalized()
	var sx := to_film(sword.transform.basis.x).normalized()
	kn.append_array([so.x, so.y, so.z, 0.0, sz.x, sz.y, sz.z, 0.0, sx.x, sx.y, sx.z, 0.0, patch.x, patch.y, patch.z, 0.0, eye.x, eye.y, eye.z, sky_on * moon.w])
	fresh = [false, false, false]
	var hb := hx.basis.orthonormalized()                                            # the head's axes, in the film's
	var hf := Basis(to_film(hb.x), to_film(hb.y), to_film(hb.z))
	var hn := PackedFloat32Array()
	var fl := FilmNight.dirn(-140, 35)
	for l: Vector4 in [moon, lamps[0], lamps[1], Vector4(fl.x, fl.y, fl.z, 1.0)]:
		var d := hf.transposed() * Vector3(l.x, l.y, l.z)
		hn.append_array([d.x, d.y, d.z, l.w])
	for q in 2:
		hn.append_array([lamplight[q].x, lamplight[q].y, lamplight[q].z, 0.0])
	hn.append_array(share)
	var hc := to_film(hx * Vector3(0.0, 5.0, 0.0))                                  # the middle of the head, from where it looks round for its hair
	kn.append_array([hc.x, hc.y, hc.z, 0.0, hf.x.x, hf.x.y, hf.x.z, 0.0, hf.y.x, hf.y.y, hf.y.z, 0.0, hf.z.x, hf.z.y, hf.z.z, 0.0])
	var hi := hx.affine_inverse()                                                   # the world, in the film's axes -> the head's own centimetres
	var rows := PackedFloat32Array()
	for q in 3:
		rows.append_array([hi.basis.x[q], -hi.basis.z[q], hi.basis.y[q], hi.origin[q]])
	RenderingServer.call_on_render_thread(_work.bind(kn, hn, at_, w, parity, rows))


func _run(cl: int, n: String, count: int, push := PackedInt32Array(), set1 := RID()) -> void:
	rd.compute_list_bind_compute_pipeline(cl, pipe[n])
	rd.compute_list_bind_uniform_set(cl, sets[n], 0)
	if set1.is_valid():
		rd.compute_list_bind_uniform_set(cl, set1, 1)
	if push.size() > 0:
		rd.compute_list_set_push_constant(cl, push.to_byte_array(), push.size() * 4)
	rd.compute_list_dispatch(cl, ceili(count / 64.0), 1, 1)
	rd.compute_list_add_barrier(cl)


func _work(kn: PackedFloat32Array, hn: PackedFloat32Array, at_: Array, w: PackedFloat32Array, par: int, rows: PackedFloat32Array) -> void:
	if not ready_:
		return
	head_rows = rows
	_fit_mask(screen)
	var kb := int(man.coarse) * 8
	var gb: int = int(man.guides[0]) * int(man.guides[1]) * 8
	for q in 4:
		var s: int = at_[q] % 4
		if slot[s] != at_[q]:
			slot[s] = at_[q]
			rd.buffer_update(buf.keys, s * kb, kb, keys.slice(at_[q] * kb, (at_[q] + 1) * kb))
			rd.buffer_update(buf.guide, s * gb, gb, guides.slice(at_[q] * gb, (at_[q] + 1) * gb))
	var by := kn.to_byte_array()
	rd.buffer_update(buf.know, 0, by.size(), by)
	by = hn.to_byte_array()
	rd.buffer_update(buf.hair_now, 0, by.size(), by)
	var P: Dictionary = man.parts
	var cl := rd.compute_list_begin()
	_run(cl, "pose", man.coarse)
	_run(cl, "refine", man.fine)
	_run(cl, "normal", man.play, PackedInt32Array([0, man.play, 0, 0]))
	_run(cl, "normal", P.hawli.fine[1], PackedInt32Array([P.hawli.fine[0], P.hawli.fine[1], 1, 0]))
	_run(cl, "normal", P.hawli.fine[1], PackedInt32Array([P.hawli.fine[0], P.hawli.fine[1], 0, 0]))
	for l in range(int(man.depth), 5, -1):
		_run(cl, "fit", 1 << l, PackedInt32Array([l, 1 << l, 0, 0]))
	_run(cl, "fit", 1, PackedInt32Array([5, 1, 1, 0]))
	_run(cl, "trace", man.points, PackedInt32Array([0, man.points, 0, 0]), sets.trace1)
	_run(cl, "trace", PATCH * PATCH, PackedInt32Array([0, PATCH * PATCH, 2, 0]), sets.trace1)
	for m in 4:
		_run(cl, "shade", man.fine if m == 3 else man.points, PackedInt32Array([m, 0, 0, 0]), sets["shade%d" % par])
	_run(cl, "trace", 4096, PackedInt32Array([0, 4096, 3, 0]), sets.trace1)
	_run(cl, "trace", 64, PackedInt32Array([0, 64, 4, 0]), sets.trace1)
	_run(cl, "hair", strands * 10, PackedInt32Array([strands * 10, 0, 0, 0]))
	rd.compute_list_bind_compute_pipeline(cl, pipe.guide)
	rd.compute_list_bind_uniform_set(cl, sets["guide%d" % par], 0)
	var g := PackedFloat32Array()
	for q in 4:
		g.append(at_[q] % 4)
	for q in 4:
		g.append(w[q] * guide_s[at_[q]])
	g.append_array([man.guides[0], man.guides[1], 0, 0])
	rd.compute_list_set_push_constant(cl, g.to_byte_array(), 48)
	rd.compute_list_dispatch(cl, ceili(man.guides[0] / 8.0), ceili(man.guides[1] / 8.0), 1)
	rd.compute_list_end()


## reads a picture or a buffer back (slow; for checking)
func read(n: String, done: Callable) -> void:
	RenderingServer.call_on_render_thread(func(): done.call(rd.texture_get_data(img[n], 0) if img.has(n) else rd.buffer_get_data(buf[n])))
