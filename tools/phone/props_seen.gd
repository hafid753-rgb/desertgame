extends SceneTree
## Which pictures of small things the phone's game shows: stands all of it up,
## asks every material for its pictures and adds those that are new to
## props_seen.txt (tools/phone/build.py takes along no others).
##   godot --headless --fixed-fps 30 --path . -s tools/phone/props_seen.gd
const LIST := "res://tools/phone/props_seen.txt"
const TEX := "res://game/art/third_party/polyhaven/tex/"
var _seen := {}


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame                                  # (the game's singletons are there from now on)
	var game: Node = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	game.set("with", {"seed": "7"})
	root.add_child(game)
	while not game.get("ready_for_play"):
		await process_frame
	game.get("district").get("city").finish()
	for i in 30:
		await process_frame
	_nodes(root)
	var was := FileAccess.get_file_as_string(LIST).split("\n", false)
	var all := {}
	for n in was:
		all[n] = true
	for n: String in _seen:
		all[n] = true
	var out := all.keys()
	out.sort()
	var f := FileAccess.open(LIST, FileAccess.WRITE)
	f.store_string("\n".join(out) + "\n")
	f.close()
	print("props_seen: %d pictures, %d of them new" % [out.size(), out.size() - was.size()])
	quit()


func _nodes(n: Node) -> void:
	var g := n as GeometryInstance3D
	if g:
		_material(g.material_override)
		_material(g.material_overlay)
		var m: Mesh = null
		if n is MeshInstance3D:
			m = (n as MeshInstance3D).mesh
			for i in m.get_surface_count() if m else 0:
				_material((n as MeshInstance3D).get_surface_override_material(i))
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			m = (n as MultiMeshInstance3D).multimesh.mesh
		for i in m.get_surface_count() if m else 0:
			_material(m.surface_get_material(i))
	for c in n.get_children():
		_nodes(c)


func _material(m: Material) -> void:
	if m == null:
		return
	for p in m.get_property_list():
		var v: Variant = m.get(p["name"])
		if v is Texture2D and (v as Texture2D).resource_path.begins_with(TEX):
			_seen[(v as Texture2D).resource_path.get_file()] = true
	_material(m.next_pass)
