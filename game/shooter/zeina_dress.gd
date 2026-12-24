extends Node3D
## Dresses the district (tevragh_zeina.gd): the ground's material, sand drifts,
## trees, cars, the street's pieces and the small things lying about. What
## stands where is zeina/plan.json (tools/zeina/plan.py); the models are
## ZeinaProps'. Only what the plan calls solid gets collision.
const PBR := "res://game/art/third_party/pbr/"
const GROUND := "res://game/art/third_party/polyhaven/ground/"
const Y := Vector3.UP
var district: Node3D            # height_at, cover (StreetCover), structure
var plan: Dictionary
static var _ground := {}


static func ground(base: int) -> ShaderMaterial:
	if _ground.has(base):
		return _ground[base]
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/zeina_ground.gdshader")
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("near_mask", load("res://game/shooter/zeina/near_mask.png"))
	m.set_shader_parameter("far_mask", load("res://game/shooter/zeina/far_mask.png"))
	m.set_shader_parameter("noise", ZeinaProps.noise())
	for l in ["asphalt", "shells", "paving"]:
		m.set_shader_parameter(l + "_diff", load(GROUND + l + "_diff.jpg"))
		m.set_shader_parameter(l + "_nh", load(GROUND + l + "_nh.jpg"))
	m.set_shader_parameter("sand_diff", load(PBR + "aerial_beach_01_diff_2k.jpg"))
	m.set_shader_parameter("sand_nor", load(PBR + "aerial_beach_01_nor_gl_2k.png"))
	_ground[base] = m
	return m


func build(d: Node3D) -> void:
	district = d
	plan = JSON.parse_string(FileAccess.get_file_as_string("res://game/shooter/zeina/plan.json"))
	if district.get("city"):
		_turn(district.city)
	_drifts()
	_trees()
	_scatter()
	_pieces()
	_cars()
	_drivable()


## What was planned beyond the dressed street goes where that place lies now
## (LastCity.turned).
func _turn(city: LastCity) -> void:
	for row in [["trees", 1, 2, 3], ["cars", 2, 3, 4], ["pieces", 1, 2, 3], ["drifts", 0, 1, 5]]:
		for e: Array in plan[row[0]]:
			_turn_one(city, e, row[1], row[2], row[3])
	for n: String in plan["props"]:
		for e: Array in plan["props"][n]:
			_turn_one(city, e, 0, 2, 3)


func _turn_one(city: LastCity, e: Array, ix: int, iz: int, iyaw: int) -> void:
	var p := Vector3(e[ix], 0, e[iz])
	var q := city.turned(p)
	if q != p:
		e[ix] = q.x
		e[iz] = q.z
		e[iyaw] = -float(e[iyaw])


func _on(x: float, z: float, y := 0.0) -> Vector3:
	return Vector3(x, district.height_at(x, z) + y, z)


# --- sand -----------------------------------------------------------------------------------

## A drift: steeper on its lee side, running out to nothing at the rim (where
## the baked ground is already sand, so no edge shows).
func _drifts() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n0 := 0
	for d: Array in plan["drifts"]:
		var r := Basis(Y, float(d[5]))
		var nu := 40
		var nv := 22
		var pts: Array[Vector3] = []
		for j in nv + 1:
			for i in nu + 1:
				var u := lerpf(-1.25, 1.25, i / float(nu))
				var v := lerpf(-1.25, 1.25, j / float(nv))
				pts.append(_drift_at(d, r, u, v))
		for j in nv + 1:
			for i in nu + 1:
				var k := j * (nu + 1) + i
				var a := pts[j * (nu + 1) + maxi(i - 1, 0)]
				var b := pts[j * (nu + 1) + mini(i + 1, nu)]
				var c := pts[maxi(j - 1, 0) * (nu + 1) + i]
				var e := pts[mini(j + 1, nv) * (nu + 1) + i]
				var n := (e - c).cross(b - a).normalized()
				st.set_normal(n if n.y > 0.0 else -n)
				st.add_vertex(pts[k])
		for j in nv:
			for i in nu:
				var a := n0 + j * (nu + 1) + i
				var q := [a, a + 1, a + nu + 2, a, a + nu + 2, a + nu + 1]
				for x in q:
					st.add_index(x)
					faces.append(pts[x - n0])
		n0 += pts.size()
	var mi := MeshInstance3D.new()
	mi.name = "Drifts"
	mi.mesh = st.commit()
	mi.material_override = ground(2)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "DriftSand"
	body.add_to_group("sand")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	add_child(body)


