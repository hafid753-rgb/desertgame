class_name FilmData
## The scene's numbers. They lie packed in data/*.pack (tools/pack.py writes them) and are unpacked on the graphics card when they are asked for.

const DIR := "res://game/film/data/"

static var _list := {}               # what there is -> [file, where it starts, what it is]
static var _dev: Card


static func bytes(path: String) -> PackedByteArray:
	var ready: Variant = FilmAhead.numbers(path.trim_prefix(DIR))                 # (made beside the building of the desert: film_ahead.gd)
	if ready != null:
		return ready
	look()
	var q: Array = _list.get(path.trim_prefix(DIR), [])
	if q.is_empty():                                                           # not packed: tests ask for more than the scene does
		if not FileAccess.file_exists(path):
			push_error("film: %s is missing" % path)
		return FileAccess.get_file_as_bytes(path)
	var e: Dictionary = q[2]
	var parts := open(path.trim_prefix(DIR))
	if e.kind == "as":
		return parts[0]
	if _dev == null:
		_dev = Card.new()
	return unpack(path.trim_prefix(DIR), parts, _dev)


## is it in a pack? Is it finished once it is opened?
static func packed(name: String) -> bool:
	return _list.has(name)


static func plain(name: String) -> bool:
	return _list[name][2].kind == "as"


## read and opened, as the graphics card wants it (any thread)
static func open(name: String) -> Array[PackedByteArray]:
	var q: Array = _list[name]
	var e: Dictionary = q[2]
	var f := FileAccess.open(q[0], FileAccess.READ)
	var parts: Array[PackedByteArray] = []
	for i in e.n.size():
		f.seek(int(q[1]) + int(e.at[i]))
		var z := f.get_buffer(int(e.n[i]))
		parts.append(z if int(e.raw[i]) == 0 else z.decompress(int(e.raw[i]), FileAccess.COMPRESSION_ZSTD))
	if e.kind != "as" and e.has("webp"):                                         # the picture itself, in eight bits
		var im := Image.new()
		im.load_webp_from_buffer(parts[0])
		im.convert(Image.FORMAT_R8 if e.webp == 1 else Image.FORMAT_RGB8)
		parts[0] = im.get_data()
	return parts


static func has(path: String) -> bool:
	look()
	return _list.has(path.trim_prefix(DIR)) or FileAccess.file_exists(path)


static func text(path: String) -> String:
	return bytes(path).get_string_from_utf8()


static func look() -> void:
	if not _list.is_empty():
		return
	for n in ["film_1", "film_2", "film_3", "film_4", "film_5", "film_6"]:
		var p: String = DIR + n + ".pack"
		if not FileAccess.file_exists(p):
			continue
		var f := FileAccess.open(p, FileAccess.READ)
		f.seek(4)
		var k := f.get_32()
		var d: Dictionary = JSON.parse_string(f.get_buffer(k).get_string_from_utf8())
		for q: String in d:
			_list[q] = [p, 8 + k, d[q]]
	for q in OS.get_environment("FILM_RAW").split(",", false):                    # (tests: these are being worked on, take them as they lie there)
		_list.erase(q)


## a device of its own on the graphics card, and the program that unpacks. It belongs to the thread that made it
class Card:
	var rd: RenderingDevice
	var sh: RID
	var pipe: RID

	func _init() -> void:
		rd = RenderingServer.create_local_rendering_device()
		if rd:
			sh = FilmPipes.ready_made(rd, "pack/unpack", "", (load("res://game/film/pack/unpack.glsl") as RDShaderFile).get_spirv())
			pipe = rd.compute_pipeline_create(sh)

	func leave() -> void:
		if rd:
			rd.free_rid(pipe)
			rd.free_rid(sh)
			rd.free()
			rd = null


static func unpack(name: String, parts: Array[PackedByteArray], dev: Card) -> PackedByteArray:
	var e: Dictionary = _list[name][2]
	if dev.rd == null:                                                         # no graphics card (tests that only reckon): small things still go by hand
		return _by_hand(e, parts[0])
	var r := PackedByteArray()
	var a := parts[0]
	for g: Array in e.go:                                                      # one after the other: how large the outcome is, what to do for it
		r = _run(dev, a, parts[1] if parts.size() > 1 else PackedByteArray([0, 0, 0, 0]), int(g[0]), g[1], e.get("head", []))
		a = r
	return r


## what unpack.glsl does with rows of numbers, slowly
static func _by_hand(e: Dictionary, a: PackedByteArray) -> PackedByteArray:
	var r := PackedByteArray()
	if int(e.go[0][0]) > 4000000 or e.has("webp"):
		push_error("film: this needs a graphics card")
		return r
	r.resize(int(e.go[0][0]))
	for i in e.get("head", []).size():
		r.encode_u32(i * 4, int(e.head[i]))
	for g: Array in e.go[0][1]:
		var n := int(g[1])
		var k := int(g[2])
		for s in n:
			var v := 0
			var d := 0
			for l in k:
				var i := int(g[5]) + s * k + l
				var z := 0
				for q in int(g[4]):
					z |= a[i + q * n * k] << (q * 8)
				var t := (z >> 1) ^ -(z & 1)
				if int(g[3]) == 0:
					v = z
				elif l == 0 or int(g[3]) == 1:
					v += t
				else:
					d += t
					v += d
				var o := int(g[6]) + s * int(g[7]) + l * int(g[8])
				match int(g[9]):
					0: r.encode_float(o * 4, float(g[12]) + float(g[13]) * (v & 0xffff))
					1: r.encode_u16(o * 2, v & 0xffff)
					2: r.encode_u32(o * 4, v & 0xffffffff)
					_: r[o] = v & 0xff
	return r


static func _run(dev: Card, a: PackedByteArray, also: PackedByteArray, size: int, go: Array, head: Array) -> PackedByteArray:
	var _rd := dev.rd
	var first := _buf(_rd, a)
	var more := _buf(_rd, also)
	var out := _rd.storage_buffer_create(ceili(size / 4.0) * 4)
	_rd.buffer_clear(out, 0, ceili(size / 4.0) * 4)
	if head.size() > 0:
		var h := PackedInt32Array(head).to_byte_array()
		_rd.buffer_update(out, 0, h.size(), h)
	var us: Array[RDUniform] = []
	for r: RID in [first, out, more]:
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = us.size()
		u.add_id(r)
		us.append(u)
	var s := _rd.uniform_set_create(us, dev.sh, 0)
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, dev.pipe)
	_rd.compute_list_bind_uniform_set(cl, s, 0)
	for g: Array in go:                                                        # sixteen numbers for the shader (the last four with a point), how many at once
		var push := PackedInt32Array(g.slice(0, 12)).to_byte_array()
		push.append_array(PackedFloat32Array(g.slice(12, 16)).to_byte_array())
		_rd.compute_list_set_push_constant(cl, push, 64)
		var n := ceili(int(g[16]) / 64.0)
		_rd.compute_list_dispatch(cl, mini(n, 4096), ceili(n / 4096.0), 1)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	var r := _rd.buffer_get_data(out, 0, size)
	for q: RID in [s, first, out, more]:
		_rd.free_rid(q)
	return r


static func _buf(_rd: RenderingDevice, b: PackedByteArray) -> RID:
	if b.size() % 4 != 0:
		b.resize((b.size() / 4 + 1) * 4)
	return _rd.storage_buffer_create(b.size(), b)


## when everything is loaded
static func done() -> void:
	FilmAhead.done()
	if _dev:
		_dev.leave()
		_dev = null
