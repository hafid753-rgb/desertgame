extends Node3D
## One of the game's jinn as the film would show it. The game moves it (Jinn: what it wants, when it strikes, how it is hit); nothing of that is changed, only its own
## body is not drawn. This reads the finished skeleton, as FilmMirror does for him, and lays ink round it: strokes that hug the limbs, a cloak of strokes that hang and
## blow, long ones that sweep round it, a pale mask with one hole, pale long hands. It draws itself up out of the sand, and when it is beaten the strokes let go one by one.
## (No class_name: this is only loaded where the game is.)

const K := FilmMirror.K
const ROWS := 9
const POINTS := 20
const LINKS := 10                     ## a strand of the cloak has only so many
const HANG := 26
const SWEEP := 5
const FLY := 26
const PATHS := HANG + SWEEP + FLY
enum {TORSO, ARM_L, ARM_R, LEG_L, LEG_R, HEAD, BRIM, TUBES}
const HEADS := 0.80                   ## how big its head is against the rest
const LONG := [0.60, 0.66, 0.66, 0.62, 0.62, 0.30, 0.62]       # about how long and how thick each limb is, at size 1
const THICK := [0.115, 0.044, 0.044, 0.046, 0.046, 0.105, 0.033]
const TORSO_R := [[0.105, 0.085], [0.098, 0.080], [0.086, 0.072], [0.088, 0.074], [0.110, 0.088], [0.145, 0.100], [0.165, 0.100], [0.120, 0.082], [0.055, 0.052]]
const ARM_R_ := [0.056, 0.050, 0.043, 0.039, 0.041, 0.040, 0.033, 0.027, 0.021]
const SOLE := 0.045                    ## so far over the ground the skeleton's toes stand (for a jinn of size one): the ink has no soles, its tips go into the sand
const LEG_R_ := [0.066, 0.060, 0.053, 0.046, 0.044, 0.042, 0.034, 0.029, 0.012]
const HEAD_R := [[0.085, 0.080], [0.088, 0.092], [0.110, 0.118], [0.127, 0.139], [0.131, 0.146], [0.124, 0.138], [0.104, 0.116], [0.071, 0.080], [0.014, 0.016]]
const HEAD_Z := [-0.180, -0.135, -0.085, -0.030, 0.025, 0.080, 0.130, 0.172, 0.200]
const HEAD_B := [0.030, 0.022, 0.012, 0.004, 0.0, 0.004, 0.014, 0.030, 0.046]      # its crown leans back a little
const JOINTS := ["hips", "spine", "chest", "head", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
const RISES := 1.7                    ## seconds it takes to draw itself up
const FALLS := 1.9                    ## ... and to come apart

static var _ink_mesh: ArrayMesh
static var _mask_mesh: ArrayMesh
static var _hand_mesh := {}
static var _count := 0

var who: Node3D                       ## Jinn
var skel: Skeleton3D
var scene: FilmScene
var shift := Vector3.ZERO             ## where the game's zero lies in the film, film axes
var tubes: int = TUBES                ## so many limbs
var low := false                      ## it goes on all its legs: its strands hang on to nothing but the sand
var size := 1.0                       ## 1: a head and a half taller than his waist, 1.3 m
var wind := Vector3.ZERO
var watched := Vector3.ZERO           ## whom it looks at (film axes)
var rises := RISES
var formed := 0.0
var shock := 0.0
var torn := 0.0
var thin := 1.0                      ## less where it stands between the lens and him: thinner ink, one sees him through it
var ember := 0.0
var clock := 0.0
var done := false                     ## nothing of it is left
var spray: Object                     ## FilmSpray: sand it throws up

var ink: ShaderMaterial
var chalk: ShaderMaterial
var hand_m := {}
var body: MeshInstance3D
var mask: MeshInstance3D
var hand := {}
var _name := ""
var _id := {}
var _own := {}
var _was := {}
var _tick := -1
var _j := {}                          # joints now: Transform3D in film axes (basis columns are the bone's own axes)
var _palm := {}
var _flip := false
var _turn := 0
var _rows := PackedFloat32Array()     # the limbs' rings, both pictures
var _path := PackedFloat32Array()
var _rt: ImageTexture
var _pt: ImageTexture
var _c := []                          # rings now: middle, across, front to back, half width, half depth
var _look := Vector3(0, -1, 0)
var _up := Vector3(0, 0, 1)
var _roll := 0.0
var _floor := 0.0
var _bent := 0.0                       ## how far the enormous one bends down to him (0..1)
var _sinks := 9.0                      ## how much lower its body is for the slope
var _feet := Vector3.ZERO
var _go := Vector3.ZERO
var _mid := Vector3.ZERO
var _mid_was := Vector3.ZERO
var _blow := Vector3.ZERO
var _claw := 0.0
var _hangs := []
var _sweeps := []
var _drops := []
var _hp := -1.0
var _dead := false
var _mask_v := Vector3.ZERO
var _mask_w := Vector3.ZERO
var _mask_x := Transform3D()
var _mask_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(jinn: Node3D, s: FilmScene, moved: Vector3) -> void:
	who = jinn
	scene = s
	shift = moved
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_count += 1
	_name = "jinn%d" % _count
	_rng.seed = _count * 7919
	_meet()
	_hp = float(jinn.get("hp"))
	if jinn.has_signal("struck"):
		jinn.connect("struck", func(info: Dictionary) -> void: _told.append(info))
	_build()


## its bones, and how tall it is
func _meet() -> void:
	skel = who.get("_skel")
	size = float(who.get("visual_scale")) / 0.75
	for b: String in JOINTS:
		_id[b] = skel.find_bone(b)
		_own[b] = skel.get_bone_global_pose(_id[b])
	_was = _own.duplicate()
	FilmMirror.by_steps(skel, who.get("_anim"))
	for sd in ["l", "r"]:
		_palm[sd] = skel.get_bone_global_rest(_id["hand." + sd]).basis.orthonormalized().transposed() * Vector3.DOWN
	skel.skeleton_updated.connect(_catch)


func _there() -> bool:                 ## the game still moves it
	return is_instance_valid(who) and is_instance_valid(skel) and not who.is_queued_for_deletion()


func _catch() -> void:
	if Engine.get_physics_frames() != _tick:
		_tick = Engine.get_physics_frames()
		_was = _own.duplicate()
	for b: String in _id:
		_own[b] = skel.get_bone_global_pose(_id[b])


func leave() -> void:
	for n in ["_ink", "_mask", "_hand_l", "_hand_r"]:
		scene._m.erase(_name + n)
	if is_instance_valid(skel) and skel.skeleton_updated.is_connected(_catch):
		skel.skeleton_updated.disconnect(_catch)
	queue_free()


# ---------------------------------------------------------------- how it is made
static func _far_box() -> AABB:
	return AABB(Vector3(-400, -200, -400), Vector3(800, 400, 800))


static func _shapes() -> void:
	if _mask_mesh == null:
		_mask_mesh = _mask_shape()
		for sd in ["l", "r"]:
			_hand_mesh[sd] = _hand_shape(-1.0 if sd == "l" else 1.0)


## before anybody plays: what the first of them brings that is new to the graphics card. (A program made at the moment it rises would halt the game.)
static func first_seen() -> Array:
	_shapes()
	return [[_mask_mesh, "film_chalk"], [_hand_mesh.l, "film_chalk"], [_hand_mesh.r, "film_chalk"]]


func _build() -> void:
	_shapes()
	smoky = scene.look != null and scene.look.smoke != null
	chalk = scene.own(_name + "_mask", "film_chalk")
	if not smoky:
		ink = scene.own(_name + "_ink", "film_ink")
		body = MeshInstance3D.new()
		body.mesh = _inked()
		body.material_override = ink
		body.custom_aabb = _far_box()
		add_child(body)
	mask = MeshInstance3D.new()
	mask.mesh = _mask_mesh
	mask.material_override = chalk
	add_child(mask)
	for sd: String in (["l", "r"] if skel else []):
		var h := MeshInstance3D.new()
		h.mesh = _hand_mesh[sd]
		hand_m[sd] = scene.own(_name + "_hand_" + sd, "film_chalk")
		h.material_override = hand_m[sd]
		hand_m[sd].set_shader_parameter("u_part", 1)
		add_child(h)
		hand[sd] = h
	for m: ShaderMaterial in [chalk] + hand_m.values():
		m.set_shader_parameter("u_size", 1.0)
		m.set_shader_parameter("u_seed", _rng.randf())
		m.set_shader_parameter("u_smoke", 1.0 if smoky else 0.0)
	_rows.resize(6 * tubes * ROWS * 4)
	_path.resize(POINTS * 4 * PATHS * 4)
	_laid.resize(FLY)
	_laid.fill(2)
	if ink:
		_rt = ImageTexture.create_from_image(Image.create_from_data(6, tubes * ROWS, false, Image.FORMAT_RGBAF, _rows.to_byte_array()))
		_pt = ImageTexture.create_from_image(Image.create_from_data(POINTS * 4, PATHS, false, Image.FORMAT_RGBAF, _path.to_byte_array()))
		ink.set_shader_parameter("u_size", size)
		ink.set_shader_parameter("u_tubes", _rt)
		ink.set_shader_parameter("u_paths", _pt)
	for i in tubes * ROWS:
		_c.append([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, 0.1, 0.1])
	var r := RandomNumberGenerator.new()
	r.seed = 11
	_strands(r)


## what hangs from it and what sweeps round it
func _strands(r: RandomNumberGenerator) -> void:
	# the cloak: from the shoulders round the back, and from the hips all round
	for i in HANG:
		var h := {"n": i}
		if i < 12:
			var f := (i + 0.5) / 12.0
			h.t = lerpf(0.70, 0.86, 0.5 - 0.5 * cos(f * TAU))
			h.a = lerpf(-0.62, PI + 0.62, f)
			h.long = r.randf_range(0.60, 0.92)
			h.w = r.randf_range(0.052, 0.080)
		else:
			var f := (i - 12 + 0.5) / 14.0
			h.t = r.randf_range(0.14, 0.40)
			h.a = f * TAU + 0.3
			h.long = (r.randf_range(0.42, 0.62) + 0.30 * (float(h.t) - 0.14)) * (1.03 + 0.20 * sin(float(h.a)))      # (longer behind than before: its legs are seen to go)
			h.w = r.randf_range(0.044, 0.070)
		if size > 2.0:                                                             # (the enormous one's cloak trails on the sand)
			h.long *= 1.15 if i < 12 else 1.9
			h.w *= 1.0 if i < 12 else 1.5
		h.id = r.randf()
		h.p = PackedVector3Array()
		h.q = PackedVector3Array()
		_hangs.append(h)
	for i in SWEEP:
		_sweeps.append({"tube": [TORSO, TORSO, ARM_R, TORSO, ARM_L][i], "t": [0.80, 0.55, 0.45, 0.30, 0.5][i], "a": [PI * 0.30, PI * 0.70, 0.0, PI * 0.5, 0.0][i], "way": 1.0 if i % 2 == 0 else -1.0,
			"r": [0.62, 0.52, 0.80, 0.70, 0.58][i], "z": [1.15, 0.62, 0.90, 0.36, 1.30][i], "go": [1.9, 1.5, 2.2, 1.6, 1.8][i], "w": [0.095, 0.075, 0.060, 0.085, 0.055][i], "id": r.randf(), "acc": 0.0, "p": PackedVector3Array(), "v": PackedVector3Array()})


func _inked() -> ArrayMesh:
	if _ink_mesh == null:
		_ink_mesh = _strokes()
	return _ink_mesh


## lays strokes on limbs, before there is a limb: each point knows which one it lies on, how far along and where round it (film_ink.gdshader puts it there)
class Brush:
	var r := RandomNumberGenerator.new()
	var long: Array                       ## about how long and how thick each limb is, at size 1
	var thick: Array
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var ix := PackedInt32Array()

	func _init(long_: Array, thick_: Array, from: int) -> void:
		long = long_
		thick = thick_
		r.seed = from

	func put(u: float, m: float, tube: float, t: float, ang: float, lift: float, id: float, along: float, hw: float, deep: float, late: float, kind: float) -> void:
		v.append(Vector3.ZERO)
		uv.append(Vector2(u, m))
		uv2.append(Vector2(tube, t))
		c0.append_array([ang, lift, id, along])
		c1.append_array([hw, deep, late, kind])

	func sheet(rows: int, cols: int) -> void:                                   # joins the last rows x cols points
		var s: int = v.size() - rows * cols
		for y in rows - 1:
			for x in cols - 1:
				var q: int = s + y * cols + x
				ix.append_array([q, q + 1, q + cols, q + 1, q + cols + 1, q + cols])

	func stroke(tube: int, t0: float, t1: float, a0: float, a1: float, hw: float, lift: float, late: float) -> void:
		var L: float = long[tube]
		var R: float = thick[tube]
		var id := r.randf()
		var n := 15
		var dl := (t1 - t0) * L
		var da := (a1 - a0) * R
		var q := maxf(sqrt(dl * dl + da * da), 1e-4)
		for y in n:
			var f := y / float(n - 1)
			var t := lerpf(t0, t1, f)
			var g := lerpf(a0, a1, f) + 0.16 * sin(f * 5.0 + id * 40.0)
			var w := hw * pow(minf(f / 0.12, 1.0), 0.5) * (1.0 - 0.62 * smoothstep(0.62, 1.0, f))
			for x in 5:
				var u := x * 0.5 - 1.0
				put(u, f * q, tube, t - da / q * u * w / L, g + clampf(dl / q * u * w / R, -1.25, 1.25), lift, id, f, w, 0.010, late, 0.0)
		sheet(n, 5)

	## what is under the strokes, so that nothing is seen through between them
	func under(tube: int) -> void:
		for y in 19:
			for x in 15:
				put(x / 7.0 - 1.0, y / 18.0 * float(long[tube]), tube, y / 18.0, x / 14.0 * TAU, -0.15 * float(thick[tube]), 0.5, 0.0, thick[tube], 0.0, 0.3, 1.0)
		sheet(19, 15)

	## what hangs, sweeps and flies
	func loose(i: int) -> void:
		var n := 41 if i < HANG + SWEEP else 12
		var id := r.randf()
		for y in n:
			for x in 5:
				put(x * 0.5 - 1.0, y / float(n - 1) * (0.8 if i < HANG else 2.2 if i < HANG + SWEEP else 0.3), i, y / float(n - 1), 0.0, 0.0, id, y / float(n - 1), 0.05, 0.006 if i < HANG + SWEEP else 0.003, 0.0, 2.0)
		sheet(n, 5)

	func mesh() -> ArrayMesh:
		var q := []
		q.resize(Mesh.ARRAY_MAX)
		q[Mesh.ARRAY_VERTEX] = v
		var nn := PackedVector3Array()
		nn.resize(v.size())
		nn.fill(Vector3.UP)
		q[Mesh.ARRAY_NORMAL] = nn
		q[Mesh.ARRAY_TEX_UV] = uv
		q[Mesh.ARRAY_TEX_UV2] = uv2
		q[Mesh.ARRAY_CUSTOM0] = c0
		q[Mesh.ARRAY_CUSTOM1] = c1
		q[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q, [], {}, (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		m.custom_aabb = AABB(Vector3(-400, -200, -400), Vector3(800, 400, 800))
		return m


static func _strokes() -> ArrayMesh:
	var b := Brush.new(LONG, THICK, 4)
	var r := b.r
	for k in TUBES:
		b.under(k)
	for i in 24:                                                              # breast and back, from the neck down
		var g := i / 24.0 * TAU + r.randf_range(-0.1, 0.1)
		b.stroke(TORSO, r.randf_range(0.86, 1.0) if i % 3 else r.randf_range(0.45, 0.6), r.randf_range(-0.06, 0.2), g, g + r.randf_range(-0.9, 0.9), r.randf_range(0.026, 0.044), r.randf_range(0.004, 0.018), r.randf())
	for i in 7:                                                               # and some across the shoulders
		var g := r.randf_range(0.0, PI)
		b.stroke(TORSO, r.randf_range(0.70, 0.80), r.randf_range(0.55, 0.72), g - 1.1, g + 1.1, r.randf_range(0.024, 0.036), 0.016, r.randf())
	for k: int in [ARM_L, ARM_R]:
		for i in 10:
			var g := r.randf() * TAU
			var t0 := r.randf_range(-0.02, 0.12) if i < 6 else r.randf_range(0.38, 0.55)
			b.stroke(k, t0, r.randf_range(0.86, 1.02) if i >= 3 else r.randf_range(0.5, 0.66), g, g + r.randf_range(1.2, 3.4) * (1.0 if r.randf() < 0.75 else -1.0), r.randf_range(0.015, 0.025), r.randf_range(0.002, 0.012), r.randf())
	for k: int in [LEG_L, LEG_R]:
		for i in 10:
			var g := r.randf() * TAU
			var t0 := r.randf_range(-0.02, 0.10) if i < 6 else r.randf_range(0.35, 0.55)
			b.stroke(k, t0, r.randf_range(0.88, 1.02) if i >= 3 else r.randf_range(0.5, 0.7), g, g + r.randf_range(0.6, 2.6) * (1.0 if r.randf() < 0.5 else -1.0), r.randf_range(0.013, 0.024), r.randf_range(0.002, 0.012), r.randf())
	for i in 18:                                                              # the hood: from its brim back over the head and down to the nape
		var sd := 1.0 if i % 2 == 0 else -1.0
		var f := (i / 2 + r.randf_range(0.2, 0.8)) / 9.0
		var g0 := -PI / 2.0 + sd * 0.82
		var t0 := lerpf(0.30, 1.0, f)
		b.stroke(HEAD, t0, maxf(t0 - r.randf_range(0.25, 0.60), -0.05), g0, -PI / 2.0 + sd * r.randf_range(2.6, 3.5), r.randf_range(0.026, 0.040), r.randf_range(0.004, 0.012), r.randf())
	for i in 13:                                                              # its brim, twice round
		var up := i % 2 == 0
		var t0 := r.randf_range(0.34, 0.66)
		b.stroke(BRIM, t0, r.randf_range(-0.03, 0.10) if up else r.randf_range(0.90, 1.03), r.randf() * TAU, r.randf() * TAU, r.randf_range(0.016, 0.026), r.randf_range(0.001, 0.007), r.randf())
	for i in PATHS:                                                           # and what hangs, sweeps and flies
		b.loose(i)
	return b.mesh()


static func _mesh_of(v: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array, more: PackedVector3Array = PackedVector3Array()) -> ArrayMesh:
	var normals := func(p: PackedVector3Array) -> PackedVector3Array:
		var n := PackedVector3Array()
		n.resize(p.size())
		for i in range(0, ix.size(), 3):
			var f := (p[ix[i + 2]] - p[ix[i]]).cross(p[ix[i + 1]] - p[ix[i]])
			for k in 3:
				n[ix[i + k]] += f
		for i in n.size():
			n[i] = n[i].normalized()
		return n
	var four := func(p: PackedVector3Array) -> PackedFloat32Array:
		var o := PackedFloat32Array()
		for q in p:
			o.append_array([q.x, q.y, q.z, 0.0])
		return o
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = normals.call(v)
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var fmt := 0
	if more.size() > 0:
		a[Mesh.ARRAY_CUSTOM0] = four.call(more)
		a[Mesh.ARRAY_CUSTOM1] = four.call(normals.call(more))
		fmt = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fmt)
	return m


## a plate like an egg shell, narrow at the chin; it looks along -z
static func _mask_shape() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	const N := 48
	const R := 14
	for j in R + 2:
		var r := minf(j / float(R), 1.0)
		for i in N:
			var w := i * TAU / N
			var x := sin(w) * r
			var y := cos(w) * r
			var wide := 0.100 * (1.0 - 0.20 * maxf(-y, 0.0) * maxf(-y, 0.0) - 0.05 * y)
			var z := -0.052 * sqrt(maxf(1.0 - 0.94 * r * r, 0.0)) + 0.012 * y * y - 0.006 * exp(-pow(x / 0.22, 2.0) - pow((y + 0.12) / 0.30, 2.0))
			if j > R:                                                             # its edge turns in
				z += 0.016
				x *= 0.96
				y *= 0.97
			v.append(Vector3(x * wide, y * 0.148, z))
			uv.append(Vector2(x, y))
	for j in R + 1:
		for i in N:
			var a := j * N + i
			var b := j * N + (i + 1) % N
			ix.append_array([a, a + N, b, b, a + N, b + N])
	return _mesh_of(v, uv, ix)


## a hand too long to be one: fingers along +y, palm towards -z; hanging, and (second shape) spread to strike
static func _hand_shape(sd: float) -> ArrayMesh:
	var shapes := [PackedVector3Array(), PackedVector3Array()]
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var tube := func(at: Array, rad: Array, sides: int, flat_: float, w0: float, w1: float) -> void:
		var n: int = (at[0] as Array).size()
		var s := uv.size()
		for y in n:
			for x in sides:
				var g := x * TAU / sides
				for k in 2:
					var p: Array = at[k]
					var d := ((p[mini(y + 1, n - 1)] as Vector3) - (p[maxi(y - 1, 0)] as Vector3)).normalized()
					var e := Vector3.RIGHT - d * d.x
					e = e.normalized()
					var f := e.cross(d)
					shapes[k].append(p[y] + (e * cos(g) + f * sin(g) * flat_) * float(rad[y]))
				uv.append(Vector2(x / float(sides), lerpf(w0, w1, y / float(n - 1))))
		for y in n - 1:
			for x in sides:
				var a := s + y * sides + x
				var b := s + y * sides + (x + 1) % sides
				ix.append_array([a, b, a + sides, b, b + sides, a + sides])
	var palm := [Vector3(0, -0.030, 0), Vector3(0, -0.012, 0), Vector3(0, 0.008, 0), Vector3(0, 0.030, 0), Vector3(0, 0.052, 0), Vector3(0, 0.068, 0), Vector3(0, 0.076, 0)]
	tube.call([palm, palm], [0.013, 0.0145, 0.021, 0.0265, 0.0285, 0.025, 0.012], 10, 0.40, 1.0, 0.55)
	for i in 5:
		var pts := []
		for k in 2:
			var claw := k == 1
			var x: float = [-0.0205, -0.0070, 0.0068, 0.0195, -0.020][i] * -sd
			var p := Vector3(x, [0.066, 0.072, 0.070, 0.062, 0.014][i], 0.0)
			var spread: float = ([-0.10, -0.03, 0.04, 0.12, -0.72][i] if not claw else [-0.30, -0.10, 0.10, 0.32, -1.05][i]) * -sd
			var bends: Array = [0.20, 0.30, 0.22] if not claw else [-0.28, 0.62, 0.55]
			if i == 4:
				bends = [0.30, 0.25, 0.15] if not claw else [0.10, 0.35, 0.40]
			var l: float = [0.098, 0.112, 0.105, 0.082, 0.074][i] * (1.0 + 0.0 * k)
			var parts := [0.46, 0.31, 0.23]
			var out := []
			var bend := 0.0
			var side := Vector3(sin(spread), cos(spread), 0.0)
			out.append(p - side * 0.012)
			for b in 3:
				bend += bends[b]
				var d := side * cos(bend) + Vector3(0, 0, -1) * sin(bend)
				for h in 3:
					p += d * (l * float(parts[b]) / 3.0)
					out.append(p)
			pts.append(out)
		var rad := []
		for y in 10:
			var f := y / 9.0
			rad.append(lerpf(0.0072, 0.0040, f) * (1.0 + 0.16 * (exp(-pow((f - 0.36) / 0.06, 2.0)) + exp(-pow((f - 0.68) / 0.05, 2.0)))) * (0.35 if y == 9 else 1.0))
		tube.call(pts, rad, 7, 0.92, 0.60, 0.05)
	return _mesh_of(shapes[0], uv, ix, shapes[1])


# ---------------------------------------------------------------- one picture
func step(dt: float) -> void:
	begin(dt)
	strokes(dt)
	show_()


## its limbs, as the game holds them
func begin(dt: float) -> void:
	clock += dt
	news.clear()
	_turn += 1
	_flip = not _flip
	if _there():
		_read(dt)
		_watch()
	formed = minf(formed + dt / rises, 1.0)
	shock *= exp(-dt / 0.13)
	if _falls > 0.0:                                                       # (it falls first, and comes apart on the sand)
		_falls = LANDS - float(who.get("state_time")) if _there() else _falls - dt      # (by its own clock: the blade holds it for a moment first)
		if _falls <= 0.0:
			news.append(["down", _mid, _blow.normalized(), 1.0, Vector3(0, 0, 1)])
			_lies = LIES
	elif _lies > 0.0:
		_lies -= dt
	elif _dead:
		torn = minf(torn + dt / FALLS, 1.0)
	_limbs()
	_head(dt)
	_go = _go.lerp((_mid - _mid_was) / maxf(dt, 1e-4), 1.0 - exp(-dt / 0.08)) if _mid_was != Vector3.ZERO else Vector3.ZERO
	_mid_was = _mid
	_hands(dt)


## everything that hangs, sweeps and flies, and what of it throws a shadow: only sums, nothing of the engine, so that several jinn can do it side by side
func strokes(dt: float) -> void:
	_hang(dt)
	_sweep(dt)
	if smoky:
		_smokes(dt)
	else:
		_fly(dt)
	_dark = _shadows()


func show_() -> void:
	_show()
	if _dead and torn >= 1.0 and _mask_t > 3.4:
		done = true


func _read(dt: float) -> void:
	var smooth := skel.is_physics_interpolated_and_enabled()
	var rel := who.global_transform.affine_inverse() * skel.global_transform          # (how it hovers up and down goes by the computer's clock, not by the game's: left out)
	rel.origin.y -= (who.get("_visual") as Node3D).position.y
	var g: Transform3D = (who.get_global_transform_interpolated() if smooth else who.global_transform) * rel
	var w := Engine.get_physics_interpolation_fraction() if smooth else 1.0
	for b: String in _id:
		var t: Transform3D = g * (_was[b] as Transform3D).interpolate_with(_own[b], w)
		_j[b] = Transform3D(Basis(FilmBoy.to_film(t.basis.x).normalized(), FilmBoy.to_film(t.basis.y).normalized(), FilmBoy.to_film(t.basis.z).normalized()), FilmBoy.to_film(t.origin) * K + shift)
	var p := FilmBoy.to_film(g.origin) * K + shift
	_floor = scene.land.height(Vector2(p.x, p.y)) if scene.land else p.z
	_feet = Vector3(p.x, p.y, _floor)
	if scene.land:
		_slope = Vector2(scene.land.height(Vector2(p.x + 0.4, p.y)) - _floor, scene.land.height(Vector2(p.x, p.y + 0.4)) - _floor) / 0.4
		_stand_on(p.z - _floor)
	if size > 2.0 and not _dead:
		_loom(dt)
	_mid = at("hips")


## The enormous one bends down to him when he comes near.
func _loom(dt: float) -> void:
	var to := watched - at("hips")
	var far := Vector2(to.x, to.y).length() / size
	var want := (1.0 - smoothstep(1.2, 4.5, far)) if watched != Vector3.ZERO else 0.0
	_bent = lerpf(_bent, want, 1.0 - exp(-dt * 1.6))
	if _bent < 0.01:
		return
	var o := at("spine")
	var fwd: Vector3 = _j["hips"].basis.z
	var side := Vector3(0, 0, 1).cross(Vector3(fwd.x, fwd.y, 0.0)).normalized()
	for b: String in _j:
		var part: float = 0.0 if "leg" in b or "foot" in b or "toes" in b or b == "hips" or b == "root" else 0.6 if b == "spine" else 1.0
		if part > 0.0:
			var r := Basis(side, 0.42 * _bent * part)
			var t: Transform3D = _j[b]
			_j[b] = Transform3D(r * t.basis, o + r * (t.origin - o))


## a point before the palm of its hand
func in_hand(sd: String, off: float) -> Vector3:
	var t: Transform3D = _j["hand." + sd]
	return t.origin + (t.origin - at("wrist." + sd)).normalized() * 0.05 * size + (t.basis * (_palm[sd] as Vector3)).normalized() * off


## The game moves it over a flat place; the sand is not flat. Each foot goes to where the sand lies under it, the knee half as far, and the
## body as far down as the lower foot needs. `above`: how far the game's ground lies over the film's there.
func _stand_on(above: float) -> void:
	above = above if absf(above) < 0.5 * size else 0.0
	var off := {}
	for sd: String in [".l", ".r"]:
		var a := at("foot" + sd)
		off[sd] = clampf(scene.land.height(Vector2(a.x, a.y)) - _floor, -0.45 * size, 0.45 * size)
	var low := minf(off[".l"], off[".r"])
	_sinks = lerpf(_sinks, low * (0.85 if low < 0.0 else 0.5), 0.35) if _sinks != 9.0 else low
	for b: String in _j:
		var sd := b.right(2)
		var d := _sinks
		if b.begins_with("foot") or b.begins_with("toes"):
			d = off[sd]
		elif b.begins_with("lowerleg"):
			d = (_sinks + float(off[sd])) * 0.5
		var t: Transform3D = _j[b]
		t.origin.z += d - above - SOLE * size
		_j[b] = t


func at(b: String) -> Vector3:
	return (_j[b] as Transform3D).origin


## what the game says of it: does it mean to strike, was it hit, is it beaten
func _watch() -> void:
	var s: int = who.get("state")
	var S: Dictionary = who.get_script().get_script_constant_map().get("S", {})
	var want := 0.035 + 0.02 * sin(clock * 2.1)
	var claw := 0.15
	if s == S.get("TELEGRAPH", -1):
		want = 1.0
		claw = 1.0
	elif s == S.get("ATTACK", -1):
		want = 1.5
		claw = 1.0
	elif s in [S.get("STAGGER", -1), S.get("DEAD", -1)]:
		want = 0.0
		claw = 0.6
	ember = lerpf(ember, want * smoothstep(0.85, 1.0, formed), 0.16)
	_claw = lerpf(_claw, claw, 0.2)
	var hp := float(who.get("hp"))
	_feels(hp)
	if s == S.get("DEAD", -1) and not _dead:
		beaten()
		_falls = LANDS if size < 2.0 and not cut_down.is_empty() else 0.0


## what a blow does to it that has just been dealt
func _feels(hp: float) -> void:
	if _hp >= 0.0 and hp < _hp - 0.01:
		var away := at("chest") - watched
		away.z = 0.0
		away = away.normalized()
		var cut := {}
		for i: Dictionary in _told:
			if i.has("velocity") and i.has("point"):
				cut = i
		if cut.is_empty():
			struck(away, clampf((_hp - hp) / 20.0, 0.6, 2.0))
		else:
			var hard: float = [0.8, 1.25, 1.6][clampi(int(cut.get("stagger", 0)), 0, 2)] if hp > 0.0 else 2.0
			var way := FilmBoy.to_film(cut.velocity).normalized()
			struck((away * 0.5 + way * 0.8).normalized(), hard)
			cuts(FilmBoy.to_film(cut.point) * K + shift, way, hard)
	cut_down = _told.duplicate() if hp <= 0.0 else []
	_told.clear()
	_hp = hp


## a blade went through it: strokes jump off the limbs, ink flies
func struck(way: Vector3, hard := 1.0) -> void:
	shock = maxf(shock, 0.75 * hard)
	_hit = way * hard + Vector3(0, 0, 0.35 * hard if hard < 1.9 else 0.15)      # (the last one throws it down)
	var from := at("chest").lerp(at("spine"), _rng.randf_range(0.0, 0.7)) - way * 0.10 * size
	for i in int(9 + 6 * hard):
		var side := way.cross(Vector3(0, 0, 1))
		var v := way * _rng.randf_range(0.6, 3.6) + side * _rng.randf_range(-2.6, 2.6) + Vector3(0, 0, _rng.randf_range(0.2, 3.2))
		_drops.append({"p": from + side * _rng.randf_range(-0.10, 0.10) * size + Vector3(0, 0, _rng.randf_range(-0.16, 0.16) * size), "v": v * (0.8 + 0.35 * hard), "t": 0.0, "life": _rng.randf_range(0.45, 0.95), "w": _rng.randf_range(0.006, 0.026) * sqrt(size), "long": _rng.randf_range(0.04, 0.10)})
	while _drops.size() > FLY:
		_drops.pop_front()


func beaten() -> void:
	_dead = true
	var way := at("chest") - watched
	way.z = 0.0
	way = way.normalized()
	_blow = way * 0.9 + Vector3(0, 0, 0.25)
	struck(way, 2.0)
	_mask_x = mask.global_transform
	_mask_v = way * _rng.randf_range(0.5, 1.0) + Vector3(0, 0, 1.4)
	_mask_w = Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3), _rng.randf_range(-4, 4))
	for h: Dictionary in _hangs:
		for i in (h.q as PackedVector3Array).size():
			h.q[i] += way * _rng.randf_range(0.5, 1.6) + Vector3(0, 0, _rng.randf_range(0.1, 0.9))


