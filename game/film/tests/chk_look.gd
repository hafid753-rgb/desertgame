extends SceneTree
## compiles every compute shader and every script, and says what is wrong
func _init() -> void:
	var n_ := 0
	for d in ["look", "boy", "land", "live", "pack", "face"]:
		for n in DirAccess.get_files_at("res://game/film/" + d):
			if not n.ends_with(".glsl"):
				continue
			var f: RDShaderFile = load("res://game/film/%s/%s" % [d, n])
			if f == null:
				print(d, "/", n, " did not load")
				continue
			var s := f.get_spirv()
			n_ += 1
			for i in 5:
				var e := s.get_stage_compile_error(i)
				if e != "" or f.base_error != "":
					print(d, "/", n, " stage ", i, ": ", e, " ", f.base_error)
			if s.bytecode_compute.size() + s.bytecode_vertex.size() < 100:
				print(d, "/", n, " is empty")
	for d in ["", "land/", "live/", "face/", "tests/"]:
		for n in DirAccess.get_files_at("res://game/film/" + d):
			if n.ends_with(".gd") and not n in ["chk_look.gd", "walk_test.gd"] and (n != "film_hero.gd" or ResourceLoader.exists("res://game/actors/player/player.gd")):          # (that one needs the game)
				var g: GDScript = load("res://game/film/" + d + n)
				n_ += 1
				if g == null or not g.can_instantiate():
					print(d, n, " cannot be used")
	print("checked ", n_)
	quit()
