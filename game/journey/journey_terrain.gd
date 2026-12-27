class_name JourneyTerrain
extends Node3D
## The demo's sand sea, loaded from the offline bake (tools/terrain/bake_dunes.py:
## barchan / transverse / seif dunes from the asymmetric cross-section, sand
## deposited and relaxed around the ksour). This node keeps the desert-drive
## DuneSea pipeline: one height source for the visible mesh, the collision and
## everything placed on the sand, plus one diffuse bounce baked from the
## neighbouring slopes for the sand shader.
##
##   height(x, z)   bicubic (Catmull-Rom) in the 1 m bake: smooth crests,
##                  exact agreement with the collision to a few millimetres
##   normal_at()    central differences of height()
##   height_texture R32F texture of the bake for shaders (deformation patch)
## Rendering: 64 m blocks, 1 m squares near the camera and 4 m squares far away
## (visibility ranges), so the slip faces stay sharp where you ride them. All
## blocks share two flat meshes; sand_dunes.gdshaderinc lifts them out of the
## height texture, so there is nothing to build at start and nothing to keep in
## memory twice, and the engine draws the blocks of a kind in one go.

const DATA := "res://game/journey/data/"
const CHUNK := 64
const NEAR_RANGE := 260.0
const TRANSFER_STEP := 4

var size := 1100.0
var cell := 1.0
var n := 1101
var half := 550.0
var heights := PackedFloat32Array()
var layout: Dictionary = {}
var height_texture: ImageTexture
var mesh_root: Node3D
var _near_blocks: Array[MeshInstance3D] = []     # row by row
var _side := 0                                   # blocks a side
var _whole: ShaderMaterial                       # the sand of an ordinary near block
var _holed: ShaderMaterial                       # … of one the deformation patch lies in
var _open := Rect2i()                            # the blocks that carry it now
var collision_body: StaticBody3D
## Kept for API compatibility with the procedural version (now baked in).
var pans: Array = []
var basins: Array = []


func _init() -> void:
	load_bake()


func load_bake() -> void:
	var f := FileAccess.open(DATA + "layout.json", FileAccess.READ)
	layout = JSON.parse_string(f.get_as_text())
	size = float(layout["size"])
	cell = float(layout["cell"])
	n = int(layout["n"])
	half = size * 0.5
	var bytes := FileAccess.get_file_as_bytes(DATA + "heights.f32")
	heights = bytes.to_float32_array()
	assert(heights.size() == n * n, "heights.f32 does not match layout.json")


func _h(i: int, j: int) -> float:
	return heights[clampi(j, 0, n - 1) * n + clampi(i, 0, n - 1)]


## Bicubic (Catmull-Rom). Asked for dozens of times a tick: no calls and no
## arrays in here; the same curve as terrain_bicubic_slope() in the shader.
func height(x: float, z: float) -> float:
	var fx := (x + half) / cell
	var fz := (z + half) / cell
	var i := floori(fx)
	var j := floori(fz)
	var t := fx - i
	var a0 := t * (t * (1.0 - 0.5 * t) - 0.5)
	var a1 := 1.0 + t * t * (1.5 * t - 2.5)
	var a2 := t * (0.5 + t * (2.0 - 1.5 * t))
	var a3 := t * t * (0.5 * t - 0.5)
	t = fz - j
	var b0 := t * (t * (1.0 - 0.5 * t) - 0.5)
	var b1 := 1.0 + t * t * (1.5 * t - 2.5)
	var b2 := t * (0.5 + t * (2.0 - 1.5 * t))
	var b3 := t * t * (0.5 * t - 0.5)
	if i < 1 or j < 1 or i > n - 3 or j > n - 3:
		return (b0 * (a0 * _h(i - 1, j - 1) + a1 * _h(i, j - 1) + a2 * _h(i + 1, j - 1) + a3 * _h(i + 2, j - 1))
			+ b1 * (a0 * _h(i - 1, j) + a1 * _h(i, j) + a2 * _h(i + 1, j) + a3 * _h(i + 2, j))
			+ b2 * (a0 * _h(i - 1, j + 1) + a1 * _h(i, j + 1) + a2 * _h(i + 1, j + 1) + a3 * _h(i + 2, j + 1))
			+ b3 * (a0 * _h(i - 1, j + 2) + a1 * _h(i, j + 2) + a2 * _h(i + 1, j + 2) + a3 * _h(i + 2, j + 2)))
	var p := (j - 1) * n + i - 1
	var q := p + n
	var r := q + n
	var s := r + n
	return (b0 * (a0 * heights[p] + a1 * heights[p + 1] + a2 * heights[p + 2] + a3 * heights[p + 3])
		+ b1 * (a0 * heights[q] + a1 * heights[q + 1] + a2 * heights[q + 2] + a3 * heights[q + 3])
		+ b2 * (a0 * heights[r] + a1 * heights[r + 1] + a2 * heights[r + 2] + a3 * heights[r + 3])
		+ b3 * (a0 * heights[s] + a1 * heights[s + 1] + a2 * heights[s + 2] + a3 * heights[s + 3]))