# ---------------------------------------------------------------- a blade in it
## (Owner: "I don't feel any weight to the hits of the character on the enemies". It drifted a little and closed at once.) Where the blade goes through, its smoke is
## open as far as the steel has come, and burns there from inside; when the steel comes out on the other side it tears smoke out with it. Then the gap closes.
const CLOSES := 0.42                  ## seconds from when the blade is out
const WIDE := 0.25                    ## so far from its middle it is cut open to both sides (size 1)
var news: Array = []                  ## this picture's: ["in" or "out", where, which way the blade goes, how hard, along the blade]: sand, sparks, light (film_foes.gd)
var glow := Vector4.ZERO              ## where it burns now, and how strongly
var glow_deep := Vector3.ZERO         ## so far back its two ends lie: it goes round its front
var glow_line := Vector4.ZERO         ## from there half its length to one side; how thick
var cut_down: Array = []              # the blow that felled it
var _falls := 0.0
var _lies := 0.0
const LANDS := 0.45                   ## seconds until it lies on its back (Jinn.HURLED_IN)
const LIES := 0.42                    ## and so long one sees it lie there
var _told: Array = []                 # what the game says of blows since the last picture
var _cuts: Array = []                 # {b: the bone it belongs to, p, way, deep: in that bone's axes, to_: way in the world's, hard, to: how far it is open (-1..1), t: since the blade is out (-1: it is in), age}
var _rags: Array = []                 # what was torn out of it: {p, v, t, life, r, much}


