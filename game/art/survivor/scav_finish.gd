extends RefCounted
## The scavenger's materials (tools/scavenger/): his model carries only names,
## the textures lie beside it in Scavenger_tex. Returns the hit flash, as
## finish.gd does for North.
const DIR := "res://game/art/survivor/Scavenger_tex/"
## Where the slung rifle lies, from his chest joint: his pack's lid and pocket
## stand 37 to 39 cm behind it.
const ON_PACK := Vector3(-0.13, 0.0, -0.402)
## How often the 4 cm canvas tile fits each sheet (its texels per millimetre).
const TILES := {"coat": 37.6, "cloth": 51.4, "gear": 55.6}
## The dye over a sheet and how much of its own paint still shows: his coat in
## the desert's faded indigo, the one large thing on him that is not the colour
## of the sand he stands on.
const DYES := {"coat": [Vector3(0.29, 0.36, 0.55), 0.45]}
## The same for the 25 mm tile of pores on his skin maps.
const PORES := {"face": 11.5, "arms": 47.0}
## The people round him (tools/people/): materials called "P <who> <sheet>".
const PEOPLE := "res://game/art/people/"
const PEOPLE_PORES := {"Face": 11.5, "Arms": 47.0, "Legs": 50.0, "Torso": 40.0}
const PEOPLE_TILES := 64.0


static func is_him(actor: Node) -> bool:
	return not actor.find_children("Scav_head*", "MeshInstance3D", true, false).is_empty()


static func apply(actor: Node3D) -> Array[StandardMaterial3D]:
	var flash := StandardMaterial3D.new()
	flash.roughness = 1.0
	flash.metallic_specular = 0.0
	flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash.albedo_color = Color.BLACK
	flash.emission_enabled = true
	flash.emission = Color.BLACK
	var made := {}
	var person := not actor.find_children("Person_cloth*", "MeshInstance3D", true, false).is_empty()
	for m: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			var key := src.resource_name if src else ""
			if not made.has(key):
				made[key] = _make(key)
				if key == "Scav Iris" and person:                       # theirs are brown
					(made[key] as StandardMaterial3D).albedo_color = Color(0.42, 0.33, 0.27)
			if made[key]:
				m.set_surface_override_material(i, made[key])
		if not m.name.begins_with("Scav_eyes") and not m.name.begins_with("Scav_hair"):
			m.material_overlay = flash
	return [flash] as Array[StandardMaterial3D]


## [mesh, blend shape index] of whatever closes his eyes.
static func lids(actor: Node3D) -> Array:
	var out := []
	for m: MeshInstance3D in actor.find_children("Scav_head*", "MeshInstance3D", true, false):
		var i := m.find_blend_shape_by_name("Blink")
		if i >= 0:
			out.append([m, i])
	return out


static func _tex(n: String, dir := DIR) -> Texture2D:
	for e in [".png", ".jpg"]:                                       # the owner's zip holds the large sheets as jpg
		if ResourceLoader.exists(dir + n + e):
			return load(dir + n + e) as Texture2D
	push_warning("The texture %s is missing" % (dir + n))
	return null


## "P nomad Cloth", "P nomad Face" ...
static func _person(key: String) -> Material:
	var k := key.split(" ")
	var sheet := "%s_%s" % [k[1], k[2]]
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/art/survivor/scav_cloth.gdshader") if k[2] == "Cloth" else preload("res://game/art/survivor/scav_skin.gdshader")
	m.set_shader_parameter("colour", _tex(sheet + "_c", PEOPLE))
	m.set_shader_parameter("orm", _tex(sheet + "_r", PEOPLE))
	m.set_shader_parameter("relief", _tex(sheet + "_n", PEOPLE))
	if k[2] == "Cloth":
		m.set_shader_parameter("cloth", _tex(sheet + "_w", PEOPLE))
		m.set_shader_parameter("canvas", _tex("canvas_tile"))
		m.set_shader_parameter("canvas_tiles", PEOPLE_TILES)
		m.set_shader_parameter("fuzz", 0.07)                       # (bazin is smooth: against the sun its folds had white edges)
	else:
		m.set_shader_parameter("pores", _tex("pore_tile"))
		m.set_shader_parameter("pore_tiles", PEOPLE_PORES.get(k[2], 20.0))
	return m


static func _make(key: String) -> Material:
	if key.begins_with("P "):
		return _person(key)
	match key:
		"Scav Coat", "Scav Cloth", "Scav Gear":
			var s := key.trim_prefix("Scav ").to_lower()
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/art/survivor/scav_cloth.gdshader")
			m.set_shader_parameter("colour", _tex(s + "_colour"))
			m.set_shader_parameter("orm", _tex(s + "_orm"))
			m.set_shader_parameter("relief", _tex(s + "_normal"))
			m.set_shader_parameter("cloth", _tex(s + "_weave"))
			m.set_shader_parameter("canvas", _tex("canvas_tile"))
			m.set_shader_parameter("canvas_tiles", TILES[s])
			if DYES.has(s):
				m.set_shader_parameter("dye", DYES[s][0])
				m.set_shader_parameter("paint", DYES[s][1])
			return m
		"Scav Face", "Scav Arms":
			var s := key.trim_prefix("Scav ").to_lower()
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/art/survivor/scav_skin.gdshader")
			m.set_shader_parameter("colour", _tex(s + "_colour"))
			m.set_shader_parameter("orm", _tex(s + "_orm"))
			m.set_shader_parameter("relief", _tex(s + "_normal"))
			m.set_shader_parameter("pores", _tex("pore_tile"))
			m.set_shader_parameter("pore_tiles", PORES[s])
			return m
		"Scav Hair":
			var m := StandardMaterial3D.new()
			m.albedo_texture = _tex("hair")
			m.albedo_color = Color(1.75, 1.75, 1.75)
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.62
			m.metallic_specular = 0.1
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return m
		"Scav Lash":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.13, 0.11, 0.09)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
			return m
		"Scav Eye":
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/art/survivor/scav_eye.gdshader")
			m.set_shader_parameter("colour", _tex("eye_colour"))
			return m
		"Scav Iris":
			var m := StandardMaterial3D.new()
			m.albedo_texture = _tex("iris_colour")
			m.roughness = 0.6
			return m
		"Scav Pupil":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.01, 0.01, 0.01)
			m.roughness = 0.4
			return m
		"Scav Mouth":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.20, 0.09, 0.08)
			m.roughness = 0.5
			return m
	return null
