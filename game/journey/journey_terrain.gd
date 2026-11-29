class_name JourneyTerrain
extends Node3D
## The demo's sand sea (ported from desert-drive's DuneSea and re-laid out
## south -> north; Godot -Z is north).
##
##   * transverse dunes, crest lines perpendicular to the wind, a long
##     windward slope and a steep slip face (asymmetric profile). The wind
##     blows toward the north-north-east here, so the slip faces look north
##     and the journey runs *down* them: surfing is earned by reading crests.
##   * the whole sea tilts gently down to the north, so momentum carries
##   * flat hard pans (reg) under the two ksour; a basin for the oasis
##   * the Adrar escarpment band is built from rock blocks by JourneyWorld;
##     here the sand only ramps up to meet it
## One height function feeds the visual mesh, the HeightMapShape3D collision
## and the placement of everything else.

const SIZE := 1100.0
const RES := 220                 # 5 m cells
const WIND := Vector2(0.38, -0.925)   # toward NNE (x east, y = z south)
const TILT := 0.018              # metres of drop per metre north
const TRANSFER_STEP := 4

## Flat places: [centre x, centre z, radius, height]
var pans: Array = []
## Basins (oasis): [x, z, radius, depth]
var basins: Array = []

var _warp := FastNoiseLite.new()
var _big := FastNoiseLite.new()
var mesh_instance: MeshInstance3D


func _init() -> void:
	_warp.seed = 11
	_warp.frequency = 0.006
	_big.seed = 23
	_big.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_big.frequency = 0.004
	_big.fractal_octaves = 3


static func _swell(phase: float, crest: float) -> float:
	# 0 at the trough, 1 at the crest; windward rise over `crest` of the
	# wavelength, steep slip face over the rest
	var u := fposmod(phase, 1.0)
	var t := u / crest if u < crest else (1.0 - u) / (1.0 - crest)
	return 0.5 - 0.5 * cos(PI * t)


## Dune sand only (no pans/basins), used by the escarpment builder too.
func dunes(x: float, z: float) -> float:
	var along := x * WIND.x + z * WIND.y           # metres downwind
	var across := x * WIND.y * -1.0 + z * WIND.x   # along the crest line
	var bend := 16.0 * sin(across / 70.0) + 9.0 * sin(across / 131.0 + along / 170.0)
	var wl := 105.0 + 25.0 * _big.get_noise_2d(x * 0.3, z * 0.3)
	var swell := _swell((along + bend + 18.0 * _warp.get_noise_2d(x, z)) / wl, 0.72)
	var supply := 0.75 + 0.35 * _big.get_noise_2d(x, z)
	# dunes grow taller toward the south and on the flanks of the route
	var flank := smoothstep(60.0, 260.0, absf(x))
	var amp := lerpf(7.5, 12.5, flank) * supply
	return swell * amp


func height(x: float, z: float) -> float:
	var h := dunes(x, z) + z * TILT
	# rise toward the escarpment band (z -20 .. -110)
	var esc := 1.0 - smoothstep(0.0, 70.0, absf(z + 65.0) - 45.0)
	h = lerpf(h, maxf(h, 6.0 + dunes(x, z) * 0.4), esc * 0.6)
	for p in pans:
		var d := Vector2(x - p[0], z - p[1]).length()
		var k := 1.0 - smoothstep(float(p[2]) * 0.75, float(p[2]) * 1.35, d)
		h = lerpf(h, float(p[3]), k)
	for b in basins:
		var d := Vector2(x - b[0], z - b[1]).length()
		var k := 1.0 - smoothstep(float(b[2]) * 0.4, float(b[2]), d)
		h -= float(b[3]) * k * k
	return h


## Surface normal by central differences (for placement and tests).
func normal_at(x: float, z: float) -> Vector3:
	var e := 0.5
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


func build(sand_material: ShaderMaterial) -> void:
	var n := RES + 1
	var step := SIZE / RES
	var half := SIZE * 0.5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height(-half + i * step, -half + j * step)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for j in n:
		for i in n:
			verts[j * n + i] = Vector3(-half + i * step, hs[j * n + i], -half + j * step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var c := verts[j * n + i]
			var l := verts[j * n + maxi(i - 1, 0)]
			var r := verts[j * n + mini(i + 1, n - 1)]
			var d := verts[maxi(j - 1, 0) * n + i]
			var u := verts[mini(j + 1, n - 1) * n + i]
			var nrm := (u - d).cross(r - l).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			normals[j * n + i] = nrm
			st.set_normal(nrm)
			st.set_uv(Vector2(c.x, c.z) / 8.0)
			st.add_vertex(c)
	for j in RES:
		for i in RES:
			var a := j * n + i
			var b := a + 1
			var c2 := a + n
			var d2 := c2 + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c2)
			st.add_index(b)
			st.add_index(d2)
			st.add_index(c2)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = st.commit()
	mesh_instance.name = "Dunes"
	add_child(mesh_instance)
	sand_material.set_shader_parameter("terrain_span", SIZE)
	sand_material.set_shader_parameter("terrain_transfer", _diffuse_transfer(verts, normals, n))
	mesh_instance.material_override = sand_material
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_to_group("sand")
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = hs
	shape.shape = hm
	shape.scale = Vector3(step, 1.0, step)
	body.add_child(shape)
	add_child(body)


## One diffuse bounce from neighbouring sand (desert-drive DuneSea).
func _diffuse_transfer(verts: PackedVector3Array, normals: PackedVector3Array, n: int) -> ImageTexture:
	var probe_count := RES / TRANSFER_STEP + 1
	var field := Image.create(probe_count, probe_count, false, Image.FORMAT_RGBAH)
	var directions := [Vector2i.RIGHT, Vector2i(1, 1), Vector2i.DOWN, Vector2i(-1, 1),
		Vector2i.LEFT, Vector2i(-1, -1), Vector2i.UP, Vector2i(1, -1)]
	for j in probe_count:
		for i in probe_count:
			var grid := Vector2i(i, j) * TRANSFER_STEP
			var receiver := grid.y * n + grid.x
			var transfer := Vector3.ZERO
			for direction: Vector2i in directions:
				var horizon := -INF
				for ring in [2, 4, 8, 16]:
					var sp := grid + direction * int(ring)
					if not Rect2i(0, 0, n, n).has_point(sp):
						break
					var donor := sp.y * n + sp.x
					var ray := (verts[donor] - verts[receiver]).normalized()
					if ray.y <= horizon:
						continue
					horizon = ray.y
					var receive := maxf(normals[receiver].dot(ray), 0.0)
					var emit := maxf(-normals[donor].dot(ray), 0.0)
					var weight := 0.21 * (1.0 - ray.y * ray.y) / maxf(normals[donor].y, 0.45)
					transfer += normals[donor] * (receive * emit * weight)
			field.set_pixel(i, j, Color(transfer.x, transfer.y, transfer.z))
	return ImageTexture.create_from_image(field)
