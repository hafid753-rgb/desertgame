class_name Graphics
extends Node
## What the setting Graphics (HUD menu) means in the journey.
##   High      the whole picture, at every point of the window
##   Balanced  the same picture, at as many points as the machine draws in
##             time (Pace: sixty pictures a second, or else an even thirty),
##             scaled up by MetalFX on a Mac and by FSR elsewhere; on a Retina
##             screen it begins at two thirds
##   Low       for weak machines: no light that bounces from surface to
##             surface, no mirror in the water, no lit haze, shorter shadows
## In every one of them the mirror in the water (screen space reflections) is
## only worked out while the pond can be seen: nothing else in the desert is
## smooth enough to use it.

const POINTS: Array[float] = [1.2e6, 2.4e6, 1e12]          # it begins with no more points than this (Low, Balanced, High)
const SHADOWS: Array[float] = [40.0, 70.0, 70.0]           # m
const MIRROR_FAR := 260.0                                  # m to the pond

var env: Environment
var sun: DirectionalLight3D
var camera: Camera3D
var pace := Pace.new()

var _pond: Node3D
var _seen: VisibleOnScreenNotifier3D
var _pictures := 0
var _last := 0
var _judges := false


func setup(p_env: Environment, p_sun: DirectionalLight3D, p_camera: Camera3D) -> void:
	env = p_env
	sun = p_sun
	camera = p_camera


## the water that mirrors: its place, and a box round what can be seen of it
func watch(pond: Node3D, box: AABB) -> void:
	_pond = pond
	_seen = VisibleOnScreenNotifier3D.new()
	_seen.aabb = box
	pond.add_child(_seen)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# (a film drawn picture by picture, and a test without a screen, have no pace)
	_judges = DisplayServer.get_name() != "headless" and Engine.get_write_movie_path() == ""
	Settings.changed.connect(apply)
	get_viewport().size_changed.connect(_measure)
	apply()


## The edges, smoothed or not, by the setting. The engine prepares the drawing
## programs of everything in the scene in advance, but for the smoothing named
## in the PROJECT's settings; asked for on the viewport alone, each thing had
## to wait for its program in the very picture it first appeared in.
static func smooth(vp: Viewport) -> void:
	var how := Viewport.MSAA_2X if Settings.quality > 0 else Viewport.MSAA_DISABLED
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", how)
	vp.msaa_3d = how


func apply() -> void:
	var q := Settings.quality
	var vp := get_viewport()
	env.ssil_enabled = q > 0
	env.ssao_enabled = q > 0
	env.volumetric_fog_enabled = q > 0
	sun.directional_shadow_max_distance = SHADOWS[q]
	smooth(vp)
	vp.mesh_lod_threshold = 1.0 if q > 0 else 2.0
	_mirror()
	_measure()


func _measure() -> void:
	if not _judges:
		return
	var vp := get_viewport()
	var hz := DisplayServer.screen_get_refresh_rate()
	pace.goal = maxf(1.0 / 60.0, 1.0 / hz if hz > 0.0 else 0.0)
	pace.screen = hz if hz > 0.0 else 60.0
	var size := vp.get_visible_rect().size if not vp is Window else Vector2((vp as Window).size)
	pace.begin(size.x * size.y, POINTS[Settings.quality])
	_scale()


func _scale() -> void:
	var vp := get_viewport()
	var s := pace.scale()
	if s < 1.0:
		var rd := RenderingServer.get_rendering_device()
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL if rd and rd.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL) else Viewport.SCALING_3D_MODE_FSR
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
	Engine.max_fps = pace.cap() if Settings.quality < 2 else 0


func _process(_delta: float) -> void:
	_pictures += 1
	if _pictures % 8 == 0:
		_mirror()
	if not _judges or Settings.quality == 2:
		return
	var now := Time.get_ticks_usec()
	var dt := (now - _last) * 1e-6
	_last = now
	if get_tree().paused or not DisplayServer.window_is_focused():
		return
	if pace.feed(dt):
		_scale()


func _mirror() -> void:
	# (on in the first pictures: what it needs is then made ready while the world is loaded, not when the water comes into view)
	var on := Settings.quality > 0
	if on and _pictures > 24 and _seen and camera:
		on = _seen.is_on_screen() and camera.global_position.distance_to(_pond.global_position) < MIRROR_FAR
	if env.ssr_enabled != on:
		env.ssr_enabled = on
