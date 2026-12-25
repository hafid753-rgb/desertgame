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

	func _all(from: String, to: String) -> int:
		var n := 0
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
