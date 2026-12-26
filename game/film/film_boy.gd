class_name FilmBoy
extends Node3D
## The boy as the film has him, alive on the graphics card: cloth, skin and hair are posed there, and light is traced to him there.
## Call at(seconds, step) once a frame. The data and all light are in the film's axes (x west, y south, z up); what is drawn is in the engine's.

const D := "res://game/film/data/boy/"
const FPS := 24.0
const E := "res://game/film/data/early/"
const STEPS := ["pose", "refine", "normal", "fit", "trace", "shade", "mask", "play", "guide", "hair"]
const ORDER := ["know", "keys", "coarse", "place", "facing", "csr_start", "csr_i", "csr_w", "ring_start", "ring", "lift", "skin", "tris", "boxes_", "points", "got", "near", "point_of", "la", "lb", "head_i", "head_w", "horizon"]
const PATCH := 64                    ## squares of sand round him, that he shades from the sky

var rays := 4                        ## looks round from every point, each frame
var edge := 2                        ## looks towards every lamp from every pixel, each frame
var every := 1                       ## only one point in so many looks round anew in one picture (the others remember)
var wide := Vector3(0.015, 0.027, 0.027)      ## half the width of each lamp, in radians
var screen := Vector2i.ZERO          ## size of the picture that is drawn
var patch := Vector3(0, 0, 2.4)      ## middle of the shaded sand and half its size (64 squares across)
var _corner := Vector2(-32, -32)
var hero := Vector2.ZERO             ## where he is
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
var first_ := 0                      ## what the lists hold: from this frame of the film to that one
var last_ := 0
var early := {}                      ## his sitting still before the cut: the same lists, and the light on him, worked out beforehand (tools/early.py, early_light.py)
var close := false                   ## that is what is shown
var row := PackedFloat32Array()      ## his lamps at this moment (tools/early_light.py says what lies where)
var hair_l := []                     ## before the cut: the four lamps his hair has [direction, how wide]
var size_ := Vector2i(2048, 101)
var strands := 0
var land: FilmLand                   ## the desert he sits in
var land_on := 0                     ## which pair of its sheets this picture goes by
var live: FilmLive                   ## what moves by itself on him; none: he is only what the film recorded
var sky_: ImageTexture
var round_map_: ImageTexture
var round_n_: ImageTexture


static func bytes(n: String) -> PackedByteArray:
	return FilmData.bytes(D + n + ".buf")


## mat: Callable(name) -> ShaderMaterial, for daraa, hawli, serwal, bodyskin, skin_face, skin_head, steel, brass, leather, hair
func build(mat: Callable, keep := 0.25) -> void:
	man = JSON.parse_string(FilmData.text(D + "boy.json"))
	sits()
	size_.y = ceili(man.fine / 2048.0)
	sky_ = FilmMesh.load_tex("res://game/film/data/sky_world.tex")
	round_map_ = FilmMesh.load_tex("res://game/film/data/round.tex")
	round_n_ = FilmMesh.load_tex("res://game/film/data/round_n.tex", false)
	for n in ["place0", "place1", "facing", "front", "back", "see_f", "see_b", "lean0", "lean1", "hair_soft", "hair_lamp", "sword_sees", "his_shade", "mask", "glow"]:
		pic[n] = Texture2DRD.new()
	var open_ := bytes("head_open").to_float32_array()
	var curve := bytes("head_curve").to_float32_array()
	var shirt := FilmData.bytes("res://game/film/data/live/shirt.buf").to_float32_array() if dressed else PackedFloat32Array()
	for n: Array in [["daraa", "daraa"], ["hawli", "hawli"], ["serwal", "serwal"], ["body", "bodyskin"], ["skin_face", "skin_face"], ["skin_head", "skin_head"]]:
		_part(_load(D + n[0] + ".mesh", open_ if n[0].begins_with("skin") else PackedFloat32Array(), int(man.parts.head.fine[0]), curve, shirt if n[0] == "body" else PackedFloat32Array(), int(man.parts.body.fine[0])), mat.call(n[1]), ["place0", "place1", "facing", "front", "back", "mask"] + (["glow", "see_f"] if n[0].begins_with("skin") else ["see_f", "see_b"]))
	body_m = mat.call("bodyskin")
	trousers_m = mat.call("serwal")
	hair_m = mat.call("hair")
	_part(_hair(keep), hair_m, ["lean0", "lean1", "hair_soft", "hair_lamp"])
	hair_i = parts.back()
	hair_m.set_shader_parameter("u_widen", hair_wide)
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
	face = Node3D.new()
	add_child(face)
	for n in ["eye", "lash", "brow", "freckle"]:
		var m := MeshInstance3D.new()
		m.mesh = FilmMesh.load_mesh(D + "eyes.bin") if n == "eye" else _freckles() if n == "freckle" else FilmMesh.load_hair(D + n + ".hair")
		var s: ShaderMaterial = mat.call(n)
		s.set_shader_parameter("u_mask", pic.mask)
		s.set_shader_parameter("u_front", pic.front)
		var f: Dictionary = man.face
		if n == "eye":
			s.set_shader_parameter("u_eyes", FilmMesh.load_tex(D + "eyes.tex", false))
			s.set_shader_parameter("u_mid", PackedVector3Array([Vector3(f.eye[0][0], f.eye[0][1], f.eye[0][2]), Vector3(f.eye[1][0], f.eye[1][1], f.eye[1][2])]))
			s.set_shader_parameter("u_plane", Vector2(f.plane[0], f.plane[1]))
			s.set_shader_parameter("u_lim", Vector2(f.lim[0], f.lim[1]))
			s.set_shader_parameter("u_under", Vector2(f.under[0], f.under[1]))
		elif n != "freckle":
			var q: Array = f.brow if n == "brow" else f.under
			s.set_shader_parameter("u_brow", Vector2(q[0], q[1]))
			if n == "lash":
				lash_m = s
				s.set_shader_parameter("u_lids", FilmMesh.load_tex(D + "lash.tex", false))
				s.set_shader_parameter("u_along", 7)
		m.material_override = s
		m.lod_bias = 1000.0
		face.add_child(m)
	for n in ["his_shade", "mask"]:
		(mat.call("sand") as ShaderMaterial).set_shader_parameter("u_" + n, pic[n])
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_prepare)


