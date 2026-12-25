class_name FilmPieces
extends RefCounted
## Large pictures that look straight along one way (how high everything stands, seen from above; the leaves, seen from the moon) taken piece by piece: a small
## viewport takes one piece with every picture of the game, and they are put together in a picture of its own, two numbers to a point. What it showed before stays
## in use until the new one is whole. A viewport as large as the whole keeps up to ten times as much memory, and halts the game while it is drawn.

var vp := SubViewport.new()
var cam := Camera3D.new()
var _p: Whole                                       ## what is being taken, of what (the middle, axes: across, up, towards the lens), and how many pieces of it
var _at := Transform3D()
var _n := -1
var _seen := false                                  ## the last piece has been drawn


class Whole:
	var size: Vector2i                              ## its points
	var wide: Vector2                               ## how much it shows (metres; its points are square)
	var tex := Texture2DRD.new()
	var use: RID                                    ## the picture itself, on the graphics card
	var work: RID                                   ## where the next one is put together (nothing: right in it)

	## twice: the old one must stay in use meanwhile
	func _init(size_: Vector2i, wide_: Vector2, twice: bool) -> void:
		size = size_
		wide = wide_
		RenderingServer.call_on_render_thread(_make.bind(twice))

	func _make(twice: bool) -> void:
		var rd := RenderingServer.get_rendering_device()
		if rd == null:
			return
		var t := RDTextureFormat.new()
		t.width = size.x
		t.height = size.y
		t.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
		t.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		use = rd.texture_create(t, RDTextureView.new())
		rd.texture_clear(use, Color(0, 0, 0, 0), 0, 1, 0, 1)
		if twice:
			work = rd.texture_create(t, RDTextureView.new())
		tex.texture_rd_rid = use


func _init(game: Node, piece: Vector2i, deep: float, msaa := Viewport.MSAA_DISABLED) -> void:
	vp.size = piece
	vp.own_world_3d = true
	vp.use_hdr_2d = true
	vp.msaa_3d = msaa
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	game.add_child(vp)
	vp.add_child(cam)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.near = 0.1
	cam.far = deep
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	cam.environment = env
	cam.current = true
	RenderingServer.frame_post_draw.connect(_drawn)


func _drawn() -> void:
	_seen = true


func add(n: Node) -> void:
	vp.add_child(n)


func busy() -> bool:
	return _n >= 0


## at: where the lens stands for the whole of it, and its axes
func take(p: Whole, at: Transform3D) -> void:
	_p = p
	_at = at
	_n = 0


## once for every picture of the game, before it is drawn: the piece that was taken with the last one is put in its place, the next one taken with this. True: it is whole, and in use from now on
func step() -> bool:
	if _n < 0 or _n > 0 and not _seen:
		return false
	var many := Vector2i((_p.size + vp.size - Vector2i.ONE) / vp.size)
	if _n > 0:
		var k := _n - 1
		RenderingServer.call_on_render_thread(_put.bind(_p, Vector2i(k % many.x, k / many.x) * vp.size, vp.get_texture().get_rid(), _n == many.x * many.y))
	if _n == many.x * many.y:
		_n = -1
		_p = null
		return true
	var c := Vector2(Vector2i(_n % many.x, _n / many.x) * vp.size) + Vector2(vp.size) / 2.0 - Vector2(_p.size) / 2.0          # the middle of this piece, in points from the middle of the whole (y down)
	var m := _p.wide / Vector2(_p.size)
	cam.size = vp.size.x * m.x
	cam.transform = Transform3D(_at.basis, _at.origin + _at.basis.x * (c.x * m.x) - _at.basis.y * (c.y * m.y))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_seen = false
	_n += 1
	return false


static func _put(p: Whole, at: Vector2i, from: RID, last: bool) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return
	var sh := FilmPipes.shader("live/piece")
	var into := p.work if p.work.is_valid() else p.use
	var s := UniformSetCacheRD.get_cache(sh, 0, [FilmLand.uni(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_nearest(rd), RenderingServer.texture_get_rd_texture(from)]), FilmLand.uni(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [into])])
	var size := (p.size - at).min(Vector2i(rd.texture_get_format(RenderingServer.texture_get_rd_texture(from)).width, rd.texture_get_format(RenderingServer.texture_get_rd_texture(from)).height))
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, FilmPipes.pipe("live/piece"))
	rd.compute_list_bind_uniform_set(cl, s, 0)
	rd.compute_list_set_push_constant(cl, PackedInt32Array([at.x, at.y, size.x, size.y]).to_byte_array(), 16)
	rd.compute_list_dispatch(cl, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
	if last and into != p.use:
		rd.texture_copy(into, p.use, Vector3.ZERO, Vector3.ZERO, Vector3(p.size.x, p.size.y, 1), 0, 0, 0, 0)


static var _samp: RID


static func _nearest(rd: RenderingDevice) -> RID:
	if not _samp.is_valid():
		_samp = rd.sampler_create(RDSamplerState.new())
	return _samp