func cuts(p: Vector3, way: Vector3, hard: float) -> void:
	var steel := [p, p + (at("chest") - watched).normalized() * 0.01]
	var foe: Variant = who.get("target") if _there() else null
	if is_instance_valid(foe) and foe.get("model") and foe.model.get("sword"):               # (the game's own sword: the film's stands where it was a picture ago)
		var o := FilmBoy.to_film(foe.model.sword.global_position) * K + shift
		var y := FilmBoy.to_film(foe.model.sword.global_basis.y.normalized())
		steel = [o + y * 0.14, o + y * 0.93]
	var c := {"to_": way, "hard": hard, "to": -1.0, "t": -1.0, "age": 0.0}
	_sits(c, steel[0], steel[1])
	_cuts.append(c)
	if _cuts.size() > 3:
		_cuts.pop_front()
	var t: Transform3D = _j[c.b]
	news.append(["in", t * (c.p as Vector3) - way * 0.14 * size, way, hard, t.basis * (c.deep as Vector3)])


## where the blade stands in it: nearest to the middle of its body. It goes on a good way from where it first touched it until it is held, and the body folds round it
func _sits(c: Dictionary, from: Vector3, tip: Vector3) -> void:
	var near := INF
	var q := at("chest")
	c.b = "chest"
	for s: Array in [["hips", "spine", 1.0], ["spine", "chest", 1.0], ["chest", "head", 0.45]]:
		var g := Geometry3D.get_closest_points_between_segments(at(s[0]), at(s[0]).lerp(at(s[1]), s[2]), from, tip)
		var d := g[0].distance_to(g[1])
		if d < near:
			near = d
			q = g[0].lerp(g[1], minf(0.5, 0.12 * size / maxf(d, 0.001)))
			c.b = s[0]
	var way: Vector3 = c.to_
	var deep := (tip - from).normalized()
	deep = (deep - way * deep.dot(way)).normalized()
	var b: Basis = (_j[c.b] as Transform3D).basis.inverse()
	c.p = b * (q - at(c.b))
	c.way = b * way
	c.deep = b * deep


