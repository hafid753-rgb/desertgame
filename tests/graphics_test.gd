extends Node
## The setting Graphics in the journey, and the resolution that finds its own
## measure (Pace), played against made-up machines: what each needs for a
## picture, shown in the beats of a 60 Hz screen.

var fails := 0


func _ok(what: String, good: bool, more := "") -> void:
	print(("ok   " if good else "FAIL ") + what + ("  " + more if more != "" else ""))
	if not good:
		fails += 1


## plays `secs` seconds: the picture costs `cpu` or `gpu` x its share of the pixels, whichever is longer; returns the levels it went through
func _play(p: Pace, secs: float, gpu: float, cpu := 0.004, noise := 0.05) -> Array[int]:
	var went: Array[int] = []
	var t := 0.0
	while t < secs:
		var need := maxf(cpu, gpu * p.scale() * p.scale()) * (1.0 + randf_range(-noise, noise))
		var beat := ceilf(need * p.screen - 0.001) / p.screen
		if p.cap() > 0:
			beat = maxf(beat, ceilf(p.screen / p.cap() - 0.001) / p.screen)
		t += beat
		if p.feed(beat):
			went.append(p.level)
	return went


func _ready() -> void:
	seed(4)
	var p := Pace.new()
	p.begin(1280.0 * 720.0, 2.4e6)
	_ok("a small window is drawn whole", p.level == 0)
	_ok("a fast machine is left alone", _play(p, 60.0, 0.010).is_empty())

	p.begin(2880.0 * 1800.0, 2.4e6)
	_ok("a Retina window begins at two thirds", is_equal_approx(p.scale(), 0.67), "%.2f" % p.scale())
	_play(p, 60.0, 0.020)
	_ok("... and does not go above where it began", is_equal_approx(p.scale(), 0.67), "%.2f" % p.scale())

	p.begin(1920.0 * 1080.0, 1e12)
	var went := _play(p, 4.0, 0.030)
	_ok("too slow by nearly half: at once to a share of pixels that does", went.size() <= 2 and 0.030 * p.scale() * p.scale() < 1.0 / 60.0, "%s %.2f" % [went, p.scale()])
	went = _play(p, 600.0, 0.030)
	_ok("... and then it settles", went.size() <= 14 and 0.030 * p.scale() * p.scale() < 1.0 / 60.0, "%d changes in ten minutes" % went.size())
	went = _play(p, 400.0, 0.012)
	_ok("easier again: back to the whole picture", p.level == 0, "%s" % [went])

	p.begin(1920.0 * 1080.0, 1e12)
	went = _play(p, 40.0, 0.008, 0.026)
	_ok("when it is not the pixels that take the time, it keeps them", p.level == 0, "%s" % [went])

	p.begin(1920.0 * 1080.0, 1e12)
	went = []
	for i in 40:
		_play(p, 0.4, 0.010)
		p.feed(0.9)
	_ok("a picture that stalls for once changes nothing", p.level == 0)

	# too weak for sixty: thirty, but even
	p.begin(1920.0 * 1080.0, 1e12)
	went = _play(p, 55.0, 0.080)
	_ok("too weak for sixty at any size: an even thirty, as sharp as that allows", p.even and p.cap() == 30 and is_equal_approx(p.scale(), 0.59), "%s %.2f" % [went, p.scale()])
	went = _play(p, 1800.0, 0.080)
	_ok("... it seldom tries the full pace again", p.even and went.size() <= 40, "%d changes in half an hour" % went.size())
	_play(p, 2400.0, 0.010)
	_ok("... and takes it when it can", not p.even and p.cap() == 0 and p.level == 0, "%.2f" % p.scale())
	p.screen = 120.0
	_ok("a screen of 120 beats is held at sixty", p.cap() == 60)
	p.screen = 60.0

	# the film's own dune: seven kinds of picture, found while the screen is still black
	for whole: float in [0.012, 0.022, 0.036, 0.056, 0.110, 0.300]:
		p.steps = [1.0, 1.0, 0.833, 0.708, 0.6, 0.5, 0.417]
		p.enough = 4
		var thirty := whole * p.steps[p.enough] * p.steps[p.enough] > 1.0 / 60.0
		var best := 0
		while best < p.steps.size() - 1 and whole * p.steps[best] * p.steps[best] > (1.0 / 30.0 if thirty else 1.0 / 60.0):
			best += 1
		p.look(2)
		var t := 0.0
		while p.looking and t < 20.0:
			var need: float = maxf(0.004, whole * p.scale() * p.scale())
			var beat := maxf(ceilf(need * 60.0 - 0.001) / 60.0, 1.0 / p.cap() if p.cap() > 0 else 0.0)
			t += beat
			p.feed(beat)
		_ok("the dune, %.0f ms at its finest: %s at step %d" % [whole * 1000.0, "thirty" if thirty else "sixty", best], p.level == best and p.even == thirty and t < 6.0, "found step %d after %.1f s of black" % [p.level, t])

	# ... and where the screen's beat can be switched off: with some room left
	for whole: float in [0.008, 0.012, 0.018, 0.028, 0.040, 0.090, 0.200]:
		var q := Pace.new()
		q.steps = [1.0, 1.0, 0.833, 0.708, 0.6, 0.5, 0.417]
		q.costs = [236.0, 193.0, 145.0, 124.0, 101.0, 78.0, 66.0]
		q.enough = 4
		q.room = 0.8
		var needs := func(k: int) -> float: return whole * q.costs[k] / q.costs[0]
		var thirty: bool = needs.call(q.enough) > 0.97 / 60.0
		var most := (1.0 / 30.0 if thirty else 1.0 / 60.0) * q.room
		var last := q.steps.size() - 1 if thirty else q.enough
		var best := 0
		while best < last and needs.call(best) > most:
			best += 1
		q.look(4)
		var beats := func() -> float:
			var need: float = needs.call(q.level) * randf_range(0.97, 1.03)
			return need if q.loose() else maxf(ceilf(need * 60.0 - 0.001) / 60.0, 1.0 / q.cap() if q.cap() > 0 else 0.0)
		var t := 0.0
		while q.looking and t < 20.0:
			var b: float = beats.call()
			t += b
			q.feed(b)
		_ok("the dune with real times, %.0f ms at its finest: %s at step %d" % [whole * 1000.0, "thirty" if thirty else "sixty", best], absi(q.level - best) <= (1 if absf(needs.call(mini(q.level, best)) / most - 1.0) < 0.05 else 0) and q.even == thirty and t < 3.0, "found step %d after %.1f s of black" % [q.level, t])
		var seen := 0
		t = 0.0
		while t < 900.0:
			var b: float = beats.call()
			t += b
			seen += 1 if q.feed(b) else 0
		_ok("... and there it stays", seen <= 2, "%d changes in a quarter of an hour" % seen)
	var easier := Pace.new()
	easier.steps = [1.0, 0.8, 0.6]
	easier.costs = [100.0, 64.0, 36.0]
	easier.enough = 2
	easier.room = 0.8
	easier.look(2)
	for i in 4000:                                                          # (first something else keeps the machine busy)
		easier.feed(0.0160 * easier.costs[easier.level] / 36.0 if easier.loose() else ceilf(0.0160 * easier.costs[easier.level] / 36.0 * 60.0 - 0.001) / 60.0)
	var busy := easier.level
	for i in 40000:
		easier.feed(0.0040 * easier.costs[easier.level] / 36.0 if easier.loose() else ceilf(0.0040 * easier.costs[easier.level] / 36.0 * 60.0 - 0.001) / 60.0)
	_ok("busy at first, free later: the picture gets sharper then", busy == 2 and easier.level == 0, "step %d, then %d" % [busy, easier.level])

	# the journey itself
	JourneySave.path = "user://graphics_test.json"
	JourneySave.clear()
	var was := Settings.quality
	Settings.quality = 1
	var j := (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	for i in 3:
		await get_tree().process_frame
	var e: Environment = j.env
	_ok("Balanced is the picture as it was made", e.ssil_enabled and e.ssao_enabled and e.volumetric_fog_enabled and get_viewport().msaa_3d == Viewport.MSAA_2X and is_equal_approx(j.sun.directional_shadow_max_distance, 70.0))
	_ok("the mirror is made ready while loading", e.ssr_enabled)
	for i in 40:
		await get_tree().process_frame
	_ok("no mirror where no water is", not e.ssr_enabled)
	Settings.quality = 0
	Settings.changed.emit()
	_ok("Low does without the dear effects", not e.ssil_enabled and not e.volumetric_fog_enabled and not e.ssr_enabled and get_viewport().msaa_3d == Viewport.MSAA_DISABLED)
	Settings.quality = 2
	Settings.changed.emit()
	_ok("High has them all again", e.ssil_enabled and e.volumetric_fog_enabled and get_viewport().msaa_3d == Viewport.MSAA_2X)
	Settings.quality = was
	print("GRAPHICS TEST: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	get_tree().quit(1 if fails > 0 else 0)
