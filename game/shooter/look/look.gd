class_name Look
extends Node
## How the picture is made and how much of it this machine can afford: what
## Unreal keeps in its post process settings and its scalability groups
## (sg.*Quality), on Godot's own means. One picture, four levels.
##   F9 the next level (kept in user://shooter.cfg), F3 what a picture costs
##   -- look=0..3   the level of this run      -- look=film   as Ultra, but
##   nothing that goes by the clock (tools/ruins/film.gd)
## The first time it is played the level is measured, as Unreal's hardware
## benchmark does it (GameUserSettings): on a few seconds of the game itself.
##
## No multisampling at any level (the project had two samples): like Unreal's,
## the picture is put together over time (FSR 2 where Unreal has TSR), which
## smooths the edges of leaves, hair and shadows as well, costs less, and lets
## the picture be drawn smaller than it is shown.

const DIR := "res://game/shooter/look/"
const CFG := "user://shooter.cfg"
const SIDE := 33                     # tools/look/lut.py
const WHITE := 16.0
const NAMES := ["Low", "Medium", "High", "Ultra"]
## screen: how much of the screen's width is drawn, FSR 2 makes up the rest
## (sg.ResolutionQuality) · shadow: the map's side, how far (m), parts, filter ·
## ao / bounce: quality, half size, blur passes, or nothing (sg.PostProcess,
## sg.GlobalIllumination) · air: the haze's grid, or none (sg.Effects) · skin:
## light under it · smear: motion blur's samples · lens: soft near him when he
## aims · detail: how many pixels a coarser mesh may be off (sg.ViewDistance) ·
## small: whether stones, bricks and tins throw shadows (r.Shadow.RadiusThreshold).
const LEVELS: Array[Dictionary] = [
	{"screen": 0.50, "shadow": [2048, 70.0, 2, 1], "ao": [0, true, 1], "bounce": [], "air": 0, "skin": 0, "smear": 0, "lens": false, "detail": 3.0, "small": false},
	{"screen": 0.59, "shadow": [2048, 100.0, 4, 2], "ao": [1, true, 2], "bounce": [], "air": 48, "skin": 1, "smear": 3, "lens": false, "detail": 2.0, "small": false},
	{"screen": 0.67, "shadow": [4096, 130.0, 4, 3], "ao": [2, true, 2], "bounce": [1, true, 3], "air": 64, "skin": 2, "smear": 4, "lens": true, "detail": 1.0, "small": true},
	{"screen": 1.00, "shadow": [8192, 160.0, 4, 4], "ao": [3, false, 2], "bounce": [2, true, 4], "air": 96, "skin": 3, "smear": 6, "lens": true, "detail": 0.7, "small": true},
]

static var asked := ""               # (as look=, from a tool)
var env: Environment
var sun: DirectionalLight3D
var cam: ShooterCamera
var hud: ShooterHud
var level := 2
var film := false
var smear: CompositorEffect
var _probe := -1.0               # seconds of the measurement still to come
var _sum := Vector2.ZERO
var _n := 0
var _again := false
var _cost: Label


## (The survey of the map has a plain camera and no display: `c` and `h` are null.)
func setup(e: Environment, s: DirectionalLight3D, c: ShooterCamera, h: ShooterHud) -> void:
	name = "Look"
	env = e
	sun = s
	cam = c
	hud = h
	paint(env)
	if cam:
		cam.camera.attributes = CameraAttributesPractical.new()
	var want := asked
	for q in OS.get_cmdline_user_args():
		if q.begins_with("look="):
			want = q.trim_prefix("look=")
	film = want == "film"
	if Phone.on:
		_watch = 6.0
	elif film:
		level = 3
	elif want.is_valid_int():
		level = clampi(int(want), 0, 3)
	else:
		var cfg := ConfigFile.new()
		if cfg.load(CFG) == OK and cfg.has_section_key("look", "level"):
			level = clampi(int(cfg.get_value("look", "level")), 0, 3)
		elif DisplayServer.get_name() != "headless":
			_probe = 4.5
	take(level)