## the cuts of this picture: open, burning, torn. Appended to what its smoke comes from
func _cut_open(dt: float) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	glow = Vector4.ZERO
	var h: Transform3D = scene.boy.hold if scene.boy else Transform3D()
	var held: bool = _there() and float(who.get("held")) > 0.0
	for c: Dictionary in _cuts:
		if c.t < 0.0 and held:
			_sits(c, h * Vector3(0, 0, 0.14), h * Vector3(0, 0, 0.93))
		var t: Transform3D = _j[c.b]
		var p: Vector3 = t * (c.p as Vector3)
		var way: Vector3 = t.basis * (c.way as Vector3)
		var deep: Vector3 = t.basis * (c.deep as Vector3)
		c.age += dt
		if c.t < 0.0:
			var on := Geometry3D.get_closest_point_to_segment(p, h * Vector3(0, 0, 0.14), h * Vector3(0, 0, 0.93)) - p
			var x := on.dot(way) / (WIDE * size)
			c.to = maxf(c.to, clampf(x + 0.15, -1.0, 1.0))
			if not held and (x > 0.75 or c.age > 0.75 or c.age > 0.12 and on.length() > 0.55 * size):
				c.to = 1.0
				c.t = 0.0
				_tears(p + way * 0.12 * size, way, deep, c.hard)
				news.append(["out", p + way * 0.16 * size, way, c.hard, deep])
		else:
			c.t += dt
		var shut: float = clampf(c.t / CLOSES, 0.0, 1.0)
		var r: float = (0.034 + 0.016 * float(c.hard)) * size * (1.0 - shut * shut)
		var a := p - way * WIDE * size
		var e := p + way * WIDE * size * float(c.to)
		if r > 0.012 * size and float(c.to) > -0.95:
			for k: float in [-0.17, -0.085, 0.0]:                                              # (from him to its middle: one looks into it)
				v.append_array(_piece(a + deep * k * size, r, e + deep * k * size, r * 0.9, _go, _go, 1.0, 4.0))
		var hot: float = float(c.hard) * (0.85 if c.t < 0.0 else 0.85 * pow(1.0 - shut, 2.0))
		if hot > glow.w:
			var m := (a + e) * 0.5 - deep * 0.12 * size
			glow = Vector4(m.x, m.y, m.z, hot)
			var l := (e - a) * 0.42
			glow_line = Vector4(l.x, l.y, l.z, (0.020 + 0.012 * float(c.hard)) * size)
			glow_deep = deep * 0.24 * size
	_cuts = _cuts.filter(func(c: Dictionary) -> bool: return c.t < CLOSES)
	for d: Dictionary in _rags:
		d.t += dt
		d.v = (d.v as Vector3).lerp(wind * 0.3 + Vector3(0, 0, 0.25), 1.0 - exp(-dt / 0.20))
		d.p += (d.v as Vector3) * dt
		var u: float = d.t / d.life
		var r: float = float(d.r) * size * (1.0 + 1.2 * u)
		var back: Vector3 = (d.v as Vector3) * 0.045
		v.append_array(_piece(d.p, r, (d.p as Vector3) - back, r * 0.6, d.v, (d.v as Vector3) * 0.75, float(d.much) * (1.0 - u * u), 1.0))
	_rags = _rags.filter(func(d: Dictionary) -> bool: return d.t < d.life)
	return v


