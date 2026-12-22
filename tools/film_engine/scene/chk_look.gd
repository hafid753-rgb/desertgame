extends SceneTree
func _init() -> void:
	for d in ["look", "boy"]:
		for n in DirAccess.get_files_at("res://game/film/" + d):
			if not n.ends_with(".glsl"):
				continue
			var f: RDShaderFile = load("res://game/film/%s/%s" % [d, n])
			var s := f.get_spirv()
			for i in 5:
				var e := s.get_stage_compile_error(i)
				if e != "" or f.base_error != "":
					print(d, "/", n, " stage ", i, ": ", e, " ", f.base_error)
	print("checked")
	quit()
