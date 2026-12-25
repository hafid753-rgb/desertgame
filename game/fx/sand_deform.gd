class_name SandDeform
extends Node3D
## Localized dynamic heightmap for the journey sand (RDR2-style), following the
## displacement technique of Flynsarmy/gd-snow-project (MIT): a dense mesh
## displaced in its vertex shader by a texture that is stamped where the
## character touches the ground, with fragment normals from a Sobel filter.
## Added here: decay, wind, displaced rims, a moving window, slope-dependent
## prominence, sword carving and a second, coarser field for long trails.
##
##   Hfinal = Hterrain + Hdef
##   Hdef(t + dt) = Hdef(t) * exp(-lambda dt)   (+ wind advection, diffusion)
##
## Two world-aligned toroidal fields, updated on the GPU by ping-pong
## SubViewports (sand_deform_update.gdshader), RGBA16F:
##   near  24 m at 2.3 cm: displaces a patch of sand around the boy (real
##         depressions and rims; the base terrain discards under it)
##   far  160 m at 16 cm: shades the base terrain (Sobel normals, disturbed
##         sand) so a surf trail stays readable far behind
## Every stamp goes to both. Collision is unchanged (visual only).
## A field is worked over when something presses into the sand or its window
## moves; left alone it only slumps and fades, and ten steps a second do.
##
## The patch is laid with tiles of 2 m: 3.6 cm squares where he and the camera
## stand, 7 and 14 cm toward the rim, where a print is smaller than that on the
## screen. The tiles behind the camera are not drawn. Their squares divide the
## metre, so at the rim they lie exactly in the base mesh's own triangles. The
## sun's shadow is thrown by a second, coarser set nobody sees.
## Same API as SandInteraction (group "sand_fx"), so existing callers work.

const MAX_STAMPS := 32
const HALF_LIFE := 50.0          # s: tracks fade by half in under a minute
const WIND_SPEED := 0.012        # m/s downwind drift of the field
const DIFFUSE_RATE := 0.05       # per second: rims slump, dents fill
const REST := 0.1                # s between two steps of a field nothing touches
const TILE := 2                  # m
const SQUARES := 56              # a side of a tile, under his feet (3.6 cm)
const COARSER: Array[int] = [1, 1, 2, 2, 4, 4]      # by ring of tiles from the middle out: how many of them one square takes
const CASTING: Array[int] = [1, 2, 2, 8, 8, 8]      # … in the set that throws the shadow
const SKIRT := 0.08              # m a tile's edge hangs down, over the seams between two sizes
const LATTICE := 2.0 / 7.0       # m: the patch moves by whole coarse squares, so no point of the sand ever slides
const WIND := Vector2(0.38, -0.925)

class Field:
	var span: float
	var res: int
	var vp: Array[SubViewport] = []
	var mat: Array[ShaderMaterial] = []
	var flip := 0
	var center := Vector2.ZERO
	var prev_center := Vector2.ZERO
	var wind_acc := Vector2.ZERO
	var recentre := 2.0
	# What the sand SAMPLES: the viewport finished last frame and the window
	# centre it was rendered for. Publishing this frame's target with this
	# frame's centre read a not-yet-rendered texture on recentre frames, so
	# the wrapped-around trail flashed ahead of the boy as a grey V (toroidal
	# field). One frame of latency on the dents is invisible.
	var shown := 0
	var shown_center := Vector2.ZERO
	var waited := 0.0           # s since the last step

	func texel() -> float:
		return span / res

	func texture() -> Texture2D:
		return vp[shown].get_texture()


var terrain: JourneyTerrain
var follow: Node3D
var patch: Node3D
var near := Field.new()
var far := Field.new()
var stamps_sent := 0
var _queue: Array = []