var body_m: ShaderMaterial
var trousers_m: ShaderMaterial
var dressed := false                 ## he wears an undershirt (when he plays; in the film the robe never opens so far)
var blink := 0.0                     ## how far his lids are closed
var lash_m: ShaderMaterial
var face: Node3D                     ## his eyes, lashes, brows and the stars under his skin, in the head's own centimetres


## the undershirt, put on when nobody is looking
func wear(yes: bool) -> void:
	body_m.set_shader_parameter("u_shirt", 1.0 if yes and dressed else 0.0)
	trousers_m.set_shader_parameter("u_least", 0.75 if yes and dressed else 0.0)


## each star: a small square that turns to the lens
func _freckles() -> ArrayMesh:
	var q := bytes("face_stars").to_float32_array()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var ix := PackedInt32Array()
	for i in q.size() / 12:
		var o := i * 12
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			v.append(Vector3(q[o], q[o + 1], q[o + 2]))
			n.append(Vector3(q[o + 4], q[o + 5], q[o + 6]))
			uv.append(k)
			c0.append_array([q[o + 3], q[o + 7], 0.0, 0.0])
			c1.append_array([q[o + 8], q[o + 9], q[o + 10], q[o + 11]])
		ix.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 1, i * 4 + 3, i * 4 + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_CUSTOM1] = c1
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return m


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


static func _load(path: String, spare: PackedFloat32Array, first: int, curve: PackedFloat32Array, worn := PackedFloat32Array(), worn_first := 0) -> ArrayMesh:         # pattern (uv), number of the point, triangles; head: how open to the sky under the hair, how round
	var b := FilmData.bytes(path)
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
	var fmt := 0
	if worn.size() > 0:                                                         # (what he wears under the robe: tools/shirt.py)
		var c := PackedFloat32Array()
		c.resize(n * 4)
		for i in n:
			for k in 4:
				c[i * 4 + k] = worn[(int(id[i]) - worn_first) * 4 + k]
		a[Mesh.ARRAY_CUSTOM0] = c
		fmt = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	a[Mesh.ARRAY_INDEX] = b.slice(12 + n * 12).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fmt)
	return m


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


## strands as ribbons that turn to the lens: rest place in the head's own centimetres, how it runs, which lock leads it and how far along.
## Again and again with half the strands (they come in no order, so the first ones cover all of his head), the last ones with fewer points along each too
const HAIR := [[1, 40], [2, 40], [4, 14], [8, 14]]
const HAIR_FINE := 0.00055                                                          ## so large (m) may a point of the picture be there, before strands are left out: they would be far thinner than it
const HAIR_LIFT := 0.07
var hair_i: MeshInstance3D
var hair_ := []                                                                    ## the meshes
var hair_wide := 1.0
var hair_used := 0
var zoom := 1.25                                                                   ## of the lens: twice its millimetres to the width of the film
var hair_less := true


func _hair(keep: float) -> ArrayMesh:
	strands = mini(15000, int(60000 * keep))
	hair_used = strands
	hair_wide = pow(1.0 / keep, 0.95)
	hair_.clear()
	for a: Array in FilmAhead.made("hair %d" % strands, hair_rows.bind(strands)):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		hair_.append(mesh)
	return hair_[0]