## Late afternoon in the dry season (the owner's sun, MAP.patch: 17 degrees
## up, over the avenue): Poly Haven's qwantani_late_afternoon sky (CC0) gives
## the light in the shadows, turned so that its sun is the level's; the haze
## is dust, thicker towards the ground.
const SKY := "res://game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr"
const SKY_SUN := 216.0        # where the picture's own sun is, degrees from -Z towards +X
static func afternoon(sun: DirectionalLight3D, env: Environment) -> void:
	RenderingServer.global_shader_parameter_set("night", 0.0)
	sun.rotation_degrees = Vector3(-18, -129, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 3.1
	# (no size for the sun: Godot's contact-hardening shadows let it through the houses' walls)
	sun.light_angular_distance = 0.0
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.20
	sun.directional_shadow_split_3 = 0.45
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var photo := ShaderMaterial.new()
	photo.shader = preload("res://game/shooter/look/sky_photo.gdshader")
	photo.set_shader_parameter("photo", load(SKY))
	env.sky.sky_material = photo
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	var to_sun := sun.global_basis.z
	env.sky_rotation = Vector3(0, deg_to_rad(SKY_SUN) - atan2(to_sun.x, -to_sun.z), 0)
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_exposure = 1.22
	env.fog_light_color = Color(0.80, 0.68, 0.53)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.22
	env.fog_aerial_perspective = 0.45
	env.fog_depth_begin = 18
	env.fog_depth_end = 620
	env.fog_depth_curve = 1.15
	env.fog_density = 0.90
	env.fog_sky_affect = 0.30
	env.volumetric_fog_density = 0.0016
	env.volumetric_fog_albedo = Color(1.0, 0.88, 0.74)
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_length = 150.0
	env.volumetric_fog_sky_affect = 0.0
	env.ssr_enabled = false


## The hour it is played at: the late afternoon, or the night (-- night).
static func light(sun: DirectionalLight3D, env: Environment) -> void:
	if Lamps.lit:
		night(sun, env)
	else:
		afternoon(sun, env)


## Night, after the owner's own photograph of the Sheraton from the street: the
## dust in the air is brown with the town's light, a few stars show through it,
## the moon stands behind one's shoulder there. What the lamps do is baked into
## the walls they light (town/lamps.gd).
static func night(sun: DirectionalLight3D, env: Environment) -> void:
	afternoon(sun, env)
	RenderingServer.global_shader_parameter_set("night", 1.0)
	sun.rotation_degrees = Vector3(-46, 118, 0)
	sun.light_color = Color(0.86, 0.90, 1.0)
	sun.light_energy = 0.13
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/look/night_sky.gdshader")
	env.sky.sky_material = m
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky_rotation = Vector3.ZERO
	env.tonemap_exposure = 2.5
	env.fog_light_color = Color(0.272, 0.258, 0.227)          # (Color is sRGB: a fifth less light, for the longer exposure)
	env.fog_sun_scatter = 0.0
	env.fog_aerial_perspective = 0.0
	env.fog_density = 0.80
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = Color(1.0, 0.86, 0.70)
	env.volumetric_fog_density = 0.0008


## What is the same at every level: the grade, bloom, occlusion's reach.
static func paint(e: Environment) -> void:
	e.tonemap_mode = Environment.TONE_MAPPER_REINHARDT          # (only a shape the table undoes: lut.py)
	e.tonemap_white = WHITE
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.0
	e.adjustment_contrast = 1.0
	e.adjustment_saturation = 0.70 if Lamps.lit else 1.0         # (an eye sees less colour in the dark)
	e.adjustment_color_correction = grade("day")
	# bloom as Unreal's: a little of everything bright, laid over in light, not in paint
	e.glow_enabled = true
	e.glow_normalized = false
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.glow_intensity = 0.11
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.6
	e.glow_hdr_scale = 2.0
	for i in 7:
		e.set_glow_level(i, [0.0, 0.6, 0.9, 1.0, 0.8, 0.5, 0.0][i])
	# occlusion: where things meet, and a man's own folds; the houses' large
	# shade is baked (tools/ruins/light.py)
	e.ssao_radius = 1.1
	e.ssao_intensity = 3.2
	e.ssao_power = 1.6
	e.ssao_detail = 0.6
	e.ssao_horizon = 0.05
	e.ssao_sharpness = 0.98
	e.ssao_light_affect = 0.12
	e.ssao_ao_channel_affect = 0.35
	e.ssil_radius = 5.0
	e.ssil_intensity = 1.2
	e.ssil_normal_rejection = 1.0


## A level, at once.
func take(l: int) -> void:
	level = l
	if Phone.on:
		_phone()
		return
	var q := LEVELS[l]
	var v := get_viewport()
	v.msaa_3d = Viewport.MSAA_DISABLED
	v.use_debanding = true
	v.use_taa = false
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	v.scaling_3d_scale = q["screen"]
	v.fsr_sharpness = 0.25
	v.mesh_lod_threshold = q["detail"]
	var s: Array = q["shadow"]
	RenderingServer.directional_shadow_atlas_set_size(s[0], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(s[3])
	RenderingServer.positional_soft_shadow_filter_set_quality(s[3])
	if sun:
		sun.directional_shadow_max_distance = s[1]
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if s[2] == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	get_tree().call_group("small_shade", "set_on", q["small"])
	var ao: Array = q["ao"]
	env.ssao_enabled = not ao.is_empty()
	if env.ssao_enabled:
		RenderingServer.environment_set_ssao_quality(ao[0], ao[1], 0.5, ao[2], 40.0, 160.0)
	var b: Array = q["bounce"]
	env.ssil_enabled = not b.is_empty()
	if env.ssil_enabled:
		RenderingServer.environment_set_ssil_quality(b[0], b[1], 0.5, b[2], 40.0, 160.0)
	env.volumetric_fog_enabled = q["air"] > 0
	if q["air"] > 0:
		RenderingServer.environment_set_volumetric_fog_volume_size(q["air"], q["air"])
	RenderingServer.sub_surface_scattering_set_quality(q["skin"])
	RenderingServer.camera_attributes_set_dof_blur_quality(clampi(l, 0, 3), true)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	if cam:
		cam.lens_blur = q["lens"]
		_smear(q["smear"])


# --- the phone ---------------------------------------------------------------------------------------------
## An iPhone 12 or better: its own number of points, edges smoothed by its
## chip while the picture is still in the tiles (two samples cost it little,
## and a picture put together over several needs Forward+), one pass from the
## sky to the grade: nothing here reads the picture back, no bloom, no blur.
## If sixty pictures a second are not kept up, first the far shadows go, then a
## few points of the width, never below SHARP; in the end thirty, evenly.
const SHARP := 0.86
const STEPS := [[1.0, 62.0], [1.0, 48.0], [0.93, 48.0], [SHARP, 44.0]]
var _step := 0
var _watch := -1.0
var _late := 0
var _shots := 0
var _good := 0.0
var _failed := -1

func _phone() -> void:
	var v := get_viewport()
	v.msaa_3d = Viewport.MSAA_2X
	v.use_taa = false
	v.use_debanding = true
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.mesh_lod_threshold = 5.0                   # (460 points to an inch: a third of a millimetre)
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.volumetric_fog_enabled = false
	env.ssr_enabled = false
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	if sun:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.22
		sun.shadow_blur = 0.9
	if cam:
		cam.lens_blur = false
		cam.camera.compositor = null
		cam.camera.attributes = null
	get_tree().call_group("small_shade", "set_on", false)
	_stage(0)


func _stage(i: int) -> void:
	_step = i
	get_viewport().scaling_3d_scale = STEPS[i][0]
	if sun:
		sun.directional_shadow_max_distance = STEPS[i][1]


func _keep_up(delta: float) -> void:
	_watch -= delta
	if _watch > 0.0:
		return
	_shots += 1
	if delta > 1.0 / 55.0:
		_late += 1
	if _shots < 150:
		return
	var late := float(_late) / _shots
	_shots = 0
	_late = 0
	if Engine.max_fps == 30:
		return
	if late > 0.30:
		_good = 0.0
		if _step < STEPS.size() - 1:
			_stage(_step + 1)
			_failed = _step - 1
			_watch = 1.0
		elif late > 0.85 and Engine.get_frames_per_second() < 44:
			Engine.max_fps = 30
	elif late < 0.03:
		_good += 1.0
		if _good > 12.0 and _step > 0 and _step - 1 != _failed:
			_stage(_step - 1)
			_good = 0.0
	else:
		_good = 0.0


## Motion blur over every pixel's own movement, as Unreal's: half the
## picture's time open (Amount 0.5), counted at 30 pictures a second however
## many are drawn (TargetFPS 30). addons/godot-motion-blur, sphynx-owner, MIT.
func _smear(samples: int) -> void:
	if samples <= 0:
		cam.camera.compositor = null
		return
	if smear == null:
		smear = GuertinSphynxMotionBlur.new()
		var f := smear as GuertinSphynxMotionBlur
		f.intensity = 0.5
		f.multiplier_camera_rotation = 1.0
		f.multiplier_camera_movement = 1.0
		f.multiplier_object_movement = 1.0
		f.activation_threshold = 0.35
		f.activation_smoothing = 0.8
		f.target_constant_framerate = 30.0
		f.uncapped_independence = true
	var f := smear as GuertinSphynxMotionBlur
	f.samples = samples
	f.framerate_independent = not film
	f.disable_activation_normalization = film
	if cam.camera.compositor == null:
		cam.camera.compositor = Compositor.new()
	cam.camera.compositor.compositor_effects = [smear]


## The grade (tools/look/lut.py): Unreal's film curve and colour correction.
static func grade(name_: String) -> ImageTexture3D:
	var raw := FileAccess.get_file_as_bytes(DIR + name_ + ".lut")
	var part := SIDE * SIDE * 8
	if raw.size() != part * SIDE:
		push_error("No grade " + name_)
		return null
	var slices: Array[Image] = []
	for i in SIDE:
		slices.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBAH, raw.slice(i * part, (i + 1) * part)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGBAH, SIDE, SIDE, SIDE, false, slices)
	return t


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_F9:
		_probe = -1.0
		take((level + 1) % 4)
		_keep()
		_say("Picture: " + NAMES[level])
	elif k.keycode == KEY_F3:
		if _cost:
			_cost.queue_free()
			_cost = null
		else:
			_cost = Label.new()
			_cost.position = Vector2(14, 10)
			_cost.add_theme_font_size_override("font_size", 14)
			_cost.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
			_cost.add_theme_constant_override("outline_size", 4)
			(hud if hud else self as Node).add_child(_cost)


## Small and grey in the corner, for the first tries on a phone: a tap on it
## (the upper left corner) hides it.
var _told := 0.0
func _phone_cost(delta: float) -> void:
	if _cost == null:
		if hud == null or _told < 0.0:
			return
		_cost = Label.new()
		_cost.position = Vector2(64, 8)
		_cost.add_theme_font_size_override("font_size", 11)
		_cost.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
		_cost.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
		_cost.add_theme_constant_override("outline_size", 3)
		hud.add_child(_cost)
	_told -= delta
	if _told > 0.0:
		return
	_told = 0.5
	var s := get_viewport().get_visible_rect().size
	var w := DisplayServer.window_get_size()
	var k := get_viewport().scaling_3d_scale
	_cost.text = "%d pictures/s · %d x %d · script %.1f ms, physics %.1f · %d calls, %d k triangles · %d MB, graphics %d MB" % [Engine.get_frames_per_second(), int(w.x * k), int(w.y * k),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576]


func _input(e: InputEvent) -> void:
	if Phone.on and e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed and (e as InputEventScreenTouch).position.x < 220.0 and (e as InputEventScreenTouch).position.y < 60.0:
		if _cost:
			_cost.queue_free()
			_cost = null
			_told = -1.0
		else:
			_told = 0.0


func _keep() -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("look", "level", level)
	c.save(CFG)


func _say(t: String) -> void:
	if hud:
		hud.announce(t, Color(0.92, 0.95, 1.0), 2.2)


func _process(delta: float) -> void:
	if Phone.on:
		if not film and not PhoneLite.on() and DisplayServer.get_name() != "headless":
			_keep_up(delta)
		_phone_cost(delta)
		return
	var v := get_viewport().get_viewport_rid()
	if _probe > 0.0 or _cost:
		RenderingServer.viewport_set_measure_render_time(v, true)
	if _probe > 0.0:
		# (the first second and a half are the engine's: shaders, the houses' light)
		_probe -= minf(delta, 0.1)
		if _probe < 3.0:
			_sum.x += RenderingServer.viewport_get_measured_render_time_gpu(v)
			_sum.y += delta * 1000.0
			_n += 1
		if _probe <= 0.0 and _n > 5:
			_choose(_sum.x / _n, _sum.y / _n)
	if _cost:
		_cost.text = "%d pictures a second · graphics %.1f ms · script and physics %.1f ms\n%d draw calls · %d thousand triangles · %s %s" % [Engine.get_frames_per_second(),
			RenderingServer.viewport_get_measured_render_time_gpu(v), (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
			NAMES[level], RenderingServer.get_video_adapter_name()]


## From what the graphics card took (ms): sixty pictures a second with a fifth
## to spare. Measured a second time after a change, then kept.
func _choose(gpu: float, all: float) -> void:
	_n = 0
	_sum = Vector2.ZERO
	var room := 1000.0 / 60.0 * 0.8
	var was := level
	if gpu > room * 2.2:
		level = maxi(level - 2, 0)
	elif gpu > room:
		level = maxi(level - 1, 0)
	elif gpu < room * 0.40 and gpu > 0.0 and not _again:
		level = mini(level + 1, 3)
	print("[look] measured: graphics %.1f ms, a picture %.1f ms: %s" % [gpu, all, NAMES[level]])
	if level != was:
		take(level)
		if not _again:
			_again = true
			_probe = 3.6
			return
	_keep()
	_say("Picture: %s (F9 changes it)" % NAMES[level])
