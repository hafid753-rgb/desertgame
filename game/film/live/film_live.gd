class_name FilmLive
extends RefCounted
## What moves by itself on him: robe, scarf and hair, worked out on the graphics card in small steps, over the pose that `rig` holds.
## `share` 1: he is seen so; 0: he is seen as the film recorded him, and the cloth here only keeps up with that, ready to go on by itself.
## FilmBoy calls plan() once a picture and hands what it returns to upload() and record() when the card is ready.

const DIR := "res://game/film/data/live/"
const RATE := 720.0                  ## small steps a second, as the film had them
const SLOWEST := 36                  ## most of them for one picture (below 20 pictures a second the cloth falls behind)
enum {WIND, AHEAD, THREADS, SPANS, BEND, EMPTY, SORT, PAIRS, TOUCH, LIE, LOOK, FACE, DRAW, COLLAR, TAKE, SHIFT, REST}

static var rate := 720.0             ## small steps a second here (what depends on them is worked out for it)
static var rounds := 1               ## how often a line's threads are pulled in one of them
static var by_line := true           ## pull the threads line by line (lines.glsl: quick); false: group by group (cloth.glsl alone, as it was first; tests compare the two)

var rig: FilmRig
var land: FilmLand
var man: Dictionary
var share := 1.0
var wind := Vector3.ZERO             ## metres a second, film axes
var gauze := 0.0                     ## the breeze that carries the scarf's loose end
var clock := 0.0
var drag := 0.12
var from := ""                       ## start from this file at the next picture
var leashed := 1.0                   ## collar and scarf cannot slip off him (tests: 0)
var looks := 0                       ## how many eighths of the cloth look for him afresh in a picture; 0: as many as the time that passed asks for
var base := Vector3.ZERO             ## middle of the cloth's own world (so that numbers stay small wherever he walks)
var steps := 0                       ## how many small steps the last picture took

var rd: RenderingDevice
var sh := {}
var pipe := []
var line_pipe := []
var skin_pipe: RID
var curl_pipe: RID
var buf := {}
var sets := {}
var _left := 0.0
var _count := 0
var _turn := 0
var _was := 0.0
var _root := Vector3.INF
var _go := Vector3.ZERO
var _past := 0.0                    # how fast the air goes past him, as his scarf feels it
var _adv := [0.0, 0.0, 0.0]          # how far the wind has carried its own eddies
var _hair_ph := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _hx := Transform3D()
var _hv := Vector3.ZERO
var _ha := Vector3.ZERO
var _hw := Vector3.ZERO
var _hal := Vector3.ZERO
var _new := true


func _init(r: FilmRig, l: FilmLand) -> void:
	rig = r
	land = l
	man = r.man


static func bytes(n: String) -> PackedByteArray:
	return FilmData.bytes(DIR + n + ".buf")


