@tool
extends EditorScenePostImport
## For the plants and rocks of the journey, which the game paints itself: rocks
## wear the palette-knife material, plants the one that moves in the wind, and
## that knows nothing but their colour. The other maps in the .glb would be read
## from the disk and kept in memory without ever being looked at.
## (Import setting of the .glb: import_script/path)


func _post_import(scene: Node) -> Object:
	var file := get_source_file().get_file()
	var rock := file.begins_with("Mountain") or file.begins_with("Stone")
	for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (n as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s) as BaseMaterial3D
			if m == null:
				continue
			for t in BaseMaterial3D.TEXTURE_MAX:
				if rock or t != BaseMaterial3D.TEXTURE_ALBEDO:
					m.set_texture(t, null)
			m.normal_enabled = false
	return scene
