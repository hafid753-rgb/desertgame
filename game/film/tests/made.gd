extends Node
## The scene plays itself (film_play.gd's own arguments, dry=1): whenever the engine has to make a program for the graphics card although the game has long begun, this says when,
## and which nodes had just come. Nothing should be made then: a Mac halts for it.
var play: Node
var n := 0
var was := [0, 0, 0, 0]
var came := []
var ago := []
var older := []
var first := [0, 0, 0, 0]
var fps := 60.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("fps="):
			fps = float(a.trim_prefix("fps="))
	process_priority = 100000
	get_tree().node_added.connect(func(q: Node) -> void:
		if q is GeometryInstance3D:
			var m := (q as GeometryInstance3D).material_override
			if m == null and q is MeshInstance3D and (q as MeshInstance3D).mesh and (q as MeshInstance3D).mesh.get_surface_count() > 0:
				m = (q as MeshInstance3D).mesh.surface_get_material(0)
			came.append("%s%s%s" % ["" if q.get_viewport() == get_viewport() else "FILM ", _where(q), " (%s)" % (((m as ShaderMaterial).shader.resource_path.get_file() if (m as ShaderMaterial).shader else "?") if m is ShaderMaterial else m.get_class() if m else "-")]))
	play = (load("res://game/film/play.tscn") as PackedScene).instantiate()
	add_child(play)


func _where(q: Node) -> String:
	var p := str(q.get_path()).split("/")
	return "/".join(p.slice(maxi(p.size() - 3, 0)))


func _process(_d: float) -> void:
	var k := []
	for i: int in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		k.append(RenderingServer.get_rendering_info(i))
	if play.get("state") == null or play.state != 2 or play.get("hero") == null:
		was = k
		first = k
		came.clear()
		return
	n += 1
	if n == 1:
		print("MADE before he stands: mesh %d, surface %d, draw %d, special %d" % k)
		first = k
	if k != was:
		came = ago + came
		came.sort_custom(func(a: String, b: String) -> bool: return a.begins_with("FILM") and not b.begins_with("FILM"))
		var more := []
		for i in 4:
			more.append("%s +%d" % [["mesh", "surface", "DRAW", "special"][i], k[i] - was[i]])
		print("MADE at %.2f s: %s; just came: %s" % [n / fps, ", ".join(more), ", ".join(came) if came else "nothing"])
	was = k
	ago = older + came
	older = came.duplicate()
	came.clear()


func _exit_tree() -> void:
	print("MADE while he played (%.0f s): mesh %d, surface %d, draw %d, special %d" % [n / fps, was[0] - first[0], was[1] - first[1], was[2] - first[2], was[3] - first[3]])