## the blade comes out: rags of smoke fly after it, a fan of them, the fastest in its middle
func _tears(p: Vector3, way: Vector3, deep: Vector3, hard: float) -> void:
	var up := way.cross(deep).normalized()
	for i in int(6 + 6 * hard):
		var a := _rng.randf_range(-1.0, 1.0)
		var b := _rng.randf_range(-1.0, 1.0)
		var fast := _rng.randf_range(2.4, 5.6) * (0.55 + 0.45 * hard) * (1.0 - 0.45 * absf(a))
		_rags.append({"p": p + up * a * 0.12 * size + deep * b * 0.10 * size, "v": (way + up * a * 0.35 + deep * b * 0.45).normalized() * fast + Vector3(0, 0, 0.5), "t": 0.0,
			"life": _rng.randf_range(0.16, 0.34), "r": _rng.randf_range(0.030, 0.055), "much": _rng.randf_range(0.7, 1.0)})
	while _rags.size() > 26:
		_rags.pop_front()


static func _piece(a: Vector3, ra: float, b: Vector3, rb: float, va: Vector3, vb: Vector3, much: float, what: float) -> Array:
	return [a.x, a.y, a.z, ra, b.x, b.y, b.z, rb, va.x, va.y, va.z, much, vb.x, vb.y, vb.z, what]


# ---------------------------------------------------------------- the limbs
func _ring(tube: int, i: int, c: Vector3, x: Vector3, y: Vector3, rx: float, ry: float) -> void:
	_c[tube * ROWS + i] = [c, x, y, rx * size, ry * size]


func _limbs() -> void:
	# the trunk: across is from its left to its right, the other way from its breast to its back
	var hr := (at("upperleg.r") - at("upperleg.l")).normalized()
	var sr := (at("upperarm.r") - at("upperarm.l")).normalized()
	var neck := at("chest").lerp(at("head"), 0.80)
	var line := [at("hips") - (at("spine") - at("hips")) * 0.5, at("spine"), at("chest"), neck]
	var when := [0.0, 2.2, 5.6, 8.0]
	for i in ROWS:
		var c := _along(line, when, i)
		var up := (_along(line, when, minf(i + 0.5, 8.0)) - _along(line, when, maxf(i - 0.5, 0.0))).normalized()
		var x := hr.lerp(sr, i / 8.0)
		x = (x - up * x.dot(up)).normalized()
		_ring(TORSO, i, c, x, x.cross(up), TORSO_R[i][0], TORSO_R[i][1])
	for k in 2:
		var sd: String = "l" if k == 0 else "r"
		_limb(ARM_L + k, [at("upperarm." + sd), at("lowerarm." + sd), at("wrist." + sd), at("hand." + sd)], [0.0, 4.0, 7.2, 8.0], _j["upperarm." + sd].basis.x, _j["lowerarm." + sd].basis.x, ARM_R_)
		_limb(LEG_L + k, [at("upperleg." + sd), at("lowerleg." + sd), at("foot." + sd), at("toes." + sd) + (at("toes." + sd) - at("foot." + sd)) * 0.7], [0.0, 4.0, 7.0, 8.0], _j["upperleg." + sd].basis.x, _j["lowerleg." + sd].basis.x, LEG_R_)


static func _along(p: Array, when: Array, f: float) -> Vector3:
	for i in p.size() - 1:
		if f <= when[i + 1] or i == p.size() - 2:
			return (p[i] as Vector3).lerp(p[i + 1], clampf((f - when[i]) / (when[i + 1] - when[i]), 0.0, 1.0))
	return p[-1]


