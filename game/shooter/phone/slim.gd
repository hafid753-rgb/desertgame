class_name PhoneSlim
## What a phone need not draw. The raiders' clothes and bodies came in without
## coarser levels: here each part gets
## one, made once by meshoptimizer (SurfaceTool.generate_lod) and shared by all
## of them. It is what is seen from across the street, and what throws the
## shadow from anywhere.
const NEAR := 8.0
static var _coarse := {}


static func people(r: Node) -> void:
	for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name).to_lower()
		if n.contains("hair") or n.contains("brow"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.lod_bias = 0.35
		elif n.contains("eye") or n.contains("tear") or n.contains("lacrimal") or n.contains("mouth"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 9.0
		elif m.mesh is ArrayMesh and _heavy(m.mesh):
			var less := _less(m)
			if less == null:
				continue
			for far in [true, false]:
				var c := MeshInstance3D.new()
				c.name = String(m.name) + ("Far" if far else "Shade")
				c.mesh = less
				c.skin = m.skin
				c.transform = m.transform
				c.layers = m.layers
				for i in less.get_surface_count():
					c.set_surface_override_material(i, m.get_active_material(i))
				if far:
					c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					c.visibility_range_begin = NEAR
				else:
					c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				m.get_parent().add_child(c)
				c.skeleton = m.skeleton
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = NEAR


## The man who stands in where the hero's own body is missing: his hair alone
## is 170,000 triangles, a phone draws its coarse levels.
static func man(model: Node) -> void:
	for m: MeshInstance3D in model.find_children("Man*", "MeshInstance3D", true, false):
		m.lod_bias = 0.05
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _heavy(m: ArrayMesh) -> bool:
	var t := 0
	for i in m.get_surface_count():
		if (RenderingServer.mesh_get_surface(m.get_rid(), i).get("lods", []) as Array).is_empty():
			t += m.surface_get_array_index_len(i) / 3
	return t > 9000


## The same mesh as it stands (its shape keys worked in), with an eighth of the triangles.
static func _less(m: MeshInstance3D) -> ArrayMesh:
	var src := m.mesh as ArrayMesh
	if _coarse.has(src):
		return _coarse[src]
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var shapes := src.surface_get_blend_shape_arrays(s)
		for b in shapes.size():
			var w := m.get_blend_shape_value(b)
			if absf(w) < 0.001:
				continue
			var q: PackedVector3Array = shapes[b][Mesh.ARRAY_VERTEX]
			var rel := src.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			for i in v.size():
				v[i] = v[i] + (q[i] if rel else q[i] - v[i]) * w
		a[Mesh.ARRAY_VERTEX] = v
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		var ix := st.generate_lod(0.012, (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 8)
		if ix.is_empty():
			return null
		# only the points still used
		var to := {}
		var keep := PackedInt32Array()
		var i2 := PackedInt32Array()
		for i in ix:
			if not to.has(i):
				to[i] = keep.size()
				keep.append(i)
			i2.append(to[i])
		var b2 := []
		b2.resize(Mesh.ARRAY_MAX)
		for k in Mesh.ARRAY_MAX:
			if a[k] == null or k == Mesh.ARRAY_INDEX:
				continue
			var per: int = a[k].size() / v.size()
			var o: Variant = a[k].duplicate()
			o.resize(keep.size() * per)
			for i in keep.size():
				for e in per:
					o[i * per + e] = a[k][keep[i] * per + e]
			b2[k] = o
		b2[Mesh.ARRAY_INDEX] = i2
		var fl := int(src.surface_get_format(s)) & ((0xfff << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b2, [], {}, fl)
	_coarse[src] = out
	return out
