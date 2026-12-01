@tool
class_name SpeedBlur
extends CompositorEffect
## Camera motion blur for speed (owner: "when speed there should be motion
## blur"). Physically a shutter: each pixel is smeared along its own screen
## motion (Godot's velocity buffer, uv per frame) for `exposure` seconds.
##   blur (uv) = motion_vector * exposure * fps
## so the length is the same at 30 or 60 fps. `exposure` rises with the
## boy's speed (set by CameraRig): 0 when walking or fighting, up to
## MAX_EXPOSURE (1/100 s, a 216 deg shutter at 60 fps) at full speed.
## Runs on the HDR buffer after transparents (sand, streak), before glow and
## tonemapping. See game/shaders/speed_blur.glsl.

const MAX_EXPOSURE := 1.0 / 100.0
const MAX_LEN := 0.05           # uv: a blur never spans more than 5% of the frame
const MAX_CA := 0.0012          # uv at the corners at full speed (slight)

var exposure := 0.0
var aberration := 0.0
var fps := 60.0

var rd: RenderingDevice
var shader: RID
var pipeline: RID


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	rd = RenderingServer.get_rendering_device()
	RenderingServer.call_on_render_thread(_init_compute)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		if shader.is_valid():
			rd.free_rid(shader)     # frees the pipeline with it


func _init_compute() -> void:
	if rd == null:
		return
	var f: RDShaderFile = load("res://game/shaders/speed_blur.glsl")
	shader = rd.shader_create_from_spirv(f.get_spirv())
	if not shader.is_valid():
		return
	pipeline = rd.compute_pipeline_create(shader)


func _uniform(type: int, binding: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for id in ids:
		u.add_id(id)
	return u


func _render_callback(_type: int, render_data: RenderData) -> void:
	if rd == null or not pipeline.is_valid():
		return
	if exposure <= 1e-5 and aberration <= 1e-5:
		return
	var rsb := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rsb == null:
		return
	var size := rsb.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	if not rsb.has_texture("speed_blur", "scratch"):
		rsb.create_texture("speed_blur", "scratch", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_STORAGE_BIT,
			RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var gx := ceili(size.x / 8.0)
	var gy := ceili(size.y / 8.0)
	for view in rsb.get_view_count():
		var color := rsb.get_color_layer(view)
		var vel := rsb.get_velocity_layer(view)
		var scratch := rsb.get_texture_slice("speed_blur", "scratch", view, 0, 1, 1)
		var set_rid := UniformSetCacheRD.get_cache(shader, 0, [
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color]),
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [vel]),
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 2, [scratch]),
		])
		for mode in 2:
			var pc := PackedFloat32Array([size.x, size.y, exposure * fps, aberration, float(mode), MAX_LEN, 0.0, 0.0])
			var cl := rd.compute_list_begin()
			rd.compute_list_bind_compute_pipeline(cl, pipeline)
			rd.compute_list_bind_uniform_set(cl, set_rid, 0)
			rd.compute_list_set_push_constant(cl, pc.to_byte_array(), pc.size() * 4)
			rd.compute_list_dispatch(cl, gx, gy, 1)
			rd.compute_list_end()


## Speed factor 0..1 from the boy's speed (CameraRig calls this each frame).
func set_speed(k: float, frames_per_second: float) -> void:
	exposure = MAX_EXPOSURE * k
	aberration = MAX_CA * k
	fps = maxf(frames_per_second, 1.0)
