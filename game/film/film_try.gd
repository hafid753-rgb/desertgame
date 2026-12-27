class_name FilmTry
extends Node
## The finished app tries itself out where nobody sits at it (try=1, for tools/apple/made.sh): it begins as it does for anybody, he is seen from close by, gets up, runs, rides, and
## meets a jinn; then it ends. How long all that took goes into the log.
var play: Node
var since := -1.0
var last := 0
var took: Array[float] = []
var made := 0
var todo: Array = [[0.5, "walk"], [4.0, "special"], [8.0, "special"], [9.0, "stop"], [9.2, "jinn"], [10.5, "attack"], [11.5, "attack"], [12.5, "attack"], [14.0, "dodge"], [16.0, "attack"], [18.0, "end"]]


func _init(play_: Node) -> void:
	play = play_
	process_priority = 1000


func _made() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(k)
	return n


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - last) / 1000.0
	last = now
	if play.dark or not play.running:
		return
	if made == 0:
		made = _made()
		print("TRIED the first picture is seen after %.1f s, %d programs were made for drawing; of the film's own %d were ready made, %d not; window %s" % [now / 1e6, made, FilmPipes.ready_ones, FilmPipes.by_text, get_window().size])
		return
	took.append(ms)
	if play.state == 0:                                                    # (he sits: as soon as he may he gets up)
		play.stand_up()
	if play.state != 2 or play.hero == null:
		return
	if since < 0.0:
		print("TRIED he stands after %.1f s" % (now / 1e6))
		since = 0.0
	since += dt
	while not todo.is_empty() and todo[0][0] <= since:
		var q: String = todo.pop_front()[1]
		match q:
			"walk": GameInput.touch_move = Vector2(0.0, -1.0)
			"stop": GameInput.touch_move = Vector2.ZERO
			"jinn": play.hero.foes.rise(play.him + Vector2(0.5, -4.0), 1.0, 1.0)
			"end": _end()
			_:
				GameInput.press(q)
				get_tree().create_timer(0.08).timeout.connect(GameInput.release.bind(q))


func _end() -> void:
	var a := took.duplicate()
	a.sort()
	var late := a.filter(func(t: float) -> bool: return t > a[a.size() / 2] * 1.6 + 6.0)
	print("TRIED %d pictures: half of them under %.1f ms, 99 of 100 under %.1f, the longest %.1f; %d came late; %d programs were made while he played; fineness %d" % [a.size(), a[a.size() / 2], a[int(a.size() * 0.99)], a[-1], late.size(), _made() - made, play.level])
	get_tree().quit()
