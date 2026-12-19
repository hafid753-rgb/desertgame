extends SceneTree
## Export opaque triangles in district coordinates for the offline light bake.
func _initialize() -> void:
	var district := preload("res://game/shooter/tevragh_zeina.gd").new()
	root.add_child(district)
	district.build()
	var file := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	for node in district.get_children():
		if node is MeshInstance3D and node.name in ["Plaster","Steel","Fabric","Glazing","Sand","Terrain","Linen","Marble"]:
			var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			file.store_buffer(points.to_byte_array())
		elif node is Node3D and not node.scene_file_path.is_empty():
			# Imported furniture is indexed and may have multiple child transforms.
			_write_prop(file,node,Transform3D.IDENTITY)
	file.close()
	district.free()
	quit()

func _write_prop(file: FileAccess, node: Node3D, parent: Transform3D) -> void:
	var xf := parent * node.transform
	if node is MeshInstance3D:
		var faces: PackedVector3Array = node.mesh.get_faces()
		file.store_buffer((xf * faces).to_byte_array())
	for child in node.get_children():
		if child is Node3D:
			_write_prop(file,child,xf)