func _limb(tube: int, p: Array, when: Array, xa: Vector3, xb: Vector3, rad: Array) -> void:
	var x := xa
	for i in ROWS:
		var d := (_along(p, when, minf(i + 0.6, 8.0)) - _along(p, when, maxf(i - 0.6, 0.0))).normalized()
		var want := xa.lerp(xb, smoothstep(2.5, 5.5, float(i)))
		x = want - d * want.dot(d)
		x = x.normalized() if x.length() > 0.05 else d.cross(Vector3(0.3, 0.8, 0.5)).normalized()
		_ring(tube, i, _along(p, when, i), x, x.cross(d), rad[i], rad[i])


## its head turns to whom it hunts, a little late, and tilts as if it listened
func _head(dt: float) -> void:
	var fwd := Vector3(0, 0, 1).cross(_c[TORSO * ROWS + 5][1] as Vector3).normalized()
	var h := at("head")
	var c := h + Vector3(0, 0, 0.055 * size)
	var to := (watched - c).normalized() if watched != Vector3.ZERO else fwd
	var off := fwd.angle_to(to)
	if off > 1.15:
		to = fwd.slerp(to, 1.15 / off) if off < 3.1 else fwd
	if not _dead:
		_look = _look.slerp(to, 1.0 - exp(-dt * 7.0)).normalized() if _look.angle_to(to) > 1e-3 else to
	_roll = lerpf(_roll, 0.34 * sin(clock * 0.7 + size * 9.0) * (0.3 if ember > 0.6 else 1.0) + (0.22 if ember > 0.6 else 0.0), 1.0 - exp(-dt * 3.0))
	var F := _look
	var X := F.cross(Vector3(0, 0, 1)).normalized()
	var U := X.cross(F)
	X = X.rotated(F, _roll)
	U = U.rotated(F, _roll)
	_up = U
	var q := HEADS
	c -= F * 0.02 * size
	for i in ROWS:
		_ring(HEAD, i, c + (U * float(HEAD_Z[i]) - F * float(HEAD_B[i])) * q * size, X, -F, HEAD_R[i][0] * q, HEAD_R[i][1] * q)
	var o := c + F * 0.098 * q * size
	for i in ROWS:
		var w := deg_to_rad(lerpf(-158.0, 158.0, i / 8.0))
		var d := (X * cos(w) * 0.112 - U * sin(w) * 0.165).normalized()
		var peak := 0.022 * maxf(cos(w), 0.0)
		_ring(BRIM, i, o + (X * sin(w) * 0.108 + U * (cos(w) * 0.158 + peak)) * q * size - F * (0.016 * absf(sin(w))) * size, F, F.cross(d), [0.018, 0.029, 0.034, 0.036, 0.040, 0.036, 0.034, 0.029, 0.018][i] * q, [0.018, 0.026, 0.030, 0.032, 0.036, 0.032, 0.030, 0.026, 0.018][i] * q)
	if not _dead:
		var s := q * size
		mask.global_transform = Transform3D(Basis(FilmBoy.from_film(X) * s, FilmBoy.from_film(U) * s, FilmBoy.from_film(-F) * s), FilmBoy.from_film(c + F * 0.104 * s))
		mask.visible = formed > 0.45
		chalk.set_shader_parameter("u_faint", smoothstep(0.45, 0.80, formed) * thin)
		return
	# the mask falls, lies there for a while, and the sand takes it
	_mask_t += dt
	var p := FilmBoy.to_film(_mask_x.origin)
	_mask_v += Vector3(0, 0, -9.81) * dt
	p += _mask_v * dt
	var sand := scene.land.height(Vector2(p.x, p.y)) + 0.03 * size if scene.land else 0.0
	if p.z < sand:
		p.z = sand
		_mask_v = Vector3(_mask_v.x * 0.35, _mask_v.y * 0.35, absf(_mask_v.z) * 0.18)
		_mask_w *= 0.25
	var b := _mask_x.basis.orthonormalized()
	if _mask_w.length() > 0.05:
		b = Basis(FilmBoy.from_film(_mask_w).normalized(), _mask_w.length() * dt) * b
	if _mask_t > 0.5:                                                          # it ends face up
		var n := -b.z
		var ax := n.cross(Vector3.UP + Vector3(0.25, 0, 0.2))
		if ax.length() > 1e-3:
			b = Basis(ax.normalized(), n.angle_to(Vector3.UP + Vector3(0.25, 0, 0.2)) * (1.0 - exp(-dt * 7.0))) * b
	_mask_x = Transform3D(b.orthonormalized().scaled(Vector3.ONE * q * size), FilmBoy.from_film(p))
	var sunk := smoothstep(1.9, 3.3, _mask_t)
	mask.global_transform = Transform3D(_mask_x.basis, _mask_x.origin - Vector3(0, sunk * 0.13 * size, 0))
	chalk.set_shader_parameter("u_faint", 1.0)


func _hands(_dt: float) -> void:
	for sd: String in hand:
		var t: Transform3D = _j["hand." + sd]
		var w := at("wrist." + sd)
		var y := (t.origin - w).normalized().lerp(t.basis.y, 0.5).normalized()
		var palm: Vector3 = t.basis * (_palm[sd] as Vector3)
		palm = (palm - y * palm.dot(y)).normalized()
		var x := y.cross(-palm)
		var s := size * 1.12
		(hand[sd] as MeshInstance3D).global_transform = Transform3D(Basis(FilmBoy.from_film(x) * s, FilmBoy.from_film(y) * s, FilmBoy.from_film(-palm) * s), FilmBoy.from_film(t.origin + y * 0.012 * size - _blow * torn * torn * 0.0))
		var m: ShaderMaterial = hand_m[sd]
		m.set_shader_parameter("u_claw", _claw)
		m.set_shader_parameter("u_faint", smoothstep(0.70, 0.98, formed) * (1.0 - smoothstep(0.0, 0.30, torn)) * thin)
		(hand[sd] as MeshInstance3D).visible = formed > 0.70 and torn < 0.30


# ---------------------------------------------------------------- strokes that go their own way
## a point on a limb: how far along, round it, how far off
func on(tube: int, t: float, a: float, lift: float) -> Array:
	var f := clampf(t, 0.0, 1.0) * (ROWS - 1)
	var i := mini(int(f), ROWS - 2)
	var u: Array = _c[tube * ROWS + i]
	var v: Array = _c[tube * ROWS + i + 1]
	var w := f - i
	var x := (u[1] as Vector3).lerp(v[1], w)
	var y := (u[2] as Vector3).lerp(v[2], w)
	var n := (x * cos(a) + y * sin(a)).normalized()
	return [(u[0] as Vector3).lerp(v[0], w) + x * (cos(a) * lerpf(u[3], v[3], w)) + y * (sin(a) * lerpf(u[4], v[4], w)) + n * lift, n]


## the strands of its cloak: each link hangs on the one above it, from root to tip once a step, and gives that one back what it was pulled by
## (after Mueller, Kim and Chentanez, "Fast simulation of inextensible hair and fur", 2012)
func _hang(dt: float) -> void:
	var steps := maxi(1, ceili(dt * 60.0 - 0.01))
	var d := dt / steps
	var neck: Vector3 = _c[TORSO * ROWS + 8][0]
	var down := maxf(neck.z - _floor, 0.1)
	var g := Vector3(0, 0, -8.5)                                              # (wet ink is heavy: it hangs down it, and only the tips go with the wind)
	var e := smoothstep(0.0, 1.0, formed * 1.5 - 0.35)
	var first := 0 if _dead else 2
	var whole := torn < 0.2 and not low
	var thick := size * lerpf(0.25, 1.0, e) * (1.0 - 0.9 * smoothstep(0.35, 1.0, torn))
	var back := 0.88 / d
	for h: Dictionary in _hangs:
		var r := on(TORSO, h.t, h.a, 0.012 * size)
		var root: Vector3 = r[0]
		var out: Vector3 = r[1]
		var seg: float = float(h.long) * size / (LINKS - 1)
		var P: PackedVector3Array = h.p
		var V: PackedVector3Array = h.q
		if P.is_empty():
			for i in LINKS:
				P.append(root + (out * 0.18 + Vector3(0, 0, -0.98)) * seg * i)
			V.resize(LINKS)
		var phase: float = float(h.id) * 40.0
		for s in steps:
			var gust := 0.55 + 0.45 * sin(clock * 3.1 + phase) + 0.25 * sin(clock * 7.7 + phase * 2.3)
			var air := wind * gust
			if not _dead:
				P[0] = root
				P[1] = root + (out * 0.34 + Vector3(0, 0, -0.94)) * seg
			var over: Vector3 = P[maxi(first - 1, 0)]
			for i in range(first, LINKS):
				var was := P[i]
				var v := V[i]
				var q := was + (v + (g + (air - v) * (1.2 + 0.13 * i)) * d) * d
				if i > 0:
					var x := q - over
					var to := over + x * (seg / maxf(x.length(), 1e-6))
					if i > first:
						V[i - 1] -= (to - q) * back
					q = to
				if whole:                                                         # outside its body
					var k := clampf((neck.z - q.z) / down, 0.0, 1.0)
					var ox := q.x - lerpf(neck.x, _feet.x, k)
					var oy := q.y - lerpf(neck.y, _feet.y, k)
					var rr := (0.115 + 0.055 * smoothstep(0.35, 0.9, k)) * size
					var l := ox * ox + oy * oy
					if l < rr * rr:
						l = sqrt(l)
						if l > 1e-4:
							q.x += ox / l * (rr - l)
							q.y += oy / l * (rr - l)
						else:
							q.x += rr
				var sand := _floor + (q.x - _feet.x) * _slope.x + (q.y - _feet.y) * _slope.y + 0.012
				if q.z < sand:                                                    # and on the sand
					q.z = sand
					V[i] = (q - was) * (0.6 / d)
				else:
					V[i] = (q - was) / d
				P[i] = q
				over = q
		h.p = P
		h.q = V
		var c := Vector3(root.x, root.y, 0.0) - out * 0.12
		var w: float = float(h.w) * thick
		var at_ := (int(h.n) * POINTS * 4 + (0 if _flip else POINTS * 2)) * 4
		for i in LINKS:
			var p := P[i]
			var n := Vector3(p.x - c.x, p.y - c.y, 0.0).normalized() * 0.8 + out * 0.4
			_path[at_] = p.x
			_path[at_ + 1] = p.y
			_path[at_ + 2] = p.z
			_path[at_ + 3] = w * TAPER[i]
			_path[at_ + 4] = n.x
			_path[at_ + 5] = n.y
			_path[at_ + 6] = n.z
			_path[at_ + 7] = e if torn <= 0.0 else e * (1.0 - smoothstep(0.25, 0.95, torn + 0.2 * i / (LINKS - 1.0)))
			at_ += 8