## on the render thread, once FilmBoy's own buffers are there
func prepare(boy: FilmBoy) -> bool:
	rd = boy.rd
	for n in ["skin", "cloth", "curls", "lines"]:
		var f: RDShaderFile = load("res://game/film/live/%s.glsl" % n)
		sh[n] = rd.shader_create_from_spirv(f.get_spirv())
		if not (sh[n] as RID).is_valid():
			push_error("film live: %s did not compile" % n)
			return false
	for w in 17 + 4:
		var c := RDPipelineSpecializationConstant.new()
		c.constant_id = 0
		c.value = w if w < 17 else w - 17
		if w < 17:
			pipe.append(rd.compute_pipeline_create(sh.cloth, [c]))
		else:
			line_pipe.append(rd.compute_pipeline_create(sh.lines, [c]))
	skin_pipe = rd.compute_pipeline_create(sh.skin)
	curl_pipe = rd.compute_pipeline_create(sh.curls)
	for n in ["links", "bends", "weave", "quads", "rest", "skin", "shape", "shape_tris", "drawn", "wound", "leash", "hair_rest", "lines", "jobs", "odd", "odd_at"]:
		var b := bytes(n)
		buf[n] = rd.storage_buffer_create(b.size(), b)
	var np := int(man.points)
	var ns := int(man.shape)
	var hb: int = int(man.hair.locks) * int(man.hair.bits)
	for q: Array in [["x", np * 16], ["q", np * 16], ["t", np * 16], ["d", np * 16], ["a", np * 32], ["cells", (65536 + np) * 4], ["near", np * 120], ["shape_now", ns * 64], ["now", 32 * 16], ["bones", rig.names.size() * 48], ["hair", hb * 32], ["hair_now", 18 * 16]]:
		var z := PackedByteArray()
		z.resize(q[1])
		buf[q[0]] = rd.storage_buffer_create(q[1], z)
	const B := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	sets.skin = rd.uniform_set_create([FilmLand.uni(B, 0, [buf.skin]), FilmLand.uni(B, 1, [buf.bones]), FilmLand.uni(B, 2, [buf.shape_now]), FilmLand.uni(B, 3, [boy.buf.coarse])], sh.skin, 0)
	var all := []
	for q: RID in [buf.x, buf.q, buf.t, buf.d, buf.a, buf.links, buf.bends, buf.weave, buf.quads, buf.rest, buf.cells, buf.near, buf.shape_now, buf.shape, buf.shape_tris, buf.now, boy.buf.coarse, buf.drawn, buf.wound, buf.leash, buf.odd_at, buf.odd]:
		all.append(FilmLand.uni(B, all.size(), [q]))
	sets.cloth = rd.uniform_set_create(all, sh.cloth, 0)
	all = []
	for q: RID in [buf.x, buf.q, buf.t, buf.d, buf.a, buf.weave, buf.quads, buf.rest, buf.now, buf.lines, buf.jobs]:
		all.append(FilmLand.uni(B, all.size(), [q]))
	sets.lines = rd.uniform_set_create(all, sh.lines, 0)
	for k in 2:
		sets["land%d" % k] = land.bind(sh.cloth, 1, k)
	var h: Dictionary = man.hair
	var f := RDTextureFormat.new()
	f.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	f.width = int(h.skull[0])
	f.height = int(h.skull[1])
	f.depth = int(h.skull[2])
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	buf.skull = rd.texture_create(f, RDTextureView.new(), [bytes("skull")])
	for k in 2:
		sets["curls%d" % k] = rd.uniform_set_create([FilmLand.uni(B, 0, [buf.hair_rest]), FilmLand.uni(B, 1, [buf.hair]), FilmLand.uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 2, [boy.img["lean%d" % k]]), FilmLand.uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [boy.edge_, buf.skull]), FilmLand.uni(B, 4, [buf.hair_now]), FilmLand.uni(B, 5, [boy.buf.leans])], sh.curls, 0)
	return true


## the numbers of this picture, dt seconds after the last one. The rig must hold the pose.
func plan(dt: float) -> Dictionary:
	var p := {"dt": dt, "share": share, "start": PackedFloat32Array(), "bones": rig.rows(), "switch": share > 0.0 and _was <= 0.0, "land": land.on}
	_was = share
	_turn += 1
	p.turn = _turn
	var root := rig.X[rig.ix.root]
	var go := (root - _root) / dt if dt > 0.0 and _root != Vector3.INF and from == "" else Vector3.ZERO
	_root = root
	_go = _go.lerp(go, 1.0 - exp(-dt / 0.05)) if dt > 0.0 else _go
	_past = lerpf(_past, minf((wind - Vector3(go.x, go.y, 0.38 * go.z)).length(), 9.0), 1.0 - exp(-dt / 0.15)) if _past > 0.0 else wind.length()
	var pace := clampf(_past / 4.5, 1.0, 2.0)
	clock += dt * pace
	var shift := Vector3.ZERO
	if (root - base).abs()[(root - base).abs().max_axis_index()] > 1.5:
		shift = root.round() - base
	if from != "":
		base += shift
		shift = Vector3.ZERO
		p.start = bytes(from).to_float32_array()
		p.moved = rig.moved
		p.turned = rig.turned
		p.about = rig.about
		from = ""
		_new = true
	base += shift
	_left += dt * rate if share > 0.0 else 0.0
	var n := mini(int(_left + 1e-3), roundi(SLOWEST * rate / RATE))
	_left = maxf(minf(_left - n, 1.0), 0.0)
	steps = n
	p.steps = n
	p.first = _new
	p.count = _count
	_count += n
	_new = false
	var W := PackedFloat32Array([base.x, base.y, base.z, share, wind.x, wind.y, wind.z, 0.55, gauze, man.wrap, man.tail, man.width, drag, 7.0, clock - dt * pace, man.shape, 0.55, 0.45, 0.8, 0.22])
	var nk := rig.X[rig.ix.neck02] + Vector3(0, 0, -0.05) - base
	W.append_array([nk.x, nk.y, nk.z, leashed, shift.x, shift.y, shift.z, pace])
	W.append_array([man.weave[0], man.weave[1], man.weave[2], man.weave[3], man.shape_at[0], man.shape_at[1], man.shape_at[2], man.shape_at[3]])
	var spare := [_past, _go.x, _go.y, _go.z]
	var im := 0
	for m: Array in man.modes:
		var ph: float = m[3] + m[0] * (base.x - _adv[0]) + m[1] * (base.y - _adv[1]) + m[2] * (base.z - _adv[2])
		W.append_array([m[0], m[1], m[2], fposmod(ph, TAU), m[4], m[5], m[6], spare[im] if im < 4 else 0.0])
		im += 1
	p.now = W
	p.shifted = shift != Vector3.ZERO
	for i in 3:
		_adv[i] += wind[i] * n / rate * 0.62
	p.hair = _hair(dt)
	return p