func _drift_at(d: Array, r: Basis, u: float, v: float) -> Vector3:
	var x := float(d[0])
	var z := float(d[1])
	var w := r * Vector3(u * float(d[2]), 0, v * float(d[3]))
	var wob := 0.10 * sin(3.1 * u + x) + 0.07 * sin(5.3 * v + z) + 0.05 * sin(7.7 * u * v + x * 0.7)
	var q := sqrt(u * u + v * v) + wob
	var f := 1.0 - smoothstep(0.0, 1.10, q)
	# the crest sits towards the lee (+v): a long rise, a short fall
	var crest := smoothstep(-1.1, 0.35, v) * (1.0 - smoothstep(0.30, 1.05, v)) * 1.25
	var h := float(d[4]) * f * lerpf(0.55, 1.0, crest) * (1.0 + 0.10 * sin(u * 9.0 + v * 3.0))
	return _on(x + w.x, z + w.z, h - 0.035 * smoothstep(0.75, 1.15, q))


# --- trees and small things ----------------------------------------------------------------------

func _trees() -> void:
	for t: Array in plan["trees"]:
		var b := Basis(Y, float(t[3])).scaled(Vector3.ONE * float(t[4]))
		ZeinaProps.tree(self, t[0], Transform3D(b, _on(t[1], t[2], -0.05)), 34.0 if String(t[0]).begins_with("palm") else 40.0)


## Things small enough to vanish in the distance without being missed.
const REACH := {"stone": 34.0, "rock": 60.0, "bottle": 38.0, "tin": 34.0, "grass": 42.0, "weed": 38.0, "plant": 34.0, "branch": 45.0, "chunk": 95.0, "bush_c": 60.0, "bush_d": 60.0}


func _scatter() -> void:
	for n: String in plan["props"]:
		var places: Array[Transform3D] = []
		for p: Array in plan["props"][n]:
			var b := Basis(Y, float(p[3])) * Basis(Vector3.RIGHT, float(p[5])) * Basis(Vector3.BACK, float(p[6]))
			places.append(Transform3D(b.scaled(Vector3.ONE * float(p[4])), _on(p[0], p[2], p[1])))
		var reach := 0.0
		for k: String in REACH:
			if n.begins_with(k):
				reach = REACH[k]
		var tints := []
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(n)
		for i in places.size():
			var t := rng.randf_range(0.82, 1.06)
			tints.append(Color(t, t * rng.randf_range(0.97, 1.02), t * rng.randf_range(0.93, 1.02)))
		# batches by neighbourhood, so that what is behind the camera is not drawn
		var cells := {}
		for i in places.size():
			var c := Vector2i(floori(places[i].origin.x / 32.0), floori(places[i].origin.z / 32.0))
			if not cells.has(c):
				cells[c] = []
			cells[c].append(i)
		for c in cells:
			var tr: Array[Transform3D] = []
			var ti := []
			for i: int in cells[c]:
				tr.append(places[i])
				ti.append(tints[i])
			var mm := ZeinaProps.scatter(self, n, tr, ti, reach)
			if mm and n.begins_with("stone"):
				mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- set pieces ---------------------------------------------------------------------------------------

