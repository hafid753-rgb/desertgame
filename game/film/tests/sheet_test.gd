extends Node
## Tool: the fine sheets of sand round a place, as they are first drawn up, after a footprint, and when he has gone on: heights and slopes into files.
## sheet_test.tscn -- at=146,-186.5 out=DIR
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