## what pulls at his hair, in the head's own axes and centimetres
func _hair(dt: float) -> PackedFloat32Array:
	var h: int = rig.ix.head
	var t := Transform3D(rig.D[h], rig.X[h])
	var d := maxf(dt, 1e-3)
	if _hx == Transform3D():
		_hx = t
	var v := (t.origin - _hx.origin) / d
	var w := FilmRig.log_(t.basis * _hx.basis.transposed()) / d
	var k := 1.0 - exp(-dt / 0.045)
	_ha = _ha.lerp(((v - _hv) / d).limit_length(40.0), k)
	_hal = _hal.lerp(((w - _hw) / d).limit_length(200.0), k)
	_hv = v
	_hw = w
	_hx = t
	var ax := [t.basis.x, t.basis.z, -t.basis.y]
	var to := func(q: Vector3) -> Vector3: return Vector3(q.dot(ax[0]), q.dot(ax[1]), q.dot(ax[2]))
	var sp := wind.length()
	var g: Vector3 = (to.call(Vector3(0, 0, -981.0)) + Vector3(0, 981.0, 0)) * 0.55 - to.call(_ha * 100.0) * 0.8
	var b: Vector3 = to.call(wind / maxf(sp, 1e-6))
	var o: Vector3 = to.call(w)
	var a: Vector3 = to.call(_hal)
	var m: Dictionary = man.hair
	var r := PackedFloat32Array([g.x, g.y, g.z, 0, b.x, b.y, b.z, 78.0 * sp, o.x, o.y, o.z, 0, a.x, a.y, a.z, 0, m.lo[0], m.lo[1], m.lo[2], 0, m.size[0], m.size[1], m.size[2], 0])
	for i in 6:
		var q: Array = m.waves[i]
		_hair_ph[i] = fposmod(_hair_ph[i] - dt * sp * 12.1 * Vector3(q[0], q[1], q[2]).length(), TAU)
		r.append_array([q[0], q[1], q[2], q[3] + _hair_ph[i], q[4], q[5], q[6], 0])
	return r


