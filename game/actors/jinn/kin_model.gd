class_name KinModel
extends BoyModel
## Jinn that look like the boy (owner: "other enemies should look like the
## kid, emulate him"). Jinn take borrowed shapes; these have borrowed HIS,
## and each copy is wrong in one way, which is the melancholy of them:
##   NASNAS  half of him: one arm, one leg, one eye; his daraa faded by sun,
##           the empty side's sleeve and trouser folded away. Hops (ballistic,
##           NasnasProto), drags an old blade.
##   GHUL    a traveller in indigo, a grown man's size (1.75 m), eyes gone
##           from the hawli slit; up close it stretches to 2.8 m, too tall and
##           too thin (vertical scale only, so it thins as it grows), forearms
##           lengthening toward the sand.
##   IFRIT   his shape in smokeless fire: heat shimmer with a flame edge whose
##           colour is a blackbody temperature, no smoke; taller (1.3x).
## Same rig, same souls-like clips, same toon art as the boy.

enum Kind { NASNAS, GHUL, IFRIT }

var kind := Kind.NASNAS
var bones: KinBones
var unfold_u := 0.0
var _unfold_t := -1.0
const GHUL_UNFOLD_T := 1.2           # matches GhulProto.UNFOLD_T
const GHUL_H0 := 1.75 / 1.535        # traveller: a man's height over the boy's
const GHUL_H1 := 2.82 / 1.535        # unfolded height (GhulProto geometry)
const GHUL_ARM := 1.4                # forearm length factor when unfolded


func build(data: Dictionary = {}) -> void:
	kind = data.get("kind", Kind.NASNAS)
	super.build(data)
	# one leg (Nasnas) or a stretched skeleton (Ghul): no two-foot planting
	foot_plant = kind == Kind.IFRIT
	bones = KinBones.new()
	skel.add_child(bones)
	skel.move_child(bones, 0)
	match kind:
		Kind.NASNAS:
			_tint(Color(1.12, 0.98, 0.82), Color(0.82, 0.8, 0.84))
			# the left half is gone; the right hand keeps the blade
			bones.scales = {"LeftUpperArm": Vector3.ONE * 0.02, "LeftUpperLeg": Vector3.ONE * 0.02,
				"LeftEye": Vector3.ONE * 0.02}
			bones.hips_offset = Vector3(-0.07, 0, 0)   # the body over its one foot
			set_armed(true, true)
		Kind.GHUL:
			_tint(Color(0.42, 0.42, 0.66), Color(0.62, 0.55, 0.52))
			bones.scales = {"LeftEye": Vector3.ONE * 0.02, "RightEye": Vector3.ONE * 0.02}
			sword.visible = false
			_apply_unfold(0.0)
		Kind.IFRIT:
			sword.visible = false
			scale = Vector3.ONE * 1.3
	_ink_body()


# --- Shadow figures (owner reference: an ink-brush shadow with a pale,
# one-holed mask and long ink ribbons sweeping around it). Every jinn is
# drawn this way on top of its borrowed shape.

var ribbons: InkRibbons
var mask: MeshInstance3D
var ink_mat: ShaderMaterial
var wrap: InkWrap
var eyes: Array[MeshInstance3D] = []
var eye_glow := 1.0


## 0 = not formed (only the eyes), 1 = whole. Ink gathers out of the air.
func set_form(f: float) -> void:
	ink_mat.set_shader_parameter("form", f)
	if wrap:
		wrap.mat.set_shader_parameter("form", clampf(f * 1.2, 0.0, 1.0))
	(ribbons.material_override as ShaderMaterial).set_shader_parameter("form", clampf(f * 1.4, 0.0, 1.0))
	(mask.material_override as ShaderMaterial).set_shader_parameter("form", clampf((f - 0.35) / 0.5, 0.0, 1.0))
	if sword.visible:
		sword.visible = f > 0.8


func set_eye_glow(g: float) -> void:
	eye_glow = g
	for e in eyes:
		var m := e.material_override as StandardMaterial3D
		m.emission_energy_multiplier = 6.0 * g
		e.visible = g > 0.01


## Two ember eyes in the mask's hole (1700 K: the smokeless fire inside).
func add_eyes() -> void:
	(mask.material_override as ShaderMaterial).set_shader_parameter("hole_w", 0.3)
	var hb := skel.find_bone("Head")
	var att := _attach("Head")
	var c := Blackbody.color(1700.0)
	for sx in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.014
		sm.height = 0.028
		sm.radial_segments = 8
		sm.rings = 4
		e.mesh = sm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(c.r, c.g, c.b).lerp(Color.WHITE, 0.3)
		m.emission_enabled = true
		m.emission = Color(c.r, c.g, c.b)
		m.emission_energy_multiplier = 6.0
		e.material_override = m
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		att.add_child(e)
		e.transform = skel.get_bone_global_rest(hb).affine_inverse() * Transform3D(Basis(), Vector3(0.024 * sx, 1.405, 0.175))
		eyes.append(e)


