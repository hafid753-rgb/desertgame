extends RefCounted
## FASQ's rooms, lobby, restaurant and terraces furnished with proper models
## (ZeinaProps: tools/zeina/hotel.py and slim.py hotel). tevragh_zeina.gd says
## where; one kind on one floor is one draw call, seen from near it only. The
## collision stays simple boxes. `sky` is how much daylight reaches a thing.
const Y := Vector3.UP
const LOW := {"h_lamp": 26.0, "h_setting": 20.0, "h_monitor": 30.0, "h_sconce": 30.0, "h_rail": 26.0, "h_rack": 26.0, "side_table": 28.0, "vase": 26.0, "bowl": 20.0, "alarm": 16.0, "kettle": 18.0, "suitcase": 28.0, "stone": 24.0, "chunk": 30.0, "tin": 22.0, "bottle": 24.0, "cardboard": 30.0,
	"h_sofa": 60.0, "h_counter": 90.0, "h_blot": 40.0, "h_swing": 80.0, "h_table_stone": 80.0, "h_chair_cane": 60.0, "h_trough": 90.0, "h_pendant": 60.0, "h_curtain": 75.0, "weed": 50.0, "grass": 50.0, "bush": 60.0, "shrub": 60.0}
const OPEN := ["h_curtain", "h_curtain_torn", "h_table_stone", "h_chair_cane", "h_swing", "h_trough", "weed_b", "weed_c", "weed_d", "grass_b", "grass_c", "bush_d"]      # seen from the street, and in the sun: these throw real shadows
var d: Node3D                                  # the district
var pieces := {}
var floors := {}                               # material -> [Rect2, y, daylight at its near and far edge]
var eyes := {}                                 # storey -> what is only seen on it
var rng := RandomNumberGenerator.new()         # its own, so that the street keeps its layout


func _init(district: Node3D) -> void:
	d = district
	rng.seed = 7717


## The facade's inner line in the middle of the front bends in (_outline).
static func front(x: float) -> float:
	return 2.35 + 4.3 * exp(-x * x / 33.0)


func put(name_: String, at: Vector3, yaw := 0.0, sky := 0.6, tint := Color.WHITE, size := Vector3.ONE, tilt := Vector3.ZERO) -> void:
	var b := Basis(Y, yaw) * Basis.from_euler(tilt) * Basis.from_scale(size)
	var k := "%s|%d|%d" % [name_, 0 if at.y < 4.3 else 1 + floori((at.y - 4.3) / 3.8), floori((at.x + 60.0) / 17.0)]
	if not pieces.has(k):
		pieces[k] = [name_, [], []]
	pieces[k][1].append(Transform3D(b, at))
	pieces[k][2].append(Color(tint.r, tint.g, tint.b, sky))


## The soft dark under a thing on the floor.
func blot(at: Vector3, size: Vector2, yaw := 0.0, k := 0.62) -> void:
	put("h_blot", at + Y * 0.013, yaw, k, Color.WHITE, Vector3(size.x, 1, size.y))


## Collision alone; the thing itself is a model.
func stop(p: Vector3, size: Vector3, yaw := 0.0, street := false) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	d._collision(d.cover if street else d.structure, sh, p, yaw)


## A floor's finish, one metre to a square, the daylight falling off inwards.
func lay(mat: String, r: Rect2, y: float, tile: float, near: float, far: float, tint := Color.WHITE) -> void:
	if not floors.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		floors[mat] = [st, 0]
	var st: SurfaceTool = floors[mat][0]
	var nx := maxi(1, roundi(r.size.x / 1.7))
	var nz := maxi(1, roundi(r.size.y / 1.7))
	var n0: int = floors[mat][1]
	for j in nz + 1:
		for i in nx + 1:
			var p := Vector2(r.position.x + r.size.x * i / nx, r.position.y + r.size.y * j / nz)
			st.set_normal(Y)
			st.set_tangent(Plane(1, 0, 0, -1))
			st.set_uv(p / tile)
			var c := tint
			c.a = lerpf(near, far, float(j) / nz)
			st.set_color(c)
			st.add_vertex(Vector3(p.x, y, p.y))
	for j in nz:
		for i in nx:
			var a := n0 + j * (nx + 1) + i
			for k in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	floors[mat][1] = n0 + (nx + 1) * (nz + 1)


