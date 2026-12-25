class_name FilmShade
extends CompositorEffect
## Before anything is coloured: which lamps reach what every pixel shows (boy/mask.glsl). Goes first in the camera's compositor.

var boy: FilmBoy


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	access_resolved_depth = true


func _render_callback(_type: int, data: RenderData) -> void:
	if boy and boy.ready_:
		boy.mask(data)
