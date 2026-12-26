extends SceneTree
## Works out what is solid of the two water jars, once, for live/film_place.gd:  godot --path . -s res://game/film/tests/jar_hulls.gd


func _init() -> void:
	for n in ["Jar01_Art", "Jar02_Art"]:
		var of := (load("res://game/art/third_party/polygonal_mind/%s.glb" % n) as PackedScene).instantiate()
		var all := of.find_children("*", "MeshInstance3D", true, false)
		assert(all.size() == 1)
		ResourceSaver.save((all[0] as MeshInstance3D).mesh.create_convex_shape(true, true), "res://game/film/live/%s_hull.res" % n.to_lower())
		of.free()
	quit()
