extends SceneTree
## How long the graphics card's compiler takes over each program of the scene (film_pipes.gd), and which of them it refuses:
##   godot --path . --rendering-driver metal -s res://game/film/tests/pipes.gd -- [all]
## all: all of them at once, on every core, as the game does it when it starts; otherwise one after the other

func _init() -> void:
	if RenderingServer.get_rendering_device() == null:
		print("PIPE no graphics card")
		quit()
		return
	var took := {}
	var t0 := Time.get_ticks_usec()
	if "all" in OS.get_cmdline_user_args():
		FilmPipes.begin(true)
		var t1 := Time.get_ticks_usec()
		var n := FilmPipes._pipes.size()
		var bad := 0
		for k: String in FilmPipes._pipes:
			var q := k.rsplit(" ", true, 2)
			if not FilmPipes.pipe(q[0], q[1], int(q[2])).is_valid():
				bad += 1
				print("PIPE REFUSED  %s" % k)
		print("PIPE %.2f s to read them, then %.2f s until all %d were compiled, %d refused; %d cores" % [(t1 - t0) / 1e6, (Time.get_ticks_usec() - t1) / 1e6, n, bad, OS.get_processor_count()])
	else:
		var all: Array = [["land/make", "place"], ["land/make", "wide"], ["land/around"], ["live/piece"], ["live/skin"], ["live/curls"]]
		for n: String in FilmBoy.STEPS:
			all.append(["boy/" + n])
		for n: String in FilmPipes.LOOK:
			all.append(["look/" + n])
		for n: String in FilmPipes.SMOKE:
			all.append(["smoke/" + n])
		for n: String in FilmPipes.FACE:
			all.append([n])
		for i in FilmPipes.CLOTH:
			all.append(["live/cloth", "", i])
		for i in FilmPipes.LINES:
			all.append(["live/lines", "", i])
		var out: Array = []
		for q: Array in all:
			var a := Time.get_ticks_usec()
			FilmPipes.shader(q[0], q[1] if q.size() > 1 else "")
			var b := Time.get_ticks_usec()
			var p := FilmPipes.pipe(q[0], q[1] if q.size() > 1 else "", q[2] if q.size() > 2 else -1)
			out.append([(b - a) / 1000.0, (Time.get_ticks_usec() - b) / 1000.0, p.is_valid(), " ".join(q)])
		out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] + a[1] > b[0] + b[1])
		for q: Array in out:
			print("PIPE %9.1f ms + %9.1f ms  %s  %s" % [q[0], q[1], "ok     " if q[2] else "REFUSED", q[3]])
		print("PIPE %.2f s for all %d, one after the other" % [(Time.get_ticks_usec() - t0) / 1e6, out.size()])
	quit()
