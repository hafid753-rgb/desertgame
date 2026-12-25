class_name FilmSmoke
extends RefCounted
## The jinn are smoke. It comes from their limbs and from the strands that hang on them (live/film_jinn.gd, `smoke`); here the graphics card lets it go: for every picture
## one step of the air in a box round each of them (smoke/move.glsl), what comes through it of moon, meteors and sky (light.glsl), and the picture of it (draw.glsl), laid
## over the desert before the film's lens sees it.

const D := "res://game/film/smoke/"
const LIST := 40                      ## (as in smoke/smoke.glslinc)
const HEAD := 32                      ## so many times four numbers before the limbs begin
const PUFFS := 220
const DENSE := 42.0                   ## what a metre of it takes of the light, for a jinn of size one
const MOST := 6                       ## so many of them at once
const PARTS := ["a", "b", "lit", "most", "land", "one", "list"]

var rd: RenderingDevice
var land: FilmLand
var sh := {}
var pipe := {}
var tex := {}
var smooth: RID                       # reads what is in a box; beyond it there is nothing
var round_: RID                       # reads what repeats
var edge: RID
var near: RID
var sets := {}
var vols := {}                        # by the jinn's number: its pictures in space
var jobs: Array = []                  # who is there: {id, head, puffs, cells, cell, box, mid, steps}
var due := false                      # its time has not been let go by yet
var ready_ := false
var fine := 1.0                       ## how small its cells are (film_play.gd, FINE)
var _on := {}                         # (what the main thread knows: who has a box, and where that was)


func _init() -> void:
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_prepare)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		for v: Dictionary in vols.values():
			for k in PARTS:
				rd.free_rid(v[k])
		for r in sh.values() + tex.values() + [smooth, round_, edge, near]:
			if r is RID and r.is_valid():
				rd.free_rid(r)


func _samp(repeat: int, f := RenderingDevice.SAMPLER_FILTER_LINEAR) -> RID:
	var s := RDSamplerState.new()
	s.min_filter = f
	s.mag_filter = f
	s.repeat_u = repeat as RenderingDevice.SamplerRepeatMode
	s.repeat_v = s.repeat_u
	s.repeat_w = s.repeat_u
	s.border_color = RenderingDevice.SAMPLER_BORDER_COLOR_FLOAT_TRANSPARENT_BLACK
	return rd.sampler_create(s)


func _space(n: Vector3i) -> RID:
	var f := RDTextureFormat.new()
	f.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	f.width = n.x
	f.height = n.y
	f.depth = n.z
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var t := rd.texture_create(f, RDTextureView.new())
	rd.texture_clear(t, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return t


func _prepare() -> void:
	if rd == null:
		return
	for n in ["seed", "near", "move", "ground", "light", "most", "draw"]:
		var f: RDShaderFile = load(D + n + ".glsl")
		sh[n] = rd.shader_create_from_spirv(f.get_spirv())
		if not (sh[n] as RID).is_valid():
			push_error("film smoke: %s did not compile" % n)
			return
		pipe[n] = rd.compute_pipeline_create(sh[n])
	smooth = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_BORDER)
	round_ = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT)
	edge = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE)
	near = _samp(RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE, RenderingDevice.SAMPLER_FILTER_NEAREST)
	tex.curl = _space(Vector3i.ONE * 64)
	_run("seed", [_i(0, tex.curl)], Vector3i.ONE * 16)
	ready_ = true


func _u(type: int, at: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at
	for i: RID in ids:
		u.add_id(i)
	return u


func _b(at: int, id: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, at, [id])


func _t(at: int, id: RID, s: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, at, [s, id])


func _i(at: int, id: RID) -> RDUniform:
	return _u(RenderingDevice.UNIFORM_TYPE_IMAGE, at, [id])


func _run(n: String, us: Array, groups: Vector3i, push := PackedFloat32Array(), more := RID()) -> void:
	FilmClock.mark(rd, "smoke " + n)
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pipe[n])
	rd.compute_list_bind_uniform_set(cl, UniformSetCacheRD.get_cache(sh[n], 0, us), 0)
	if more.is_valid():
		rd.compute_list_bind_uniform_set(cl, more, 1)
	if push.size() > 0:
		rd.compute_list_set_push_constant(cl, push.to_byte_array(), push.size() * 4)
	for k in FilmClock.times():
		rd.compute_list_dispatch(cl, groups.x, groups.y, groups.z)
		if FilmClock.times() > 1:
			rd.compute_list_add_barrier(cl)
	rd.compute_list_end()