func _ink_body() -> void:
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://game/shaders/ink_shadow.gdshader")
	ink_mat = ink
	for gi in find_children("*", "MeshInstance3D", true, false):
		var m := gi as MeshInstance3D
		if m == _streak or m == _trail or m.mesh == null:
			continue
		if m.name in ["Eyes", "Lashes"]:
			m.visible = false
			continue
		for si in m.mesh.get_surface_count():
			m.set_surface_override_material(si, ink)
	if scarf:
		for gi in scarf.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).material_override = ink
	_build_mask()
	# the body's shape is its brush strokes, wrapped round the bones
	wrap = InkWrap.new()
	var skip: Array = []
	if kind == Kind.NASNAS:
		skip = ["LeftUpperArm", "LeftLowerArm", "LeftUpperLeg", "LeftLowerLeg"]
	add_child(wrap)
	wrap.setup(skel, 1.0, skip)
	ribbons = InkRibbons.new()
	ribbons.centre = self
	var spots := [["Head", Vector3(0, 0.12, -0.08), 0.1], ["UpperChest", Vector3(0.14, 0.1, -0.1), 0.16],
		["UpperChest", Vector3(-0.14, 0.1, -0.1), 0.16], ["Hips", Vector3(0, -0.1, -0.12), 0.2],
		["RightHand", Vector3.ZERO, 0.06], ["LeftHand", Vector3.ZERO, 0.06]]
	if kind == Kind.NASNAS:
		spots.remove_at(5)            # its left arm is gone
	for sp in spots:
		var att := _attach(sp[0])
		var n := Node3D.new()
		n.position = sp[1]
		att.add_child(n)
		ribbons.add_anchor(n, float(sp[2]) * 0.6 * (1.3 if kind == Kind.IFRIT else 1.0))
	if kind == Kind.IFRIT:
		ribbons.gamma = 11.0
	ribbons.gamma *= 1.3
	add_child(ribbons)


func _build_mask() -> void:
	var hb := skel.find_bone("Head")
	if hb < 0:
		return
	var att := _attach("Head")
	mask = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.27, 0.36) * (1.15 if kind == Kind.GHUL else 1.0)
	q.subdivide_width = 6
	q.subdivide_depth = 6
	mask.mesh = q
	var mm := ShaderMaterial.new()
	mm.shader = preload("res://game/shaders/ink_mask.gdshader")
	if kind == Kind.IFRIT:
		# smokeless fire behind the mask: the hole glows at 1500 K
		var c := Blackbody.color(1500.0)
		mm.set_shader_parameter("hole", Color(c.r, c.g, c.b) * 1.6)
	mask.material_override = mm
	mask.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	att.add_child(mask)
	# in front of the face (the eyes sit at ~1.42 m, z 0.06 in skeleton space)
	var face := Transform3D(Basis(), Vector3(0, 1.39, 0.15))
	mask.transform = skel.get_bone_global_rest(hb).affine_inverse() * face


func _tint(cloth: Color, skin: Color) -> void:
	# _mats = [skin, cloth, metal] (BoyModel); the glb's vertex colours carry
	# the patterns, the tint shifts the whole palette
	_mats = _mats.duplicate()
	for i in _mats.size():
		_mats[i] = (_mats[i] as ShaderMaterial).duplicate()
	(_mats[0] as ShaderMaterial).set_shader_parameter("tint", skin)
	(_mats[1] as ShaderMaterial).set_shader_parameter("tint", cloth)
	(_mats[2] as ShaderMaterial).set_shader_parameter("tint", skin)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		if not (mi.name in ["Eyes", "Lashes"]):
			_assign(mi as MeshInstance3D)


func _fire_body() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/ifrit_shimmer.gdshader")
	var edge := Blackbody.color(1500.0)
	var core := Blackbody.color(2300.0)
	m.set_shader_parameter("flame", edge)
	m.set_shader_parameter("core", core)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		for s in mm.mesh.get_surface_count():
			mm.set_surface_override_material(s, m)
	var l := OmniLight3D.new()
	l.light_color = Blackbody.color(1800.0)
	l.light_energy = 1.2
	l.omni_range = 4.0
	l.omni_attenuation = 2.0
	l.position = Vector3(0, 1.0, 0)
	add_child(l)


## Ghul: begin the unfold (traveller -> creature).
func unfold() -> void:
	if kind == Kind.GHUL and _unfold_t < 0.0:
		_unfold_t = 0.0


func _apply_unfold(u: float) -> void:
	unfold_u = u
	var h := lerpf(GHUL_H0, GHUL_H1, u)
	scale = Vector3(GHUL_H0, h, GHUL_H0)
	var a := lerpf(1.0, GHUL_ARM, u)
	bones.scales["LeftLowerArm"] = Vector3(1, a, 1)
	bones.scales["RightLowerArm"] = Vector3(1, a, 1)
	bones.scales["LeftHand"] = Vector3(1, 1.0 / a, 1)
	bones.scales["RightHand"] = Vector3(1, 1.0 / a, 1)


func animate(delta: float, info: Dictionary) -> void:
	super.animate(delta, info)
	if kind == Kind.GHUL and _unfold_t >= 0.0 and _unfold_t <= GHUL_UNFOLD_T:
		_unfold_t += delta
		# smoothstep: zero velocity at both ends, no snap (GhulProto)
		_apply_unfold(smoothstep(0.0, GHUL_UNFOLD_T, _unfold_t))
