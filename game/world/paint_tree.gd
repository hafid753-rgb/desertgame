class_name PaintTree
extends RefCounted
## Painterly trees (owner's tree references, adapted to the Sahel): painted
## plate bark (paint_bark.gdshader) and foliage made of brush-tuft cards
## (paint_tuft.gdshader) gathered into pads at the branch ends.
##   acacia(): Vachellia tortilis - forked trunk, limbs spreading into a flat
##             umbrella of horizontal pads (the refs' layered pine pads)
##   dead():   a dry snag with bare twisting branches and a few orange tufts
## Lighting uses a smooth crown normal per tuft (top/out lit, underside in
## the blue-teal shade) and a baked AO (inner tufts darker).

static var _tuft_mesh: ArrayMesh
static var _tuft_mat: ShaderMaterial
static var _bark_mat: ShaderMaterial


static func _materials() -> void:
	if _tuft_mat:
		return
	_tuft_mat = ShaderMaterial.new()
	_tuft_mat.shader = load("res://game/shaders/paint_tuft.gdshader")
	_bark_mat = ShaderMaterial.new()
	_bark_mat.shader = load("res://game/shaders/paint_bark.gdshader")
	# a tuft: two crossed cards, pivot at the base, growing along +Y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var ax := Vector3.RIGHT if k == 0 else Vector3.BACK
		var q := [-ax * 0.5, ax * 0.5, ax * 0.5 + Vector3.UP, -ax * 0.5 + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.set_normal(Vector3.FORWARD if k == 0 else Vector3.RIGHT)
			st.add_vertex(q[i])
	_tuft_mesh = st.commit()


## Tube along a spine with UVs in metres (u round, v along) for the bark.
static func _tube(st: SurfaceTool, spine: Array, r0: float, r1: float, sides: int = 7) -> void:
	var n := spine.size()
	var along := 0.0
	var rings: Array = []
	for i in n:
		var tdir: Vector3 = ((spine[mini(i + 1, n - 1)] as Vector3) - (spine[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := tdir.cross(Vector3.UP if absf(tdir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT).normalized()
		var nrm := side.cross(tdir).normalized()
		var r := lerpf(r0, r1, pow(float(i) / float(n - 1), 0.8))
		if i > 0:
			along += (spine[i] as Vector3).distance_to(spine[i - 1])
		var ring := []
		for k in sides + 1:
			var a := TAU * float(k) / float(sides)
			var dir := side * cos(a) + nrm * sin(a)
			ring.append([(spine[i] as Vector3) + dir * r, dir, Vector2(float(k) / sides * TAU * r0, along)])
		rings.append(ring)
	for i in n - 1:
		for k in sides:
			var a: Array = rings[i][k]
			var b: Array = rings[i][k + 1]
			var c: Array = rings[i + 1][k + 1]
			var d: Array = rings[i + 1][k]
			for v in [a, c, b, a, d, c]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])


## A curved limb from a toward b, bowing upward.
static func _limb(a: Vector3, b: Vector3, lift: float, rng: RandomNumberGenerator, n: int = 6) -> Array:
	var pts: Array = []
	var wob := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * a.distance_to(b) * 0.08
	for i in n:
		var t := float(i) / float(n - 1)
		pts.append(a.lerp(b, t) + Vector3(0, sin(t * PI) * lift, 0) + wob * sin(t * PI * 2.0))
	return pts


static func _add_bark(root: Node3D, spine: Array, r0: float, r1: float, height: float) -> void:
	root.set_meta("sway_h", height)
	if not root.has_meta("bark"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		root.set_meta("bark", st)
	_tube(root.get_meta("bark"), spine, r0, r1)


## Tufts for one pad: a flat-ish disc of tufts pointing out and up.
static func _pad(items: Array, centre: Vector3, radius: float, tuft: float, rng: RandomNumberGenerator, dry: float,
		crown_c: Vector3, count: int) -> void:
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var pos := centre + Vector3(cos(a) * r, rng.randf_range(-0.08, 0.1) * radius, sin(a) * r)
		var out := Vector3(cos(a), 0, sin(a))
		var pitch := lerpf(1.25, 0.45, r / radius) + rng.randf_range(-0.2, 0.2)   # centre tufts stand up
		var up := (out * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
		var fwd := side.cross(up).normalized()
		var basis := Basis(side, up, fwd).rotated(up, rng.randf() * TAU)
		var s := tuft * rng.randf_range(0.75, 1.25)
		var n := (pos - crown_c).normalized().lerp(Vector3.UP, 0.35).normalized()
		var ao := clampf(0.45 + 0.55 * (r / radius) * 0.6 + 0.4 * clampf((pos.y - centre.y) / radius + 0.5, 0.0, 1.0), 0.3, 1.0)
		items.append([Transform3D(basis.scaled(Vector3.ONE * s), pos), n, ao, rng.randf(), dry * rng.randf_range(0.6, 1.0)])


static func _foliage(root: Node3D, items: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _tuft_mesh
	mm.instance_count = items.size()
	for i in items.size():
		var it: Array = items[i]
		mm.set_instance_transform(i, it[0])
		var n: Vector3 = it[1]
		mm.set_instance_color(i, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, float(it[2])))
		# tree bend: height up the tree / sway height and the tree's phase
		var rel: float = float(it[5]) if it.size() > 5 else (it[0] as Transform3D).origin.y / maxf(float(root.get_meta("sway_h", 4.0)), 0.5)
		var phase: float = float(it[6]) if it.size() > 6 else root.position.x * 0.37
		mm.set_instance_custom_data(i, Color(float(it[3]), float(it[4]), rel, phase))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _tuft_mat
	root.add_child(mmi)
	root.set_meta("tuft_count", items.size())


## The tree is grown: its trunk and limbs become one mesh, and every part learns
## the limb reach for the branch sway (cantilever length).
static func _set_crown(root: Node3D, reach: float) -> void:
	var st: SurfaceTool = root.get_meta("bark")
	root.remove_meta("bark")
	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _bark_mat
	mi.set_instance_shader_parameter("sway_height", root.get_meta("sway_h"))
	root.add_child(mi)
	for c in root.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).set_instance_shader_parameter("crown_r", reach)


static func _collider(root: Node3D, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Combat.LAYER_WORLD
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	col.shape = shape
	col.position = Vector3(0, h * 0.5, 0)
	body.add_child(col)
	root.add_child(body)


static func acacia(parent: Node3D, base: Vector3, scale: float, rng: RandomNumberGenerator) -> Node3D:
	_materials()
	var root := Node3D.new()
	root.position = base
	parent.add_child(root)
	var h := rng.randf_range(2.4, 3.0) * scale
	var lean := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25)) * scale
	var fork := Vector3(0, h * 0.5, 0) + lean * 0.5
	_add_bark(root, _limb(Vector3(0, -0.2, 0), fork, 0.0, rng, 5), 0.2 * scale, 0.15 * scale, h * 1.6)
	var items: Array = []
	var crown_y := h * 1.15
	var crown_c := Vector3(lean.x, crown_y - 0.9 * scale, lean.z)
	var limbs := rng.randi_range(3, 4)
	for l in limbs:
		var yaw := TAU * float(l) / limbs + rng.randf_range(-0.35, 0.35)
		var reach := rng.randf_range(1.4, 2.2) * scale
		var tip := Vector3(cos(yaw) * reach, crown_y + rng.randf_range(-0.25, 0.2) * scale, sin(yaw) * reach) + lean
		var spine := _limb(fork, tip, 0.25 * scale, rng)
		_add_bark(root, spine, 0.13 * scale, 0.05 * scale, h * 1.6)
		# sub-branches into separate pads, like the refs' layered pine pads
		for sb in rng.randi_range(1, 2):
			var from: Vector3 = spine[rng.randi_range(2, 4)]
			var syaw := yaw + rng.randf_range(-0.9, 0.9)
			var stip := from + Vector3(cos(syaw), 0, sin(syaw)) * rng.randf_range(0.7, 1.3) * scale + Vector3(0, rng.randf_range(0.2, 0.5) * scale, 0)
			_add_bark(root, _limb(from, stip, 0.12 * scale, rng, 4), 0.06 * scale, 0.025 * scale, h * 1.6)
			_pad(items, stip + Vector3(0, 0.05, 0), rng.randf_range(0.6, 0.9) * scale, 0.55 * scale, rng, 0.0, crown_c, rng.randi_range(14, 20))
		_pad(items, tip + Vector3(0, 0.08, 0), rng.randf_range(0.8, 1.2) * scale, 0.65 * scale, rng, 0.0, crown_c, rng.randi_range(20, 28))
	_foliage(root, items)
	_set_crown(root, 2.6 * scale)
	_collider(root, 0.24 * scale, h)
	return root


static func dead(parent: Node3D, base: Vector3, scale: float, rng: RandomNumberGenerator) -> Node3D:
	_materials()
	var root := Node3D.new()
	root.position = base
	parent.add_child(root)
	var h := rng.randf_range(2.6, 3.6) * scale
	var lean := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)) * scale
	var trunk := _limb(Vector3(0, -0.2, 0), Vector3(0, h, 0) + lean, 0.0, rng, 7)
	_add_bark(root, trunk, 0.16 * scale, 0.05 * scale, h * 1.5)
	var items: Array = []
	var crown_c := Vector3(lean.x, h * 0.6, lean.z)
	for b in rng.randi_range(6, 9):
		var from: Vector3 = trunk[rng.randi_range(2, 6)]
		var yaw := rng.randf() * TAU
		var tip := from + Vector3(cos(yaw), rng.randf_range(0.1, 0.7), sin(yaw)).normalized() * rng.randf_range(0.6, 1.4) * scale
		_add_bark(root, _limb(from, tip, 0.1 * scale, rng, 4), 0.05 * scale, 0.012 * scale, h * 1.5)
		if rng.randf() < 0.5:
			_pad(items, tip, 0.3 * scale, 0.45 * scale, rng, 1.0, crown_c, rng.randi_range(3, 6))
	if not items.is_empty():
		_foliage(root, items)
	_set_crown(root, 1.5 * scale)
	_collider(root, 0.18 * scale, h)
	return root


## A desert scrub clump (steppe shrubs): tufts radiating from the ground,
## olive with some dry yellow-orange; added to `items` for a shared MultiMesh.
static func shrub_items(items: Array, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var dry := rng.randf_range(0.0, 0.45) if rng.randf() < 0.6 else rng.randf_range(0.5, 0.9)
	var centre := at + Vector3(0, size * 0.15, 0)
	for i in rng.randi_range(6, 9):
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var pitch := rng.randf_range(0.5, 1.35)
		var up := (out * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
		var basis := Basis(side, up, side.cross(up).normalized()).rotated(up, rng.randf() * TAU)
		var pos := at + out * rng.randf_range(0.0, 0.18) * size
		var s := size * rng.randf_range(0.7, 1.2)
		var n := (pos + up * s * 0.6 - (centre - Vector3(0, size * 0.4, 0))).normalized()
		var ao := clampf(0.5 + 0.5 * sin(pitch), 0.4, 1.0)
		items.append([Transform3D(basis.scaled(Vector3.ONE * s), pos), n, ao, rng.randf(), dry * rng.randf_range(0.7, 1.0),
			0.55, at.x * 0.37])


static func foliage_multimesh(items: Array) -> MultiMeshInstance3D:
	_materials()
	var holder := Node3D.new()
	_foliage(holder, items)
	var mmi := holder.get_child(0) as MultiMeshInstance3D
	holder.remove_child(mmi)
	holder.free()
	mmi.set_instance_shader_parameter("branch_amount", 0.0)     # scrub: no limbs
	return mmi