const TAPER := [0.7500, 0.8782, 0.9958, 1.0930, 1.1618, 1.1964, 1.1930, 0.8991, 0.4334, 0.1964]      ## (0.75 + 0.45 sin 2.6 f)(1 - 0.80 ss(0.66, 1, f)), f = 0..1: how wide a strand is along its way
var _slope := Vector2.ZERO             ## how the sand it stands on leans


func _sweep(dt: float) -> void:
	const EVERY := 1.0 / 13.0
	for q in _sweeps.size():
		var h: Dictionary = _sweeps[q]
		var r := on(h.tube, h.t, h.a, 0.0)
		var root: Vector3 = r[0]
		if formed < 1.0:                                                      # while it rises they come off the sand round it
			var w: float = float(h.id) * TAU + clock * 3.4 * float(h.way)
			root = (_feet + Vector3(cos(w) * 0.5, sin(w) * 0.5, 0.06 + 0.7 * formed) * size).lerp(root, smoothstep(0.55, 1.0, formed))
		var P: PackedVector3Array = h.p
		var V: PackedVector3Array = h.v
		if P.is_empty():
			for i in POINTS:
				P.append(root)
				V.append(Vector3.ZERO)
		h.acc += dt
		while h.acc >= EVERY:
			h.acc -= EVERY
			for i in range(POINTS - 1, 0, -1):
				P[i] = P[i - 1]
				V[i] = V[i - 1]
			P[0] = root
			V[0] = _go * 0.35
		for i in POINTS:
			var p := P[i]
			var o := Vector3(p.x - _mid.x, p.y - _mid.y, 0.0)
			var l := maxf(o.length(), 0.02)
			var u := o / l
			var t := Vector3(-u.y, u.x, 0.0) * float(h.way)
			var up: float = _floor + float(h.z) * size + 0.12 * size * sin(clock * 1.3 + float(h.id) * 20.0 + i * 0.25)
			var want := t * float(h.go) * sqrt(size) * (1.0 - 0.75 * torn) + u * ((float(h.r) * size - l) * 2.2) + Vector3(0, 0, (up - p.z) * 1.1) + wind * (0.10 + 0.5 * torn) + _go * 0.45
			V[i] = V[i].lerp(want, 1.0 - exp(-dt * 5.0))
			P[i] = p + V[i] * dt
			P[i].z = maxf(P[i].z, _floor + (P[i].x - _feet.x) * _slope.x + (P[i].y - _feet.y) * _slope.y + 0.04)
		h.p = P
		h.v = V
		var w1: float = 1.0 - float(h.acc) / EVERY
		for i in POINTS:
			var f := i / float(POINTS - 1)
			var p := root if i == 0 else P[i - 1].lerp(P[i], w1)
			var u := Vector3(p.x - _mid.x, p.y - _mid.y, 0.0).normalized()
			var n := u * 0.55 + Vector3(0, 0, 0.9 * cos(f * 2.4 + float(h.id) * 6.0 + clock * 0.5))
			var w: float = float(h.w) * size * pow(maxf(sin(PI * pow(f, 0.62)), 0.0), 0.85) * (1.0 - smoothstep(0.1, 0.9, torn))
			_lay(HANG + q, i, p, w, n, lerpf(1.0, 0.45, f) * smoothstep(0.0, 0.25, formed) * (1.0 - smoothstep(0.35, 1.0, torn)))


var _laid := PackedInt32Array()


func _fly(dt: float) -> void:
	for d: Dictionary in _drops:
		d.t += dt
	_drops = _drops.filter(func(d: Dictionary) -> bool: return d.t < d.life)
	for q in FLY:
		if q >= _drops.size():
			if _laid[q] > 0:                                                      # (nothing there any more: in this picture's half and in the other's)
				_laid[q] -= 1
				for i in POINTS:
					_lay(HANG + SWEEP + q, i, _feet, 0.0, Vector3(0, 0, 1), 0.0)
			continue
		_laid[q] = 2
		var d: Dictionary = _drops[q]
		const TD := 0.42
		var vt := wind * 0.4 + Vector3(0, 0, -9.81 * TD)
		var sand := scene.land.height(Vector2((d.p as Vector3).x, (d.p as Vector3).y)) + 0.006 if scene.land else 0.0
		for i in POINTS:
			var f := i / float(POINTS - 1)
			var t := maxf(float(d.t) - f * float(d.long), 0.0)
			var p: Vector3 = d.p + vt * t + ((d.v as Vector3) - vt) * TD * (1.0 - exp(-t / TD))
			p.z = maxf(p.z, sand)
			_lay(HANG + SWEEP + q, i, p, float(d.w) * pow(maxf(sin(PI * pow(f + 0.02, 0.5)), 0.0), 0.7), Vector3(0.3, 0.5, 0.8), 1.0 - 0.6 * f)


func _lay(path: int, i: int, p: Vector3, w: float, n: Vector3, much: float) -> void:
	var o := (path * POINTS * 4 + (0 if _flip else POINTS * 2) + i * 2) * 4
	_path[o] = p.x
	_path[o + 1] = p.y
	_path[o + 2] = p.z
	_path[o + 3] = w
	_path[o + 4] = n.x
	_path[o + 5] = n.y
	_path[o + 6] = n.z
	_path[o + 7] = much


func _show() -> void:
	for i in tubes * ROWS:
		var r: Array = _c[i]
		var o := (i * 6 + (0 if _flip else 3)) * 4
		for k in 3:
			var v: Vector3 = r[k]
			_rows[o + k * 4] = v.x
			_rows[o + k * 4 + 1] = v.y
			_rows[o + k * 4 + 2] = v.z
		_rows[o + 3] = r[3]
		_rows[o + 11] = r[4]
	if _turn == 1:                                                             # nothing lies before its first picture
		for i in tubes * ROWS:
			for k in 12:
				_rows[(i * 6 + (3 if _flip else 0)) * 4 + k] = _rows[(i * 6 + (0 if _flip else 3)) * 4 + k]
		for q in PATHS:
			for k in POINTS * 8:
				_path[(q * POINTS * 4 + (POINTS * 2 if _flip else 0)) * 4 + k] = _path[(q * POINTS * 4 + (0 if _flip else POINTS * 2)) * 4 + k]
	if ink:
		_rt.update(Image.create_from_data(6, tubes * ROWS, false, Image.FORMAT_RGBAF, _rows.to_byte_array()))
		_pt.update(Image.create_from_data(POINTS * 4, PATHS, false, Image.FORMAT_RGBAF, _path.to_byte_array()))
		body.position = Vector3(0.001 if _flip else -0.001, 0.0, 0.0)
		var st := Vector4(formed, shock, torn, clock)
		ink.set_shader_parameter("u_state0" if _flip else "u_state1", st)
		if _turn == 1:
			ink.set_shader_parameter("u_state1" if _flip else "u_state0", st)
		ink.set_shader_parameter("u_from", _feet)
		ink.set_shader_parameter("u_thin", thin)
		ink.set_shader_parameter("u_blow", _blow)
		ink.set_shader_parameter("u_wind", wind)
		ink.set_shader_parameter("u_turn", float(_turn % 64))
	chalk.set_shader_parameter("u_turn", float(_turn % 64))
	chalk.set_shader_parameter("u_ember", ember)
	for sd in hand_m:
		hand_m[sd].set_shader_parameter("u_turn", float(_turn % 64))


