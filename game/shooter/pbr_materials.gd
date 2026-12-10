class_name PbrMaterials
## Photoscanned CC0 materials for the realistic look, set up as Godot's own
## StandardMaterial3D (no custom shaders). World-space triplanar mapping,
## because the journey's procedural meshes carry no UVs. Vertex colours still
## tint, so the builders' per-block colour variation survives.
##   sand:  Poly Haven aerial_beach_01 (normal derived from its displacement)
##   mud:   Poly Haven clay_plaster
##   rock:  ambientCG Rock023 (from Terrain3D's demo, split into single maps)
## Sources and licences: game/art/third_party/pbr/CREDITS.md

const DIR := "res://game/art/third_party/pbr/"


static func _tex(f: String) -> Texture2D:
	return load(DIR + f) as Texture2D


static func _base(tile_m: float, tint: Color, vertex_tint: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE / tile_m
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = vertex_tint
	m.vertex_color_is_srgb = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func sand() -> StandardMaterial3D:
	# grey-beige beach sand warmed to the Sahara's orange
	# stretched and flattened: wind-smoothed Saharan sand, not a pitted beach
	var m := _base(10.0, Color(1.42, 1.0, 0.7), false)
	m.albedo_texture = _tex("aerial_beach_01_diff_2k.jpg")
	m.roughness_texture = _tex("aerial_beach_01_rough_2k.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.normal_enabled = true
	m.normal_texture = _tex("aerial_beach_01_nor_gl_2k.png")
	m.normal_scale = 0.25
	# beach sand is damp and glossy; dry Saharan sand barely reflects
	m.metallic_specular = 0.25
	return m


static func mud() -> StandardMaterial3D:
	var m := _base(2.0, Color(1.75, 1.4, 1.12), true)
	m.albedo_texture = _tex("clay_plaster_diff_2k.jpg")
	var arm := _tex("clay_plaster_arm_2k.jpg")
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.normal_enabled = true
	m.normal_texture = _tex("clay_plaster_nor_gl_2k.jpg")
	return m


static func rock(tile_m: float, tint: Color) -> StandardMaterial3D:
	var m := _base(tile_m, tint, true)
	m.albedo_texture = _tex("rock023_alb.png")
	m.roughness_texture = _tex("rock023_rough.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.normal_enabled = true
	m.normal_texture = _tex("rock023_nrm.png")
	return m


const SANDSTONE := Color(1.25, 0.86, 0.62)


## Swap JourneyWorld's painted materials for the photoscanned ones (call after
## world._materials(), before the builders run). "masonry" stays painted here:
## the well's builder needs its shader; see apply_late.
static func apply_to_world(mats: Dictionary) -> void:
	var sandstone := SANDSTONE
	mats["mud"] = mud()
	mats["rock"] = rock(3.0, sandstone)
	mats["rock_small"] = rock(1.5, sandstone)
	mats["rock_prop"] = rock(2.0, sandstone)
	mats["rock_warm"] = rock(6.0, Color(1.3, 0.8, 0.55))


## After the builders, before world._commit(): masonry, and any node the
## builders made with a painted shader of their own (the well's stone ring).
static func apply_late(mats: Dictionary, root: Node) -> void:
	var stone := rock(2.0, SANDSTONE)
	mats["masonry"] = stone
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var sm := mi.material_override as ShaderMaterial
		if sm and sm.shader and sm.shader.resource_path.ends_with("stone_masonry.gdshader"):
			mi.material_override = stone
