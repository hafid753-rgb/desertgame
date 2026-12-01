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
## Rendering: 64 m chunks, a 1 m mesh near the camera and a 4 m mesh far away
## (visibility ranges), so the slip faces stay sharp where you ride them.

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


static func _cr(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0)))


func height(x: float, z: float) -> float:
	var fx := (x + half) / cell
	var fz := (z + half) / cell
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var r := PackedFloat32Array()
	r.resize(4)
	for k in 4:
		var jj := j - 1 + k
		r[k] = _cr(_h(i - 1, jj), _h(i, jj), _h(i + 1, jj), _h(i + 2, jj), tx)
	return _cr(r[0], r[1], r[2], r[3], tz)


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
	mesh_root = Node3D.new()
	mesh_root.name = "Dunes"
	add_child(mesh_root)
	var normals := _normals()
	var chunks := int(ceil(float(n - 1) / CHUNK))
	for cj in chunks:
		for ci in chunks:
			var i0 := ci * CHUNK
			var j0 := cj * CHUNK
			var centre := Vector3(-half + (i0 + CHUNK * 0.5) * cell, 0, -half + (j0 + CHUNK * 0.5) * cell)
			var hi := MeshInstance3D.new()
			hi.mesh = _chunk_mesh(i0, j0, 1, normals)
			hi.material_override = sand_material
			hi.visibility_range_end = NEAR_RANGE
			hi.visibility_range_end_margin = 20.0
			hi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mesh_root.add_child(hi)
			var lo := MeshInstance3D.new()
			lo.mesh = _chunk_mesh(i0, j0, 4, normals)
			lo.material_override = sand_material
			lo.visibility_range_begin = NEAR_RANGE
			lo.visibility_range_begin_margin = 20.0
			lo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mesh_root.add_child(lo)
			hi.set_meta("centre", centre)
	sand_material.set_shader_parameter("terrain_span", size)
	sand_material.set_shader_parameter("terrain_transfer", _diffuse_transfer(normals))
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
	# heights for shaders (the deformation patch rebuilds the surface on the GPU)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	height_texture = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("terrain_height", height_texture)
	RenderingServer.global_shader_parameter_set("terrain_rect", Vector4(-half, -half, size, float(n)))


func _normals() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(n * n)
	for j in n:
		for i in n:
			var dx := _h(i + 1, j) - _h(i - 1, j)
			var dz := _h(i, j + 1) - _h(i, j - 1)
			out[j * n + i] = Vector3(-dx, 2.0 * cell, -dz).normalized()
	return out


func _chunk_mesh(i0: int, j0: int, step: int, normals: PackedVector3Array) -> ArrayMesh:
	var cnt := CHUNK / step + 1
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(cnt * cnt)
	nrms.resize(cnt * cnt)
	uvs.resize(cnt * cnt)
	for b in cnt:
		for a in cnt:
			var i := mini(i0 + a * step, n - 1)
			var j := mini(j0 + b * step, n - 1)
			var p := Vector3(-half + i * cell, heights[j * n + i], -half + j * cell)
			verts[b * cnt + a] = p
			nrms[b * cnt + a] = normals[j * n + i]
			uvs[b * cnt + a] = Vector2(p.x, p.z) / 8.0
	var idx := PackedInt32Array()
	for b in cnt - 1:
		for a in cnt - 1:
			var q := b * cnt + a
			idx.append_array([q, q + 1, q + cnt, q + 1, q + cnt + 1, q + cnt])
	# skirt: drop the far mesh's outer edge a little to hide LOD cracks
	if step > 1:
		for k in cnt:
			for e in [k, (cnt - 1) * cnt + k, k * cnt, k * cnt + cnt - 1]:
				verts[e].y -= 0.25
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## One diffuse bounce from neighbouring sand (desert-drive DuneSea), sampled
## every TRANSFER_STEP metres.
func _diffuse_transfer(normals: PackedVector3Array) -> ImageTexture:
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
	return ImageTexture.create_from_image(field)