# ---------------------------------------------------------------- what its smoke comes from (film_smoke.gd)
var smoky := false                    ## it is smoke; else ink, stroke by stroke (film_ink.gdshader)
var _puffs := PackedFloat32Array()    # sixteen numbers each: one end, how thick | the other end, how thick | how fast the one goes, how dense | how fast the other goes, what it is
var _puffed := PackedFloat32Array()   # one picture ago
var _more := PackedFloat32Array()     # what a blade has done to it (_cut_open), with its own speeds
var _hit := Vector3.ZERO              # which way the last blow went, and how hard


func smoke() -> PackedFloat32Array:
	return _puffs if _more.is_empty() or _puffs.is_empty() else _puffs + _more


## what burns behind its face
func face_at() -> Vector3:
	return FilmBoy.to_film(mask.global_transform.origin) - _look * 0.03 * size


func _puff(a: Vector3, ra: float, b: Vector3, rb: float, much: float, what := 0.0) -> void:
	_puffs.append_array([a.x, a.y, a.z, ra, b.x, b.y, b.z, rb, 0.0, 0.0, 0.0, much, 0.0, 0.0, 0.0, what])


func _smokes(dt: float) -> void:
	_puffed = _puffs
	_puffs = PackedFloat32Array()
	var left := 1.0 - smoothstep(0.0, 0.16, torn)
	_bodied(left)
	var o := 0 if _flip else POINTS * 2
	for q in _hangs.size():
		for i: int in [0, 3, 6]:
			var w := _strand(q, o, i)
			_puff(_strand_at(q, o, i), w.x * 0.80, _strand_at(q, o, i + 3), _strand(q, o, i + 3).x * 0.80, w.y * (0.72 - 0.075 * i) * left, 1.0)
	for k in _sweeps.size():
		var q := HANG + k
		for i: int in [0, 3, 6, 9, 12, 15]:
			var w := _strand(q, o, i + 1)
			_puff(_strand_at(q, o, i), w.x * 0.75, _strand_at(q, o, i + 3), w.x * 0.70, w.y * 0.42 * left, 1.0)
	if _puffed.size() == _puffs.size() and dt > 1e-4:
		for i in range(0, _puffs.size(), 16):
			for e: int in [0, 4]:
				var v := Vector3(_puffs[i + e] - _puffed[i + e], _puffs[i + e + 1] - _puffed[i + e + 1], _puffs[i + e + 2] - _puffed[i + e + 2]) / dt
				var l := v.length()
				if l > 14.0:
					v *= 14.0 / l
				_puffs[i + 8 + e] = v.x
				_puffs[i + 9 + e] = v.y
				_puffs[i + 10 + e] = v.z
	_more = _cut_open(dt)


## how much of a limb is there while it rises: from the feet up
func _up_to(p: Vector3) -> float:
	return 1.0 if formed >= 1.0 else smoothstep(0.0, 1.0, formed * 2.1 - 1.1 * clampf((p.z - _floor) / (1.75 * size), 0.0, 1.0))


func _bodied(e: float) -> void:
	for i: int in [0, 2, 4, 6]:                                              # the trunk: two side by side, so that it is wider than it is deep
		var u: Array = _c[TORSO * ROWS + i]
		var v: Array = _c[TORSO * ROWS + i + 2]
		for sd: float in [-1.0, 1.0]:
			_puff((u[0] as Vector3) + (u[1] as Vector3) * (sd * (float(u[3]) - float(u[4]))), float(u[4]), (v[0] as Vector3) + (v[1] as Vector3) * (sd * (float(v[3]) - float(v[4]))), float(v[4]), e * _up_to(u[0]))
	for t: int in [ARM_L, ARM_R, LEG_L, LEG_R]:
		for i: int in [0, 2, 4, 6]:
			var u: Array = _c[t * ROWS + i]
			var v: Array = _c[t * ROWS + i + 2]
			_puff(u[0], float(u[3]) * 1.05, v[0], float(v[3]) * 1.05, e * _up_to(u[0]) * (1.0 if t < LEG_L or i < 4 else 0.85))
	for sd in ["l", "r"]:                                                    # it hangs about its hands too
		var w := at("wrist." + sd)
		var h := at("hand." + sd)
		_puff(w, 0.045 * size, h + (h - w).normalized() * 0.10 * size, 0.032 * size, 0.62 * e * _up_to(h))
	_hooded(e)


## its hood: the head behind the face, the brim round it, and clear air before it
func _hooded(e: float) -> void:
	var up := _up_to(_c[HEAD * ROWS + 4][0])
	var s := HEADS * size
	for i: int in [0, 4]:
		var u: Array = _c[HEAD * ROWS + i]
		var v: Array = _c[HEAD * ROWS + i + (4 if i == 0 else 3)]
		_puff((u[0] as Vector3) - _look * 0.040 * s, float(u[3]) * 1.05, (v[0] as Vector3) - _look * 0.040 * s, float(v[3]) * 1.05, e * up)
	var o := face_at()
	for i in ROWS - 1:
		var u: Array = _c[BRIM * ROWS + i]
		var v: Array = _c[BRIM * ROWS + i + 1]
		_puff(o + ((u[0] as Vector3) - o) * 1.24, float(u[3]) * 1.55, o + ((v[0] as Vector3) - o) * 1.24, float(v[3]) * 1.55, e * up)
	var f := face_at() + _look * 0.125 * s
	var m := up * (1.0 if not _dead else 0.0)
	_puff(f - _up * 0.050 * s, 0.105 * s, f + _up * 0.055 * s, 0.105 * s, m, 4.0)
	_puff(f + _look * 0.08 * s, 0.125 * s, f + _look * 0.42 * s, 0.22 * s, 0.85 * m, 4.0)


# ---------------------------------------------------------------- what it takes away of the light
## limbs, strokes and ribbons as capsules: one end, half as thick | the other end, how dark
func shadows() -> PackedFloat32Array:
	return _dark


var _dark := PackedFloat32Array()


func _shadows() -> PackedFloat32Array:
	_caps = PackedFloat32Array()
	var e := smoothstep(0.55, 1.0, formed) * (1.0 - smoothstep(0.0, 0.32, torn))
	if e > 0.0:
		_solid(e)
	var o := 0 if _flip else POINTS * 2
	for q in _hangs.size():
		for i in [0, 3, 6]:
			var w := _strand(q, o, i + 1)
			_cap(_strand_at(q, o, i), _strand_at(q, o, i + 3), w.x * 0.80, w.y * 0.95)
	for k in _sweeps.size():
		var q := HANG + k
		for i in [0, 3, 6, 9, 12, 15]:
			var w := _strand(q, o, i + 2)
			_cap(_strand_at(q, o, i), _strand_at(q, o, i + 3), w.x * 0.62, w.y * 0.72)
	return _caps


var _caps := PackedFloat32Array()


func _cap(a: Vector3, b: Vector3, r: float, dark: float) -> void:
	if r > 0.002 and dark > 0.02:
		_caps.append_array([a.x, a.y, a.z, r, b.x, b.y, b.z, dark])


func _strand_at(path: int, half: int, i: int) -> Vector3:
	var o := (path * POINTS * 4 + half + i * 2) * 4
	return Vector3(_path[o], _path[o + 1], _path[o + 2])


func _strand(path: int, half: int, i: int) -> Vector2:      ## half as wide, how much ink
	var o := (path * POINTS * 4 + half + i * 2) * 4
	return Vector2(_path[o + 3], _path[o + 7])


## its trunk, limbs and head
func _solid(e: float) -> void:
	for t: int in [TORSO, ARM_L, ARM_R, LEG_L, LEG_R]:
		for i in ([0, 3, 6] if t == TORSO else [0, 4]):
			var u: Array = _c[t * ROWS + i]
			var v: Array = _c[t * ROWS + mini(i + (3 if t == TORSO else 4), ROWS - 1)]
			_cap(u[0], v[0], (float(u[3]) + float(v[3])) * 0.5 * (1.0 if t != TORSO else 0.95), e)
	_cap(_c[HEAD * ROWS + 2][0], _c[HEAD * ROWS + 6][0], 0.128 * HEADS * size, e)


## middle and half height, for the soft darkening of the sand it stands on
func shades() -> Array:
	var e := smoothstep(0.3, 1.0, formed) * (1.0 - smoothstep(0.1, 0.8, torn))
	return [Vector4(_feet.x, _feet.y, _floor + 0.30 * size, 0.20 * size * e), Vector4(_mid.x, _mid.y, _mid.z + 0.25 * size, 0.26 * size * e)]
