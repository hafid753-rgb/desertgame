extends Node
## The far shape of every block of the town (game/shooter/ruins/city/far.bin),
## what Unreal calls its HLOD: the walls, roofs and heaps of the .ruin files as
## they are seen from the street, made coarser by meshoptimizer (Godot's own
## copy, SurfaceTool.generate_lod), with a colour to each point and nothing else.
##   godot --headless --path . res://tools/ruins/far.tscn
const OFF := 0.003                     # how far it may be off, of the block's size (64 m: 19 cm)
const COARSER := [0.0065, 0.013]       # and for farther away still (Godot takes them by their size in the picture)

func _ready() -> void:
	var city: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LastCity.DIR + "city.json"))
	var raw := PackedByteArray()
	var head := []
	var was := 0
	var now := 0
	var coarse := [0, 0]
	var kinds := {}                                # every kind of piece that stands anywhere in the town
	var had := 0
	for b: Array in city["blocks"]:
		var d := RuinBlock.read(LastCity.DIR + "block_%d_%d.ruin" % [int(b[0]), int(b[1])])
		if d.is_empty():
			continue
		for q: Array in d["head"].get("props", []):
			kinds[String(q[0])] = true
		var at := {}                               # place -> number
		var pts := PackedVector3Array()
		var col := PackedColorArray()
		var ix := PackedInt32Array()
		for s: Dictionary in d["head"]["surfaces"]:
			var n := String(s["name"])
			if not n in ["Wall", "Floor", "Rubble"]:
				continue
			var a := RuinBlock.arrays(d["raw"], s)
			var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var m: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var t: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for i in range(0, t.size(), 3):
				if n != "Rubble" and m[t[i] * 4 + 2] > 191 and m[t[i + 1] * 4 + 2] > 191 and m[t[i + 2] * 4 + 2] > 191:
					continue                       # (indoors)
				var tri := [0, 0, 0]
				for k in 3:
					var v := p[t[i + k]]
					var key := Vector3i((v * 500.0).round())
					var g: int = at.get(key, -1)
					if g < 0:
						g = pts.size()
						at[key] = g
						pts.append(v)
						var paint := c[t[i + k]]
						col.append(Color(paint.r, paint.g, paint.b) if n == "Wall" else (Color(0.46, 0.42, 0.36) if n == "Floor" else Color(0.44, 0.39, 0.33)))
					tri[k] = g
				if tri[0] != tri[1] and tri[1] != tri[2] and tri[0] != tri[2]:
					ix.append_array(PackedInt32Array(tri))
		was += ix.size() / 3
		if ix.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in pts:
			st.add_vertex(v)
		for i in ix:
			st.add_index(i)
		var less := st.generate_lod(OFF, 0)
		if less.is_empty():
			less = ix
		var posts := PackedInt32Array()
		# the poles of the lines, as plain posts
		for q: Array in d["head"].get("props", []):
			var kind := String(q[0])
			if not (kind.begins_with("power") or kind.begins_with("water")):
				continue
			var me := ZeinaProps.mesh(kind)
			if me == null:
				continue
			var box := me.get_aabb()
			var w := minf(box.size.x, box.size.z) * 0.5
			if kind.begins_with("power"):
				w = 0.13
			else:
				w = minf(w, 0.9)
			var x := RuinBlock._place(q)
			var mid := Vector3(0, 0, 0) if kind.begins_with("power") else Vector3(box.get_center().x, 0, box.get_center().z)
			var o := pts.size()
			for y in [box.position.y, box.end.y]:
				for e in [Vector2(-w, -w), Vector2(w, -w), Vector2(w, w), Vector2(-w, w)]:
					pts.append(x * (mid + Vector3(e.x, y, e.y)))
					col.append(Color(0.30, 0.23, 0.16) if kind.begins_with("power") else Color(0.10, 0.10, 0.11))
			for f in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
				for k in [0, 2, 1, 0, 3, 2]:
					posts.append(o + f[k])
		less.append_array(posts)
		# only the points that are still used
		var to := {}
		var p2 := PackedVector3Array()
		var c2 := PackedColorArray()
		var i2 := PackedInt32Array()
		for i in less:
			if not to.has(i):
				to[i] = p2.size()
				p2.append(pts[i])
				c2.append(col[i])
			i2.append(to[i])
		if i2.is_empty():
			continue
		now += i2.size() / 3
		var h := {"at": [int(b[0]), int(b[1])]}
		h["l"] = []
		var s2 := SurfaceTool.new()
		s2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in p2:
			s2.add_vertex(v)
		for i in i2:
			s2.add_index(i)
		for e in COARSER.size():
			var i3 := s2.generate_lod(COARSER[e], 0)
			if i3.is_empty() or i3.size() >= i2.size() * 0.85:
				continue
			h["l"].append([float(COARSER[e]) * 64.0, raw.size(), i3.size() * 4])
			raw.append_array(i3.to_byte_array())
			coarse[e] += i3.size() / 3
			had += 1
		for e in [["p", p2.to_byte_array()], ["c", c2.to_byte_array()], ["i", i2.to_byte_array()]]:
			h[e[0]] = [raw.size(), (e[1] as PackedByteArray).size()]
			raw.append_array(e[1])
		head.append(h)
	var js := JSON.stringify({"blocks": head, "kinds": kinds.keys()}).to_utf8_buffer()
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var f := FileAccess.open(LastCity.DIR + "far.bin", FileAccess.WRITE)
	f.store_buffer("FARS".to_ascii_buffer())
	f.store_32(js.size())
	f.store_32(raw.size())
	f.store_32(z.size())
	f.store_buffer(js)
	f.store_buffer(z)
	print("FAR %d blocks, %d -> %d triangles, coarser %s (%d), %d kB" % [head.size(), was, now, coarse, had, z.size() / 1024])
	get_tree().quit()