func put(n: String, at: Vector3, yaw := 0.0, s := 1.0, tint := Color.WHITE, pitch := 0.0, roll := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = ZeinaProps.mesh(n)
	m.transform = Transform3D((Basis(Y, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)).scaled(Vector3.ONE * s), at)
	if tint != Color.WHITE:
		for i in m.mesh.get_surface_count():
			var mat := (m.mesh.surface_get_material(i) as ShaderMaterial).duplicate() as ShaderMaterial
			mat.set_shader_parameter("base", tint)
			m.set_surface_override_material(i, mat)
	add_child(m)
	return m


func solid(at: Vector3, size: Vector3, yaw := 0.0, street := true) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = at + Y * size.y * 0.5
	cs.rotation.y = yaw
	(district.cover if street else district.structure).add_child(cs)


func text(at: Vector3, words: String, size: float, col: Color, yaw := 0.0, lines := 1.0) -> void:
	var l := Label3D.new()
	l.text = words
	l.font = preload("res://game/shooter/zeina_houses.gd").font()
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.outline_size = 0
	l.modulate = col
	l.line_spacing = -12.0 * lines
	l.position = at
	l.rotation.y = yaw
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	add_child(l)


## The parked and the abandoned. The wrecks on the avenue keep the boxes that
## tevragh_zeina.gd gives them; the rest get theirs here.
func _cars() -> void:
	var i := 0
	for c: Array in plan["cars"]:
		var at := _on(c[2], c[3])
		var n := ZeinaProps.car(c[0], c[1], c[5], i + 1)
		n.name = "Car%d" % i
		n.transform = Transform3D(Basis(Y, float(c[4])), at)
		add_child(n)
		if i > 5:
			solid(at + Y * 0.26, Vector3(4.5, 0.65, 1.7), float(c[4]))
		var pick: bool = c[0] == "pickup"
		var cab := Basis(Y, float(c[4])) * Vector3(0.35 if pick else -0.25, 0.9, 0)
		solid(at + cab, Vector3(1.6 if pick else 2.1, 0.80 if pick else 0.48, 1.4), float(c[4]), false)
		i += 1


## The pickups he can drive, at the kerbs: [paint, state, x, z, yaw]. Not in the
## plan: they leave, so no sand has gathered behind them.
const DRIVE := [["white", "dusty", 5.6, -27.2, 0.02], ["blue", "dusty", -14.6, -26.95, 3.12]]
func _drivable() -> void:
	var i := 0
	for d: Array in DRIVE:
		var c := DrivenPickup.new()
		c.name = "Pickup%d" % i
		c.paint = d[0]
		c.look_state = d[1]
		c.seed_ = 3 + i * 4
		c.ground_at = sand_at
		c.add_to_group("vehicles")
		add_child(c)
		c.global_transform = Transform3D(Basis(Y, float(d[4])), _on(d[2], d[3]) + Y * 0.04)
		i += 1


## How much loose sand lies at a place: 0 clean asphalt .. 1 sand (the masks the
## ground's shader draws from).
var _near: Image
var _far: Image
func sand_at(p: Vector3) -> float:
	if _near == null:
		_near = (load("res://game/shooter/zeina/near_mask.png") as Texture2D).get_image()
		_far = (load(LastCity.DIR + "ground.png" if district.get("city") else "res://game/shooter/zeina/far_mask.png") as Texture2D).get_image()
		for im in [_near, _far]:
			if (im as Image).is_compressed():
				(im as Image).decompress()
	var u := (p.x + 96.0) / 192.0
	var v := (p.z + 62.0) / 96.0
	var c: Color
	var span := 4.0
	if u > 0.0 and v > 0.0 and u < 1.0 and v < 1.0:
		c = _near.get_pixel(int(u * (_near.get_width() - 1)), int(v * (_near.get_height() - 1)))
	else:
		u = clampf((p.x + 512.0) / 1024.0, 0.0, 1.0)
		v = clampf((p.z + 512.0) / 1024.0, 0.0, 1.0)
		c = _far.get_pixel(int(u * (_far.get_width() - 1)), int(v * (_far.get_height() - 1)))
		span = 16.0
	var road := clampf((c.r - 0.5) * span + 0.5, 0.0, 1.0)       # (signed distance to the road's edge)
	return clampf(maxf(c.g, 1.0 - road), 0.0, 1.0)


func _pieces() -> void:
	for p: Array in plan["pieces"]:
		var x := float(p[1])
		var z := float(p[2])
		var yaw := float(p[3])
		var at := _on(x, z)
		var f := Basis(Y, yaw)
		match p[0]:
			"container":
				# its open side to the street
				put("container", at, yaw)
				solid(at, Vector3(6.06, 2.59, 2.44), yaw)
				text(at + f * Vector3(0.2, 2.98, 1.215), "بقالة البركة", 0.30, Color("7c1f17"), yaw)
				text(at + f * Vector3(0.2, 2.72, 1.215), "ÉPICERIE  EL  BARAKA", 0.15, Color("23465c"), yaw)
				for q in [["crate_yellow", Vector3(-2.35, 0, 1.75), 0.2], ["crate_red", Vector3(-2.3, 0.26, 1.72), 0.5], ["gas_bottle", Vector3(2.55, 0, 1.6), 0.0], ["gas_bottle", Vector3(2.92, 0, 1.55), 1.0], ["gas_small", Vector3(2.7, 0, 1.95), 2.0], ["plastic_chair", Vector3(-1.2, 0, 2.6), 2.8], ["sack", Vector3(1.2, 0, 1.75), 0.4], ["sack", Vector3(0.7, 0, 1.8), 1.9], ["aircon_rusted", Vector3(-3.28, 1.5, 0.2), -PI / 2]]:
					put(q[0], at + f * (q[1] as Vector3), yaw + float(q[2]))
			"stall", "stall_b":
				put(p[0], at, yaw)
				solid(at + f * Vector3(0, 0, 0.15), Vector3(2.4, 0.85, 1.1), yaw)
				for q in [["crate_yellow", Vector3(-0.8, 0, -0.75), 0.1], ["crate_pink", Vector3(-0.25, 0, -0.8), 0.3], ["crate_yellow", Vector3(-0.75, 0.25, -0.78), 0.4], ["crate_wood", Vector3(0.7, 0, -0.75), 0.0], ["stool", Vector3(0.1, 0, -1.4), 0.0], ["sack", Vector3(1.35, 0, 1.0), 1.0], ["drum_blue_plastic", Vector3(-1.75, 0, 0.5), 0.0]]:
					put(q[0], at + f * (q[1] as Vector3), yaw + float(q[2]))
			"khaima":
				put("khaima", at, yaw)
				for sx in [-1, 1]:
					solid(at + f * Vector3(sx * 0.4, 0, 0), Vector3(0.12, 2.5, 0.12), yaw, false)
			"kiosk":
				put("kiosk", at, yaw)
				solid(at, Vector3(2.1, 2.35, 1.6), yaw)
				text(at + f * Vector3(0, 2.19, 0.82), "شحن الهاتف  ·  RECHARGE", 0.13, Color("ece4cf"), yaw)
				put("plastic_chair", at + f * Vector3(1.6, 0, 1.0), yaw + 0.5)
				put("cardboard", at + f * Vector3(-1.4, 0, 0.6), yaw + 0.9)
			"cart":
				put("cart", at, yaw)
				solid(at, Vector3(2.05, 1.0, 1.1), yaw)
				for s in [-1, 1]:
					var w := at + f * Vector3(-0.15, 0.30, 0.66 * s)
					put("tyre", w, yaw, 1.0, Color.WHITE, 0.0, 0.0)
					put("rim", w, yaw, 0.95)
				for q in [Vector3(-0.55, 0.755, 0.0), Vector3(0.12, 0.70, 0.0)]:
					put("drum_blue_plastic", at + f * q, yaw + 0.3)
				put("jerrycan_plastic", at + f * Vector3(0.72, 0.655, 0.22), yaw + 0.4)
			"sandbags":
				put("sandbags", at, yaw)
			"burn_barrel":
				put("barrel_stove", at, yaw)
				put("log", at + Vector3(0.55, 0.0, 0.5), 0.8, 0.45)
			"lamp_down":
				var m := put("lamp", at + Y * 0.12, yaw)
				m.transform = Transform3D(Basis(Y, yaw) * Basis(Vector3.BACK, PI / 2 - 0.045), at + Y * 0.10)
			"slab_pile":
				# two torn-off strips of the terrace over the heap
				for q in [[Vector3(-1.2, 0.42, 0.3), 0.4, 2.1, 0.30, 0.22], [Vector3(0.9, 0.30, -0.4), 1.7, 1.8, -0.35, 0.10], [Vector3(0.1, 0.75, 0.6), 2.6, 1.7, 0.24, -0.42], [Vector3(-0.4, 0.18, -1.5), 0.9, 1.5, -0.12, 0.2]]:
					put("chunk_a", at + (q[0] as Vector3), q[1], q[2], Color.WHITE, q[3], q[4])
				solid(at + Vector3(-0.2, 0, 0.1), Vector3(3.6, 0.62, 2.0), 0.0)
