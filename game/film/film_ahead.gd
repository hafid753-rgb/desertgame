class_name FilmAhead
## What the scene will ask for is made ready beside the building of the desert, on cores that would stand idle: opened (Openers, several threads), unpacked on the
## graphics card (one thread with a card device of its own: RenderingServer.create_local_rendering_device() is made for that), and made into pictures (Makers).
## Whoever asks for a thing gets it from here, or waits for it. (A job nobody has begun with he does himself.)

const OPENERS := 3
const MAKERS := 3
enum {ASKED, BEGUN, DONE}

## what the scene asks for, in this order (twice: it is asked for twice) ...
const HIM := ["sky_sh.json", "brdf.json", "cloth.json", "cam_back.buf", "desert_near_0.tex", "desert_near_1.tex", "desert_near_2.tex", "desert_near_3.tex", "desert_far_0.tex",
	"desert_far_1.tex", "desert_far_2.tex", "desert_far_3.tex", "land.buf", "live/live.json", "live/bone_rest.buf", "live/strings.buf", "live/sword.buf", "boy/boy.json",
	"boy/boy.json", "boy/keys.buf", "boy/guides.buf", "boy/boxes.buf", "boy/bones.buf", "boy/sword.buf", "boy/head.buf", "boy/guides_s.buf", "sky_world.tex", "round.tex",
	"round_n.tex", "boy/head_open.buf", "boy/head_curve.buf", "live/shirt.buf", "boy/daraa.mesh", "daraa_slope.tex", "daraa_colour.tex", "daraa_metal.tex", "boy/hawli.mesh",
	"hawli_slope.tex", "hawli_colour.tex", "hawli_metal.tex", "boy/serwal.mesh", "serwal_slope.tex", "serwal_colour.tex", "serwal_metal.tex", "boy/body.mesh", "skin_lut.tex",
	"boy/skin_face.mesh", "skin_face.tex", "boy/skin_head.mesh", "skin_head.tex", "boy/hair.buf", "boy/hair_lobes.buf", "boy/sword_steel.bin", "marks.tex", "blade.tex",
	"boy/sword_brass.bin", "boy/sword_leather.bin", "boy/eyes.bin", "boy/eyes.tex", "boy/lash.hair", "boy/lash.tex", "boy/brow.hair", "boy/face_stars.buf", "boy/csr_start.buf",
	"boy/csr_i.buf", "boy/csr_w.buf", "boy/ring_start.buf", "boy/ring.buf", "boy/lift.buf", "boy/skin.buf", "boy/lids.buf", "boy/tris.buf", "boy/points.buf", "boy/near.buf",
	"boy/point_of.buf", "boy/head_i.buf", "boy/head_w.buf", "boy/hair_see.buf", "boy/hair_vol.bin", "live/links.buf", "live/bends.buf", "live/weave.buf", "live/quads.buf",
	"live/rest.buf", "live/skin.buf", "live/shape.buf", "live/shape_tris.buf", "live/drawn.buf", "live/wound.buf", "live/leash.buf", "live/hair_rest.buf", "live/lines.buf",
	"live/jobs.buf", "live/odd.buf", "live/odd_at.buf", "live/skull.buf", "stars.buf", "stars_face.buf", "ev_curve.buf", "noise.buf", "sparks.buf", "mica.buf", "pour.buf",
	"chart.buf", "wind_n.tex", "grain.tex", "sky.rgbe", "live/gait.json"]
## ... and for the film's first shot
const FACE := ["early/early.json", "early/keys.buf", "early/guides.buf", "early/boxes.buf", "early/bones.buf", "early/sword.buf", "early/head.buf", "early/guides_s.buf", "early/frames.buf",
	"early/light.buf", "early/open.buf", "face/face.json", "face/frames.buf", "face/stars.buf", "boy/boy.json", "face/face_colour.webp", "face/face_gloss.webp",
	"face/face_slope.webp", "face/face.mesh", "face/head_colour.webp", "face/head_gloss.webp", "face/head_slope.webp", "face/head.mesh", "face/iris.webp", "face/sclera.webp",
	"face/eyelight.tex", "face/flesh.mesh", "face/mean.buf", "face/shape.buf", "face/near.buf", "face/ref.buf", "face/light.buf", "face/open.buf", "sky_face.rgbe"]


## the pictures among them, his hair, and what grows: made beside, too
static func jobs(face: bool, strands: int) -> Array:
	var r := []
	for p: String in HIM + (FACE if face else []):
		if p.ends_with(".tex") and p not in RAW:
			var mips := not PLAIN.any(func(q: String) -> bool: return p.contains(q))
			var path := FilmData.DIR + p
			if not r.any(func(j: Array) -> bool: return j[0] == FilmMesh.name_of(path, mips)):
				r.append([FilmMesh.name_of(path, mips), FilmMesh.image.bind(path, mips)])
		elif p.ends_with(".webp"):
			var n := p.get_file().trim_suffix(".webp")
			r.append([n, FilmFace.opened.bind(n, n.ends_with("gloss") or n.ends_with("slope"))])
		elif p == "boy/hair.buf":
			r.append(["hair %d" % strands, FilmBoy.hair_rows.bind(strands)])
	return r


