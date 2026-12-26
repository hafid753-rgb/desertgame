extends Node
## Comes before everything else that is loaded. Where the game runs in the film's look (game/film/play.tscn) nobody ever sees the materials the game was painted with
## before, but the engine compiles their shaders all the same, some sixty of them, one after the other, while the player waits. So each of them is an empty one of the
## same name there, and whoever loads or preloads it gets that. (What a thing is made of is still known by its shader's name: film_place.gd, _wears.)
## Where another scene is run, or the card cannot draw the film's look, they stay as they are.

const FILM := "res://game/film/play.tscn"
const OLD := ["res://game/shaders", "res://game/world", "res://game/actors/jinn"]
var _empty: Array[Shader] = []               ## they are kept, or the real ones would be loaded again


func _init() -> void:
	if not _film():
		return
	for d: String in OLD:
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gdshader"):
				continue
			var path := d.path_join(f)
			var kind := _kind(path)                    # (what is laid over the whole screen, flares, stays: an empty one of those is a white screen)
			if kind != "spatial" or ResourceLoader.has_cached(path):
				continue
			var s := Shader.new()
			s.code = "shader_type %s;\n" % kind
			s.take_over_path(path)
			_empty.append(s)


static func _film() -> bool:
	if RenderingServer.get_rendering_device() == null:
		return false
	if OS.has_environment("FILM_EMPTY_SHADERS"):             # (tests)
		return true
	for a in OS.get_cmdline_args():
		if a.ends_with(".tscn") or a.ends_with(".scn"):
			return a == FILM
		if a in ["-s", "--script", "-e", "--editor"]:
			return false
	return ProjectSettings.get_setting_with_override("application/run/main_scene") == FILM


static func _kind(path: String) -> String:
	for l in FileAccess.get_file_as_string(path).split("\n"):
		if l.begins_with("shader_type "):
			return l.trim_prefix("shader_type ").get_slice(";", 0).strip_edges()
	return ""
