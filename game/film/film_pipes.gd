class_name FilmPipes
## The programs of the scene that run on the graphics card. Its compiler takes a while over each of them the first time (Apple's above all), so all of them are
## handed to it at once when the game starts, on every core, while the desert is being built; whoever needs one waits for that one only.

const H := "res://game/film/"
const FACE := ["face/face"]
const LOOK := ["keep", "blur", "lens", "air", "pool", "join", "disc", "print", "grain"]                      ## (sparks, freckle and cut are drawn: film_look.gd)
const SMOKE := ["seed", "near", "move", "ground", "light", "most", "draw"]
const CLOTH := 17                                                                                              ## so many kinds of steps the cloth has (WHAT in live/cloth.glsl)
const LINES := 4                                                                                               ## ... and its lines (WAY in live/lines.glsl)
static var _shaders := {}                                                                                      ## "land/make place" -> shader
static var _pipes := {}                                                                                        ## the same and its number -> [pipeline, who is at work on it (-1: nobody any more)]


## everything the game needs. place: it plays in the journey's desert, not in the film's
static func begin(place: bool) -> void:
	if RenderingServer.get_rendering_device() == null:
		return
	var all: Array = ([["land/make", "place"], ["land/make", "wide"]] if place else [["land/make", "film"]]) + [["land/around"], ["live/skin"], ["live/curls"], ["live/piece"]]
	for n: String in FilmBoy.STEPS:
		all.append(["boy/" + n])
	for n: String in LOOK:
		all.append(["look/" + n])
	for n: String in SMOKE:
		all.append(["smoke/" + n])
	for n: String in FACE:
		all.append([n])
	for i in CLOTH:
		all.append(["live/cloth", "", i])
	for i in LINES:
		all.append(["live/lines", "", i])
	for q: Array in all:
		var version: String = q[1] if q.size() > 1 else ""
		var number: int = q[2] if q.size() > 2 else -1
		var s := shader(q[0], version)
		if s.is_valid():
			var e: Array = [RID(), -1]
			_pipes[_key(q[0], version, number)] = e
			e[1] = WorkerThreadPool.add_task(func() -> void: e[0] = _make(s, number), true, q[0])


static func shader(name: String, version := "") -> RID:
	var k := _key(name, version, -1)
	if not _shaders.has(k):
		_shaders[k] = RenderingServer.get_rendering_device().shader_create_from_spirv((load(H + name + ".glsl") as RDShaderFile).get_spirv(version), name)
		if not (_shaders[k] as RID).is_valid():
			push_error("film: %s did not compile" % k)
	return _shaders[k]


## number: what its one constant is set to (-1: it has none)
static func pipe(name: String, version := "", number := -1) -> RID:
	var k := _key(name, version, number)
	if not _pipes.has(k):
		_pipes[k] = [_make(shader(name, version), number), -1]
	var e: Array = _pipes[k]
	if e[1] != -1:
		WorkerThreadPool.wait_for_task_completion(e[1])
		e[1] = -1
	return e[0]


## how many are still being worked on
static func left() -> int:
	var n := 0
	for k: String in _pipes:
		if _pipes[k][1] != -1 and not WorkerThreadPool.is_task_completed(_pipes[k][1]):
			n += 1
	return n


static func _key(name: String, version: String, number: int) -> String:
	return "%s %s %d" % [name, version, number]


static func _make(s: RID, number: int) -> RID:
	var c: Array[RDPipelineSpecializationConstant] = []
	if number >= 0:
		var q := RDPipelineSpecializationConstant.new()
		q.constant_id = 0
		q.value = number
		c.append(q)
	return RenderingServer.get_rendering_device().compute_pipeline_create(s, c)
