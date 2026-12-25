extends Node
## Tool: the fine sheets of sand round a place, as they are first drawn up, after a footprint, and when he has gone on: heights and slopes into files.
## sheet_test.tscn -- at=146,-186.5 out=DIR      cost=1: instead of that, how long each piece of the work for a new pair of sheets takes
func _ready() -> void:
	var A := {}
	for a in OS.get_cmdline_user_args():
		A[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var q := str(A.get("at", "146,-186.5")).split(",")
	var him := Vector2(float(q[0]), float(q[1]))
	var cam := Camera3D.new()
	add_child(cam)
	var scene := FilmScene.new()
	scene.opt = {"boy": "0", "face": "0", "look": "0"}
	add_child(scene)
	scene.build(cam, false)
	var land := scene.land
	await get_tree().process_frame
	land.follow(him - FilmLand.HOME, true)
	if A.has("cost"):
		await _costs(land, him)
		get_tree().quit()
		return
	await _dump(land, A.out + "_1")
	print("first: sheets ", land.on, ", middle ", land.mid)
	var p := land.new_print(him, 0.0, 1.0)
	for i in 6:
		land.press(p, 0.16)
		await get_tree().process_frame
	await _dump(land, A.out + "_2")
	land.follow(him - FilmLand.HOME + Vector2(-2.0, -2.4), true)
	await _dump(land, A.out + "_3")
	print("gone on: sheets ", land.on, ", middle ", land.mid)
	get_tree().quit()


func _dump(land: FilmLand, to: String) -> void:
	for i in 3:
		await get_tree().process_frame
	RenderingServer.call_on_render_thread(func() -> void:
		var n := "%d0" % land.on
		FileAccess.open(to + "_h.bin", FileAccess.WRITE).store_buffer(land.rd.texture_get_data(land.img["h" + n], 0))
		FileAccess.open(to + "_n.bin", FileAccess.WRITE).store_buffer(land.rd.texture_get_data(land.img["n" + n], 0)))
	await get_tree().process_frame


func _costs(land: FilmLand, him: Vector2) -> void:
	get_viewport().disable_3d = true
	for i in 4:
		await get_tree().process_frame
	var sums := {}
	for turn in 3:
		land.todo.clear()
		var m := FilmLand.HOME + ((him + Vector2(3.0 * turn, 2.0)) / FilmLand.STEP).round() * FilmLand.STEP
		land._plan(1 - land.on, m, false, m - FilmLand.HOME)
		for job: Callable in land.todo:
			var a := job.get_bound_arguments()
			var what := {"_place": "where", "_stamp": "prints", "_make": "sheet %s: %s", "_around": "round him: %s"}[job.get_method()] as String
			if job.get_method() == "_make":
				what = what % [a[1], {2: "heights", 3: "slopes"}[a[3]]]
			elif job.get_method() == "_around":
				what = what % {0: "ground and its light", 1: "horizons", 2: "his horizon", 3: "bare heights"}[a[1]]
			if job.get_method() == "_stamp":
				job = land._stamp.bind(a[0], a[1], land.prints)
			var took := [0]
			RenderingServer.call_on_render_thread(func() -> void:
				land.rd.buffer_get_data(land.buf.wide)
				var t := Time.get_ticks_usec()
				job.call()
				land.rd.buffer_get_data(land.buf.wide)                    # (waits until it is done)
				took[0] = Time.get_ticks_usec() - t)
			await get_tree().process_frame
			await get_tree().process_frame
			var s: Array = sums.get_or_add(what, [0.0, 0])
			s[0] += took[0] / 1000.0
			s[1] += 1
		land.todo.clear()
	for k: String in sums:
		print("%-32s %2d pieces, %7.1f ms each, %7.1f ms an update" % [k, sums[k][1] / 3, sums[k][0] / sums[k][1], sums[k][0] / 3.0])