func setup(t: JourneyTerrain, p_follow: Node3D, sand_material: ShaderMaterial) -> void:
	terrain = t
	follow = p_follow
	add_to_group("sand_fx")
	_make_field(near, 24.0, 1024, 1.5)
	_make_field(far, 160.0, 1024, 8.0)
	patch = Node3D.new()
	patch.name = "DeformPatch"
	patch.top_level = true
	# the base terrain discards exactly sand_def_rect (set immediately); the
	# patch must move in lockstep. With physics interpolation on, its
	# transform lagged a frame on every recentre and a strip along the
	# leading edges had no ground at all: the fog showed through as a grey V
	# ahead of the boy every ~0.35 s at surf speed.
	patch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := sand_material.duplicate() as ShaderMaterial
	m.shader = load("res://game/world/sand_dunes_patch.gdshader")
	var sheets := {}
	for k: int in [1, 2, 4, 8]:
		sheets[k] = JourneyTerrain.sheet(SQUARES / k, float(TILE) * k / SQUARES, SKIRT)
	var half := COARSER.size()
	for j in 2 * half:
		for i in 2 * half:
			var ring := maxi(maxi(i - half, half - 1 - i), maxi(j - half, half - 1 - j))
			for throws in [false, true]:
				var tile := MeshInstance3D.new()
				tile.mesh = sheets[(CASTING if throws else COARSER)[ring]]
				tile.material_override = m
				tile.position = Vector3(i - half, 0, j - half) * TILE
				tile.custom_aabb = AABB(Vector3(0, -200, 0), Vector3(TILE, 400, TILE))
				tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if throws else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				patch.add_child(tile)
	add_child(patch)
	if follow:
		var fp := Vector2(follow.global_position.x, follow.global_position.z)
		for f in [near, far]:
			f.center = _snap(f, fp)
			f.prev_center = f.center
			f.shown_center = f.center
	_place()


func _make_field(f: Field, span: float, res: int, recentre: float) -> void:
	f.span = span
	f.res = res
	f.recentre = recentre
	var shader := load("res://game/shaders/sand_deform_update.gdshader")
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(res, res)
		vp.use_hdr_2d = true
		vp.transparent_bg = false
		vp.disable_3d = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(res, res)
		rect.color = Color(0, 0, 0, 1)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("res", float(res))
		m.set_shader_parameter("span", span)
		rect.material = m
		vp.add_child(rect)
		add_child(vp)
		f.vp.append(vp)
		f.mat.append(m)
	f.mat[0].set_shader_parameter("prev", f.vp[1].get_texture())
	f.mat[1].set_shader_parameter("prev", f.vp[0].get_texture())


func _snap(f: Field, p: Vector2) -> Vector2:
	var step := LATTICE if f == near else f.texel()
	return (p / step).round() * step


## The patch, the hole for it in the base terrain and what the shaders read, all in one go.
func _place() -> void:
	patch.global_position = Vector3(near.shown_center.x, 0.0, near.shown_center.y)
	if terrain:
		terrain.open_for(Rect2(near.shown_center - Vector2.ONE * near.span * 0.5, Vector2.ONE * near.span))
	RenderingServer.global_shader_parameter_set("sand_def", near.texture())
	RenderingServer.global_shader_parameter_set("sand_def_rect", Vector4(near.shown_center.x, near.shown_center.y, near.span, 1.0))
	RenderingServer.global_shader_parameter_set("sand_far", far.texture())
	RenderingServer.global_shader_parameter_set("sand_far_rect", Vector4(far.shown_center.x, far.shown_center.y, far.span, 1.0))


## Slope- and sand-dependent strength: subtle on flat or firm ground, full on
## loose slip faces (owner: minimal on flats, more prominent on dunes).
func prominence(world: Vector3) -> float:
	if terrain == null:
		return 1.0
	var n := terrain.normal_at(world.x, world.z)
	var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	var down := Vector2(n.x, n.z).normalized()
	var loose := 1.0 if (down.dot(WIND) > 0.3 and slope > 18.0) else (0.75 if slope > 4.0 else 0.6)
	return loose * lerpf(0.4, 1.0, smoothstep(3.0, 24.0, slope))


func _downslope(world: Vector3) -> Vector2:
	if terrain == null:
		return Vector2.ZERO
	var n := terrain.normal_at(world.x, world.z)
	var d := Vector2(n.x, n.z)
	return d.normalized() * clampf(d.length() * 2.0, 0.0, 1.0) if d.length() > 0.001 else Vector2.ZERO


func _push(a: Vector4, b: Vector4, c: Vector4) -> void:
	_queue.append([a, b, c])
	stamps_sent += 1


# --- API (SandInteraction compatible) ------------------------------------------

