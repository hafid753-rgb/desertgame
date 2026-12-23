extends Node3D
## The district's houses, drawn: plastered or bare block walls on the mapped
## footprints (zeina_map.json), with windows, steel doors, shutters, balconies,
## shops with their signs on the street side, and what stands on roofs here.
## tevragh_zeina.gd keeps their collision; nothing here has any.
const Y := Vector3.UP
const STOREY := 3.24
const PAINTS := ["e4dcc8", "efe9dc", "d9c39c", "d8b48c", "e6d6bd", "cfae86", "dcc8b8", "c9b7a0", "e9e2d2", "d2a884", "bfc4bc", "d8cfa8"]
const TRIMS := ["f2eee4", "e6ddca", "b98f63", "8b9a94", "efe6d4", "c7b08c"]
const STEEL := ["3d5a4a", "2f4a63", "6b3b2c", "8a8577", "4a4038", "9aa39c", "5b6d70"]
const SHOPS := [["صيدلية السلام", "PHARMACIE  ES-SALAM", "1f7a4d"], ["مخبزة النور", "BOULANGERIE  ENNOUR", "8c4a1c"], ["مكتبة الأمل", "LIBRAIRIE  EL AMEL", "1f4f7a"], ["خياط عصري", "COUTURE  MODERNE", "6b2453"], ["حلاق الشباب", "COIFFURE  DES JEUNES", "9c2a22"],
	["مطعم الواحة", "RESTAURANT  L'OASIS", "a8661a"], ["قطع غيار السيارات", "PIÈCES  AUTO", "2b2f36"], ["بيع الهواتف", "TÉLÉPHONES  ·  ACCESSOIRES", "17626b"], ["مقهى تفرغ زينة", "CAFÉ  TEVRAGH ZEINA", "5a3a22"], ["مغسلة", "PRESSING", "2d6aa3"]]
var district: Node3D
var _st := {}
var _put := {}                  # part -> cell -> [transforms, colours]
var _far_road: Image
static var _font: FontFile


static func font() -> FontFile:
	if _font == null:
		_font = load("res://game/art/third_party/fonts/cairo_arabic_700.woff2")
		_font.fallbacks = [load("res://game/art/third_party/fonts/cairo_latin_700.woff2")]
	return _font


func _surface(key: String) -> SurfaceTool:
	if not _st.has(key):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = s
	return _st[key]


## A wall from a to b (their y is its foot), h high, seen from `out`.
func _wall(cell: String, a: Vector3, b: Vector3, h: float, out: Vector3, col: Color, id: float, block: float, tall: float, base := 0.0) -> void:
	var s := _surface(cell)
	var L := a.distance_to(b)
	var c := Color(col.r, col.g, col.b, tall / 20.0).srgb_to_linear()
	c.a = clampf(tall / 20.0, 0.0, 1.0)
	var q := [[a, 0.0, base], [b, L, base], [b + Y * h, L, base + h], [a + Y * h, 0.0, base + h]]
	var order := [0, 1, 2, 0, 2, 3]
	if (b - a).cross(Y).dot(out) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		s.set_normal(out)
		s.set_color(c)
		s.set_uv(Vector2(q[i][1], q[i][2]))
		s.set_uv2(Vector2(id, block))
		s.set_tangent(Plane((b - a).normalized(), 1.0 if (b - a).cross(Y).dot(out) > 0.0 else -1.0))
		s.add_vertex(q[i][0])


func _part(n: String, at: Vector3, out: Vector3, tint := Color.WHITE, s := Vector3.ONE) -> void:
	var c := Vector2i(floori(at.x / 48.0), floori(at.z / 48.0))
	if not _put.has(n):
		_put[n] = {}
	if not _put[n].has(c):
		_put[n][c] = [[], []]
	_put[n][c][0].append(Transform3D(Basis(Y.cross(out) * s.x, Y * s.y, out * s.z), at))
	_put[n][c][1].append(tint)


## How far on a mapped road this point is, metres (under -8: far off).
func _road(p: Vector3) -> float:
	var x := clampi(int((p.x + 512.0) * 2.0), 0, 2047)
	var z := clampi(int((p.z + 512.0) * 2.0), 0, 2047)
	return (_far_road.get_pixel(x, z).r - 0.5) * 16.0


