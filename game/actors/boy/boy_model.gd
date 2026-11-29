class_name BoyModel
extends Node3D
## The journey protagonist: a young Mauritanian boy (tools/blender/build_boy.py)
## skinned to the KayKit Rig_Medium skeleton, so its 76 CC0 clips play on him.
## Same contract as CreatureModel (player.gd calls build(), animate(),
## set_armed(), emote(), flash(), puff()), so the Player state machine,
## combat and traversal code are reused unchanged.
##
## Sword (oversized takouba): on the back when calm, two-handed in fights,
## flat under the feet while sword-surfing. Surfing pose is procedural:
## sideways stance, knees bent by board compression, the whole body rolled
## into the turn, arms out for balance, feet pinned to the blade by
## TwoBoneIK3D (Godot 4.6 IK nodes).

const BOY_PATH := "res://game/art/boy/boy.glb"
const SWORD_PATH := "res://game/art/boy/takouba.glb"
const LOOPS: Array[String] = ["Idle", "Unarmed_Idle", "Walking_A", "Walking_B", "Running_A", "Running_B",
	"Blocking", "Jump_Idle", "2H_Melee_Idle", "Sit_Floor_Idle"]
## Big sword: two-handed clips. Combo: diagonal slice, stab, spin; heavy: chop.
const ATTACK_CLIPS: Array[String] = ["2H_Melee_Attack_Slice", "2H_Melee_Attack_Stab", "2H_Melee_Attack_Spin"]
const HEAVY_CLIP := "2H_Melee_Attack_Chop"
const IMPACT := {"2H_Melee_Attack_Slice": 0.42, "2H_Melee_Attack_Stab": 0.35,
	"2H_Melee_Attack_Spin": 0.48, "2H_Melee_Attack_Chop": 0.42}
## Diagonal across the back, hilt over the right shoulder, blade down to the
## left hip. Model space (forward -Z, right +X); converted to chest-bone space
## from the rest pose in _build_sword().
const BACK_ANGLE := 0.72
const BACK_GRIP := Vector3(0.17, 1.36, 0.16)
var BACK_SWORD := Transform3D.IDENTITY
const HAND_SWORD := Transform3D.IDENTITY
const STANCE := 0.24        # half the distance between the feet on the blade
## Sword origin (grip) while surfing: blade centred under the feet, hilt behind.
const BOARD_AT := Vector3(0, 0.035, 0.62)
const HAWLI := Color(0.13, 0.19, 0.42)
const HAWLI_TRIM := Color(0.29, 0.36, 0.63)

var rig: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var anim_name := ""
var sword: Node3D
var armed := false
var enchanted := false
var garment = null           # API parity with CreatureModel (no daraa sim here)
var hand_r: Node3D
var hand_l: Node3D
var scarf: HawliScarf
var surfing := false
## 0 = upright, 1 = deep crouch (set by the surf controller: compression)
var surf_crouch := 0.3
var surf_lean := 0.0          # radians, + leans right
var surf_brake := 0.0

var _sword_back: BoneAttachment3D
var _sword_hand: BoneAttachment3D
var _anim_state := ""
var _hit_flip := false
var _land_t := 0.0
var _emote_t := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _mats: Array[ShaderMaterial] = []
var _dust: Array[CPUParticles3D] = []
var _dust_i := 0
var _step_prev := 0.0
var _print_from := Vector3.INF
var _print_right := false
var _ik: TwoBoneIK3D
var _foot_l: Node3D
var _foot_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _balance: BoyBalance
var _last_yaw := 0.0
var _turn := 0.0

const STRIDE := 0.62


func has_rig() -> bool:
	return rig != null


func build(_data: Dictionary = {}) -> void:
	rig = (load(BOY_PATH) as PackedScene).instantiate()
	add_child(rig)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	anim = rig.find_children("*", "AnimationPlayer", true, false)[0]
	for n in LOOPS:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_apply_materials()
	hand_r = _attach("handslot.r")
	hand_l = _attach("handslot.l")
	_build_sword()
	_build_scarf()
	_build_dust()
	_build_surf_ik()
	_play("Unarmed_Idle", 0.0)


