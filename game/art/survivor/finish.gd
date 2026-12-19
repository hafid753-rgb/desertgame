extends RefCounted
## Godot can leave vertex color disabled on imported skinned primitives.
## The hit flash (AglsMan._flash_mats, driven through .emission) is an additive
## overlay instead of emission on the surfaces themselves: emission on these
## textured / vertex-colored skinned surfaces hangs the Vulkan llvmpipe
## renderer (software rendering: the Movie Maker reels).
static func apply(actor: Node3D) -> Array[StandardMaterial3D]:
	var flash := StandardMaterial3D.new()
	# lit but black and matte: only the emission shows (unshaded ignores it)
	flash.roughness = 1.0
	flash.metallic_specular = 0.0
	flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash.albedo_color = Color.BLACK
	flash.emission_enabled = true
	flash.emission = Color.BLACK
	for m in actor.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mat: StandardMaterial3D = m.mesh.surface_get_material(i).duplicate()
			mat.vertex_color_use_as_albedo = (m.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0
			mat.vertex_color_is_srgb = false
			mat.metallic_specular = 0.19
			m.set_surface_override_material(i, mat)
		(m as MeshInstance3D).material_overlay = flash
	return [flash] as Array[StandardMaterial3D]