func normal_at(x: float, z: float) -> Vector3:
	var e := 0.35
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Far-field sand for the horizon ring: the bake mirrored outward, so the
## distant dunes share the same shapes and scale.
func dunes(x: float, z: float) -> float:
	var span := size
	var mx := absf(fposmod(x + half, 2.0 * span) - span) - half
	var mz := absf(fposmod(z + half, 2.0 * span) - span) - half
	return height(mx, mz) - mz * float(layout.get("tilt", 0.024))


func build(sand_material: ShaderMaterial) -> void:
	# heights for the shaders (these blocks, the deformation patch, the footing of plants)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	height_texture = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("terrain_height", height_texture)
	RenderingServer.global_shader_parameter_set("terrain_rect", Vector4(-half, -half, size, float(n)))
	sand_material.set_shader_parameter("terrain_span", size)
	sand_material.set_shader_parameter("terrain_transfer", _diffuse_transfer())
	_whole = sand_material
	_holed = sand_material.duplicate() as ShaderMaterial
	_holed.shader = load("res://game/world/sand_dunes_hole.gdshader")
	var far := sand_material.duplicate() as ShaderMaterial
	far.shader = load("res://game/world/sand_dunes_far.gdshader")
	mesh_root = Node3D.new()
	mesh_root.name = "Dunes"
	add_child(mesh_root)
	var fine := sheet(CHUNK, 1.0 * cell)
	# the coarse blocks' outer edge hangs a little lower and hides the seam to the fine ones
	var coarse := sheet(CHUNK / 4, 4.0 * cell, 0.0, 0.25)
	_side = int(ceil(float(n - 1) / CHUNK))
	for cj in _side:
		for ci in _side:
			var at := Vector3(-half + ci * CHUNK * cell, 0, -half + cj * CHUNK * cell)
			var box := _bounds(ci * CHUNK, cj * CHUNK)
			var hi := MeshInstance3D.new()
			hi.mesh = fine
			hi.position = at
			hi.custom_aabb = box
			hi.material_override = _whole
			# no margins: with them a block that came into view between 240 and
			# 280 m was neither near nor far, and there was a hole in the sand
			hi.visibility_range_end = NEAR_RANGE
			mesh_root.add_child(hi)
			_near_blocks.append(hi)
			var lo := MeshInstance3D.new()
			lo.mesh = coarse
			lo.position = at
			lo.custom_aabb = box
			lo.material_override = far
			lo.visibility_range_begin = NEAR_RANGE
			lo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mesh_root.add_child(lo)
	# collision: the bake itself, so the board rides exactly what you see
	collision_body = StaticBody3D.new()
	collision_body.collision_layer = 1
	collision_body.add_to_group("sand")
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = heights
	shape.shape = hm
	shape.scale = Vector3(cell, 1.0, cell)
	collision_body.add_child(shape)
	add_child(collision_body)


## The deformation patch draws the sand of this square itself: the blocks under
## it throw their pixels away there, and only they pay for asking.
func open_for(square: Rect2) -> void:
	if _near_blocks.is_empty():
		return
	var a := ((square.position + Vector2(half, half)) / (CHUNK * cell)).floor()
	var b := ((square.end + Vector2(half, half)) / (CHUNK * cell)).floor()
	var now := Rect2i(Vector2i(a), Vector2i(b - a) + Vector2i.ONE)
	if now == _open:
		return
	for old in [true, false]:
		var r := _open if old else now
		for j in range(maxi(r.position.y, 0), mini(r.end.y, _side)):
			for i in range(maxi(r.position.x, 0), mini(r.end.x, _side)):
				_near_blocks[j * _side + i].material_override = _whole if old else _holed
	_open = now