## what these meshes are made of (any thread)
static func hair_rows(many: int) -> Array:
	var r := []
	var b := FilmData.bytes(D + "hair.buf")                                            # made ready by pack/unpack.glsl: places, (how it runs, half its width), (lock, how far along), triangles
	var all := 15000
	var k := 40
	var v := all * k * 2
	for h: Array in HAIR:
		var n: int = many / int(h[0])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		if int(h[1]) == k:
			var c := n * k * 2
			a[Mesh.ARRAY_VERTEX] = b.slice(0, c * 12).to_vector3_array()
			a[Mesh.ARRAY_CUSTOM0] = b.slice(v * 12, v * 12 + c * 16).to_float32_array()
			a[Mesh.ARRAY_TEX_UV] = b.slice(v * 28, v * 28 + c * 8).to_vector2_array()
			a[Mesh.ARRAY_INDEX] = b.slice(v * 36, v * 36 + n * (k - 1) * 24).to_int32_array()
		else:
			var m := int(h[1])
			var at_ := PackedByteArray()
			var how := PackedByteArray()
			var lock := PackedByteArray()
			for i in n:
				for j in m:
					var q := (i * k + j * (k - 1) / (m - 1)) * 2
					at_.append_array(b.slice(q * 12, (q + 2) * 12))
					how.append_array(b.slice(v * 12 + q * 16, v * 12 + (q + 2) * 16))
					lock.append_array(b.slice(v * 28 + q * 8, v * 28 + (q + 2) * 8))
			a[Mesh.ARRAY_VERTEX] = at_.to_vector3_array()
			a[Mesh.ARRAY_CUSTOM0] = how.to_float32_array()
			a[Mesh.ARRAY_TEX_UV] = lock.to_vector2_array()
			var ix := PackedInt32Array()
			ix.resize(n * (m - 1) * 6)
			var w := 0
			for i in n:
				for j in m - 1:
					var q := (i * m + j) * 2
					for o in [0, 1, 2, 1, 3, 2]:
						ix[w] = q + o
						w += 1
			a[Mesh.ARRAY_INDEX] = ix
		r.append(a)
	return r


## how large (m) a point of the picture is where his head is: from that, how many strands are drawn and lit. Those about to go grow thin while the others grow wide, so nothing jumps
func hair_seen(point: float) -> void:
	var x := clampf(log(point / HAIR_FINE) / log(2.0), 0.0, HAIR.size() - 1.0) if hair_less else 0.0
	var l := int(x)
	var t := smoothstep(0.4, 1.0, x - l)
	hair_i.mesh = hair_[l]
	hair_used = strands / int(HAIR[l][0])
	hair_m.set_shader_parameter("u_points", HAIR[l][1])
	hair_m.set_shader_parameter("u_widen", hair_wide * pow(int(HAIR[l][0]) * (1.0 + t), 0.95))
	hair_m.set_shader_parameter("u_lift", 1.0 + HAIR_LIFT * (l + t))
	hair_m.set_shader_parameter("u_going", Vector2(hair_used / 2 if t > 0.0 else 1000000, 1.0 - t))


var _short := true                    ## of what the film recorded only the last frames are there
var _edition := 0                     ## the graphics card gets them anew when this changes


## all of what the film recorded after the cut: he sits, and will stand up
func sits() -> void:
	if not _short or close:
		return
	_short = false
	_edition += 1
	keys = bytes("keys")
	guides = bytes("guides")
	boxes = bytes("boxes").to_float32_array()
	bones = bytes("bones").to_float32_array()
	swords = bytes("sword").to_float32_array()
	heads = bytes("head").to_float32_array()
	guide_s = bytes("guides_s").to_float32_array()
	first_ = int(man.first)
	last_ = int(man.last)


## he stands, and moves by himself: only the last frames of it are still looked at (the others are 130 MB)
func stands() -> void:
	var many := last_ - first_ + 1
	if _short or close or many < 9:
		return
	_short = true
	_edition += 1
	var n := many - 4
	keys = keys.slice(keys.size() / many * n)
	guides = guides.slice(guides.size() / many * n)
	boxes = boxes.slice(boxes.size() / many * n)
	bones = bones.slice(bones.size() / many * n)
	swords = swords.slice(swords.size() / many * n)
	heads = heads.slice(heads.size() / many * n)
	guide_s = guide_s.slice(guide_s.size() / many * n)
	first_ += n