func build(d: Node3D, rows: Array) -> void:
	district = d
	_far_road = (load("res://game/shooter/zeina/far_mask.png") as Texture2D).get_image()
	if _far_road.is_compressed():
		_far_road.decompress()
	for row: Array in rows:
		_house(row)
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/zeina_wall.gdshader")
	for l in ["plaster_diff", "plaster_nh", "peeling_diff", "peeling_nh", "stained_diff"]:
		m.set_shader_parameter(l, load("res://game/art/third_party/polyhaven/ground/%s.jpg" % l))
	m.set_shader_parameter("block_diff", load("res://game/art/third_party/polyhaven/tex/m_block_diff.jpg"))
	m.set_shader_parameter("block_nor", load("res://game/art/third_party/polyhaven/tex/m_block_nor.jpg"))
	m.set_shader_parameter("noise", ZeinaProps.noise())
	for key: String in _st:
		var mi := MeshInstance3D.new()
		mi.name = "Walls_" + key
		mi.mesh = (_st[key] as SurfaceTool).commit()
		mi.material_override = m
		add_child(mi)
	_st.clear()
	for n: String in _put:
		var far := n.ends_with("_far")
		var twin: bool = ZeinaProps.mesh(n + "_far") != null
		for c: Vector2i in _put[n]:
			var tr: Array[Transform3D] = []
			tr.assign(_put[n][c][0])
			var mm := ZeinaProps.scatter(self, n, tr, _put[n][c][1], 0.0)
			if mm == null:
				continue
			if twin:
				mm.visibility_range_end = 78.0
				var fm := ZeinaProps.scatter(self, n + "_far", tr, _put[n][c][1], 0.0)
				fm.visibility_range_begin = 78.0
				fm.visibility_range_end = 420.0
				fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif far:
				mm.visibility_range_end = 420.0
				mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mm.visibility_range_end = 150.0
	_put.clear()


func _house(row: Array) -> void:
	var id := int(row[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(id) * 31 + 7
	var poly := PackedVector2Array()
	for v in row[1]:
		poly.append(Vector2(v[0], v[1]))
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return
	var lo := INF
	var hi := -INF
	var mid := Vector2.ZERO
	var area := 0.0
	for i in poly.size():
		var y: float = district.height_at(poly[i].x, poly[i].y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
		mid += poly[i]
		area += poly[i - 1].cross(poly[i]) * 0.5
	mid /= poly.size()
	# (the same storeys as the collision: tevragh_zeina.gd _compound)
	var palace := id == 453754197
	var floors := int(row[2])
	if floors < 1:
		floors = 1 + absi(id * 17) % 3 if absf(area) > 150.0 else 1
		if palace or id == 1010183915:
			floors = 4
	var top := hi + floors * STOREY
	var dist := mid.length()
	var seed_ := rng.randf()
	var block := 1.0 if rng.randf() < 0.13 and not palace and floors < 4 else 0.0
	var col := Color(PAINTS[rng.randi() % PAINTS.size()])
	var trim := Color(TRIMS[rng.randi() % TRIMS.size()])
	var steel := Color(STEEL[rng.randi() % STEEL.size()])
	var style: String = ["window_slide", "window_grille", "window_shut", "window_arch", "window_slide", "window_grille"][rng.randi() % 6]
	if palace:
		style = "window_arch"
		col = Color("e9dfc9")
	var cell := "%d_%d" % [floori(mid.x / 128.0), floori(mid.y / 128.0)]
	# the roof and its parapet
	var s := _surface(cell)
	var rc := (col.darkened(0.18) if block < 0.5 else Color("a59a8a")).srgb_to_linear()
	rc.a = 1.0
	for k in range(0, idx.size(), 3):
		var t := [poly[idx[k]], poly[idx[k + 1]], poly[idx[k + 2]]]
		if (t[1] - t[0]).cross(t[2] - t[0]) < 0.0:
			t = [t[0], t[2], t[1]]
		for v: Vector2 in t:
			s.set_normal(Y)
			s.set_color(rc)
			s.set_uv(Vector2(v.x, 40.0 + v.y))
			s.set_uv2(Vector2(seed_, 0.0))
			s.set_tangent(Plane(Vector3.RIGHT, 1.0))
			s.add_vertex(Vector3(v.x, top, v.y))
	# which side has the street
	var best := -1
	var best_v := -99.0
	for i in poly.size():
		var a := poly[i - 1]
		var b := poly[i]
		if a.distance_to(b) < 5.0:
			continue
		var out2 := Vector2(b.y - a.y, a.x - b.x).normalized() * signf(area)
		var v := -99.0
		for k in [3.0, 7.0, 11.0]:
			var p: Vector2 = (a + b) * 0.5 + out2 * float(k)
			v = maxf(v, _road(Vector3(p.x, 0, p.y)) - float(k) * 0.15)
		v += a.distance_to(b) * 0.02
		if v > best_v:
			best_v = v
			best = i
	var shops := best_v > -2.5 and floors > 1 and block < 0.5 and not palace and rng.randf() < 0.75
	var dado_far := dist > 330.0
	for i in poly.size():
		var a := Vector3(poly[i - 1].x, lo - 0.2, poly[i - 1].y)
		var b := Vector3(poly[i].x, lo - 0.2, poly[i].y)
		var L := a.distance_to(b)
		if L < 0.05:
			continue
		var out := Y.cross(b - a).normalized() * signf(area)
		_wall(cell, a, b, top + 0.62 - a.y, out, col, seed_, block, top + 0.62 - a.y)
		# the parapet's own back and cap
		var ia := a - out * 0.16 + Y * (top - a.y)
		var ib := b - out * 0.16 + Y * (top - b.y)
		_wall(cell, ia, ib, 0.62, -out, col.darkened(0.1), seed_, block, 0.62, 2.0)
		if dist < 330.0:
			_cap(a + Y * (top + 0.62 - a.y), b + Y * (top + 0.62 - b.y), out, trim if block < 0.5 else Color("a59a8a"))
		if L < 2.7 or dado_far:
			continue
		var t := (b - a).normalized()
		var right := Y.cross(out)          # along the wall as seen from outside
		var bays := clampi(floori(L / 3.4), 1, 18)
		var front := i == best
		var door_bay := bays / 2 if front else -1
		for level in floors:
			var y := hi + level * STOREY
			for k in bays:
				var p := a + t * L * (k + 0.5) / bays
				p.y = y
				if level == 0 and k == door_bay and not (shops and bays > 2):
					_part("door_steel", p + Y * 0.02, out, steel)
					continue
				if level == 0 and front and shops and k % 2 == 0 and k / 2 < 3:
					_shop(p, out, rng, L / bays)
					continue
				if block > 0.5:
					if rng.randf() < 0.45:
						_part("window_slide", p + Y * 0.95, out, Color("a59a8a"))
					continue
				if rng.randf() < 0.10:
					continue
				var w := style
				if rng.randf() < 0.14:
					w = "window_shut"
				if level > 0 and front and k % 3 == 1 and floors > 1 and not palace:
					_part("balcony", p + Y * 0.02, out, trim)
					_part("window_wide", p + Y * 0.12, out, trim, Vector3(0.92, 1.55, 1.0))
					continue
				_part(w, p + Y * 0.92, out, trim)
				if dist < 200.0 and rng.randf() < 0.17:
					_part("aircon" if rng.randf() < 0.6 else "aircon_rusted", p + Y * 0.10 + right * 1.15 + out * 0.20, out)
	if dist > 330.0:
		return
	# the roof: tank, dish, aerial, and on unfinished houses the next floor's iron
	var c3 := Vector3(mid.x, top, mid.y)
	if absf(area) > 60.0:
		for k in (2 if absf(area) > 260.0 else 1):
			var p := c3 + Vector3(rng.randf_range(-2.6, 2.6), 0, rng.randf_range(-2.6, 2.6)) + Vector3(k * 1.7, 0, 0)
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), poly):
				_part("water_tank", p, Vector3.BACK.rotated(Y, rng.randf() * TAU), Color.WHITE)
		if rng.randf() < 0.8:
			var p := c3 + Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
			if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), poly):
				_part("dish", p, Vector3(0.75, 0, 0.66).normalized(), Color.WHITE, Vector3.ONE * rng.randf_range(0.9, 1.5))
		if rng.randf() < 0.45:
			_part("aerial", c3 + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)), Vector3.RIGHT)
	if block > 0.5 and dist < 260.0:
		for v in poly:
			var q := Vector3(v.x, top + 0.55, v.y) + (c3 - Vector3(v.x, top, v.y)).normalized() * 0.35
			_part("rebar", q, Vector3.BACK.rotated(Y, rng.randf() * TAU), Color.WHITE, Vector3(0.35, 1.0, 0.35))