# ---------------------------------------------------------------- who is there
## all of them, as they are in this picture. dirs, cols: moon and meteors as they shine on him; near: a lamp by him in place of the second meteor; sky: nine
func feed(jinn: Array, dt: float, dirs: Array, cols: Array, wide: Array, by: Vector4, sky: PackedVector3Array, stirs: PackedFloat32Array) -> void:
	var list := []
	var now := {}
	for j: Node3D in jinn:
		var p: PackedFloat32Array = j.smoke()
		if p.is_empty() or list.size() >= MOST:
			continue
		var id: int = j.get_instance_id()
		var s: float = j.size
		var low: bool = j.low
		var n := Vector3i(96, 96, 56) if low else Vector3i(128, 128, 112) if s > 2.0 else Vector3i(96, 96, 80)
		n = Vector3i((Vector3(n) * fine / 8.0).round()) * 8
		var cell := (3.0 if low else 2.5) * s / n.x
		var mid: Vector3 = j._mid
		var box := Vector3(mid.x - n.x * cell * 0.5, mid.y - n.y * cell * 0.5, j._floor - 0.14 * s)
		box = (box / cell).floor() * cell
		var was: Dictionary = _on.get(id, {})
		var fresh: bool = was.is_empty() or was.cells != n or (was.box as Vector3).distance_to(box) > n.x * cell * 0.5
		now[id] = {"box": box, "cells": n}
		var h := PackedFloat32Array()
		h.resize(HEAD * 4)
		var put := func(i: int, v: Vector3, w: float) -> void:
			h[i * 4] = v.x
			h[i * 4 + 1] = v.y
			h[i * 4 + 2] = v.z
			h[i * 4 + 3] = w
		put.call(0, box, cell)
		put.call(1, Vector3(n), dt)
		put.call(2, Vector3(DENSE / s, s, j.torn), j.formed)
		put.call(3, j.wind, j.clock)
		var all := p + stirs
		var many := mini(all.size() / 16, PUFFS)
		put.call(4, mid, many)
		put.call(5, j._go, j.shock)
		put.call(6, j._hit, fmod(id * 0.6180339, 1.0))
		put.call(7, j.face_at(), j.ember)
		for i in 3:
			put.call(8 + i, dirs[i], 1.0 if (cols[i] as Vector3).length() > 1e-6 else 0.0)
			put.call(11 + i, cols[i], wide[i])
		put.call(14, Vector3(by.x, by.y, by.z), by.w)
		for i in 9:
			put.call(15 + i, sky[i], 0.0)
		put.call(24, Vector3.ZERO, 0.0)
		h[96] = j.thin
		h[97] = j._feet.x
		h[98] = j._feet.y
		h[99] = j._feet.z
		for i in 4:
			h[100 + i] = j.glow[i]
			h[104 + i] = j.glow_line[i]
		h[108] = j.glow_deep.x
		h[109] = j.glow_deep.y
		h[110] = j.glow_deep.z
		h[111] = 1.0 if j._falls > 0.0 or j._lies > 0.0 else 0.0
		h.append_array(all.slice(0, many * 16))
		list.append({"id": id, "by": h.to_byte_array(), "cells": n, "cell": cell, "box": box, "fresh": fresh, "mid": mid, "dt": dt, "steps": clampi(ceili(dt * 48.0 - 0.01), 1, 3)})
	_on = now
	RenderingServer.call_on_render_thread(func() -> void:
		jobs = list
		due = true)


# ---------------------------------------------------------------- on the render thread
func _volume(j: Dictionary) -> Dictionary:
	if vols.has(j.id) and vols[j.id].cells == j.cells:
		return vols[j.id]
	if vols.has(j.id):
		_free(vols[j.id])
	var n: Vector3i = j.cells
	var v := {"cells": n, "on": 0, "box": j.box, "empty": true, "a": _space(n), "b": _space(n), "lit": _space(n / 2), "most": _space(n / 8), "land": _space(Vector3i.ONE * 8), "one": rd.storage_buffer_create((HEAD + 4 * PUFFS) * 16),
		"list": rd.storage_buffer_create((n.x / 8) * (n.y / 8) * (n.z / 8) * LIST * 4)}
	vols[j.id] = v
	return v


func _free(v: Dictionary) -> void:
	for k in PARTS:
		rd.free_rid(v[k])


func _land_set() -> RID:
	var k := land.on if land else 0
	if not sets.has(k) or not rd.uniform_set_is_valid(sets[k]):
		sets[k] = land.bind(sh.ground, 1, k)
	return sets[k]


func _groups(n: Vector3i) -> Vector3i:
	return (n + Vector3i.ONE * 3) / 4


