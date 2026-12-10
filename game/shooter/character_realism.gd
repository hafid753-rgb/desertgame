class_name CharacterRealism
## Realistic look for the boy and the raiders: their toon materials (ink
## outline passes included) swapped for Godot's own StandardMaterial3D, after
## BoyModel.build(). Models, AGLS animation, daraa folds and colours stay; the
## colours come from the same vertex colours (stored linear, as the toon shader
## read them). Cloth takes Poly Haven's CC0 rough_linen weave (normal, AO,
## roughness), mapped object-space triplanar: the meshes have no UVs. Skin uses
## Godot's subsurface scattering. Sources: game/art/third_party/pbr/CREDITS.md

const DIR := "res://game/art/third_party/pbr/"


static func _base() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = false
	return m


static func cloth(tint: Color) -> StandardMaterial3D:
	var m := _base()
	m.albedo_color = tint
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 2.0
	m.uv1_scale = Vector3.ONE / 0.12
	var arm := load(DIR + "rough_linen_arm_1k.jpg") as Texture2D
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.3
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.normal_enabled = true
	m.normal_texture = load(DIR + "rough_linen_nor_gl_1k.jpg") as Texture2D
	m.normal_scale = 0.6
	# the faint bloom of light along cotton's edges
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	return m


static func skin() -> StandardMaterial3D:
	var m := _base()
	m.roughness = 0.55
	m.metallic_specular = 0.4
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.35
	m.subsurf_scatter_skin_mode = true
	return m


static func metal() -> StandardMaterial3D:
	var m := _base()
	m.metallic = 0.85
	m.roughness = 0.35
	return m


static func face(toon_face: ShaderMaterial) -> StandardMaterial3D:
	var m := skin()
	var paint: Texture2D = toon_face.get_shader_parameter("paint_tex")
	if paint:
		m.albedo_texture = paint
		m.vertex_color_use_as_albedo = false
	return m


## Swap every toon material on `model` (a built BoyModel: body, face, sword,
## scabbard, hawli scarf). `cloth_tint` darkens the raiders' daraa.
static func apply(model: Node3D, cloth_tint: Color = Color.WHITE) -> void:
	var toon: Array = model.get("_mats")
	if toon == null or toon.size() < 4:
		return
	var by_mat := {toon[0]: skin(), toon[1]: cloth(cloth_tint), toon[2]: metal(), toon[3]: face(toon[3])}
	var cloth_shader: Shader = (toon[1] as ShaderMaterial).shader
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			mi.material_override = _swap(mi.material_override, by_mat, cloth_shader, cloth_tint)
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s)
			if m is ShaderMaterial:
				mi.set_surface_override_material(s, _swap(m, by_mat, cloth_shader, cloth_tint))


static func _swap(m: ShaderMaterial, by_mat: Dictionary, cloth_shader: Shader, tint: Color) -> Material:
	if by_mat.has(m):
		return by_mat[m]
	# copies made from the cloth (the hawli scarf) stay cloth; other shaders
	# (painted props) are left alone
	if m.shader == cloth_shader:
		return cloth(tint)
	return m