## his sitting still before the cut is wanted too
func load_early() -> void:
	early = JSON.parse_string(FilmData.text(E + "early.json"))
	for n in ["keys", "guides"]:
		early[n] = FilmData.bytes(E + n + ".buf")
	for n in ["boxes", "bones", "sword", "head", "guides_s", "frames"]:
		early[n] = FilmData.bytes(E + n + ".buf").to_float32_array()
	if ready_:
		RenderingServer.call_on_render_thread(_early_card)


## ... and no more
func drop_early() -> void:
	if close or early.is_empty():
		return
	early = {}
	RenderingServer.call_on_render_thread(func() -> void:
		for n in ["see_f", "see_b"]:
			(pic[n] as Texture2DRD).texture_rd_rid = none_
			rd.free_rid(img[n])                                                      # (what is bound to them goes with them)
			img.erase(n)
		for n in ["light", "open", "lamps_now"]:
			rd.free_rid(buf[n])
			buf.erase(n)
		for n in ["see_to0", "see_to1", "play_1"]:
			sets.erase(n))


## the other half of the film: before the cut, after it
func show_close(on: bool) -> void:
	if on == close or early.is_empty():
		return
	close = on
	var other := {"keys": keys, "guides": guides, "boxes": boxes, "bones": bones, "sword": swords, "head": heads, "guides_s": guide_s, "first": first_, "last": last_}
	keys = early.keys
	guides = early.guides
	boxes = early.boxes
	bones = early.bones
	swords = early.sword
	heads = early.head
	guide_s = early.guides_s
	first_ = int(early.first)
	last_ = int(early.last)
	for n: String in other:
		early[n] = other[n]
	fresh = [true, true, true]
	parts[4].visible = not on                                                        # (close up his head is another, far finer one)
	face.visible = not on
	for i in 6:
		parts[i].material_override.set_shader_parameter("u_close", on)
	hair_m.set_shader_parameter("u_close", on)
	for s in sword_m:
		s.set_shader_parameter("u_close", on)


## this moment's lamps, before the cut
func read_early(t: float) -> void:
	var n := int(early.row)
	var x := clampf(t * FPS, 0.0, float(early.rows) - 1.001)
	var i := int(x)
	var f := x - i
	row = early.frames.slice(i * n, i * n + n)
	if f > 1e-4:
		var b: PackedFloat32Array = early.frames.slice(i * n + n, i * n + 2 * n)
		for k in n:
			row[k] += (b[k] - row[k]) * f


## one of its lamps: [direction, colour, half its width]
func lamp_of(n: String, i: int) -> Array:
	var o: int = int(early.col[n]) + i * 7
	return [Vector3(row[o], row[o + 1], row[o + 2]).normalized(), Vector3(row[o + 3], row[o + 4], row[o + 5]), row[o + 6]]


func numbers(n: String, many: int) -> PackedVector3Array:
	var o: int = int(early.col[n])
	var r := PackedVector3Array()
	for i in many:
		r.append(Vector3(row[o + i * 3], row[o + i * 3 + 1], row[o + i * 3 + 2]))
	return r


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


var none_: RID                        ## a picture of one point, for what is not there


