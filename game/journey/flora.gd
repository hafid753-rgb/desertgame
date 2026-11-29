class_name Flora
extends RefCounted
## Smooth stylized desert plants for the journey (replaces the pixel-art
## sprite vegetation there): geometry leaves coloured per vertex, swaying in
## the shared wind (foliage_smooth.gdshader). Vertex alpha = sway weight.
##   date_palm  ringed trunk, arching pinnate fronds, date clusters
##   acacia     forked trunk, flat umbrella canopy of small leaf clusters
##   tuft       desert grass (or reeds when tall)
## Plus the oasis: an irregular pond with depth-faded water, palms, reeds,
## grass, and damp sand around it (sand shader soil_zone).

const BARK := Color(0.42, 0.3, 0.22)
const BARK_RING := Color(0.33, 0.23, 0.17)
const FROND := Color(0.36, 0.5, 0.2)
const FROND_TIP := Color(0.62, 0.62, 0.3)
const ACACIA_LEAF := Color(0.42, 0.5, 0.24)
const ACACIA_LEAF_LIGHT := Color(0.6, 0.62, 0.33)
const GRASS := Color(0.7, 0.62, 0.36)
const GRASS_GREEN := Color(0.44, 0.55, 0.25)
const DATES := Color(0.62, 0.3, 0.12)

static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://game/shaders/foliage_smooth.gdshader")
	return _mat