func finish() -> void:
	for k in pieces:
		var e: Array = pieces[k]
		var places: Array[Transform3D] = []
		places.assign(e[1])
		var reach := 42.0
		for w: String in LOW:
			if String(e[0]).begins_with(w):
				reach = LOW[w]
		# (measured from the middle of the group, which is up to 9 m from its edge)
		var n := ZeinaProps.scatter(d, e[0], places, e[2], reach + 9.0)
		if n:
			n.name = "Hotel_" + String(k).replace("|", "_")
			n.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if not e[0] in OPEN:
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if not eyes.has(int(String(k).get_slice("|", 1))):
					eyes[int(String(k).get_slice("|", 1))] = []
				eyes[int(String(k).get_slice("|", 1))].append(n)
	for mat: String in floors:
		var mi := MeshInstance3D.new()
		mi.name = "Finish_" + mat
		mi.mesh = (floors[mat][0] as SurfaceTool).commit()
		mi.material_override = ZeinaProps.material(mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(mi)
	pieces.clear()
	floors.clear()
	var w := Storeys.new()
	w.name = "HotelStoreys"
	w.things = eyes
	d.add_child(w)


## Rooms are drawn from their own storey (and the stairs from the next ones);
## from the street only the ground floor and the restaurant above it.
class Storeys extends Node:
	var things := {}
	var last := Vector2i(-9, -9)

	func _process(_t: float) -> void:
		var c := get_viewport().get_camera_3d()
		if c == null:
			return
		var p := c.global_position
		var see := Vector2i(0, 1)
		if absf(p.x) < 32.0 and p.z > -3.0 and p.z < 27.0:
			var y := p.y - 0.4
			var f := 0 if y < 4.4 else 1 + floori((y - 4.4) / 3.8)
			var stairs := p.x > 5.0 and p.x < 10.2 and p.z > 10.4
			see = Vector2i(f - 1, f + 1) if stairs else Vector2i(f, f)
		if see == last:
			return
		last = see
		for f: int in things:
			for n: Node3D in things[f]:
				n.visible = f >= see.x and f <= see.y


# --- a room -----------------------------------------------------------------------------------

## x, y: the middle of its door on the corridor; three kinds of leaving.
func suite(x: float, y: float, rear: bool, number: int, burnt: bool) -> void:
	var s := -1.0 if rear else 1.0
	var door := Vector3(x, y, 12.3 if rear else 8.1)
	var p := door - Vector3.BACK * s * 2.9
	var deep := 7.25 if rear else 5.6                                   # door to window
	var soot := Color(0.16, 0.14, 0.13)
	var ash := Color(0.30, 0.27, 0.25)
	var how := number % 5
	var lit := 0.72 if not rear else 0.55
	# the bed's end of the room: x + 2.53 is the wall
	put("h_headboard", p + Vector3(2.53, 0, 0), -PI / 2, lit, ash if burnt else Color.WHITE)
	stop(p + Vector3(2.47, 1.03, 0), Vector3(0.10, 2.06, 3.7))
	var bed := "h_bed_bare" if burnt or how == 3 else ("h_bed_slept" if how in [1, 4] else "h_bed")
	put(bed, p + Vector3(1.40, 0, 0), -PI / 2, lit, soot if burnt else Color(1, 1, 1))
	stop(p + Vector3(1.40, 0.29, 0), Vector3(2.05, 0.58, 1.90))
	blot(p + Vector3(1.36, 0.022, 0), Vector2(2.75, 2.65), 0.0, 0.85)
	if not burnt:
		put("h_rug", p + Vector3(0.62, 0.012, 0.0), PI / 2, lit, Color.WHITE, Vector3(0.95, 1, 0.80))
	for i in [-1, 1]:
		var n := p + Vector3(2.27, 0, i * 1.34)
		put("h_nightstand", n, -PI / 2, lit * 0.9, ash if burnt else Color.WHITE)
		stop(n + Y * 0.26, Vector3(0.46, 0.52, 0.60))
		blot(n + Vector3(-0.04, 0, 0), Vector2(0.95, 1.05))
		if burnt:
			continue
		if how == 1 and i == 1:                                       # knocked over
			put("h_lamp", p + Vector3(1.62, 0.17, i * 1.62), rng.randf() * TAU, lit, Color.WHITE, Vector3.ONE, Vector3(1.45, 0, 0))
		else:
			put("h_lamp", n + Vector3(0.05, 0.521, 0), rng.randf() * TAU, lit)
		if i == -1 and number % 2 == 0:
			put("alarm_clock", n + Vector3(-0.12, 0.521, 0.17), -PI / 2 + 0.3, lit)
	# desk, mirror and screen on the wall across
	put("h_desk", p + Vector3(-2.255, 0, 0), PI / 2, lit, ash if burnt else Color.WHITE)
	stop(p + Vector3(-2.255, 0.39, 0), Vector3(0.55, 0.78, 2.5))
	blot(p + Vector3(-2.18, 0, 0), Vector2(1.05, 3.0))
	put("h_mirror", p + Vector3(-2.53, 1.52, -0.48), PI / 2, lit * 0.8, ash if burnt else Color.WHITE)
	put("h_screen", p + Vector3(-2.53, 1.46, 0.72), PI / 2, lit, ash if burnt else Color.WHITE)
	var chair := p + Vector3(-1.62, 0, -0.42)
	if how == 1 or burnt:
		put("chair_dining", chair + Vector3(0.1, 0.24, -0.35), 1.1 + number, lit, soot if burnt else Color.WHITE, Vector3.ONE, Vector3(-PI / 2 + 0.03, 0, 0))
	else:
		put("chair_dining", chair, -PI / 2 + rng.randf_range(-0.5, 0.5), lit)
	blot(chair, Vector2(0.95, 0.95), 0.0, 0.5)
	if not burnt:
		if number % 3 != 1:
			put("kettle_electric", p + Vector3(-2.30, 0.778, 0.62), 0.8, lit)
		if number % 2 == 1:
			put("vase_white" if number % 4 == 1 else "bowl_wood", p + Vector3(-2.32, 0.778, -1.02), 0.0, lit)
	# the door stands open against the wall beside it
	put("h_door", door + Vector3(-2.47, 0.0, -s * 0.10), PI / 2 * s, lit * 0.6, ash if burnt else Color.WHITE)
	# by the window
	var win := 19.45 if rear else maxf(front(x - 1.4), front(x + 1.4)) + 0.20
	var at := Vector3(x, y, win)
	var sun := 0.95 if not rear else 0.8
	if not burnt:
		put("h_rail", at + Y * 3.28, 0.0, sun, Color.WHITE, Vector3(1.45, 1, 1))
		for i in [-1, 1]:
			var torn: bool = how == 3 and i == 1
			put("h_curtain_torn" if torn else "h_curtain", at + Vector3(i * 1.92, 3.27, 0), 0.0 if i < 0 else PI, sun, Color("c9b393") if number % 2 else Color("a9b2ae"))
	else:
		put("h_curtain_torn", at + Vector3(-1.9, 3.27, 0), 0.0, sun, soot)
	var corner := Vector3(x - 1.45, y, win + s * 1.05)
	if burnt:
		put("armchair_wood", corner, 2.4, lit, soot)
	elif rear:
		put("h_sofa_two", Vector3(x + 1.35, y, win - 0.75), PI, sun)
		stop(Vector3(x + 1.35, y + 0.35, win - 0.75), Vector3(1.75, 0.70, 0.92))
		blot(Vector3(x + 1.35, y, win - 0.78), Vector2(2.35, 1.5))
		blot(Vector3(x + 1.25, y, win - 2.0), Vector2(1.25, 1.25), 0.0, 0.45)
		blot(Vector3(x - 0.75, y, win - 1.55), Vector2(1.3, 1.3))
		put("coffee_round", Vector3(x + 1.25, y, win - 2.0), number * 0.7, sun, Color.WHITE, Vector3(0.72, 0.85, 0.72))
		put("armchair_wood", Vector3(x - 0.75, y, win - 1.55), PI * 0.62, sun)
		put("vase_blue", Vector3(x + 1.2, y + 0.42, win - 2.0), 0.0, sun)
	else:
		put("armchair_lounge" if number % 2 else "armchair_wood", corner, 0.75, sun)
		blot(corner, Vector2(1.35, 1.35))
		put("side_table", corner + Vector3(0.82, 0, -0.42), 0.0, sun, Color.WHITE, Vector3(1, 0.78, 1))
		if number % 4 != 2:
			put("vase_brass" if number % 3 == 0 else "vase_white", corner + Vector3(0.82, 0.59, -0.42), 0.0, sun, Color.WHITE, Vector3.ONE * 0.7)
	if burnt:
		rubble(p, 1.75, 26, lit * 0.8, ash)
	elif number % 3 == 0:
		var b := Vector3(x - 0.55, y, door.z - s * 0.62)
		put("h_rack", b + Vector3(1.35, 0, 0), 0.0, lit * 0.8)
		put("suitcase_a" if number % 2 else "suitcase_b", b + Vector3(1.35, 0.50, 0.0), 0.05, lit * 0.8, Color.WHITE, Vector3.ONE, Vector3(-PI / 2, 0, 0))
		stop(b + Vector3(1.35, 0.30, 0), Vector3(0.60, 0.60, 0.46))
		rubble(p - Vector3.RIGHT * 0.9, 1.0, 7, lit * 0.8)
	elif number % 4 == 1:
		rubble(Vector3(x, y, win + s * 0.9), 1.3, 8, sun)


## What fell from ceilings and walls: lumps, block ends, chips.
func rubble(p: Vector3, radius: float, amount: int, sky := 0.6, tint := Color.WHITE) -> void:
	const KINDS := ["chunk_c", "chunk_d", "chunk_e", "chunk_f", "stone_a", "stone_b", "chunk_c", "chunk_f"]
	for i in amount:
		var at := p + Vector3.RIGHT.rotated(Y, rng.randf() * TAU) * radius * sqrt(rng.randf())
		var big := i % 9 == 0
		put("chunk_g" if big else KINDS[rng.randi() % KINDS.size()], at, rng.randf() * TAU, sky, tint * rng.randf_range(0.82, 1.08), Vector3.ONE * (rng.randf_range(0.65, 0.95) if big else rng.randf_range(0.22, 0.75) * (0.6 if i % 2 else 1.0)))


# --- below ------------------------------------------------------------------------------------

## A table for two under its cloth, the lamp above it.
func table(p: Vector3, i: int, sky: float) -> void:
	var gone := i % 7 == 3
	put("h_table_laid", p, rng.randf_range(-0.06, 0.06) + (0.35 if gone else 0.0), sky)
	stop(p + Y * 0.40, Vector3(0.95, 0.80, 0.95))
	blot(p, Vector2(2.1, 2.1), 0.0, 0.7)
	for s in [-1, 1]:
		var c := p + Vector3(0, 0, s * 0.86)
		if (i + s) % 6 == 2:                                          # on its back
			put("chair_dining", c + Vector3(0.35, 0.24, s * 0.15), rng.randf() * TAU, sky, Color.WHITE, Vector3.ONE, Vector3(-PI / 2 + 0.03, 0, 0))
		else:
			put("chair_dining", c, (PI if s > 0 else 0.0) + rng.randf_range(-0.35, 0.35), sky)
			stop(c + Y * 0.24, Vector3(0.45, 0.48, 0.48))
		blot(c, Vector2(0.95, 0.95), 0.0, 0.5)
		if not gone and (i + s) % 5 != 1:
			put("h_setting", p + Vector3(0, 0.803, s * 0.27), (0.0 if s > 0 else PI), sky)
	if i % 2 == 0 and not gone:
		put("vase_white", p + Vector3(0.05, 0.803, 0), 0.0, sky, Color.WHITE, Vector3.ONE * 0.55)
	put("h_pendant_lit" if i % 3 == 0 else "h_pendant", p + Y * 3.36, 0.0, sky, Color.WHITE, Vector3(1.35, 1.35, 1.35))


## The terrace's table for two, cane chairs.
func terrace(p: Vector3, i: int) -> void:
	put("h_table_stone", p, 0.0, 1.0)
	stop(p + Y * 0.745, Vector3(1.4, 0.10, 0.84))
	for s in [-1, 1]:
		var c := p + Vector3(s * 1.02, 0, 0)
		if (i * 3 + s) % 7 == 1:
			put("h_chair_cane", c + Vector3(s * 0.45, 0.27, 0.3), rng.randf() * TAU, 1.0, Color.WHITE, Vector3.ONE, Vector3(-PI / 2 - 0.12, 0, 0))
		else:
			put("h_chair_cane", c, -PI / 2 * s + rng.randf_range(-0.4, 0.4), 1.0)


## A long planter with what still grows in it.
func trough(p: Vector3, i: int, sky := 1.0) -> void:
	put("h_trough", p, 0.0, sky)
	stop(p + Y * 0.36, Vector3(2.6, 0.72, 0.75))
	const KINDS := ["weed_c", "grass_c", "weed_b", "bush_d", "grass_b", "weed_d"]
	for k in 5:
		if (i * 5 + k) % 6 == 4:
			continue
		var n: String = KINDS[(i * 2 + k) % KINDS.size()]
		var h: float = ZeinaProps.mesh(n).get_aabb().size.y if ZeinaProps.mesh(n) else 0.5
		put(n, p + Vector3(-1.0 + 0.5 * k + rng.randf_range(-0.09, 0.09), 0.63, rng.randf_range(-0.12, 0.12)), rng.randf() * TAU, sky, Color(1.0, 0.94, 0.80).lerp(Color(0.86, 0.90, 0.70), rng.randf()), Vector3.ONE * rng.randf_range(0.55, 0.85) / maxf(h, 0.25))


## Where guests waited: a sofa, two armchairs, a stone table on a rug.
func salon(p: Vector3, i: int, sky: float) -> void:
	put("h_rug", p + Vector3(0, 0.018, -1.15), 0.0, sky, Color.WHITE, Vector3(1.12, 1, 1.05))
	put("h_sofa" if i % 2 == 0 else "sofa_leather", p, PI, sky * 0.9, Color.WHITE, Vector3.ONE if i % 2 == 0 else Vector3(1.25, 1.1, 1.15))
	stop(p + Y * 0.40, Vector3(2.5, 0.80, 0.94))
	blot(p, Vector2(3.1, 1.6), 0.0, 0.8)
	blot(p + Vector3(0.05, 0.012, -1.35), Vector2(1.8, 1.8 if i % 2 == 0 else 1.2), 0.0, 0.5)
	put("coffee_round" if i % 2 == 0 else "coffee_wood", p + Vector3(0.05, 0.0, -1.35), 0.4 * i + (PI / 2 if i % 2 else 0.0), sky)
	stop(p + Vector3(0.05, 0.22, -1.35), Vector3(1.1, 0.44, 1.1 if i % 2 == 0 else 0.6))
	put("vase_blue" if i % 2 == 0 else "bowl_wood", p + Vector3(0.12, 0.49 if i % 2 == 0 else 0.39, -1.38), 0.0, sky)
	for s in [-1, 1]:
		if i == 2 and s == 1:
			put("armchair_wood", p + Vector3(1.75, 0.32, -1.9), 2.2, sky, Color.WHITE, Vector3.ONE, Vector3(-PI / 2 + 0.25, 0, 0))
			continue
		put("armchair_lounge" if i % 2 == 0 else "armchair_wood", p + Vector3(s * 1.52, 0.02, -1.55), -s * (PI / 2 - 0.25) + rng.randf_range(-0.2, 0.2), sky)


func reception(p: Vector3) -> void:
	put("h_counter", p, PI, 0.55)
	blot(p + Y * 0.012, Vector2(7.7, 2.0), 0.0, 0.85)
	for x in [-2.0, 0.0, 2.0]:
		if x == 2.0:                                                   # swept off its place
			put("h_monitor", p + Vector3(x + 0.3, 1.13, 0.05), 0.6, 0.55, Color.WHITE, Vector3.ONE, Vector3(-PI / 2 + 0.03, 0, 0))
		else:
			put("h_monitor", p + Vector3(x, 1.10, 0.0), 0.18 * (x + 1.0), 0.55)
	put("vase_blue", p + Vector3(-3.05, 1.10, -0.2), 0.0, 0.6)
	put("vase_brass", p + Vector3(3.1, 1.10, -0.15), 0.0, 0.6, Color.WHITE, Vector3.ONE * 0.8)
	put("bowl_wood", p + Vector3(-1.05, 1.10, -0.3), 0.0, 0.6)
	put("cardboard", p + Vector3(1.2, 1.10, 0.1), 0.5, 0.5, Color.WHITE, Vector3.ONE * 0.7)
	put("h_trolley", p + Vector3(-5.0, 0.02, -4.1), 0.5, 0.6)
	stop(p + Vector3(-5.0, 0.30, -4.1), Vector3(1.1, 0.60, 0.62), 0.5)
	put("suitcase_a", p + Vector3(-5.12, 0.29, -4.1), 0.62, 0.6)
	put("suitcase_b", p + Vector3(-4.85, 0.29, -4.02), 0.40, 0.6)
	put("suitcase_b", p + Vector3(-3.9, 0.03, -3.75), 1.9, 0.6, Color.WHITE, Vector3.ONE, Vector3(-PI / 2, 0, 0))
	for x in [-4.6, 4.6]:
		put("pot_plant", p + Vector3(x, 0.02, 0.1), x, 0.5, Color(1, 0.93, 0.74), Vector3.ONE * 1.7)