func _step(j: Dictionary) -> void:
	var v := _volume(j)
	rd.buffer_update(v.one, 0, (j.by as PackedByteArray).size(), j.by)
	var one := _b(0, v.one)
	var n: Vector3i = j.cells
	_run("near", [one, _b(1, v.list)], _groups(n / 8))
	var steps: int = j.steps
	var fresh: bool = j.fresh or v.empty
	for i in steps:
		var from: Vector3 = v.box if i == 0 and not fresh else j.box           # (where it stood in the last picture that was drawn: one may have been left out)
		var a: RID = v.a if v.on == 0 else v.b
		var b: RID = v.b if v.on == 0 else v.a
		_run("move", [one, _t(1, a, smooth), _i(2, b), _t(3, tex.curl, round_), _b(4, v.list)], _groups(n),
			PackedFloat32Array([from.x, from.y, from.z, float(j.dt) / steps, (i + 1.0) / steps, 1.0 if fresh and i == 0 else 0.0, 0.0, 0.0]))
		v.on = 1 - v.on
	v.box = j.box
	v.empty = false
	if land:
		_run("ground", [one, _i(1, v.land)], Vector3i.ONE * 2, PackedFloat32Array(), _land_set())
	_run("light", [one, _t(1, v.b if v.on == 1 else v.a, smooth), _i(2, v.lit), _t(3, v.land, edge)], _groups(n / 2))
	_run("most", [_t(0, v.b if v.on == 1 else v.a, smooth), _i(1, v.most)], _groups(n / 8))


## their smoke over this picture. -> how far off everything is now, and which way it goes
func over(look: FilmLook, b: RenderSceneBuffersRD, size: Vector2i, K: RDUniform, geo: RID, depth: RID, vel: RID) -> Array:
	if not ready_:
		return [depth, vel, geo]
	if due:
		due = false
		for id: int in vols.keys():
			if not jobs.any(func(j: Dictionary) -> bool: return j.id == id):
				_free(vols[id])
				vols.erase(id)
		for j: Dictionary in jobs:
			_step(j)
	var cam: Array = look._was
	var seen := []
	for j: Dictionary in jobs:
		var r := _where(j, cam, size)
		if r.has_area() and vols.has(j.id):
			seen.append([((j.mid as Vector3) - (cam[0] as Vector3)).length(), j, r])
	if seen.is_empty():
		return [depth, vel, geo]
	seen.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	var deep := look._made(b, "deep", size, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	var way := look._made(b, "way2", size)
	var with_ := look._made(b, "smoky", size)
	var by := look.looks_at - look.looked_at
	for i in range(-1, seen.size()):
		var j: Dictionary = seen[maxi(i, 0)][1]
		var r: Rect2i = seen[maxi(i, 0)][2] if i >= 0 else Rect2i(Vector2i.ZERO, size)
		var v: Dictionary = vols[j.id]
		for mode: float in ([0.0] if i < 0 else [1.0] if i == seen.size() - 1 else [1.0, 2.0]):
			_run("draw", [K, _b(1, v.one), _t(2, v.a if v.on == 0 else v.b, smooth), _t(3, v.lit, edge), _t(4, tex.curl, round_), _t(5, depth, near), _t(6, vel, near), _i(7, geo if mode > 1.5 else with_), _i(8, deep), _i(9, way), _t(10, v.most, near), _t(11, with_ if mode > 1.5 else geo, near)],
				Vector3i(ceili(r.size.x / 8.0), ceili(r.size.y / 8.0), 1), PackedFloat32Array([look.looks_at.x, look.looks_at.y, by.x, by.y, r.position.x, r.position.y, mode, look.turn_n]))
	return [deep, way, with_]


## the part of the picture its box covers
func _where(j: Dictionary, cam: Array, size: Vector2i) -> Rect2i:
	var back := (cam[2] as Vector3).cross(cam[3])
	var lo := Vector2(1e9, 1e9)
	var hi := -lo
	var before := 0
	for i in 8:
		var p: Vector3 = (j.box as Vector3) + Vector3(j.cells) * Vector3(i & 1, (i >> 1) & 1, i >> 2) * float(j.cell) - (cam[0] as Vector3)
		var z := -p.dot(back)
		if z < 0.08:
			before += 1
			continue
		var q := Vector2(p.dot(cam[2]), -p.dot(cam[3])) * (float(cam[1]) / z)
		lo = lo.min(q)
		hi = hi.max(q)
	if before == 8:
		return Rect2i()
	if before > 0:
		return Rect2i(Vector2i.ZERO, size)
	var a := Vector2i((lo + Vector2(size) * 0.5).floor()).clamp(Vector2i.ZERO, size)
	var e := Vector2i((hi + Vector2(size) * 0.5).ceil()).clamp(Vector2i.ZERO, size)
	return Rect2i(a, e - a)
