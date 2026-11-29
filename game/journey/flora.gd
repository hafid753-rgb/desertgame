class_name Flora
extends RefCounted
## Painterly stylized desert plants for the journey (owner reference: hand-
## painted stylized trees — organic foliage clumps, dark-to-light gradient,
## baked AO, rim light; painted bark plates). No textures and no pixel art:
##   * foliage = clumps of leaf cards cut procedurally (foliage_painterly):
##     COLOR.r baked AO, COLOR.g gradient, COLOR.b per-card seed, COLOR.a sway;
##     normals spherified from the clump centre for soft volumetric shading
##   * trunks = tubes with the painted bark shader (plates, or palm boots)
##   * the oasis = an organic pond outline, banks of grass and reeds in
##     patches, palms in leaning clusters, rounded boulders, turquoise water

const ACACIA := [Color(0.16, 0.22, 0.1), Color(0.38, 0.47, 0.18), Color(0.82, 0.74, 0.32)]
const PALM := [Color(0.12, 0.24, 0.12), Color(0.3, 0.5, 0.2), Color(0.74, 0.76, 0.34)]
const SHRUB := [Color(0.24, 0.24, 0.14), Color(0.46, 0.46, 0.25), Color(0.78, 0.7, 0.42)]
const GRASS := [Color(0.3, 0.32, 0.14), Color(0.56, 0.56, 0.26), Color(0.9, 0.8, 0.46)]
const REED := [Color(0.14, 0.28, 0.14), Color(0.32, 0.52, 0.22), Color(0.7, 0.76, 0.36)]

static var _mats := {}


static func _mat(key: String) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	match key:
		"bark", "palm_bark":
			m.shader = load("res://game/shaders/bark_painterly.gdshader")
			m.set_shader_parameter("mode", 1 if key == "palm_bark" else 0)
			if key == "palm_bark":
				m.set_shader_parameter("plate_a", Color(0.55, 0.4, 0.27))
				m.set_shader_parameter("plate_b", Color(0.38, 0.27, 0.18))
		_:
			m.shader = load("res://game/shaders/foliage_painterly.gdshader")
			var pal: Array = {"acacia": ACACIA, "palm": PALM, "shrub": SHRUB, "grass": GRASS, "reed": REED}[key]
			m.set_shader_parameter("col_dark", pal[0])
			m.set_shader_parameter("col_mid", pal[1])
			m.set_shader_parameter("col_light", pal[2])
			m.set_shader_parameter("shape", 0 if key in ["acacia", "shrub"] else 1)
			if key in ["grass", "reed"]:
				m.set_shader_parameter("sway", 0.35)
				m.set_shader_parameter("ao_strength", 0.45)
	_mats[key] = m
	return m


# --- geometry helpers ---------------------------------------------------------------

