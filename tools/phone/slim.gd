extends SceneTree
## Light bodies for the low-end phone build: the CC0 man's meshes cut down to
## what a phone can skin, written to third_party/vitruvian/lite/ (AglsMan and
## ZombieStandIn use them through PhoneLook.slim). Run after --import:
##   godot --headless --path . --script tools/phone/slim.gd
const DIR := "res://game/art/third_party/vitruvian/"
## file -> triangles a mesh may keep (eyes and the like go by the smallest)
const KEEP := {"man_body": 3200, "man_head": 2600}


func _initialize() -> void:
	for f: String in KEEP:
		var root := (load(DIR + f + ".glb") as PackedScene).instantiate()
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var out := _slim(m.mesh, KEEP[f] if m.mesh.get_faces().size() / 3 > 5000 else 200)
			ResourceSaver.save(out, DIR + "lite/%s_%s.res" % [f, m.name], ResourceSaver.FLAG_COMPRESS)
			print(f, " ", m.name, ": ", m.mesh.get_faces().size() / 3, " -> ", out.get_faces().size() / 3)
		root.free()
	quit()


func _slim(mesh: Mesh, keep: int) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mesh.surface_get_material(s), "", mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		im.generate_lods(60.0, 0.0, [])
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for l in im.get_surface_lod_count(0):
			var li := im.get_surface_lod_indices(0, l)
			if absi(li.size() / 3 - keep) < absi(ix.size() / 3 - keep):
				ix = li
		# only the points that are still used
		var to := {}
		var from := PackedInt32Array()
		var nx := PackedInt32Array()
		for i in ix:
			if not to.has(i):
				to[i] = from.size()
				from.append(i)
			nx.append(to[i])
		var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if a[k] == null:
				continue
			var w: int = a[k].size() / n
			var c = a[k].duplicate()
			c.resize(from.size() * w)
			for i in from.size():
				for j in w:
					c[i * w + j] = a[k][from[i] * w + j]
			b[k] = c
		b[Mesh.ARRAY_INDEX] = nx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out