func _cap(a: Vector3, b: Vector3, out: Vector3, col: Color) -> void:
	var L := a.distance_to(b)
	_part("cap", (a + b) * 0.5 - out * 0.08, out, col, Vector3(L + 0.06, 1.0, 1.0))


func _shop(p: Vector3, out: Vector3, rng: RandomNumberGenerator, wide: float) -> void:
	var k := minf(1.35, (wide - 0.5) / 2.1)
	_part("shutter_window" if rng.randf() < 0.75 else "shutter_window_tagged", p + Y * 0.05 + out * 0.06, out, Color.WHITE, Vector3(k, 1.32, 1.0))
	var shop: Array = SHOPS[rng.randi() % SHOPS.size()]
	_part("shop_sign", p + Y * 2.78 + out * 0.08, out, Color(shop[2]), Vector3(k * 1.05, 1.0, 1.0))
	if Vector2(p.x, p.z).length() > 170.0:
		return
	for q in [[shop[0], 0.27, 0.13], [shop[1], 0.12, -0.14]]:
		var l := Label3D.new()
		l.font = font()
		l.text = q[0]
		l.font_size = 72
		l.pixel_size = float(q[1]) / 72.0 * minf(1.0, k)
		l.outline_size = 0
		l.modulate = Color("f1e9d6")
		l.shaded = true
		l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		l.transform = Transform3D(Basis(Y.cross(out), Y, out), p + Y * (2.78 + float(q[2])) + out * 0.135)
		l.visibility_range_end = 120.0
		add_child(l)