static func _tube(st: SurfaceTool, spine: PackedVector3Array, r0: float, r1: float, sides: int,
		col: Color, col_b: Color, ring_every: float, sway0: float, sway1: float) -> void:
	var n := spine.size()
	var rings := []
	for i in n:
		var t := float(i) / (n - 1)
		var fwd := (spine[mini(i + 1, n - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.FORWARD if absf(fwd.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(fwd).normalized()
		var r := lerpf(r0, r1, t)
		var ring := []
		for k in sides + 1:
			var a := TAU * k / sides
			var off := (side * cos(a) + up * sin(a)) * r
			ring.append([spine[i] + off, off.normalized()])
		rings.append(ring)
	var length_acc := 0.0
	for i in n - 1:
		length_acc += spine[i].distance_to(spine[i + 1])
		var c := col_b if ring_every > 0.0 and int(length_acc / ring_every) % 2 == 0 else col
		var t0 := float(i) / (n - 1)
		var t1 := float(i + 1) / (n - 1)
		for k in sides:
			var q := [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
			var w := [t0, t0, t1, t1]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(c, lerpf(sway0, sway1, w[idx])))
				st.set_normal(q[idx][1])
				st.add_vertex(q[idx][0])


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, wa: float, wb: float) -> void:
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
	for v in [[a, ca, wa], [b, ca, wa], [c, cb, wb], [a, ca, wa], [c, cb, wb], [d, cb, wb]]:
		st.set_color(Color(v[1], v[2]))
		st.set_normal(n)
		st.add_vertex(v[0])


static func _finish(parent: Node3D, st: SurfaceTool, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material()
	mi.position = at
	parent.add_child(mi)
	return mi


static func date_palm(parent: Node3D, base: Vector3, height: float, lean: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine := PackedVector3Array()
	for i in 14:
		var t := i / 13.0
		spine.append(Vector3(lean.x * t * t, t * height, lean.z * t * t))
	_tube(st, spine, 0.2, 0.15, 9, BARK, BARK_RING, 0.18, 0.0, 0.25)
	var crown := spine[spine.size() - 1]
	var fronds := rng.randi_range(14, 19)
	for f in fronds:
		var yaw := TAU * f / fronds + rng.randf_range(-0.15, 0.15)
		var droop := rng.randf_range(0.2, 1.0)
		var length := rng.randf_range(2.4, 3.4)
		var dir := Vector3(cos(yaw), 0, sin(yaw))
		var pts := []
		for k in 13:
			var t := k / 12.0
			var up := (0.9 - droop * 1.6 * t) * t * length * 0.6
			pts.append(crown + dir * t * length + Vector3(0, up, 0))
		for k in 12:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var t := k / 12.0
			var side := (b - a).cross(Vector3.UP).normalized()
			var span := 0.42 * sin(PI * clampf(t * 1.05 + 0.08, 0.0, 1.0))
			var c0 := FROND.lerp(FROND_TIP, t * 0.7)
			var c1 := FROND.lerp(FROND_TIP, (t + 0.08) * 0.7)
			for sgn: float in [-1.0, 1.0]:
				# leaflets angle forward and droop, giving the V-section of a frond
				var tip_a: Vector3 = a + side * sgn * span + (b - a) * 0.6 + Vector3(0, -0.12 * span, 0)
				var tip_b: Vector3 = b + side * sgn * span * 0.92 + (b - a) * 0.6 + Vector3(0, -0.12 * span, 0)
				_quad(st, a, b, tip_b, tip_a, c0, c1, 0.3 + 0.7 * t, 0.35 + 0.65 * t)
	# date clusters under the crown
	for k in rng.randi_range(2, 4):
		var yaw := rng.randf() * TAU
		var c := crown + Vector3(cos(yaw) * 0.32, -0.35, sin(yaw) * 0.32)
		var cl := PackedVector3Array([c + Vector3(0, 0.25, 0), c, c - Vector3(0, 0.35, 0)])
		_tube(st, cl, 0.12, 0.05, 6, DATES, DATES.darkened(0.2), 0.08, 0.3, 0.45)
	var mi := _finish(parent, st, base)
	var body := StaticBody3D.new()
	body.add_to_group("rock")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = height
	cs.shape = cap
	cs.position = base + Vector3(lean.x * 0.25, height * 0.5, lean.z * 0.25)
	body.add_child(cs)
	parent.add_child(body)
	return mi


static func acacia(parent: Node3D, base: Vector3, scale: float, rng: RandomNumberGenerator) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 3.2 * scale
	var trunk := PackedVector3Array([Vector3.ZERO, Vector3(0.05, h * 0.35, 0), Vector3(-0.05, h * 0.55, 0.05)])
	_tube(st, trunk, 0.16 * scale, 0.12 * scale, 7, BARK, BARK_RING, 0.0, 0.0, 0.05)
	var top := trunk[2]
	var crown_h := h * rng.randf_range(0.95, 1.1)
	var radius := 2.6 * scale
	var tips := []
	for b in rng.randi_range(4, 6):
		var yaw := TAU * b / 5.0 + rng.randf_range(-0.3, 0.3)
		var reach := radius * rng.randf_range(0.5, 0.85)
		var tip := Vector3(cos(yaw) * reach, crown_h, sin(yaw) * reach)
		var mid := top.lerp(tip, 0.5) + Vector3(0, -0.2, 0)
		_tube(st, PackedVector3Array([top, mid, tip]), 0.09 * scale, 0.03 * scale, 5, BARK, BARK, 0.0, 0.05, 0.35)
		tips.append(tip)
	# flat-topped umbrella canopy: clusters of small horizontal leaf sprays
	for i in int(260 * scale):
		var r := radius * sqrt(rng.randf())
		var a := rng.randf() * TAU
		var p := Vector3(cos(a) * r, crown_h + rng.randf_range(-0.15, 0.35) - 0.25 * (r / radius) * (r / radius), sin(a) * r)
		var s := rng.randf_range(0.16, 0.3) * scale
		var rot := rng.randf() * TAU
		var u := Vector3(cos(rot), rng.randf_range(-0.15, 0.15), sin(rot)) * s
		var v := Vector3(-sin(rot), rng.randf_range(-0.1, 0.1), cos(rot)) * s * 0.6
		var lit := clampf((p.y - crown_h + 0.3) / 0.7, 0.0, 1.0)
		var c := ACACIA_LEAF.lerp(ACACIA_LEAF_LIGHT, lit * 0.8 + rng.randf() * 0.2)
		_quad(st, p - u - v, p + u - v, p + u + v, p - u + v, c, c, 0.6 + 0.4 * r / radius, 0.6 + 0.4 * r / radius)
	return _finish(parent, st, base)


static func tuft(parent: Node3D, base: Vector3, rng: RandomNumberGenerator, tall := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := rng.randi_range(10, 18) if not tall else rng.randi_range(14, 24)
	for i in blades:
		var a := rng.randf() * TAU
		var hgt := rng.randf_range(0.25, 0.55) if not tall else rng.randf_range(1.0, 1.9)
		var lean := Vector3(cos(a), 0, sin(a)) * hgt * rng.randf_range(0.2, 0.55)
		var root := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.12)
		var w := 0.025 if not tall else 0.035
		var side := Vector3(-sin(a), 0, cos(a)) * w
		var mid := root + lean * 0.4 + Vector3(0, hgt * 0.6, 0)
		var tip := root + lean + Vector3(0, hgt, 0)
		var c0 := (GRASS_GREEN if tall else GRASS).darkened(0.15)
		var c1 := GRASS if not tall else GRASS_GREEN.lerp(GRASS, 0.4)
		_quad(st, root - side, root + side, mid + side * 0.6, mid - side * 0.6, c0, c0.lerp(c1, 0.6), 0.0, 0.5)
		for v in [[mid - side * 0.6, c0.lerp(c1, 0.6), 0.5], [mid + side * 0.6, c0.lerp(c1, 0.6), 0.5], [tip, c1, 1.0]]:
			st.set_color(Color(v[1], v[2]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	_finish(parent, st, base)


## The oasis at `c` (pond centre on flat ground): water, palms, reeds, grass.
static func oasis(parent: Node3D, c: Vector3, radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Oasis"
	root.position = c
	parent.add_child(root)
	# pond: irregular disc slightly below the pan, a darker bed under it
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 48
	var rim := []
	for k in seg:
		var a := TAU * k / seg
		var r := radius * (0.82 + 0.18 * sin(a * 3.0 + 1.3) + 0.08 * sin(a * 7.0))
		rim.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for k in seg:
		for v in [Vector3.ZERO, rim[(k + 1) % seg], rim[k]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v + Vector3(0, -0.12, 0))
	var water := MeshInstance3D.new()
	water.mesh = st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = load("res://game/shaders/water_smooth.gdshader")
	water.material_override = wm
	root.add_child(water)
	var bed := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = radius * 1.05
	bm.bottom_radius = radius * 0.6
	bm.height = 1.4
	bed.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.36, 0.3, 0.2)
	bed.material_override = bmat
	bed.position = Vector3(0, -0.85, 0)
	root.add_child(bed)
	# damp sand and a little green around the water (sand shader soil_zone)
	RenderingServer.global_shader_parameter_set("soil_zone", Vector4(c.x, c.z, radius * 1.1, radius * 2.0))
	for k in 9:
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(1.1, 1.6)
		date_palm(root, Vector3(cos(a) * r, -0.05, sin(a) * r), rng.randf_range(4.5, 8.0),
			Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.4, 1.4), rng)
	for k in 26:
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(0.85, 1.05)
		tuft(root, Vector3(cos(a) * r, -0.1, sin(a) * r), rng, true)
	for k in 70:
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(1.05, 2.0)
		tuft(root, Vector3(cos(a) * r, -0.02, sin(a) * r), rng, false)
	acacia(root, Vector3(radius * 2.2, 0, -radius * 0.8), 1.2, rng)
	return root
