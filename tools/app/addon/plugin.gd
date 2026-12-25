@tool
extends EditorPlugin
## The engine looks for programs that are ready made in res://.godot/shader_cache, a place no export filter reaches: so they are laid in by hand.

class Lays extends EditorExportPlugin:
	func _get_name() -> String:
		return "made"

	func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		if not "macos" in features:
			return
		var n := _all(ProjectSettings.globalize_path("res://made/engine"), "res://.godot/shader_cache") + _all(ProjectSettings.globalize_path("res://made/film"), "res://game/film/made")
		print("made: %d programs laid in" % n)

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