## what the graphics card needs of his sitting still
func _early_card() -> void:
	const B := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	const I := RenderingDevice.UNIFORM_TYPE_IMAGE
	for n in ["see_f", "see_b"]:
		_image(n, size_, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for i in 2:
		sets["see_to%d" % i] = rd.uniform_set_create([_uni(I, 0, [img["place%d" % i]]), _uni(I, 1, [img.facing]), _uni(I, 2, [img.see_f]), _uni(I, 3, [img.see_b])], sh.shade, 1)
	for n in ["light", "open"]:
		var b := FilmData.bytes(E + n + ".buf")
		b.resize(ceili(b.size() / 4.0) * 4)
		buf[n] = rd.storage_buffer_create(b.size(), b)
	buf.lamps_now = rd.storage_buffer_create((3 * int(early.parts) + 3 * int(early.shares) + 36) * 4)
	rd.buffer_clear(buf.lamps_now, 0, (3 * int(early.parts) + 3 * int(early.shares) + 36) * 4)
	sets.play_1 = rd.uniform_set_create([_uni(B, 0, [buf.light]), _uni(B, 1, [buf.open]), _uni(B, 2, [buf.lamps_now])], sh.play, 1)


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
		sh[n] = FilmPipes.shader("boy/" + n)
		if not (sh[n] as RID).is_valid():
			return
		pipe[n] = FilmPipes.pipe("boy/" + n)
	var np := int(man.points)
	for q: Array in [["know", 16 * 160], ["keys", int(man.coarse) * 32], ["coarse", int(man.coarse) * 16], ["place", int(man.fine) * 16], ["facing", int(man.fine) * 16], ["boxes_", (2 << int(man.depth)) * 32],
			["got", np * 80], ["la", np * 16], ["lb", np * 16], ["guide", int(man.guides[0]) * int(man.guides[1]) * 32], ["hair_now", 16 * 23], ["leans", int(man.guides[0]) * int(man.guides[1]) * 16], ["shade", (PATCH * PATCH * 2 + 4096 * 3 + 64 * 3) * 16], ["lens", 16 * 20]]:
		buf[q[0]] = rd.storage_buffer_create(q[1])
		rd.buffer_clear(buf[q[0]], 0, q[1])                                        # (new memory holds whatever lay there before: he would take it for light, and glow for seconds)
	for n in ["csr_start", "csr_i", "csr_w", "ring_start", "ring", "lift", "skin", "tris", "points", "near", "point_of", "head_i", "head_w", "hair_see"]:
		var b := bytes(n)
		if n == "skin":
			b.append_array(bytes("lids"))
		buf[n] = rd.storage_buffer_create(b.size(), b)
	for i in 2:
		_image("place%d" % i, size_, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
		_image("lean%d" % i, Vector2i(int(man.guides[0]), int(man.guides[1])), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for n in ["facing", "front", "back"]:
		_image(n, size_, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	var one := RDTextureFormat.new()
	one.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	one.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	none_ = rd.texture_create(one, RDTextureView.new())
	for n in ["hair_soft", "hair_lamp"]:
		_image(n, Vector2i(2048, ceili(strands * 10 / 2048.0)), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_image("sword_sees", Vector2i(128, 96), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_image("his_shade", Vector2i(PATCH, PATCH), RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	for k in 2:
		buf.horizon = land.buf["horizon%d" % k]
		var all := []
		for i in ORDER.size():
			all.append(_uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, i, [buf[ORDER[i]]]))
		for n in STEPS.slice(0, 8):
			sets[n + str(k)] = rd.uniform_set_create(all, sh[n], 0)
	near_ = _nearest()
	edge_ = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	var wrap := _samp(RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT)
	const T := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	const B := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	const I := RenderingDevice.UNIFORM_TYPE_IMAGE
	var rs := RenderingServer
	for i in 2:
		sets["trace_%d" % i] = rd.uniform_set_create([_uni(T, 0, [wrap, rs.texture_get_rd_texture(sky_.get_rid())]), _uni(T, 1, [edge_, land.img["ground%d" % i]]),
			_uni(T, 2, [edge_, land.img["sky%d" % i]]), _uni(I, 4, [img.his_shade]), _uni(B, 5, [buf.shade]), _uni(I, 6, [img.sword_sees]), _uni(T, 7, [wrap, rs.texture_get_rd_texture(round_map_.get_rid())]), _uni(T, 3, [wrap, rs.texture_get_rd_texture(round_n_.get_rid())])], sh.trace, 1)
	for i in 2:
		sets["land%d" % i] = land.bind(sh.mask, 2, i)
		sets["shade_to%d" % i] = rd.uniform_set_create([_uni(I, 0, [img["place%d" % i]]), _uni(I, 1, [img.facing]), _uni(I, 2, [img.front]), _uni(I, 3, [img.back])], sh.shade, 1)
		sets["guide%d" % i] = rd.uniform_set_create([_uni(B, 0, [buf.guide]), _uni(I, 1, [img["lean%d" % i]]), _uni(B, 2, [buf.leans])], sh.guide, 0)
	if early:
		_early_card()
	var vb := FilmData.bytes(D + "hair_vol.bin")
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
	if live and not live.prepare(self):
		live = null
	ready_ = true


var _box := Vector2.ZERO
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


## the picture gets finer or coarser: at once, or one picture would be lit by lamps seen through another one
func fits(size: Vector2i) -> void:
	screen = size
	RenderingServer.call_on_render_thread(func() -> void:
		if ready_:
			_fit_mask(size))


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
	var lace: RID = land.img.solids
	if land.place and land.place.lace().is_valid():
		lace = land.place.lace()
		a.append_array(land.place.lace_window())
	else:
		a.append_array(PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0]))
	a.append_array(near_lamp)
	var by := a.to_byte_array()
	rd.buffer_update(buf.lens, 0, by.size(), by)
	var ib := (ink if ink.size() > 0 else PackedFloat32Array([0, 0, 0, 0])).to_byte_array()
	if not buf.has("ink"):
		buf.ink = rd.storage_buffer_create(16 * 16 + 32 * INK)
		rd.buffer_clear(buf.ink, 0, 16 * 16 + 32 * INK)
	rd.buffer_update(buf.ink, 0, mini(ib.size(), 16 * 16 + 32 * INK), ib)
	var one := UniformSetCacheRD.get_cache(sh.mask, 1, [_uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [near_, b.get_depth_layer(0)]), _uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [mask_]),
		_uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [edge_, vol]), _uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [buf.lens]), _uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 4, [glow_]), _uni(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 5, [buf.ink]), _uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 6, [edge_, lace])])
	FilmClock.mark(rd, "lamps by pixel")
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe.mask)
	rd.compute_list_bind_uniform_set(cl, sets["mask%d" % land_on], 0)
	rd.compute_list_bind_uniform_set(cl, one, 1)
	rd.compute_list_bind_uniform_set(cl, sets["land%d" % land_on], 2)
	for k in FilmClock.times():
		rd.compute_list_dispatch(cl, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		if FilmClock.times() > 1:
			rd.compute_list_add_barrier(cl)
	rd.compute_list_end()
	FilmClock.mark(rd, "drawn: colour")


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


var near_lamp := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])      ## a lamp that stands near him (boy/mask.glsl, M[15] on)
const INK := 640                     ## capsules at most
var ink := PackedFloat32Array()      ## the jinn's shadows, as boy/mask.glsl reads them
var hold := Transform3D()            ## the sword while he moves by himself, in the film's axes
var flung := false                   ## and it is swung so fast that it must not be smeared: its way is drawn instead (live/film_cut.gd)