static func _tube(st: SurfaceTool, spine: PackedVector3Array, r0: float, r1: float, sides: int) -> void:
	var n := spine.size()
	var rings := []
	for i in n:
		var t := float(i) / (n - 1)
		var fwd := (spine[mini(i + 1, n - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var side := fwd.cross(Vector3.FORWARD if absf(fwd.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(fwd).normalized()
		var r := lerpf(r0, r1, t) * (1.0 + 0.12 * exp(-t * 10.0))   # root flare
		var ring := []
		for k in sides + 1:
			var a := TAU * k / sides
			var off := (side * cos(a) + up * sin(a)) * r
			ring.append([spine[i] + off, off.normalized()])
		rings.append(ring)
	for i in n - 1:
		for k in sides:
			var q := [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[idx][1])
				st.add_vertex(q[idx][0])


## A foliage clump: `count` cards scattered in a flattened ellipsoid. Normals
## point out of the clump (soft volume shading); AO is dark in the core and
## underneath; the gradient brightens toward the top and the outside.
static func _clump(st: SurfaceTool, c: Vector3, radius: Vector3, count: int, card: float,
		rng: RandomNumberGenerator, sway: float, droop: float = 0.0) -> void:
	for i in count:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if d.length() > 1.0:
			d = d.normalized() * rng.randf()
		var p := c + d * radius
		var out := (d * Vector3(1.0, 1.4, 1.0) + Vector3(0, 0.35, 0)).normalized()
		var dist := clampf(d.length(), 0.0, 1.0)
		var ao := clampf(0.3 + 0.6 * dist + 0.25 * d.y, 0.0, 1.0)
		var grad := clampf(0.35 + 0.4 * d.y + 0.35 * dist + rng.randf_range(-0.1, 0.1), 0.0, 1.0)
		var s := card * rng.randf_range(0.75, 1.25)
		# cards roughly face outward with some random roll
		var u := out.cross(Vector3.UP if absf(out.y) < 0.95 else Vector3.RIGHT).normalized()
		var v := out.cross(u).normalized()
		var roll := rng.randf() * TAU
		var ru := (u * cos(roll) + v * sin(roll)) * s
		var rv := (v * cos(roll) - u * sin(roll)) * s
		rv += Vector3(0, -droop * s, 0)
		var col := Color(ao, grad, rng.randf(), sway * (0.5 + 0.5 * dist))
		var corners := [p - ru - rv, p + ru - rv, p + ru + rv, p - ru + rv]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(out)
			st.set_uv(uvs[idx])
			st.add_vertex(corners[idx])


static func _commit(parent: Node3D, st: SurfaceTool, mat: Material, at: Vector3, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = at
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _collider(parent: Node3D, at: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.add_to_group("rock")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	cs.shape = cap
	cs.position = at + Vector3(0, height * 0.5, 0)
	body.add_child(cs)
	parent.add_child(body)


# --- plants ----------------------------------------------------------------------------

static func date_palm(parent: Node3D, base: Vector3, height: float, lean: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = base
	parent.add_child(root)
	var bark := _st()
	var spine := PackedVector3Array()
	for i in 16:
		var t := i / 15.0
		spine.append(Vector3(lean.x * t * t, t * height, lean.z * t * t) + Vector3(0, 0, 0))
	_tube(bark, spine, 0.21, 0.16, 10)
	var crown := spine[spine.size() - 1]
	# date clusters hanging under the crown
	for k in rng.randi_range(2, 4):
		var yaw := rng.randf() * TAU
		var c := crown + Vector3(cos(yaw) * 0.3, -0.25, sin(yaw) * 0.3)
		_tube(bark, PackedVector3Array([c + Vector3(0, 0.2, 0), c, c - Vector3(0, 0.4, 0)]), 0.11, 0.04, 6)
	_commit(root, bark, _mat("palm_bark"), Vector3.ZERO)
	var leaves := _st()
	var fronds := rng.randi_range(16, 22)
	for f in fronds:
		var yaw := TAU * f / fronds + rng.randf_range(-0.2, 0.2)
		var up0 := rng.randf_range(-0.1, 0.9)            # young fronds stand, old ones droop
		var length := rng.randf_range(2.6, 3.6)
		var dir := Vector3(cos(yaw), 0, sin(yaw))
		var pts := []
		for k in 15:
			var t := k / 14.0
			pts.append(crown + dir * t * length * 0.95 + Vector3(0, (up0 - 1.3 * t) * t * length * 0.7, 0))
		for k in 14:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var t := k / 14.0
			var side := (b - a).cross(Vector3.UP).normalized()
			var span := 0.72 * sin(PI * clampf(t * 1.02 + 0.06, 0.0, 1.0))
			for sgn: float in [-1.0, 1.0]:
				for j2 in 3:
					# three leaflets per segment and side, angled forward and down: a V-section
					var o: Vector3 = a.lerp(b, j2 / 3.0)
					var tip: Vector3 = o + side * sgn * span + (b - a).normalized() * span * 0.55 + Vector3(0, -0.22 * span, 0)
					var w := (b - a).normalized() * 0.075
					var nrm := ((o - crown).normalized() + Vector3(0, 0.6, 0)).normalized()
					var grad := clampf(0.3 + 0.5 * t + 0.2 * (o.y - crown.y), 0.0, 1.0)
					var col := Color(clampf(0.45 + 0.55 * t, 0, 1), grad, rng.randf(), 0.35 + 0.65 * t)
					var q := [o - w, tip - w * 0.2, tip + w * 0.2, o + w]
					var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
					for idx in [0, 1, 2, 0, 2, 3]:
						leaves.set_color(col)
						leaves.set_normal(nrm)
						leaves.set_uv(uv[idx])
						leaves.add_vertex(q[idx])
	_commit(root, leaves, _mat("palm"), Vector3.ZERO)
	_collider(parent, base + Vector3(lean.x * 0.25, 0, lean.z * 0.25), 0.25, height)
	return root


static func acacia(parent: Node3D, base: Vector3, scale: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = base
	parent.add_child(root)
	var bark := _st()
	var h := 2.8 * scale
	var fork := Vector3(rng.randf_range(-0.2, 0.2), h * 0.45, rng.randf_range(-0.2, 0.2))
	_tube(bark, PackedVector3Array([Vector3.ZERO, Vector3(0.05, h * 0.2, 0.02), fork]), 0.17 * scale, 0.13 * scale, 8)
	var crown_h := h * rng.randf_range(1.0, 1.15)
	var radius := 2.7 * scale
	var tips := []
	var nb := rng.randi_range(4, 6)
	for b in nb:
		var yaw := TAU * b / nb + rng.randf_range(-0.35, 0.35)
		var reach := radius * rng.randf_range(0.45, 0.8)
		var tip := Vector3(cos(yaw) * reach, crown_h - rng.randf_range(0.0, 0.4), sin(yaw) * reach)
		var mid := fork.lerp(tip, 0.45) + Vector3(cos(yaw) * 0.2, -0.15, sin(yaw) * 0.2)
		_tube(bark, PackedVector3Array([fork, mid, tip]), 0.1 * scale, 0.035 * scale, 6)
		tips.append(tip)
	_commit(root, bark, _mat("bark"), Vector3.ZERO)
	# the flat umbrella: wide, flattened clumps on the branch tips plus fill
	var leaves := _st()
	for tip in tips:
		_clump(leaves, tip + Vector3(0, 0.25 * scale, 0), Vector3(1.25, 0.42, 1.25) * scale, int(70 * scale), 0.36 * scale, rng, 0.8, 0.2)
	for k in 3:
		var a := rng.randf() * TAU
		_clump(leaves, Vector3(cos(a), 0, sin(a)) * radius * 0.3 + Vector3(0, crown_h + 0.3 * scale, 0),
			Vector3(1.4, 0.35, 1.4) * scale, int(60 * scale), 0.36 * scale, rng, 0.8, 0.2)
	_commit(root, leaves, _mat("acacia"), Vector3.ZERO)
	_collider(parent, base, 0.2 * scale, h * 0.5)
	return root


static func shrub(parent: Node3D, base: Vector3, scale: float, rng: RandomNumberGenerator) -> void:
	var st := _st()
	for k in rng.randi_range(2, 3):
		var off := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4)) * scale
		_clump(st, off + Vector3(0, 0.35 * scale, 0), Vector3(0.55, 0.38, 0.55) * scale, int(26 * scale), 0.24 * scale, rng, 0.5)
	_commit(parent, st, _mat("shrub"), base)


## Grass (or reeds): blades as tapered leaflet cards from one root.
static func tuft(parent: Node3D, base: Vector3, rng: RandomNumberGenerator, tall := false) -> void:
	var st := _st()
	var blades := rng.randi_range(10, 16) if not tall else rng.randi_range(14, 22)
	for i in blades:
		var a := rng.randf() * TAU
		var hgt := rng.randf_range(0.3, 0.6) if not tall else rng.randf_range(1.1, 2.0)
		var dir := Vector3(cos(a), 0, sin(a))
		var tip := dir * hgt * rng.randf_range(0.2, 0.5) + Vector3(0, hgt, 0)
		var root := dir * rng.randf_range(0.0, 0.12)
		var side := Vector3(-sin(a), 0, cos(a)) * (0.05 if not tall else 0.07)
		var nrm := (dir * 0.5 + Vector3.UP).normalized()
		var grad := rng.randf_range(0.55, 0.95)
		var col := Color(1.0, grad, rng.randf(), 1.0)
		var colr := Color(0.35, 0.1, rng.randf(), 0.0)
		# leaflet card: uv.x along the blade (root 0 -> tip 1)
		var q := [root - side, root + tip - side * 0.2, root + tip + side * 0.2, root + side]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var cols := [colr, col, col, colr]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(cols[idx])
			st.set_normal(nrm)
			st.set_uv(uv[idx])
			st.add_vertex(q[idx])
	_commit(parent, st, _mat("reed" if tall else "grass"), base, tall)


## A rounded, organic boulder: a noise-displaced, squashed sphere, painted
## per vertex (dusty sand on top, warm sides, dark underneath).
static func boulder(parent: Node3D, base: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 12
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	var seed_v := rng.randf() * 100.0
	var noise := FastNoiseLite.new()
	noise.seed = int(seed_v)
	noise.frequency = 0.9
	var squash := rng.randf_range(0.5, 0.75)
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + 0.22 * noise.get_noise_3dv(v * 1.3) + 0.08 * noise.get_noise_3dv(v * 4.0)
		v = v * d
		v.y = v.y * squash if v.y > -0.2 else -0.2 * squash + (v.y + 0.2) * 0.3
		verts[i] = v * size
		var top := clampf(v.normalized().y, -1.0, 1.0)
		var c := Color(0.5, 0.33, 0.24).lerp(Color(0.86, 0.66, 0.5), smoothstep(0.35, 0.85, top))
		c = c.lerp(Color(0.24, 0.15, 0.11), smoothstep(-0.1, -0.6, top))
		cols[i] = c * (0.9 + 0.2 * noise.get_noise_3dv(v * 7.0 + Vector3.ONE * 3.0))
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	mi.material_override = m
	mi.position = base
	mi.rotation.y = rng.randf() * TAU
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.add_to_group("rock")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = size * 0.85
	cs.shape = sh
	cs.position = base + Vector3(0, -size * 0.2, 0)
	body.add_child(cs)
	parent.add_child(body)


# --- the oasis --------------------------------------------------------------------------

static func pond_radius(a: float, r: float) -> float:
	return r * (1.0 + 0.16 * sin(2.0 * a + 1.3) + 0.09 * sin(3.0 * a + 0.4) + 0.05 * sin(5.0 * a + 2.2))


## The oasis at `c` (pond centre, water level): organic outline, turquoise
## water, banks of grass in patches, reed beds at the edge, palms leaning out
## in clusters, rounded boulders on one bank, shrubs and acacias beyond.
static func oasis(parent: Node3D, c: Vector3, radius: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Oasis"
	root.position = c
	parent.add_child(root)
	var st := _st()
	var seg := 72
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var p0 := Vector3(cos(a0), 0, sin(a0)) * pond_radius(a0, radius)
		var p1 := Vector3(cos(a1), 0, sin(a1)) * pond_radius(a1, radius)
		for v in [Vector3.ZERO, p1, p0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	var water := MeshInstance3D.new()
	water.mesh = st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = load("res://game/shaders/water_smooth.gdshader")
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)
	RenderingServer.global_shader_parameter_set("soil_zone", Vector4(c.x, c.z, radius * 1.15, radius * 2.3))
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.6
	# reed beds: a few dense patches right at the water's edge
	for patch in 4:
		var pa := rng.randf() * TAU
		for k in 9:
			var a := pa + rng.randf_range(-0.3, 0.3)
			var r := pond_radius(a, radius) * rng.randf_range(0.9, 1.04)
			tuft(root, Vector3(cos(a) * r, -0.15, sin(a) * r), rng, true)
	# grass banks in patches following the outline
	for k in 110:
		var a := rng.randf() * TAU
		if noise.get_noise_1d(a * 3.0) < -0.15:
			continue
		var r := pond_radius(a, radius) * rng.randf_range(1.05, 1.9)
		tuft(root, Vector3(cos(a) * r, 0.02, sin(a) * r), rng, false)
	# palms in leaning clusters of two or three
	for cl in 4:
		var ca := TAU * cl / 4.0 + rng.randf_range(-0.4, 0.4)
		for k in rng.randi_range(2, 3):
			var a := ca + rng.randf_range(-0.25, 0.25)
			var r := pond_radius(a, radius) * rng.randf_range(1.15, 1.6)
			var out := Vector3(cos(a), 0, sin(a))
			date_palm(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(4.5, 8.5),
				out * rng.randf_range(0.5, 1.6) + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)), rng)
	# boulders on the north bank, half sunk in the sand
	var ba := -PI * 0.5
	for k in 6:
		var a := ba + rng.randf_range(-0.7, 0.7)
		var r := pond_radius(a, radius) * rng.randf_range(1.0, 1.35)
		boulder(root, Vector3(cos(a) * r, 0.0, sin(a) * r), rng.randf_range(0.4, 1.3), rng)
	for k in 10:
		var a := rng.randf() * TAU
		var r := radius * rng.randf_range(1.9, 3.0)
		shrub(root, Vector3(cos(a) * r, 0.05, sin(a) * r), rng.randf_range(0.7, 1.3), rng)
	acacia(root, Vector3(radius * 2.6, 0.05, -radius * 0.9), 1.25, rng)
	acacia(root, Vector3(-radius * 2.3, 0.05, radius * 1.4), 1.0, rng)
	return root
