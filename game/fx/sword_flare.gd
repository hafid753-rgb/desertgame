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
var _rect := ColorRect.new()
var _mat := ShaderMaterial.new()
var _vis := 0.0


func _ready() -> void:
	layer = 4
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = load("res://game/shaders/sword_flare.gdshader")
	_rect.material = _mat
	add_child(_rect)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	var size := get_viewport().get_visible_rect().size
	if cam and brightness > 0.001 and not cam.is_position_behind(source):
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, source, Combat.LAYER_WORLD)
		if cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			want = 1.0
		_mat.set_shader_parameter("src_uv", cam.unproject_position(source) / size)
	_vis = lerpf(_vis, want, 1.0 - exp(-10.0 * delta))
	var k := brightness * _vis
	_rect.visible = k > 0.002
	_mat.set_shader_parameter("intensity", k)
	_mat.set_shader_parameter("aspect", size.x / size.y)
	_mat.set_shader_parameter("temp", temperature)
	var c := Blackbody.color(temperature)
	_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
