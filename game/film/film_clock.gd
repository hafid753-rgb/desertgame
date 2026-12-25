class_name FilmClock
## How long each part of a picture takes on the graphics card, for finding out what is worth making cheaper: FILM_CLOCK=1 in the environment.
## (Not every card tells: with Apple's Metal all of them are nought. There tests/timed.gd finds out: it has a part done several times over.)

static var on := OS.has_environment("FILM_CLOCK")
static var sums := {}
static var order: Array[String] = []
static var pictures := 0
static var _last := -1
static var asked := false            ## somebody wants to know what the parts are called
static var names: Array[String] = []
static var again := {}               ## tests: this part is done so many times more
static var at := ""                  ## the part under way


static func mark(rd: RenderingDevice, what: String) -> void:
	at = what
	if asked and what not in names:
		names.append(what)
	if on:
		rd.capture_timestamp("film " + what)


## how many times the part under way is to be done
static func times() -> int:
	return 1 if again.is_empty() else 1 + int(again.get(at, 0))


## once a picture, on the render thread
static func collect(rd: RenderingDevice) -> void:
	if not on or rd.get_captured_timestamps_frame() == _last:
		return
	_last = rd.get_captured_timestamps_frame()
	var n := rd.get_captured_timestamps_count()
	for i in n - 1:
		var q := rd.get_captured_timestamp_name(i)
		if not sums.has(q):
			order.append(q)
		sums[q] = sums.get(q, 0.0) + (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1e6
	pictures += 1


## tests (stages=1): how far the scene has got since the program began, how long this step took, and what is in memory after it
static var stages := false
static var share := 0.0              ## of all that is to be done before one can play; how much is done after which step:
const PARTS := {"the engine runs, the scene is read": 0.08, "place built": 0.18, "place measured": 0.26, "scene built": 0.42, "place shown in it": 0.52, "player, journey, fire": 0.66, "his face": 0.76,
	"sounds": 0.77, "the desert is drawn up": 0.86, "all is ready": 0.96}
static var _t := 0
static func stage(what: String) -> void:
	share = PARTS.get(what, share)
	if not stages:
		return
	var now := Time.get_ticks_usec()
	var rd := RenderingServer.get_rendering_device()
	var mb := func(i: RenderingDevice.MemoryType) -> float: return rd.get_memory_usage(i) / 1048576.0 if rd else 0.0
	print("STAGE %7.2f s  +%6.2f s  memory %5.0f MB, graphics %5.0f MB (pictures %.0f, buffers %.0f)  %s" % [now / 1e6, (now - _t) / 1e6, OS.get_static_memory_usage() / 1048576.0,
		mb.call(RenderingDevice.MEMORY_TOTAL), mb.call(RenderingDevice.MEMORY_TEXTURES), mb.call(RenderingDevice.MEMORY_BUFFERS), what])
	_t = now


static func tell() -> void:
	if on:
		for q in order:
			print("%10.2f ms  %s" % [sums[q] / maxi(pictures, 1), q])


static func forget() -> void:
	sums.clear()
	order.clear()
	pictures = 0
