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
			# painted as sRGB: read as linear, Forward+ washed the clothes out
			# (OpenGL ignores the flag, so films made with it never showed it)
			mat.vertex_color_is_srgb = true
			mat.albedo_texture = _smaller(_coloured(mat.albedo_texture))
			mat.normal_texture = _smaller(mat.normal_texture)
			mat.roughness_texture = _smaller(mat.roughness_texture)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mat.metallic_specular = 0.19
			m.set_surface_override_material(i, mat)
		(m as MeshInstance3D).material_overlay = flash
	return [flash] as Array[StandardMaterial3D]


## A texture that came inside the .glb has no smaller sizes: a weave seen from
## across the street shimmers without them.
static func _smaller(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.has_mipmaps() or img.is_compressed():
		return tex
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A greyscale image has no sRGB format in Vulkan: Forward+ skips the decode
## and draws it far too light (the shirt, the gloves). As RGB it is decoded.
static func _coloured(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.get_format() not in [Image.FORMAT_L8, Image.FORMAT_LA8]:
		return tex
	img.convert(Image.FORMAT_RGBA8 if img.get_format() == Image.FORMAT_LA8 else Image.FORMAT_RGB8)
	if not img.has_mipmaps():
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