# ---------------------------------------------------------------- on the graphics card
func upload(p: Dictionary) -> void:
	for q: Array in [["bones", p.bones], ["now", p.now], ["hair_now", p.hair]]:
		var b: PackedByteArray = (q[1] as PackedFloat32Array).to_byte_array()
		rd.buffer_update(buf[q[0]], 0, b.size(), b)
	var s: PackedFloat32Array = p.start
	if s.size() > 0:
		var np := int(man.points)
		var rest := bytes("rest").to_float32_array()
		var x := PackedFloat32Array()
		var t := PackedFloat32Array()
		x.resize(np * 4)
		t.resize(np * 4)
		for i in np:
			var at := Vector2(s[i * 6] + p.moved.x, s[i * 6 + 1] + p.moved.y)
			var go := Vector2(s[i * 6 + 3], s[i * 6 + 4])
			if p.turned != 0.0:
				at = p.about + (at - p.about).rotated(p.turned)
				go = go.rotated(p.turned)
			x[i * 4] = at.x - p.now[0]
			x[i * 4 + 1] = at.y - p.now[1]
			x[i * 4 + 2] = s[i * 6 + 2] + p.moved.z - p.now[2]
			x[i * 4 + 3] = rest[i * 4 + 3]
			t[i * 4] = go.x
			t[i * 4 + 1] = go.y
			t[i * 4 + 2] = s[i * 6 + 5]
		rd.buffer_update(buf.x, 0, np * 16, x.to_byte_array())
		rd.buffer_update(buf.t, 0, np * 16, t.to_byte_array())


func _push(cl: int, first: int, count: int, a: float, b: float, since: float, dt: float, turn: int) -> void:
	var u := PackedInt32Array([first, count]).to_byte_array()
	u.append_array(PackedFloat32Array([a, b, since, dt, rate * rate / (RATE * RATE)]).to_byte_array())
	u.append_array(PackedInt32Array([turn]).to_byte_array())
	rd.compute_list_set_push_constant(cl, u, 32)
	rd.compute_list_dispatch(cl, ceili(count / 64.0), 1, 1)
	rd.compute_list_add_barrier(cl)


func _do(cl: int, what: int, first: int, count: int, a := 0.0, b := 1.0, since := 0.0, dt := 1.0 / rate, turn := 0) -> void:
	rd.compute_list_bind_compute_pipeline(cl, pipe[what])
	_push(cl, first, count, a, b, since, dt, turn)


## robe, scarf, trousers and skin (before anything smooth is made of them)
func record(cl: int, p: Dictionary) -> void:
	var np := int(man.points)
	var ns := int(man.shape)
	var nd := int(man.drawn)
	for k in 2 if p.first else 1:
		rd.compute_list_bind_compute_pipeline(cl, skin_pipe)
		rd.compute_list_bind_uniform_set(cl, sets.skin, 0)
		var u := PackedInt32Array([man.body, man.serwal, ns, nd]).to_byte_array()
		u.append_array(PackedFloat32Array([p.now[0], p.now[1], p.now[2], p.share]).to_byte_array())
		rd.compute_list_set_push_constant(cl, u, 32)
		rd.compute_list_dispatch(cl, ceili((int(man.body) + int(man.serwal) + ns) / 64.0), 1, 1)
		rd.compute_list_add_barrier(cl)
		rd.compute_list_bind_compute_pipeline(cl, pipe[FACE])
		rd.compute_list_bind_uniform_set(cl, sets.cloth, 0)
		rd.compute_list_bind_uniform_set(cl, sets["land%d" % p.land], 1)
		if p.shifted and k == 0:
			_shift(cl, np, ns)
		_do(cl, FACE, 0, ns)
	if p.share <= 0.0:
		_do(cl, TAKE, 0, nd, 0.0, 1.0, 0.0, p.dt, 0 if p.first else 1)
		return
	for k in 8 if p.first or p.switch else (looks if looks > 0 else clampi(ceili(p.dt * 48.0 - 0.01), 1, 8)):          # (all of it within a sixth of a second, however slowly the pictures come)
		_do(cl, LOOK, np, ceili(np / 8.0), 0.0, 1.0, 0.0, 0.0, p.turn + k)
	var n: int = p.steps * FilmClock.times()
	var blows := maxi(roundi(3.0 * rate / RATE), 1)                                      # (the wind every 240th of a second, who touches whom every 144th)
	var meets := maxi(roundi(5.0 * rate / RATE), 1)
	for s in n:
		var c: int = p.count + s
		var a := float(s) / n
		var b := float(s + 1) / n
		var t := s / rate
		if by_line:
			rd.compute_list_bind_uniform_set(cl, sets.lines, 0)
			for w in 4:
				_lines(cl, w, 1 if w == 0 and (c % blows == 0 or s == 0) else 0, t)
			rd.compute_list_bind_uniform_set(cl, sets.cloth, 0)
			rd.compute_list_bind_uniform_set(cl, sets["land%d" % p.land], 1)
			if c % meets == 0 or s == 0:
				_do(cl, EMPTY, 0, 65536)
				_do(cl, SORT, 0, np)
				_do(cl, PAIRS, 0, np)
			_do(cl, REST, 0, np, a, b, 0.0, 1.0 / rate, int(man.odd))
			continue
		if c % blows == 0 or s == 0:
			_do(cl, WIND, 0, np, a, b, t)
		_do(cl, AHEAD, 0, np, a, b, t)
		_groups(cl, SPANS, man.spans)
		_groups(cl, BEND, man.bends)
		_groups(cl, THREADS, man.links)
		_groups(cl, THREADS, man.stitches)
		if c % meets == 0 or s == 0:
			_do(cl, EMPTY, 0, 65536)
			_do(cl, SORT, 0, np)
			_do(cl, PAIRS, 0, np)
		_do(cl, TOUCH, 0, np, a, b)
		_do(cl, LIE, 0, np, a, b)
	_do(cl, DRAW, 0, nd)
	_do(cl, COLLAR, 0, nd, 0.0, 1.0, 0.0, 0.0, int(man.wound))


