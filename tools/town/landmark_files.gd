extends SceneTree
## Which files a landmark uses when it stands in the game, asked of the game
## itself: godot --headless --path . -s tools/town/landmark_files.gd -- <its name> <out.json>
## (tools/town/landmark_files.py makes the list in the documentation of it.)
var used := {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var city: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/shooter/ruins/city/city.json"))
	for q: Dictionary in city["plots"]:
		if q["name"] != a[0]:
			continue
		for f in DirAccess.get_files_at(Landmark.DIR + a[0]):
			used[Landmark.DIR + a[0] + "/" + f] = true
		var m := Landmark.open(a[0], q["ring"])
		m._ready()                                       # (here the tree has not begun yet)
		while not m.up():
			m.raise(1)
		_nodes(m)
		m.free()
	var out := FileAccess.open(a[1], FileAccess.WRITE)
	out.store_string(JSON.stringify(used.keys()))
	out.close()
	quit()


func _nodes(n: Node) -> void:
	var g := n as GeometryInstance3D
	if g:
		_material(g.material_override)
		_material(g.material_overlay)
	if n is MeshInstance3D:
		_mesh((n as MeshInstance3D).mesh)
	elif n is MultiMeshInstance3D:
		_mesh((n as MultiMeshInstance3D).multimesh.mesh)
	for c in n.get_children():
		_nodes(c)


func _file(r: Resource) -> void:
	if r and r.resource_path.begins_with("res://"):
		used[r.resource_path.get_slice("::", 0)] = true


func _mesh(m: Mesh) -> void:
	_file(m)
	for i in m.get_surface_count() if m else 0:
		_material(m.surface_get_material(i))


func _material(m: Material) -> void:
	_file(m)
	var s := m as ShaderMaterial
	if s == null or s.shader == null:
		return
	_file(s.shader)
	_includes(s.shader.resource_path)
	for u: Dictionary in s.shader.get_shader_uniform_list():
		var v: Variant = s.get_shader_parameter(u["name"])
		if v is Texture:
			_file(v)
	_material(m.next_pass)


func _includes(path: String) -> void:
	if not path.begins_with("res://"):
		return
	for l in FileAccess.get_file_as_string(path).split("\n"):
		if l.begins_with("#include"):
			var f := l.get_slice("\"", 1)
			if not f.begins_with("res://"):
				f = path.get_base_dir().path_join(f)
			if not used.has(f):
				used[f] = true
				_includes(f)