## The box a block fills: heights every 8 m, and the most that can lie between.
func _bounds(i0: int, j0: int) -> AABB:
	var lo := INF
	var hi := -INF
	for b in 9:
		for a in 9:
			var h := _h(i0 + a * 8, j0 + b * 8)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return AABB(Vector3(0, lo - 3.0, 0), Vector3(mini(CHUNK, n - 1 - i0) * cell, hi - lo + 6.0, mini(CHUNK, n - 1 - j0) * cell))


## A flat sheet of k × k squares from its corner toward +x and +z, cut along the
## same diagonal everywhere. drop: how far its outer edge hangs down; skirt: a
## flap of this depth all round.
static func sheet(k: int, square: float, skirt: float = 0.0, drop: float = 0.0) -> ArrayMesh:
	var m := k + 1
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for b in m:
		for a in m:
			verts.append(Vector3(a * square, -drop if a % k == 0 or b % k == 0 else 0.0, b * square))
	for b in k:
		for a in k:
			var q := b * m + a
			idx.append_array([q, q + 1, q + m, q + 1, q + m + 1, q + m])
	if skirt > 0.0:
		# once round the edge: north, east, south, west
		var ring := PackedInt32Array()
		for a in k:
			ring.append(a)
		for b in k:
			ring.append(b * m + k)
		for a in k:
			ring.append(k * m + k - a)
		for b in k:
			ring.append((k - b) * m)
		var base := verts.size()
		for q in ring:
			verts.append(verts[q] + Vector3(0, -skirt, 0))
		for e in ring.size():
			var f := (e + 1) % ring.size()
			idx.append_array([ring[f], ring[e], base + e, ring[f], base + e, base + f])
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	nrms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## The one diffuse bounce, out of the file tools/terrain/bake_transfer.gd made of
## these very heights; worked out here (two seconds) when the file is of others.
func _diffuse_transfer() -> ImageTexture:
	var probes := (n - 1) / TRANSFER_STEP + 1
	var file := FileAccess.get_file_as_bytes(DATA + "transfer.f16")
	if file.size() == 8 + probes * probes * 8 and file.decode_s64(0) == hash(heights):
		return ImageTexture.create_from_image(Image.create_from_data(probes, probes, false, Image.FORMAT_RGBAH, file.slice(8)))
	return ImageTexture.create_from_image(diffuse_transfer())


## One diffuse bounce from neighbouring sand (desert-drive DuneSea), sampled
## every TRANSFER_STEP metres.
func diffuse_transfer() -> Image:
	var normals := PackedVector3Array()
	normals.resize(n * n)
	for j in n:
		for i in n:
			normals[j * n + i] = Vector3(_h(i - 1, j) - _h(i + 1, j), 2.0 * cell, _h(i, j - 1) - _h(i, j + 1)).normalized()
	var probes := (n - 1) / TRANSFER_STEP + 1
	var field := Image.create(probes, probes, false, Image.FORMAT_RGBAH)
	var dirs := [Vector2i.RIGHT, Vector2i(1, 1), Vector2i.DOWN, Vector2i(-1, 1),
		Vector2i.LEFT, Vector2i(-1, -1), Vector2i.UP, Vector2i(1, -1)]
	var rect := Rect2i(0, 0, n, n)
	for pj in probes:
		for pi in probes:
			var g := Vector2i(pi, pj) * TRANSFER_STEP
			var rc := Vector3(g.x * cell, _h(g.x, g.y), g.y * cell)
			var rn := normals[mini(g.y, n - 1) * n + mini(g.x, n - 1)]
			var transfer := Vector3.ZERO
			for d: Vector2i in dirs:
				var horizon := -INF
				for ring in [3, 8, 18, 40]:
					var sp := g + d * int(ring)
					if not rect.has_point(sp):
						break
					var dn := normals[sp.y * n + sp.x]
					var ray := (Vector3(sp.x * cell, _h(sp.x, sp.y), sp.y * cell) - rc).normalized()
					if ray.y <= horizon:
						continue
					horizon = ray.y
					var receive := maxf(rn.dot(ray), 0.0)
					var emit := maxf(-dn.dot(ray), 0.0)
					transfer += dn * (receive * emit * 0.21 * (1.0 - ray.y * ray.y) / maxf(dn.y, 0.45))
			field.set_pixel(pi, pj, Color(transfer.x, transfer.y, transfer.z))
	return field
