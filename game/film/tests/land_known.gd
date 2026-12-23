extends SceneTree
## how far the heights that are remembered (squares, a curve between them) lie from what the formula says, and how long each takes
func _init() -> void:
	var l := FilmLand.new()
	l.tab = FilmData.bytes(FilmLand.DIR + "land.buf")
	var r := RandomNumberGenerator.new()
	r.seed = 5
	l.alone = true
	for c: Vector2 in [Vector2(0, 0), Vector2(62, -222), Vector2(130, -205), Vector2(300, 100), Vector2(-150, -90)]:
		var worst := 0.0
		var sum := 0.0
		var p := []
		for i in 4000:
			p.append(c + Vector2(r.randf_range(-24, 24), r.randf_range(-24, 24)))
			l.height(p[i])
		l.learn(c)
		var bad := Vector2.ZERO
		for q: Vector2 in p:
			var e := absf(l.height(q) - l.formula(q))
			sum += e
			if e > worst:
				worst = e
				bad = q
		var t := Time.get_ticks_usec()
		for q: Vector2 in p:
			l.formula(q)
		var a := Time.get_ticks_usec()
		for q: Vector2 in p:
			l.height(q)
		var b := Time.get_ticks_usec()
		print("round %s: off by %.2f mm in the middle, %.1f mm at most (%.1f, %.1f); the formula %.1f us, remembered %.2f us" % [c, sum / p.size() * 1000.0, worst * 1000.0, bad.x, bad.y, (a - t) / 4000.0, (b - a) / 4000.0])
	l.free()
	quit()