## something built in the engine's axes, turned and placed in the film's
static func posed(t: Transform3D) -> Transform3D:
	var o := t.basis.orthonormalized()
	return Transform3D(Basis(from_film(o.x), from_film(o.z), -from_film(o.y)), from_film(t.origin))


## the head's own centimetres -> the world
func head_xf(i: Array, w: PackedFloat32Array) -> Transform3D:
	return rigid(heads, i, w) * head_rest()


func head_rest() -> Transform3D:
	var r: Dictionary = man.head_rest
	var s: float = r.S
	return Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(r.T[0] - r.hb[0], r.T[2] - r.hb[2], -(r.T[1] - r.hb[1])))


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
	var n := last_ - first_
	var x := clampf(t * FPS - float(first_), 0.0, float(n))
	var i := mini(int(x + 1e-4), n)
	var f := maxf(x - i, 0.0)
	var at_ := [clampi(i - 1, 0, n), i, clampi(i + 1, 0, n), clampi(i + 2, 0, n)]
	var w := curve(f)
	parity = 1 - parity
	frame += 1
	for p in parts:
		p.transform.origin = Vector3(0.001 if parity == 1 else -0.001, 0, 0)       # tells the shaders which of the two pictures is now, and so how fast every thread moves
	var own := live != null and live.share > 0.0
	sword.transform = posed(hold) if own else rigid(swords, at_, w)
	if own and flung:
		for m: MeshInstance3D in sword.get_children():
			RenderingServer.instance_teleport(m.get_instance())
	var hx := posed(Transform3D(live.rig.D[live.rig.ix.head], live.rig.X[live.rig.ix.head])) * head_rest() if own else head_xf(at_, w)
	hair_m.set_shader_parameter("u_head%d" % parity, Projection(hx))
	hair_seen(from_film(eye).distance_to(hx.origin) * 2.0 / (zoom * maxf(screen.x, 1.0)))
	face.transform = hx
	lash_m.set_shader_parameter("u_blink", blink)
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
	if own:
		var all := live.rig.rows()
		for q in 5:
			var b: int = live.rig.ix[["spine01", "neck01", "neck02", "neck03", "head"][q]]
			for j in 12:
				kn[36 * 4 + q * 12 + j] = all[b * 12 + j]
	kn.append_array([moon.x, moon.y, moon.z, moon.w])
	for q in 2:
		kn.append_array([lamps[q].x, lamps[q].y, lamps[q].z, lamps[q].w])
	kn.append_array([moonlight.x, moonlight.y, moonlight.z, wide.x])
	for q in 2:
		kn.append_array([lamplight[q].x, lamplight[q].y, lamplight[q].z, wide[q + 1]])
	kn.append_array(table)
	kn.append_array([sky_scale, rays, frame, maxf(memory / maxf(dt, 1e-4), 1.0), 1.0 if fresh[0] else 0.0, 1.0 if fresh[1] else 0.0, 1.0 if fresh[2] else 0.0, sky_on])
	kn.append_array(tail)
	var corner := (hero / (patch.z / 32.0)).round() - Vector2(32, 32)
	patch = Vector3((corner.x + 32.0) * patch.z / 32.0, (corner.y + 32.0) * patch.z / 32.0, patch.z)
	var so := to_film(sword.transform.origin)
	var sz := to_film(sword.transform.basis.y).normalized()
	var sx := to_film(sword.transform.basis.x).normalized()
	kn.append_array([so.x, so.y, so.z, 0.0, sz.x, sz.y, sz.z, 0.0, sx.x, sx.y, sx.z, 0.0, patch.x, patch.y, patch.z, 0.0, eye.x, eye.y, eye.z, sky_on * (0.35 if close else moon.w)])
	var fresh_ := fresh.has(true)                                                   # (everything anew: all points at once)
	fresh = [false, false, false]
	var hb := hx.basis.orthonormalized()                                            # the head's axes, in the film's
	var hf := Basis(to_film(hb.x), to_film(hb.y), to_film(hb.z))
	var hn := PackedFloat32Array()
	var fl := FilmNight.dirn(-140, 35)
	for l: Vector4 in (hair_l if close else [moon, lamps[0], lamps[1], Vector4(fl.x, fl.y, fl.z, 1.0)]):
		var d := hf.transposed() * Vector3(l.x, l.y, l.z)
		hn.append_array([d.x, d.y, d.z, l.w])                                           # (close up: how wide it is, plus one)
	for q in 2:
		hn.append_array([lamplight[q].x, lamplight[q].y, lamplight[q].z, 0.0])
	hn.append_array(share)
	hn.append_array([1.0 if close else 0.0, 0.0, 0.0, 0.0])
	var hc := to_film(hx * Vector3(0.0, 5.0, 0.0))                                  # the middle of the head, from where it looks round for its hair
	kn.append_array([hc.x, hc.y, hc.z, 0.0, hf.x.x, hf.x.y, hf.x.z, 0.0, hf.y.x, hf.y.y, hf.y.z, 0.0, hf.z.x, hf.z.y, hf.z.z, 0.0])
	var gw := land.window()
	kn.append_array([gw.x, gw.y, gw.z, gw.w, land.height(Vector2(gw.x + gw.z / 2.0, gw.y + gw.w / 2.0)), hero.x, hero.y, blink, corner.x, corner.y, _corner.x, _corner.y])
	kn.append_array([1.0 if close else 0.0, man.parts.body.fine[0], 0.0, 0.0])
	_corner = corner
	if (hero - _box).length() > 0.7:
		_box = hero
		for p in parts:
			p.custom_aabb = AABB(Vector3(hero.x - 3.0, land.height(hero) - 2.0, -hero.y - 3.0), Vector3(6, 5, 6))
	var hi := hx.affine_inverse()                                                   # the world, in the film's axes -> the head's own centimetres
	var rows := PackedFloat32Array()
	for q in 3:
		rows.append_array([hi.basis.x[q], -hi.basis.z[q], hi.basis.y[q], hi.origin[q]])
	RenderingServer.call_on_render_thread(_work.bind(kn, hn, at_, w, parity, rows, live.plan(dt) if live and not close else {}, land.on, 1 if every < 2 or fresh_ else every, [keys, guides, guide_s, 1000 * (2 * _edition + int(close))], _lamps_now() if close else PackedByteArray()))