func _attach(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skel.add_child(a)
	return a


func _apply_materials() -> void:
	var outline := Color(0.12, 0.08, 0.07)
	var skin := CharacterArt.toon_material(outline, 0.005, "skin")
	var cloth := CharacterArt.toon_material(outline, 0.005, "fabric")
	cloth.shader = CharacterArt.TOON_DOUBLE
	cloth.set_shader_parameter("damask_strength", 0.0)
	cloth.set_shader_parameter("sheen_strength", 0.05)
	var metal := CharacterArt.toon_material(outline, 0.004, "skin")
	metal.set_shader_parameter("spec_strength", 0.9)
	_mats = [skin, cloth, metal]
	for m in _mats:
		# build_boy.py writes linear vertex colours; no pixel-art detail
		m.set_shader_parameter("vertex_color_linear", true)
		m.set_shader_parameter("pixel_detail_strength", 0.0)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		_assign(mi as MeshInstance3D)


func _assign(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var nm := mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else "skin"
		var m: ShaderMaterial = _mats[1] if nm.begins_with("cloth") else (_mats[2] if nm.begins_with("metal") else _mats[0])
		mi.set_surface_override_material(s, m)


func _build_sword() -> void:
	sword = (load(SWORD_PATH) as PackedScene).instantiate()
	for mi in sword.find_children("*", "MeshInstance3D", true, false):
		_assign(mi as MeshInstance3D)
	_sword_back = _attach("chest")
	_sword_hand = _attach("handslot.r")
	# blade (+Y) pointing down and to the left: rotate about the model's Z
	var desired := Transform3D(Basis(Vector3.BACK, PI - BACK_ANGLE), BACK_GRIP)
	var chest_rest := _model_xform(skel) * skel.get_bone_global_rest(skel.find_bone("chest"))
	BACK_SWORD = chest_rest.affine_inverse() * desired
	_sword_back.add_child(sword)
	sword.transform = BACK_SWORD


func _model_xform(n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


func _build_scarf() -> void:
	var head := _attach("head")
	var anchor := Node3D.new()
	head.add_child(anchor)
	# the knot at the back of the head (rig faces +Z in bone space: back = -Z)
	anchor.position = Vector3(0, 0.05, -0.12)
	scarf = HawliScarf.new()
	scarf.segments = 10
	scarf.seg_len = 0.085
	scarf.width = 0.12
	scarf.head_node = head
	scarf.head_radius = 0.15
	scarf.daraa_rx = 0.2
	scarf.daraa_rz = 0.14
	scarf.daraa_cz = 0.0
	scarf.shoulder_y = 1.17
	scarf.color = HAWLI
	scarf.anchor = anchor
	scarf.body_root = self
	add_child(scarf)
	var rib := _mats[1].duplicate() as ShaderMaterial
	rib.next_pass = null
	scarf.set_cloth(rib, HAWLI, HAWLI_TRIM)


func _build_dust() -> void:
	# soft lit puffs (no dithering): a radial gradient sprite
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.3
	mat.albedo_color = Color(0.86, 0.68, 0.52)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	mat.albedo_texture = gt
	var quad := QuadMesh.new()
	quad.size = Vector2(0.26, 0.26)
	quad.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	for i in 4:
		var p := CPUParticles3D.new()
		p.top_level = true
		p.mesh = quad
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.amount = 10
		p.lifetime = 0.8
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 1.2
		p.gravity = Vector3(0, -0.6, 0)
		p.damping_min = 1.5
		p.damping_max = 2.5
		p.color_ramp = fade
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_dust.append(p)


func _build_surf_ik() -> void:
	# targets live on the model root; positions are refreshed while surfing
	_foot_l = Node3D.new()
	_foot_r = Node3D.new()
	_knee_l = Node3D.new()
	_knee_r = Node3D.new()
	for n in [_foot_l, _foot_r, _knee_l, _knee_r]:
		add_child(n)
	_balance = BoyBalance.new()
	skel.add_child(_balance)
	_ik = TwoBoneIK3D.new()
	skel.add_child(_ik)
	_ik.set_setting_count(2)
	var sides := [["l", _foot_l, _knee_l], ["r", _foot_r, _knee_r]]
	for i in 2:
		var s: String = sides[i][0]
		_ik.set_root_bone_name(i, "upperleg." + s)
		_ik.set_middle_bone_name(i, "lowerleg." + s)
		_ik.set_end_bone_name(i, "foot." + s)
		_ik.set_target_node(i, _ik.get_path_to(sides[i][1]))
		_ik.set_pole_node(i, _ik.get_path_to(sides[i][2]))
	_ik.active = false
	_balance.active = false


# --- Public API (CreatureModel parity) -------------------------------------------

func set_armed(on: bool, force: bool = false) -> void:
	if surfing:
		return
	if on == armed and not force:
		return
	armed = on
	if sword.get_parent():
		sword.get_parent().remove_child(sword)
	if on:
		_sword_hand.add_child(sword)
		sword.transform = HAND_SWORD
	else:
		_sword_back.add_child(sword)
		sword.transform = BACK_SWORD


func emote(_pose: String, seconds: float = 1.6) -> void:
	_emote_t = seconds


func is_emoting() -> bool:
	return _emote_t > 0.0


func set_enchant(on: bool, _color: Color) -> void:
	enchanted = on


func set_hand_pose(_side: String, _pose: String) -> void:
	pass


func flash(color: Color, amount: float = 1.0) -> void:
	_flash = amount
	_flash_color = color


func puff(at: Vector3, amount: int = 10) -> void:
	var p := _dust[_dust_i]
	_dust_i = (_dust_i + 1) % _dust.size()
	p.global_position = at + Vector3(0, 0.05, 0)
	p.amount = clampi(amount, 2, 24)
	p.restart()


func attack_trail(_on: bool) -> void:
	pass


# --- Animation --------------------------------------------------------------------

func animate(delta: float, info: Dictionary) -> void:
	var state: String = info.get("state", "MOVE")
	var move: float = info.get("move", 0.0)
	var t: float = info.get("t", 0.0)
	var sprinting: bool = info.get("sprinting", false)
	_emote_t = maxf(0.0, _emote_t - delta)
	_set_surfing(state == "SURF" or (state == "AIR" and info.get("on_board", false)))
	var entered := state != _anim_state
	var prev := _anim_state
	_anim_state = state
	var combo: int = info.get("combo", 0)
	if surfing:
		_play("Jump_Idle", 0.15, 0.0)
	else:
		match state:
			"ATTACK", "HEAVY":
				var clip := HEAVY_CLIP if state == "HEAVY" else ATTACK_CLIPS[posmod(combo, ATTACK_CLIPS.size())]
				var length := anim.get_animation(clip).length
				var w: float = info.get("windup_frac", 0.25)
				var a: float = info.get("active_frac", 0.45)
				var imp: float = IMPACT.get(clip, 0.4)
				var at: float
				if t < w:
					at = (t / maxf(w, 0.01)) * imp
				elif t < a:
					at = imp + (t - w) / maxf(a - w, 0.01) * 0.08
				else:
					at = imp + 0.08 + (t - a) / maxf(1.0 - a, 0.01) * (0.92 - imp - 0.08)
				_scrub(clip, at * length)
			"HEAVY_CHARGE":
				_scrub(HEAVY_CLIP, 0.3 * anim.get_animation(HEAVY_CLIP).length)
			"GUARD", "DEFENSE":
				_play("Blocking", 0.1)
			"DODGE", "MOBILITY":
				_play("Dodge_Forward", 0.06, 1.5)
			"HITSTUN":
				if entered:
					_hit_flip = not _hit_flip
					anim_name = ""
				_play("Hit_A" if _hit_flip else "Hit_B", 0.05, 1.2)
			"DEAD":
				_play("Death_A", 0.1)
			"REST":
				_play("Sit_Floor_Idle", 0.4)
			"DRINK":
				_play("Interact", 0.2, 0.6)
			"AIR", "GLIDE":
				if entered and prev in ["MOVE", "DODGE"] and info.get("rising", false):
					anim_name = ""
					_play("Jump_Start", 0.05, 1.6)
				elif anim_name != "Jump_Start" or not anim.is_playing():
					_play("Jump_Idle", 0.15)
			"CLIMB":
				_play("Running_A", 0.15, clampf(absf(t) * 0.5, 0.0, 1.2))
			"MANTLE":
				_play("Jump_Land", 0.08, 1.4)
			_:
				if entered and prev in ["AIR", "GLIDE", "SURF"]:
					_land_t = 0.22
					anim_name = ""
				_land_t = maxf(0.0, _land_t - delta)
				if _emote_t > 0.0:
					_play("Cheer", 0.12)
				elif _land_t > 0.0 and move < 0.5:
					_play("Jump_Land", 0.04, 1.3)
				elif move < 0.06:
					_play("2H_Melee_Idle" if armed else "Unarmed_Idle", 0.25)
				elif sprinting or move > 0.62:
					_play("Running_A", 0.15, lerpf(0.95, 1.2, move))
					_footsteps(true)
				else:
					_play("Walking_A" if move < 0.38 else "Running_A", 0.18, lerpf(0.75, 1.1, move / 0.62))
					_footsteps(false)
	if surfing:
		_surf_pose(delta, info)
	_flash = maxf(0.0, _flash - delta * 6.0)
	for m in _mats:
		m.set_shader_parameter("flash", _flash * 0.9)
		m.set_shader_parameter("flash_color", _flash_color)


func _set_surfing(on: bool) -> void:
	if on == surfing:
		return
	surfing = on
	_ik.active = on
	_balance.active = on
	if sword.get_parent():
		sword.get_parent().remove_child(sword)
	if on:
		# flat under the feet, blade along the direction of travel
		add_child(sword)
		sword.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), BOARD_AT)
	else:
		rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var a := armed
		armed = not a
		set_armed(a, true)


func _surf_pose(delta: float, info: Dictionary) -> void:
	var yaw := global_rotation.y
	var turn := wrapf(yaw - _last_yaw, -PI, PI) / maxf(delta, 0.001)
	_last_yaw = yaw
	_turn = lerpf(_turn, turn, 1.0 - exp(-8.0 * delta))
	var lean := clampf(surf_lean if absf(surf_lean) > 0.001 else -_turn * 0.1, -0.5, 0.5)
	var crouch := clampf(surf_crouch, 0.0, 1.0)
	# sideways stance (left foot forward), body rolled into the turn and
	# lowered by the crouch; the blade stays flat on the sand
	var drop := 0.12 + crouch * 0.18
	# regular stance: the rig faces model +X, its left foot forward (-Z)
	var stance := Basis(Vector3.UP, -PI * 0.5)
	var roll := Basis(Vector3.FORWARD, lean)
	rig.transform = Transform3D(roll * stance * Basis(Vector3.UP, PI), Vector3(0, 0.05 - drop, 0))
	_balance.lean = lean
	_balance.crouch = crouch
	_balance.brake = surf_brake
	# feet on the blade (model space: forward = -Z)
	_foot_l.position = Vector3(0.02, 0.105, -STANCE)
	_foot_r.position = Vector3(0.02, 0.105, STANCE)
	_foot_l.rotation = Vector3.ZERO
	_foot_r.rotation = Vector3.ZERO
	# knees point out over the toes (the rig faces model +X in this stance)
	_knee_l.position = Vector3(0.7, 0.45, -STANCE * 1.3)
	_knee_r.position = Vector3(0.7, 0.45, STANCE * 1.3)
	sword.position = BOARD_AT


## Footprints: one per stride of travelled distance (it never misses a step,
## whatever the frame rate), placed under the hip on the stepping side and
## pressed a little deeper when running. A rare small puff when running.
func _footsteps(running: bool) -> void:
	var body := get_parent() as Node3D
	if body == null or not body.is_in_group("player"):
		return
	var pos := body.global_position
	var stride := 0.78 if running else 0.6
	if _print_from == Vector3.INF or pos.distance_to(_print_from) > stride * 4.0:
		_print_from = pos
		return
	var d := Vector3(pos.x - _print_from.x, 0, pos.z - _print_from.z)
	if d.length() < stride:
		return
	var fwd := d.normalized()
	_print_from += fwd * stride
	_print_right = not _print_right
	var side := Vector3(-fwd.z, 0, fwd.x) * (0.085 if _print_right else -0.085)
	var at := Vector3(_print_from.x, pos.y, _print_from.z) + side
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx:
		sfx.footprint(at, fwd, 1.25 if running else 0.85)
	if running and _print_right:
		puff(at, 1)


func _play(clip: String, blend: float = 0.14, speed: float = 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if clip == anim_name and anim.is_playing():
		anim.speed_scale = speed
		return
	anim_name = clip
	anim.play(clip, blend)
	anim.speed_scale = speed


func _scrub(clip: String, time: float) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if clip != anim_name:
		anim_name = clip
		anim.play(clip, 0.0)
	anim.speed_scale = 0.0
	anim.seek(clampf(time, 0.0, anim.get_animation(clip).length - 0.01), true)
