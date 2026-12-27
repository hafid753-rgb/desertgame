class_name Rifle
extends Node3D
## The AGLS AK-47 (read out of AK-47.uasset with its AGLS material colours,
## tools/agls/), its fire effects and the points the hands need. Local
## frame: the weapon's own (Unreal's, converted): +Z is the muzzle
## direction, +Y up. AglsRifleLayer places it on AGLS's hand_RifleSocket.

const MODEL := "res://game/art/third_party/agls/ak47.glb"
const MUZZLE := Vector3(0.0, 0.103, 0.675)
const GUARD := Vector3(0.0, 0.035, 0.33)      # left wrist under the handguard
const MAG_SIZE := 30

## What the hero needs to know of a weapon (Pistol overrides it). hold: the
## overlay state; damage and interval as this game has always had them for the AK.
var hold := "rifle"
var pose_set := "Default"
var title := "AK-47"
var mag_size := MAG_SIZE
var damage := 34.0
var interval := 0.11
var automatic := true
var sound := "ak47"
var reload_clip := "agls_rifle/ALSP2_Reloading_Rifle_AK47"
var recoil_clip := "agls_rifle/ALS_Props_Rifle_AK-47_ShotRecoil_Normal"
var muzzle: Node3D
var _flash: MeshInstance3D
var _light: OmniLight3D
var _flash_t := 0.0
var _tracers: Array = []    # [MeshInstance3D, from, to, t]
var _tracer_mat: StandardMaterial3D


func guard_point() -> Vector3:
	return global_transform * GUARD


func forward() -> Vector3:
	return global_basis.z.normalized()


func _ready() -> void:
	var ak := (load(_model_path()) as PackedScene).instantiate()
	add_child(ak)
	for mi in ak.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	muzzle = Node3D.new()
	muzzle.position = MUZZLE
	add_child(muzzle)
	_fit(ak)
	# muzzle flash: two crossed additive quads and a short light
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.albedo_color = Color(1.0, 0.72, 0.32)
	fm.albedo_texture = _star_tex()
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var b := Basis(Vector3.BACK, PI * k / 3.0)
		var q := [Vector3(-0.16, 0, 0), Vector3(0.16, 0, 0), Vector3(0.16, 0, 0.42), Vector3(-0.16, 0, 0.42)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[idx])
			st.add_vertex(b * q[idx])
	_flash = MeshInstance3D.new()
	_flash.mesh = st.commit()
	_flash.material_override = fm
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	muzzle.add_child(_flash)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.omni_range = 6.0
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	muzzle.add_child(_light)
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.85, 0.5)
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = Color(1.0, 0.75, 0.4)
	_tracer_mat.emission_energy_multiplier = 3.0


func _model_path() -> String:
	return MODEL


## The weapon's own parts, once its model is in. (The AK's four plain colours
## become wood and steel: look/gun.gdshader.)
func _fit(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var was := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if was == null or not was.resource_name.begins_with("AK47_"):
				continue
			var m := ShaderMaterial.new()
			m.shader = preload("res://game/shooter/look/gun.gdshader")
			m.set_shader_parameter("base", was.albedo_color)
			m.set_shader_parameter("wood", 1.0 if was.resource_name == "AK47_R" else 0.0)
			m.set_shader_parameter("metal", was.metallic)
			m.set_shader_parameter("rough", was.roughness)
			m.set_shader_parameter("noise", ZeinaProps.noise())
			mi.set_surface_override_material(i, m)


## The weapon's moving parts for a shot or a reload (the AK's are one mesh).
func work(_what: String) -> void:
	pass


func _star_tex() -> Texture2D:
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var u := absf(x - 15.5) / 16.0
			var v := y / 63.0
			var a := clampf(1.0 - u / maxf(0.05, 1.0 - v * 0.9), 0.0, 1.0) * clampf(v * 3.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


## One shot's light and flash; the tracer flies from the muzzle to `hit`.
func fire_fx(hit: Vector3) -> void:
	_flash_t = 0.05
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_light.light_energy = 6.0
	var from := muzzle.global_position
	if from.distance_to(hit) > 2.0:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.025, 0.025, 1.6)
		mi.mesh = bm
		mi.material_override = _tracer_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_tree().current_scene.add_child(mi)
		_tracers.append([mi, from, hit, 0.0])


func _process(delta: float) -> void:
	_flash_t -= delta
	if _flash_t <= 0.0 and _flash.visible:
		_flash.visible = false
	_light.light_energy = maxf(0.0, _light.light_energy - delta * 140.0)
	for i in range(_tracers.size() - 1, -1, -1):
		var tr: Array = _tracers[i]
		var mi: MeshInstance3D = tr[0]
		var a: Vector3 = tr[1]
		var b: Vector3 = tr[2]
		tr[3] += delta
		var speed := 420.0
		var d := a.distance_to(b)
		var s: float = tr[3] * speed
		if s > d + 0.8 or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			_tracers.remove_at(i)
			continue
		var dir := (b - a) / d
		var head := a + dir * minf(s, d)
		mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), head - dir * 0.8)


## The AK's magazine is part of the mesh: the AGLS reload clip moves the
## hands; nothing to hide.
func set_mag_visible(_on: bool) -> void:
	pass