## what play.glsl adds up: the numbers of the light, then the three lamps of his clothes and of his skin, over PI
func _lamps_now() -> PackedByteArray:
	var a := row.slice(int(early.col.light), int(early.col.light) + 3 * int(early.parts) + 3 * int(early.shares))
	for n in ["cloth", "rest"]:
		for i in 3:
			var l := lamp_of(n, i)
			a.append_array([l[0].x, l[0].y, l[0].z, l[1].x / PI, l[1].y / PI, l[1].z / PI])
	return a.to_byte_array()


func _run(cl: int, n: String, count: int, push := PackedInt32Array(), set1 := RID()) -> void:
	rd.compute_list_bind_compute_pipeline(cl, pipe[n])
	rd.compute_list_bind_uniform_set(cl, sets[n + str(land_on)] if sets.has(n + str(land_on)) else sets[n], 0)
	if set1.is_valid():
		rd.compute_list_bind_uniform_set(cl, set1, 1)
	if push.size() > 0:
		rd.compute_list_set_push_constant(cl, push.to_byte_array(), push.size() * 4)
	for k in FilmClock.times():
		rd.compute_list_dispatch(cl, ceili(count / 64.0), 1, 1)
		rd.compute_list_add_barrier(cl)


func _mark(cl: int, what: String) -> int:
	if not FilmClock.on:
		FilmClock.mark(rd, what)
		return cl
	rd.compute_list_end()
	FilmClock.mark(rd, what)
	return rd.compute_list_begin()


