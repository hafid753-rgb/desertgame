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


static func tell() -> void:
	if on:
		for q in order:
			print("%10.2f ms  %s" % [sums[q] / maxi(pictures, 1), q])


static func forget() -> void:
	sums.clear()
	order.clear()
	pictures = 0