## A footstep. depth: 1 = walking (about 1 cm on flat reg, 4 cm on a slip face).
func footprint(world: Vector3, fwd: Vector3, depth: float = 1.0) -> void:
	var s := prominence(world)
	var d := 0.042 * depth * s
	var f := Vector2(fwd.x, fwd.z).normalized()
	if f.length() < 0.5:
		f = Vector2(0, -1)
	var ds := _downslope(world)
	_push(Vector4(world.x, world.z, 0.0, d), Vector4(f.x, f.y, 0.13, 0.055), Vector4(ds.x, ds.y, d * 0.42, 0.0))


## Old groove API (slides): a symmetric carve.
func groove(a: Vector3, b: Vector3, width: float = 0.22, depth: float = 0.8) -> void:
	carve(a, b, width, 0.03 * depth, 0.008, 0.0)


## Sword carve from a to b. width/depth in metres before prominence; berm =
## displaced sand height; side = +1 / -1 throws the berm to that side of the
## segment (the outside of the turn), 0 = symmetric.
func carve(a: Vector3, b: Vector3, width: float, depth: float, berm: float, side: float) -> void:
	var s := prominence(b)
	var ds := _downslope(b)
	_push(Vector4(a.x, a.z, 1.0, depth * s), Vector4(b.x, b.z, width, berm * s), Vector4(ds.x, ds.y, 0.0, side))


func crater(world: Vector3, radius: float = 0.4, depth: float = 1.0, rim_amt: float = 0.7) -> void:
	var s := prominence(world)
	var d := 0.05 * depth * s
	_push(Vector4(world.x, world.z, 2.0, d), Vector4(0, 0, radius, 0), Vector4(0, 0, d * rim_amt * 0.5, 0))


func _process(delta: float) -> void:
	if near.vp.is_empty():
		return
	var fp := Vector2.ZERO
	if follow:
		fp = Vector2(follow.global_position.x, follow.global_position.z)
	var count := mini(_queue.size(), MAX_STAMPS)
	var new := false
	for f: Field in [near, far]:
		if f.shown != f.flip or f.shown_center != f.center:
			# what was drawn in the last frame can be read now
			f.shown = f.flip
			f.shown_center = f.center
			new = true
	if new:
		_place()
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var c := PackedVector4Array()
	if count > 0:
		a.resize(MAX_STAMPS)
		b.resize(MAX_STAMPS)
		c.resize(MAX_STAMPS)
		for i in count:
			a[i] = _queue[i][0]
			b[i] = _queue[i][1]
			c[i] = _queue[i][2]
		_queue = _queue.slice(MAX_STAMPS)
	for f: Field in [near, far]:
		f.waited += delta
		if count > 0 or f.waited >= REST or (follow and fp.distance_to(f.center) > f.recentre):
			_step(f, fp, f.waited, count, a, b, c)
			f.waited = 0.0


func _step(f: Field, fp: Vector2, delta: float, count: int, a: PackedVector4Array, b: PackedVector4Array, c: PackedVector4Array) -> void:
	if follow and fp.distance_to(f.center) > f.recentre:
		f.center = _snap(f, fp)
	f.flip = 1 - f.flip
	var m := f.mat[f.flip]
	m.set_shader_parameter("center", f.center)
	m.set_shader_parameter("prev_center", f.prev_center)
	m.set_shader_parameter("decay", exp(-log(2.0) / HALF_LIFE * delta))
	m.set_shader_parameter("dist_decay", exp(-log(2.0) / (HALF_LIFE * 0.7) * delta))
	# advect in whole-texel steps (no per-frame bilinear blur)
	f.wind_acc += WIND * WIND_SPEED * delta / f.texel()
	var shift := Vector2.ZERO
	if f.wind_acc.length() >= 1.0:
		shift = f.wind_acc.round()
		f.wind_acc -= shift
	m.set_shader_parameter("wind_shift", shift)
	# diffusion per second is defined in metres^2, so scale by texel area
	var k := 1.0 - exp(-DIFFUSE_RATE * delta * pow(0.0234 / f.texel(), 2.0))
	m.set_shader_parameter("diffuse", clampf(k, 0.0, 0.5))
	m.set_shader_parameter("count", count)
	if count > 0:
		m.set_shader_parameter("sa", a)
		m.set_shader_parameter("sb", b)
		m.set_shader_parameter("sc", c)
	f.vp[f.flip].render_target_update_mode = SubViewport.UPDATE_ONCE
	f.prev_center = f.center
