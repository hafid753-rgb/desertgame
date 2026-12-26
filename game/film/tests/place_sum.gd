extends Node
## One number for everything that stands in the journey (every point of every mesh, where it all is, what is solid) and how long it took to build:
## a quicker way to build it must give the same.  godot --headless --path . res://game/film/tests/place_sum.tscn

var kinds := {}


func _put(kind: String, v: Variant) -> void:
	kinds[kind] = int(kinds.get(kind, 0)) + hash(var_to_bytes(v))            # (in whatever order they come)


func _ready() -> void:
	var Place := load("res://game/film/live/film_place.gd")
	var t := Time.get_ticks_usec()
	var p = Place.new(10.0, 403.0, true)
	p.build(self)
	print("PLACE built in %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var n := 0
	for c: Node in p.world.find_children("*", "", true, false):
		n += 1
		if c is Node3D:
			_put("where", (c as Node3D).global_transform)
		if c is GeometryInstance3D:
			_put("seen", [c.visibility_range_begin, c.visibility_range_end, c.lod_bias, c.cast_shadow])
		if c is MeshInstance3D and c.mesh:
			_put("points", c.mesh.get_aabb())
			if c.mesh is ArrayMesh:
				for i in c.mesh.get_surface_count():
					_put("points", c.mesh.surface_get_arrays(i))
		if c is MultiMeshInstance3D and c.multimesh:
			for i in c.multimesh.instance_count:
				_put("many", c.multimesh.get_instance_transform(i))
		if c is CollisionShape3D and c.shape:
			_put("solid", c.shape.points if c.shape is ConvexPolygonShape3D else c.shape.get_faces() if c.shape is ConcavePolygonShape3D else c.shape.size if c.shape is BoxShape3D else 0)
	for q in [p.world.grows, p.world.doors, p.world.lanterns]:
		_put("noted", q)
	print("PLACE %d things" % n)
	print("PLACE ", kinds)
	get_tree().quit()
