class_name SwordFlare
extends CanvasLayer
## Screen-space flare of the takouba's light (sword_flare.gdshader): the
## diffraction-grating spokes of the owner's reference clip. The model feeds
## it the blade's world point, brightness and blackbody temperature; it
## projects the point, fades with world occlusion (a dune crest between the
## lens and the blade) and with distance from the lens.

var source := Vector3.ZERO
var brightness := 0.0
var temperature := 9000.0
## blade frame (world): long axis and the flat face's normal. The flare turns
## with the blade's direction on screen, and fades as the flat face turns
## edge-on to the lens: the glowing face's projected area ~ |cos(angle)|,
## raised to a power because a flare needs the bright face itself.
var blade_axis := Vector3.FORWARD
var blade_normal := Vector3.UP
var _rect := ColorRect.new()
var _mat := ShaderMaterial.new()
var _vis := 0.0
var _first := 4                  # pictures in which it is drawn without any light, so that it is ready


func _ready() -> void:
	layer = 4
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = load("res://game/shaders/sword_flare.gdshader")
	_rect.material = _mat
	add_child(_rect)


## Once a picture, when the lens and the blade are where it shows them (called
## by the model; by itself it was a picture late, 30 cm at the ride's speed).
func look(delta: float) -> void:
	if _first > 0:
		_first -= 1
		_mat.set_shader_parameter("intensity", 0.0)
		_rect.visible = true
		return
	if brightness <= 0.001 and _vis < 0.002:
		if _rect.visible:
			_rect.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	var size := get_viewport().get_visible_rect().size
	if cam and brightness > 0.001 and not cam.is_position_behind(source):
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, source, Combat.LAYER_WORLD)
		if cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			var to_cam := (cam.global_position - source).normalized()
			var facing := absf(blade_normal.normalized().dot(to_cam))
			want = pow(smoothstep(0.02, 0.45, facing), 1.5)
		var p0 := cam.unproject_position(source)
		var p1 := cam.unproject_position(source + blade_axis.normalized() * 0.6)
		_mat.set_shader_parameter("src_uv", p0 / size)
		if p1.distance_to(p0) > 1.0:
			_mat.set_shader_parameter("grating_rot", (p1 - p0).angle())
	_vis = lerpf(_vis, want, 1.0 - exp(-10.0 * delta))
	var k := brightness * _vis
	_rect.visible = k > 0.002
	_mat.set_shader_parameter("intensity", k)
	_mat.set_shader_parameter("aspect", size.x / size.y)
	_mat.set_shader_parameter("temp", temperature)
	var c := Blackbody.color(temperature)
	_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
