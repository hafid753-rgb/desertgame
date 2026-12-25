@tool
extends EditorPlugin
## The engine looks for programs that are ready made in res://.godot/shader_cache, a place no export filter reaches: so they are laid in by hand.

class Lays extends EditorExportPlugin:
	func _get_name() -> String:
		return "made"

	func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		if not "macos" in features:
			return
		var made := ProjectSettings.globalize_path("res://made")
		var n := _all(made.path_join("engine"), "res://.godot/shader_cache") + _film(made, "res://game/film")
		print("made: %d programs laid in" % n)

	# The heavy programs of the film's look go by the sum of their code (film_pipes.gd), and one and the same text gives another sum on every kind of computer. So each is laid in by
	# the name it has here, as long as the texts it was made from (made.sh notes them down) are still the same.
	func _film(made: String, at: String) -> int:
		var from := made.path_join("film")
		var have := {}
		for f in (DirAccess.get_files_at(from) if DirAccess.dir_exists_absolute(from) else PackedStringArray()):
			have[f.left(-23)] = f                                              # (without _, the sum and .metal)
		if have.is_empty():
			return 0
		var was := {}
		for l in FileAccess.get_file_as_string(made.path_join("texts.sha256")).split("\n", false):
			was["res://" + l.get_slice("  ", 1)] = l.get_slice("  ", 0)
		var texts: Array[String] = []
		_texts(at, texts)
		for f: String in texts:                                                # (what many of them take in: if that is another, all are)
			if f.ends_with(".glslinc") and was.get(f, "") != FileAccess.get_sha256(f):
				push_warning("made: %s has changed since, the film's programs stay out" % f)
				return 0
		var n := 0
		for f: String in texts:
			if f.ends_with(".glslinc"):
				continue
			var sf := load(f) as RDShaderFile
			for v in (sf.get_version_list() if sf else []):
				var name := (f.trim_prefix(at + "/").trim_suffix(".glsl") + " " + String(v)).strip_edges().replace("/", "_").replace(" ", "_")
				if not have.has(name):
					print("made: %s is not ready made" % name)
				elif was.get(f, "") != FileAccess.get_sha256(f):
					push_warning("made: %s has changed since, it stays out" % f)
				else:
					add_file(at.path_join("made/%s_%s.metal" % [name, _sum(sf.get_spirv(v))]), FileAccess.get_file_as_bytes(from.path_join(have[name])), false)
					n += 1
		return n

	func _texts(at: String, to: Array[String]) -> void:
		for f in DirAccess.get_files_at(at):
			if f.ends_with(".glsl") or f.ends_with(".glslinc"):
				to.append(at.path_join(f))
		for d in DirAccess.get_directories_at(at):
			_texts(at.path_join(d), to)

	func _sum(code: RDShaderSPIRV) -> String:                                  # as in film_pipes.gd
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA1)
		for i in RenderingDevice.SHADER_STAGE_COMPUTE + 1:
			var b := code.get_stage_bytecode(i)
			if not b.is_empty():
				h.update(b)
		return h.finish().hex_encode().left(16)

	# What the game's own look would draw is never seen in the film's light (film_play.gd, _unseen), and yet the engine gets programs ready for every model that comes with
	# materials, some sixty of them at a first start. So the models come without: an empty one of the same name stands for each.
	func _begin_customize_scenes(_platform: EditorExportPlatform, _features: PackedStringArray) -> bool:
		return true

	func _get_customization_configuration_hash() -> int:
		return 1

	func _customize_scene(scene: Node, path: String) -> Node:
		if not path.ends_with(".glb"):
			return null
		var n := 0
		for q: Node in [scene] + scene.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (q as MeshInstance3D).mesh if q is MeshInstance3D else null
			for i in (mesh.get_surface_count() if mesh else 0):
				var was := mesh.surface_get_material(i)
				if was is BaseMaterial3D:
					var none := ShaderMaterial.new()
					none.resource_name = was.resource_name
					mesh.surface_set_material(i, none)
					n += 1
		if n:
			print("made: %s goes without its %d materials" % [path.get_file(), n])
		return scene if n else null

	func _all(from: String, to: String) -> int:
		var n := 0
		if not DirAccess.dir_exists_absolute(from):
			return 0
		for f in DirAccess.get_files_at(from):
			add_file(to.path_join(f), FileAccess.get_file_as_bytes(from.path_join(f)), false)
			n += 1
		for d in DirAccess.get_directories_at(from):
			n += _all(from.path_join(d), to.path_join(d))
		return n


var lays := Lays.new()


func _enter_tree() -> void:
	add_export_plugin(lays)


func _exit_tree() -> void:
	remove_export_plugin(lays)