func _groups(cl: int, what: int, g: Array) -> void:
	rd.compute_list_bind_compute_pipeline(cl, pipe[what])
	for i in g.size() - 1:
		_push(cl, int(g[i]), int(g[i + 1]) - int(g[i]), 0.0, 1.0, 0.0, 1.0 / rate, 0)


func _lines(cl: int, way: int, blows: int, since: float) -> void:
	rd.compute_list_bind_compute_pipeline(cl, line_pipe[way])
	var u := PackedInt32Array([int(man.ways[way * 2]), blows]).to_byte_array()
	u.append_array(PackedFloat32Array([since, 1.0 / rate, rate * rate / (RATE * RATE)]).to_byte_array())
	u.append_array(PackedInt32Array([rounds if way < 2 else 1, 0, 0]).to_byte_array())
	rd.compute_list_set_push_constant(cl, u, 32)
	rd.compute_list_dispatch(cl, int(man.ways[way * 2 + 1]), 1, 1)
	rd.compute_list_add_barrier(cl)


func _shift(cl: int, np: int, ns: int) -> void:              # (the shape has just been hung in the new world: only what it was before has to move)
	_do(cl, SHIFT, 0, maxi(np, ns), 0.0, 1.0, 0.0, 0.0, np)


## tests: how far collar and coil are from where they lie on him: middle, farthest (metres), and how many are beyond their limit
func slipped() -> Vector3:
	var x := rd.buffer_get_data(buf.x).to_float32_array()
	var s := rd.buffer_get_data(buf.shape_now).to_float32_array()
	var l := bytes("leash")
	var li := l.to_int32_array()
	var lf := l.to_float32_array()
	var ns := int(man.shape)
	var d := PackedFloat32Array()
	var over := 0
	for i in int(man.points):
		if lf[i * 2 + 1] > 0.0:
			var k := (li[i * 2] + ns) * 4
			var q := Vector3(x[i * 4] - s[k], x[i * 4 + 1] - s[k + 1], x[i * 4 + 2] - s[k + 2]).length()
			d.append(q)
			over += int(q > lf[i * 2 + 1] + 0.004)
	d.sort()
	return Vector3(d[d.size() / 2], d[-1], over)


## his hair, into the picture the strands read
func hair(cl: int, p: Dictionary, par: int) -> void:
	var m: Dictionary = man.hair
	var subs := maxi(1, roundi(p.dt * 96.0))
	rd.compute_list_bind_compute_pipeline(cl, curl_pipe)
	rd.compute_list_bind_uniform_set(cl, sets["curls%d" % par], 0)
	var u := PackedInt32Array([m.locks, m.bits, subs]).to_byte_array()
	u.append_array(PackedFloat32Array([p.dt / subs, 1.0 if p.first else 2.0 if p.share <= 0.0 else 0.0, p.share, 0, 0]).to_byte_array())
	rd.compute_list_set_push_constant(cl, u, 32)
	rd.compute_list_dispatch(cl, ceili(int(m.locks) / 64.0), 1, 1)
	rd.compute_list_add_barrier(cl)
