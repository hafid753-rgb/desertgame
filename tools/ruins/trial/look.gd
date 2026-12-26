extends "res://tools/ruins/look.gd"
## The trial's picture: with "new" the walls and heaps get the trial's shaders.
func _enter_tree() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if "new" in OS.get_cmdline_user_args():
		for q in [["Wall", "wall"], ["Rubble", "heap"]]:
			var m := RuinBlock.material(q[0]) as ShaderMaterial
			m.shader = load("res://tools/ruins/trial/%s.gdshader" % q[1])