func _work(kn: PackedFloat32Array, hn: PackedFloat32Array, at_: Array, w: PackedFloat32Array, par: int, rows: PackedFloat32Array, own: Dictionary, ground: int, share_: int, take: Array, lamps_now: PackedByteArray) -> void:
	if not ready_:
		return
	if not own.is_empty():
		live.upload(own)
	head_rows = rows
	land_on = ground
	_fit_mask(screen)
	var seen: RID = sets["trace_%d" % ground]
	var kb := int(man.coarse) * 8
	var gb: int = int(man.guides[0]) * int(man.guides[1]) * 8
	for q in 4:
		var s: int = at_[q] % 4
		if slot[s] != at_[q] + take[3]:
			slot[s] = at_[q] + take[3]
			rd.buffer_update(buf.keys, s * kb, kb, take[0].slice(at_[q] * kb, (at_[q] + 1) * kb))
			rd.buffer_update(buf.guide, s * gb, gb, take[1].slice(at_[q] * gb, (at_[q] + 1) * gb))
	if lamps_now.size() > 0:
		rd.buffer_update(buf.lamps_now, 0, lamps_now.size(), lamps_now)
	var by := kn.to_byte_array()
	rd.buffer_update(buf.know, 0, by.size(), by)
	by = hn.to_byte_array()
	rd.buffer_update(buf.hair_now, 0, by.size(), by)
	var P: Dictionary = man.parts
	FilmClock.collect(rd)
	FilmClock.mark(rd, "cloth")
	var cl := rd.compute_list_begin()
	if own.is_empty() or own.share < 1.0:
		_run(cl, "pose", man.coarse)
	if not own.is_empty():
		live.record(cl, own)
		rd.compute_list_end()                                                        # (a new list: the next step takes no numbers, and the last step's would be handed to it)
		cl = rd.compute_list_begin()
	cl = _mark(cl, "refine")
	_run(cl, "refine", man.fine)
	_run(cl, "normal", man.play, PackedInt32Array([0, man.play, 0, 0]))
	_run(cl, "normal", P.hawli.fine[1], PackedInt32Array([P.hawli.fine[0], P.hawli.fine[1], 1, 0]))
	_run(cl, "normal", P.hawli.fine[1], PackedInt32Array([P.hawli.fine[0], P.hawli.fine[1], 0, 0]))
	cl = _mark(cl, "boxes")
	for l in range(int(man.depth), 5, -1):
		_run(cl, "fit", 1 << l, PackedInt32Array([l, 1 << l, 0, 0]))
	_run(cl, "fit", 1, PackedInt32Array([5, 1, 1, 0]))
	cl = _mark(cl, "trace him")
	if lamps_now.size() > 0:
		_run(cl, "play", man.points, PackedInt32Array([early.parts, early.shares, 0, 0]), sets.play_1)
	else:
		_run(cl, "trace", ceili(float(man.points) / share_), PackedInt32Array([frame % share_, man.points, 0, share_]), seen)
	cl = _mark(cl, "trace sand")
	_run(cl, "trace", PATCH * PATCH, PackedInt32Array([0, PATCH * PATCH, 2, 0]), seen)
	cl = _mark(cl, "shade")
	for m in ([3, 4] if lamps_now.size() > 0 else [0, 1, 2, 3]):
		_run(cl, "shade", man.fine if m > 2 else man.points, PackedInt32Array([m, 0, 0, 0]), sets[("see_to%d" if m == 4 else "shade_to%d") % par])
	cl = _mark(cl, "trace sword and hair")
	_run(cl, "trace", 4096, PackedInt32Array([0, 4096, 3, 0]), seen)
	_run(cl, "trace", 64, PackedInt32Array([0, 64, 4, 0]), seen)
	cl = _mark(cl, "hair")
	_run(cl, "hair", hair_used * 10, PackedInt32Array([hair_used * 10, 0, 0, 0]))
	rd.compute_list_bind_compute_pipeline(cl, pipe.guide)
	rd.compute_list_bind_uniform_set(cl, sets["guide%d" % par], 0)
	var g := PackedFloat32Array()
	for q in 4:
		g.append(at_[q] % 4)
	for q in 4:
		g.append(w[q] * take[2][at_[q]])
	g.append_array([man.guides[0], man.guides[1], 0, 0])
	rd.compute_list_set_push_constant(cl, g.to_byte_array(), 48)
	if own.is_empty() or own.share < 1.0:
		rd.compute_list_dispatch(cl, ceili(man.guides[0] / 8.0), ceili(man.guides[1] / 8.0), 1)
		rd.compute_list_add_barrier(cl)
	if not own.is_empty():
		live.hair(cl, own, par)
	rd.compute_list_end()
	FilmClock.mark(rd, "drawn: depth")


## reads a picture or a buffer back (slow; for checking)
func read(n: String, done: Callable) -> void:
	RenderingServer.call_on_render_thread(func(): done.call(rd.texture_get_data(img[n], 0) if img.has(n) else rd.buffer_get_data(buf[n])))
