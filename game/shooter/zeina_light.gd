extends Node
## Shared lighting for the game and the standalone district.
var sun: DirectionalLight3D
var env: Environment
var sky := ShaderMaterial.new()
var evening := false
var forward := false
var fixtures := Node3D.new()

func setup(light: DirectionalLight3D, environment: Environment) -> void:
	sun = light
	env = environment
	forward = RenderingServer.get_current_rendering_method()=="forward_plus"
	var texture := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.seed = 583
	noise.frequency = 0.009
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.57
	texture.noise = noise
	texture.width = 1024
	texture.height = 1024
	texture.seamless = true
	sky.shader = preload("res://game/shooter/zeina_sky.gdshader")
	sky.set_shader_parameter("clouds",texture)
	env.sky.sky_material = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.93
	env.adjustment_contrast = 1.04
	env.fog_depth_begin = 3
	env.fog_depth_end = 460
	env.fog_depth_curve = 0.89
	env.fog_sky_affect = 0.08
	env.fog_aerial_perspective = 0.32
	env.fog_sun_scatter = 0.24
	env.glow_enabled = true
	env.glow_intensity = 0.51
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 118
	sun.shadow_normal_bias = 0.63
	sun.shadow_bias = 0.045
	sun.shadow_blur = 1.12
	sun.light_angular_distance = 0.6
	if forward:
		env.ssao_enabled = true
		env.ssao_radius = 0.74
		env.ssao_intensity = 1.8
		env.ssil_enabled = true
		env.ssil_intensity = 0.53
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.volumetric_fog_enabled = true
		env.volumetric_fog_length = 110
		env.volumetric_fog_anisotropy = 0.54
		env.volumetric_fog_sky_affect = 0.08
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().use_taa = true
	add_child(fixtures)
	for x in [-36,-13,33,56]:
		_fixture(Vector3(x,7.55,-27.2),13,12,48)
	for x in [-4,0,4]:
		_fixture(Vector3(x,3.86,-2.4),5,6,56)
	apply(OS.get_cmdline_user_args().has("dusk"))

func apply(dusk: bool) -> void:
	evening = dusk
	fixtures.visible = dusk
	sun.rotation_degrees = Vector3(-7,-108,0) if dusk else Vector3(-19,-124,0)
	sun.light_color = Color("ff9951") if dusk else Color("ffdbad")
	sun.light_energy = 0.76 if dusk else 1.86
	env.ambient_light_color = Color("a6badd") if dusk else Color("b4cbec")
	env.ambient_light_energy = 0.36 if dusk else 0.41
	env.fog_light_color = Color("ac7b74") if dusk else Color("e4ba93")
	env.tonemap_exposure = 1.12 if dusk else 0.90
	if forward:
		env.volumetric_fog_density = 0.0031 if dusk else 0.0019
	sky.set_shader_parameter("solar",sun.global_basis.z.normalized())
	sky.set_shader_parameter("dusk",dusk)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F7:
		apply(not evening)

func _fixture(p: Vector3, energy: float, reach: float, angle: float) -> void:
	var bulb := MeshInstance3D.new()
	var panel := BoxMesh.new()
	panel.size = Vector3(0.29,0.045,0.74)
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color("ffb466")
	mat.emission_energy_multiplier = 4
	panel.material = mat
	bulb.mesh = panel
	bulb.position = p
	fixtures.add_child(bulb)
	var light := SpotLight3D.new()
	light.position = p-Vector3.UP*0.05
	light.rotation_degrees.x = -90
	light.spot_range = reach
	light.spot_angle = angle
	light.light_energy = energy
	light.light_color = Color("ffb466")
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60
	light.distance_fade_length = 24
	fixtures.add_child(light)
