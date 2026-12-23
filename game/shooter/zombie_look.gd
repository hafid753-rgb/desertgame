class_name ZombieLook
extends RefCounted
## The zombies' materials: their models (tools/zombie/assemble.py) carry only
## names, the textures lie beside them (local, like the models).

const DIR := "res://game/art/zombie/"
## Texels per millimetre are known per sheet: how often the 25 mm tile of pores
## and the 40 mm tile of weave repeat over a map.
const PORES := {"Face": 11.5, "Arms": 47.0, "Torso": 40.0, "Legs": 50.0}


static func apply(rig: Node3D) -> void:
	var made := {}
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			var key := src.resource_name if src else ""
			if not made.has(key):
				made[key] = _make(key)
			if made[key]:
				m.set_surface_override_material(i, made[key])


static func _tex(n: String) -> Texture2D:
	for e in [".png", ".jpg"]:
		if ResourceLoader.exists(DIR + n + e):
			return load(DIR + n + e) as Texture2D
	return null


static func _plain(c: Color, rough: float, spec := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = spec
	return m


static func _make(key: String) -> Material:
	if key.begins_with("Scav "):                      # the guard's boots are the scavenger's, and some belts
		var m := preload("res://game/art/survivor/scav_finish.gd")._make(key) as ShaderMaterial
		m.shader = preload("res://game/shooter/zombie_gear.gdshader")
		return m
	match key:
		"Z Flesh":
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/shooter/zombie_flesh.gdshader")
			return m
		"Z Mouth":
			return _plain(Color(0.115, 0.022, 0.018), 0.32)
		"Z Teeth":
			return _plain(Color(0.42, 0.31, 0.17), 0.30)
		"Z Pupil":
			return _plain(Color(0.30, 0.32, 0.31), 0.25)
		"Z Iris":
			var m := _plain(Color.WHITE, 0.4)
			m.albedo_texture = _tex("zombie_iris")
			return m
		"Z Eye":
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/art/survivor/scav_eye.gdshader")
			m.set_shader_parameter("colour", _tex("zombie_eye"))
			return m
		"Z Hair":
			var m := StandardMaterial3D.new()
			m.albedo_texture = _tex("hair")
			m.vertex_color_use_as_albedo = true
			m.albedo_color = Color(1.25, 1.35, 1.5)               # black under the dust
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS      # as the scavenger's
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.8
			m.metallic_specular = 0.1
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
	var p := key.split(" ")                           # "Z Worker Face"
	if p.size() != 3:
		return null
	var sheet := "%s_%s" % [p[1].to_lower(), p[2]]
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/zombie_cloth.gdshader") if p[2] == "Cloth" else preload("res://game/shooter/zombie_skin.gdshader")
	m.set_shader_parameter("colour", _tex(sheet + "_c"))
	m.set_shader_parameter("orm", _tex(sheet + "_r"))
	m.set_shader_parameter("relief", _tex(sheet + "_n"))
	if p[2] == "Cloth":
		m.set_shader_parameter("canvas", _tex("canvas_tile"))
	else:
		m.set_shader_parameter("pores", _tex("pore_tile"))
		m.set_shader_parameter("pore_tiles", PORES.get(p[2], 20.0))
	return m
