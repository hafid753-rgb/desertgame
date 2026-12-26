class_name FilmMesh
## Reads the small binary meshes written by tools (positions, normals, uv, extra, triangles).


static func load_mesh(path: String) -> ArrayMesh:
	var b := FilmData.bytes(path)
	var n := b.decode_u32(4)
	var m := b.decode_u32(8)
	var f := b.decode_u32(12)
	var at := 16
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = b.slice(at, at + n * 12).to_vector3_array()
	at += n * 12
	a[Mesh.ARRAY_NORMAL] = b.slice(at, at + n * 12).to_vector3_array()
	at += n * 12
	var fmt := 0
	if f & 1:
		a[Mesh.ARRAY_TEX_UV] = b.slice(at, at + n * 8).to_vector2_array()
		at += n * 8
	for i in 4:
		if f & (2 << i):
			a[Mesh.ARRAY_CUSTOM0 + i] = b.slice(at, at + n * 16).to_float32_array()
			at += n * 16
			fmt |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	if f & 32:
		a[Mesh.ARRAY_TEX_UV2] = b.slice(at, at + n * 8).to_vector2_array()
		at += n * 8
	a[Mesh.ARRAY_INDEX] = b.slice(at, at + m * 4).to_int32_array()
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fmt)
	return r


## strands as ribbons that turn to the lens in the vertex shader: every point twice,
## its neighbour along the hair in the normal slot, side and thickness in uv
static func load_hair(path: String, keep := 1.0) -> ArrayMesh:
	var b := FilmData.bytes(path)
	var n := b.decode_u32(4)
	var k := b.decode_u32(8)
	var q := b.slice(12).to_float32_array()
	var cnt := int(n * keep)
	var v := PackedVector3Array()
	var t := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	v.resize(cnt * k * 2)
	t.resize(cnt * k * 2)
	uv.resize(cnt * k * 2)
	uv2.resize(cnt * k * 2)
	ix.resize(cnt * (k - 1) * 6)
	var w := 0
	for i in cnt:
		var s := i * k * 4
		var r := fmod(i * 0.6180339887, 1.0)
		for j in k:
			var o := s + j * 4
			var p := Vector3(q[o], q[o + 1], q[o + 2])
			var o0 := s + maxi(j - 1, 0) * 4
			var o1 := s + mini(j + 1, k - 1) * 4
			var d := Vector3(q[o1] - q[o0], q[o1 + 1] - q[o0 + 1], q[o1 + 2] - q[o0 + 2]).normalized()
			var e := (i * k + j) * 2
			v[e] = p
			v[e + 1] = p
			t[e] = d
			t[e + 1] = d
			uv[e] = Vector2(-1.0, q[o + 3])
			uv[e + 1] = Vector2(1.0, q[o + 3])
			uv2[e] = Vector2(float(j) / (k - 1), r)
			uv2[e + 1] = uv2[e]
			if j < k - 1:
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
	a[Mesh.ARRAY_NORMAL] = t
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static var _shown := {}              ## the pictures that are in use: who asks for one a second time gets the same


## a picture written as raw half floats: width, height, channels, rows from the top
static func load_tex(path: String, mips := true) -> ImageTexture:
	var k := name_of(path, mips)
	var w: WeakRef = _shown.get(k)
	var t: ImageTexture = w.get_ref() if w else null
	if t == null:
		t = ImageTexture.create_from_image(FilmAhead.made(k, image.bind(path, mips)))
		_shown[k] = weakref(t)
	return t


static func name_of(path: String, mips := true) -> String:
	return path + ("" if mips else " alone")


## the same before it goes to the graphics card (any thread)
static func image(path: String, mips := true) -> Image:
	var b := FilmData.bytes(path)
	var c := b.decode_u32(8)
	var im := Image.create_from_data(b.decode_u32(0), b.decode_u32(4), false, {1: Image.FORMAT_RH, 2: Image.FORMAT_RGH, 3: Image.FORMAT_RGBH, 4: Image.FORMAT_RGBAH}[c], b.slice(12))
	if mips:
		im.generate_mipmaps()
	if c == 3:                                                                 # (no graphics card knows three halves a point: the engine would do this when it is handed over, on the main thread)
		im.convert(Image.FORMAT_RGBAH)
	return im


static func load_pack(path: String) -> Array[ArrayMesh]:
	var b := FilmData.bytes(path)
	var r: Array[ArrayMesh] = []
	var at := 8
	var hor := b.slice(0, 4).get_string_from_ascii() == "HPAK"
	for i in b.decode_u32(4):
		var n := b.decode_u32(at)
		var m := b.decode_u32(at + 4)
		at += 8
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = b.slice(at, at + n * 12).to_vector3_array()
		at += n * 12
		a[Mesh.ARRAY_NORMAL] = b.slice(at, at + n * 12).to_vector3_array()
		at += n * 12
		if hor:
			for k in 4:
				a[Mesh.ARRAY_CUSTOM0 + k] = b.slice(at, at + n * 4)
				at += n * 4
		a[Mesh.ARRAY_INDEX] = b.slice(at, at + m * 4).to_int32_array()
		at += m * 4
		var q := ArrayMesh.new()
		q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		r.append(q)
	return r
