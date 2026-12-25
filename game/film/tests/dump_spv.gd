extends SceneTree
## writes every compute and drawing shader of the scene as SPIR-V, to be put through other tools: godot --headless --path . -s res://game/film/tests/dump_spv.gd -- OUT_DIR

func _init() -> void:
	var o := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(o)
	for d: String in ["boy", "face", "look", "land", "live", "pack", "smoke"]:
		for f in DirAccess.get_files_at("res://game/film/" + d):
			if not f.ends_with(".glsl"):
				continue
			var s := (load("res://game/film/%s/%s" % [d, f]) as RDShaderFile).get_spirv()
			for k: Array in [["comp", s.bytecode_compute], ["vert", s.bytecode_vertex], ["frag", s.bytecode_fragment]]:
				if (k[1] as PackedByteArray).size() > 0:
					FileAccess.open("%s/%s_%s.%s.spv" % [o, d, f.get_basename(), k[0]], FileAccess.WRITE).store_buffer(k[1])
	quit()