const RAW := ["wind_n.tex", "grain.tex"]       ## (these go to the card as they are)
const PLAIN := ["desert_", "round_n", "eyes", "lash", "skin_lut", "eyelight"]      ## no smaller copies are wanted of these


static var _door := Mutex.new()
static var _threads: Array[Thread] = []
static var _paths: Array[String] = []          ## of the packs, in the order they will be wanted
static var _state := {}                        ## path -> ASKED ...
static var _parts := {}                        ## path -> what an opener has made of it
static var _opened := {}                       ## path -> true: an opener has it, or had it
static var _bytes := {}                        ## path -> the finished numbers
static var _uses := {}                         ## path -> how often it will be asked for
static var _jobs: Array[Array] = []            ## [name, what makes it]
static var _job_state := {}
static var _made := {}
static var _stop := false
static var waited := 0                         ## (tests) microseconds others have stood waiting here


## paths: of the packs (FilmData); jobs: [name, Callable]. A job may ask FilmData for numbers
static func begin(paths: Array, work: Array) -> void:
	if not _threads.is_empty() or OS.get_processor_count() < 2:
		return
	FilmData.look()
	_stop = false
	for p: String in paths:
		if not FilmData.packed(p):
			continue
		if not _state.has(p):
			_state[p] = ASKED
			_paths.append(p)
		_uses[p] = int(_uses.get(p, 0)) + 1
	for j: Array in work:
		if not _job_state.has(j[0]):
			_job_state[j[0]] = ASKED
			_jobs.append(j)
	for i in OPENERS:
		_start(_open)
	_start(_card)
	for i in MAKERS:
		_start(_make)


static func _start(what: Callable) -> void:
	var t := Thread.new()
	if t.start(what) == OK:
		_threads.append(t)


static func _open() -> void:
	for p in _paths:
		_door.lock()
		var mine: bool = not _stop and not _opened.has(p) and _state.get(p, -1) == ASKED
		if mine:
			_opened[p] = true
			_state[p] = BEGUN
		_door.unlock()
		if mine:
			var q := FilmData.open(p)
			_door.lock()
			if FilmData.plain(p):
				_bytes[p] = q[0]
				_state[p] = DONE
			else:
				_parts[p] = q
			_door.unlock()


static func _card() -> void:
	var dev: FilmData.Card = null
	for p in _paths:
		if FilmData.plain(p):
			continue
		var q: Array[PackedByteArray] = []
		while true:
			_door.lock()
			var gone := _stop
			var there: bool = _parts.has(p)
			if there:
				q = _parts[p]
				_parts.erase(p)
			_door.unlock()
			if there or gone:
				break
			OS.delay_usec(200)
		if q.is_empty():
			continue
		if dev == null:
			dev = FilmData.Card.new()
		var r := FilmData.unpack(p, q, dev)
		_door.lock()
		_bytes[p] = r
		_state[p] = DONE
		_door.unlock()
	if dev:
		dev.leave()


static func _make() -> void:
	for j: Array in _jobs:
		_door.lock()
		var mine: bool = not _stop and _job_state.get(j[0], -1) == ASKED
		if mine:
			_job_state[j[0]] = BEGUN
		_door.unlock()
		if mine:
			var r: Variant = (j[1] as Callable).call()
			_door.lock()
			_made[j[0]] = r
			_job_state[j[0]] = DONE
			_door.unlock()


## the numbers of a pack, or null: nobody makes them here
static func numbers(p: String) -> Variant:
	var t := 0
	while true:
		_door.lock()
		var s: int = _state.get(p, -1)
		var r: Variant = null
		if s == DONE:
			r = _bytes[p]
			_uses[p] -= 1
			if _uses[p] <= 0:
				_bytes.erase(p)
				_state.erase(p)
		_door.unlock()
		if s == DONE or s == -1 or _stop:
			if t:
				waited += Time.get_ticks_usec() - t
			return r
		if t == 0:
			t = Time.get_ticks_usec()
		OS.delay_usec(100)
	return null


## what a job has made; `else_`: makes it here and now, if no job was given out for it or none has begun with it
static func made(name: String, else_: Callable) -> Variant:
	var t := 0
	while true:
		_door.lock()
		var s: int = _job_state.get(name, -1)
		var r: Variant = null
		if s == ASKED or s == DONE:
			r = _made.get(name)
			_made.erase(name)
			_job_state.erase(name)
		_door.unlock()
		if s == DONE:
			if t:
				waited += Time.get_ticks_usec() - t
			return r
		if s != BEGUN or _stop:
			break
		if t == 0:
			t = Time.get_ticks_usec()
		OS.delay_usec(100)
	return else_.call()


## when everything has been fetched, or the scene goes
static func done() -> void:
	_door.lock()
	_stop = true
	_door.unlock()
	for t in _threads:
		t.wait_to_finish()
	_threads.clear()
	for d: Dictionary in [_state, _parts, _opened, _bytes, _uses, _job_state, _made]:
		d.clear()
	_paths.clear()
	_jobs.clear()
