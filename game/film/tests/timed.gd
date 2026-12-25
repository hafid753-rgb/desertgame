extends RefCounted
## What each part of a picture costs on a graphics card that tells no times (Apple's Metal tells none): one part is done several times over for a while, and
## what the pictures then take longer is what it costs. Then one thing after the other is left out of the desert, and at last every fineness is tried.
## In the scene played by itself:  timed=FROM[,PICTURES[,TIMES[,PART+PART...]]]  seconds of the story from which on; pictures for each part; how many times
## more; only parts with these words in their names

var play: Control
var from := 4.0
var many := 40
var more := 4
var only: PackedStringArray = []
var jobs: Array = []                 ## [what, before, after, by how much to divide]
var took: Dictionary = {}
var _n := 0
var _t := 0
var _sum := 0
var _k := -1
var _all: PackedInt64Array = []
var _rest: Array = []                ## the pictures as they are, between the others
var _last := 0
var _early := 0                      ## the slowest of the pictures before


func _init(p: Control, how: String) -> void:
	play = p
	var q := how.split(",")
	from = float(q[0])
	if q.size() > 1:
		many = int(q[1])
	if q.size() > 2:
		more = int(q[2])
	if q.size() > 3:
		only = q[3].split("+")


func _jobs() -> void:
	jobs.append(["as it is", Callable(), Callable(), 1.0])
	for w: String in FilmClock.names:
		jobs.append(["x " + w, func() -> void: FilmClock.again = {w: more}, func() -> void: FilmClock.again = {}, float(more)])
	var s: Node = play.scene
	for c: Node in s.get_children():
		if c is Node3D and (c as Node3D).visible:
			var d := c as Node3D
			jobs.append(["without %s (%s)" % [d.name, d.get_class()], func() -> void: d.visible = false, func() -> void: d.visible = true, -1.0])
	jobs.append(["without everything that is drawn", func() -> void: s.visible = false, func() -> void: s.visible = true, -1.0])
	jobs.append(["without the lens and the print", func() -> void: s.look.enabled = false, func() -> void: s.look.enabled = true, -1.0])
	for f: int in play.FINE.size():
		var was: int = play.level
		jobs.append(["fineness %d: %s" % [f, play.FINE[f]], func() -> void: play._level_to(f), func() -> void: play._level_to(was), 0.0])
	if not only.is_empty():
		jobs = jobs.filter(func(j: Array) -> bool: return j == jobs[0] or Array(only).any(func(w: String) -> bool: return w in j[0]))
	RenderingServer.viewport_set_measure_render_time(play.vp.get_viewport_rid(), true)


## after every picture; true when all is known
func note(at: float) -> bool:
	var now := Time.get_ticks_usec()
	if _last == 0:
		print("TIMED %8.2f s   from the start of the program to the first picture" % (now / 1e6))
	var dt := now - _last
	_last = now
	if at < from:
		FilmClock.asked = true
		_early = maxi(_early, dt) if at > 0.1 else 0
		return false
	if jobs.is_empty():
		_jobs()
		print("TIMED %s, %s, %d x %d, fineness %d, %d parts" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), play.vp.size.x, play.vp.size.y, play.level, jobs.size()])
		print("TIMED memory: graphics %.0f MB (pictures %.0f, buffers %.0f), the rest %.0f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, OS.get_static_memory_usage() / 1048576.0])
		print("TIMED %8.2f ms  the slowest picture in the first %.0f seconds of the story" % [_early / 1000.0, from])
		_k = 0
		_n = 0
		return false
	# every job: `many` pictures as they are, then `many` with the change; the first eight of each don't count (two or three are always under way)
	var phase := 0 if _n < many else 1
	if _n % many == 0:
		if phase == 1 and (jobs[_k][1] as Callable).is_valid():
			(jobs[_k][1] as Callable).call()
		_all = PackedInt64Array()
	elif _n % many >= 8:
		_all.append(dt)
	_n += 1
	if _n % many == 0:
		var a := Array(_all)
		a.sort()
		var ms: float = a[a.size() / 2] / 1000.0
		if phase == 0:
			_rest.append(ms)
		else:
			if (jobs[_k][2] as Callable).is_valid():
				(jobs[_k][2] as Callable).call()
			var by: float = jobs[_k][3]
			var was: float = _rest[-1]
			if _k == 0:
				print("TIMED %8.2f ms  of it the processor: scripts and physics %.2f, telling the card what to draw %.2f" % [ms, 1000.0 * (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)),
					RenderingServer.viewport_get_measured_render_time_cpu(play.vp.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()])
			print("TIMED %8.2f ms  %-60s (%.2f, as it is %.2f, slowest of ten %.2f)" % [(ms if by == 0.0 else (ms - was) / by) if _k > 0 else ms, jobs[_k][0], ms, was, a[int(a.size() * 0.9)] / 1000.0])
			_k += 1
			_n = 0
			if _k >= jobs.size():
				_rest.sort()
				print("TIMED %8.2f ms  a picture as it is (the middle of %d)" % [_rest[_rest.size() / 2], _rest.size()])
				return true
	return false
