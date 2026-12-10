class_name BoyModel
extends Node3D
## The journey protagonist: a young Mauritanian boy (tools/blender/build_boy2.py)
## on a full humanoid skeleton retargeted to Godot's SkeletonProfileHumanoid,
## animated with the 85-clip melee/traversal library from Cat's Godot 4
## Souls-Like Template (Unlicense/CC0, game/art/third_party/souls_like).
## Same contract as CreatureModel (player.gd calls build(), animate(),
## set_armed(), emote(), flash(), puff()).
##
## Sword (oversized takouba): on the back when calm, two-handed in fights
## (heavy two-handed clip set), flat under the feet while sword-surfing.
## Combat reads: hit frames measured from the clips (peak hand speed), a blade
## trail during the active frames, guard / parry / blocked reactions.
## Surfing pose is procedural: sideways stance, knees bent by compression,
## body rolled into the turn, arms out, feet pinned by BoyLimbIK.

const BOY_PATH := "res://game/art/boy/boy2.glb"
const FACE_SHADER := preload("res://game/shaders/toon_face.gdshader")
const FACE_PAINT := preload("res://game/art/boy/face_paint.png")
const LIB_PATH := "res://game/art/third_party/souls_like/melee_lib.res"
## The takouba built from the museum record (tools/blender/build_takouba.py):
## the sword and its scabbard (the old KayKit two-hander stays in third_party)
const SWORD_PATH := "res://game/art/boy/takouba2.glb"
const LOOPS: Array[String] = ["LightIdle", "HeavyIdle", "LightWalking", "HeavyWalking", "LightRunning",
	"HeavyRunning", "Sprint", "Guarding", "LightFalling", "HeavyFalling", "InjuredIdle", "Ladder_Climbing02",
	"HeavyStrafeL", "HeavyStrafeR"]
## The light chain is Quaternius' Universal Animation Library 2 sword set
## (CC0; game/art/third_party/ual2): cut A, cut B and the dash cut as the
## finisher (cut C sweeps 43 deg to his right; the dash lands square ahead),
## played two-handed
## through BoyOffHand. The charged blow keeps the souls-like two-handed
## release, which follows its own charge clip.
const ATTACK_CLIPS: Array[String] = ["ual2/Sword_Regular_A", "ual2/Sword_Regular_B", "ual2/Sword_Dash_RM"]
const HEAVY_CLIP := "HeavyRelease"
## A blow that lands on his guard: UAL2's block meets it and turns it aside
## (holding the guard keeps the souls-like stance, which sits close to the
## armed run: entering the block clip from a run carried a ~107 deg offset
## and jumped the forearm 23-26 deg a frame).
const BLOCKED_CLIP := "ual2/Sword_Block"
## The roll fills the journey dodge (Player.JOURNEY_ROLL_TIME).
const ROLL_TIME := 0.8
const UAL2_PATH := "res://game/art/third_party/ual2/UAL2_Standard.glb"
const CHARGE_CLIP := "HeavyCharge"
## Diagonal across the back, hilt over the right shoulder (model space).
const BACK_ANGLE := 0.72
const BACK_GRIP := Vector3(0.16, 1.27, 0.15)
var BACK_SWORD := Transform3D.IDENTITY
## In the right hand: the mount FITTED to the heavy clips' own swings. The
## clips came with a weapon mounted differently from the template's sword,
## so neither the thumb-side nor the little-finger grip made the blade
## follow the arc: the arms swept sideways while the blade stood up like a
## pole. Fitted over the fast frames (hand speed > 50 % of peak) of Heavy1,
## Heavy2, HeavySpin and HeavyRelease (38 frames):
##  * direction: the blade in the swing plane (span of shoulder->hand and the
##    hand's velocity) and near the arm's line, as a cut extends the arms:
##    out of plane 74.9 -> 7.5 deg, against the arm line 88.6 -> 31.7 deg
##  * roll about the blade: the edge leads along the direction of travel
##    (hasuji, the test-cutter's rule: no twist between blade and path):
##    edge-lead error 55.3 -> 11.7 deg
## Grip point unchanged: the fist's centre on the sword's grip.
const HAND_SWORD_Q := Quaternion(0.423523, 0.904531, 0.014315, -0.047404)
var HAND_SWORD := Transform3D(Basis(HAND_SWORD_Q.normalized()), Vector3(0.0, 0.085, 0.025))
const STANCE := 0.24
## Grip position when the takouba is the board: the blade (guard 0.3 m,
## tip 1.3 m from the grip) is centred under the rider.
const BOARD_AT := Vector3(0, 0.035, 0.8)
## IK ankle targets: the foot's middle (not the ankle) over the blade's
## centreline (toes point +X in the sideways stance, the foot's centre is
## ~7 cm toe-ward of the ankle), the sandal sole on the blade's top face
## (blade top ~0.05, sole 1.6 cm, ankle 8.7 cm above the sole).
const FOOT_X := -0.07
const FOOT_Y := 0.155
const HAWLI := Color(0.15, 0.23, 0.53)   # matches the fitted wrap (#263A86)
const HAWLI_TRIM := Color(0.29, 0.36, 0.63)
const STRIDE := 0.62

static var _impact_cache := {}

var rig: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var anim_name := ""
var sword: Node3D
var scabbard: Node3D
var armed := false
var enchanted := false
var garment = null
var hand_r: Node3D
var hand_l: Node3D
var scarf: HawliScarf
var surfing := false
var surf_crouch := 0.3
var surf_lean := 0.0
var surf_brake := 0.0
## World attitude of the board (SwordSurf.board) while hovering: the blade
## lies on the slope and flies by physics; the feet stay on it.
var board_world := Basis.IDENTITY
var has_board := false

var _sword_back: BoneAttachment3D
var blade: BladeTracker
var swing: SwingWeight
var inertia: BoyInertia
var weight: BoyWeight
## Where he looks (the threat, something worth a glance); INF = ahead.
var look_target := Vector3.INF
## Inertialized clip changes (BoyInertia); off = the AnimationPlayer's crossfade.
var use_inertia := true
var _sword_hand: BoneAttachment3D
var _anim_state := ""
var _hit_flip := false
var _land_t := 0.0
var _land_clip := "LandSoft"
var _react_t := 0.0
var _react_clip := ""
var _emote_t := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _mats: Array[ShaderMaterial] = []
var _dust: Array[CPUParticles3D] = []
var _dust_i := 0
var _print_from := Vector3.INF
var _print_right := false
var _ik: BoyLimbIK
var foot_keep: BoyFootKeep
var orient: BoyOrientWarp
## Play this clip ("library/name") instead of the state's own (reels and
## cutscenes); the state still drives the body layers.
var clip_override := ""
## With clip_override: >= 0 holds the clip at this time (scrubbed by the
## caller, e.g. AGLS climbing actions synced to the capsule); < 0 plays it.
var clip_time := -1.0
var clip_speed_scale := 1.0
var _foot_l: Node3D
var _foot_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _balance: BoyBalance
var _plant: BoyFootPlant
## Foot planting on uneven ground (BoyFootPlant); off = the clip as authored.
var foot_plant := true
var _last_yaw := 0.0
var _turn := 0.0
# --- rider dynamics (sword surf) ---------------------------------------------
# The body is driven by the board's measured acceleration, not by keyframes:
#  * fore-aft: an inverted pendulum on the board. The rider wants to lean
#    INTO acceleration (theta* = atan(a_fwd / g_eff)) so the board does not
#    shoot out from under him, but he reacts ~0.12 s late, and the inertial
#    pseudo-force (-a_fwd / L) throws the trunk back first. Kick the thrust
#    on: shoulders snap back, then he pitches forward over the front foot.
#  * bank: lean so gravity + centripetal pass through the feet,
#    phi* = atan(a_lat / g_eff); a 2nd-order spring gives the small overshoot
#    on turn entry and the settle on exit.
#  * crouch: knees as a spring-damper on the measured load (g's). Landings
#    and compressions over crests bounce through the legs.
#  * arms: respond to the balance ERROR (where the trunk wants to be minus
#    where it is), so they only fly out when he is actually caught out.
# g_eff = g * load, load = (a_y + g) / g; in the air (load ~ 0) he tucks.
const RIDER_G := 9.8
const RIDER_L := 0.95          # hips-to-chest pendulum length (m)
const FA_W := 7.5              # fore-aft spring (rad/s)
const FA_Z := 0.55
const FA_REACT := 0.12         # reaction delay (s)
const BANK_W := 9.0
const BANK_Z := 0.6
const KNEE_W := 13.0
const KNEE_Z := 0.42
## Stylised inertia: the trunk snap on a thrust kick is exaggerated (BotW
## proportions read small at gameplay distance).
const FA_PASSIVE := 4.0
var _v_prev := Vector3.INF
var _acc := Vector3.ZERO
var _fa := 0.0
var _fa_v := 0.0
var _fa_goal := 0.0
var _afwd_lp := 0.0
var _bank := 0.0
var _bank_v := 0.0
var _knee := 0.3
var _knee_v := 0.0
var rider_debug := {}
var _last_stats := {}
# blade trail
var _trail_mesh := ImmediateMesh.new()
var _trail: MeshInstance3D
var _trail_pts: Array = []      # [base, tip, t]
var _trail_on := false
var _t := 0.0
var _fall_v := 0.0


func has_rig() -> bool:
	return rig != null


func build(_data: Dictionary = {}) -> void:
	rig = (load(BOY_PATH) as PackedScene).instantiate()
	add_child(rig)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	anim = AnimationPlayer.new()
	rig.add_child(anim)
	anim.root_node = anim.get_path_to(rig)
	var lib: AnimationLibrary = _clean_library()
	anim.add_animation_library("", lib)
	anim.add_animation_library("ual2", _ual2_library())
	# UAL2 clips carry a Root track: its travel is extracted, not posed (the
	# controller moves the body; reels read get_root_motion_position)
	anim.root_motion_track = NodePath("%GeneralSkeleton:Root")
	for n in LOOPS:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.playback_default_blend_time = 0.15
	_apply_materials()
	hand_r = _attach("RightHand")
	hand_l = _attach("LeftHand")
	_build_sword()
	_build_scarf()
	_build_dust()
	_build_trail()
	_build_surf_ik()
	# the blade's real path for hit detection (BladeTracker, last modifier)
	blade = BladeTracker.new()
	skel.add_child(blade)
	blade.calibrate(sword)
	# the blade's weight on the body (before the leg IK and the tracker)
	swing = SwingWeight.new()
	swing.tracker = blade
	skel.add_child(swing)
	skel.move_child(swing, 0)
	# clip changes carry their momentum (inertialization, first modifier)
	inertia = BoyInertia.new()
	skel.add_child(inertia)
	skel.move_child(inertia, 0)
	# directional locomotion: the legs take the residual angle (before the
	# inertialization, which then smooths the clip switches with it)
	orient = BoyOrientWarp.new()
	orient.model = self
	skel.add_child(orient)
	skel.move_child(orient, 0)
	_build_off_hand()
	# the blade tracker samples the FINAL pose: keep it last
	skel.move_child(blade, -1)
	_play("LightIdle", 0.0)


static var _lib_clean: AnimationLibrary = null


## The retargeted clips carry 2-3 % non-uniform scale tracks on the limbs (a
## retargeting artifact, not acting). The leg IK solves with the bones' rest
## lengths, so a scaled thigh made it bend the knee for the wrong lengths and
## stop the planted foot ~2 cm short of the sand. Scale tracks are dropped
## once (shared by every boy): bones keep their real lengths.
static var _lib_ual2: AnimationLibrary = null


## Universal Animation Library 2, retargeted to the humanoid profile on import
## (UAL2_Standard.glb.import), loops as imported, scale tracks dropped as for
## the souls-like set. Built once, shared by every boy.
static func _ual2_library() -> AnimationLibrary:
	if _lib_ual2 == null:
		_lib_ual2 = AnimationLibrary.new()
		var src := (load(UAL2_PATH) as PackedScene).instantiate()
		var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for n in ap.get_animation_list():
			var a := ap.get_animation(n).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
			_lib_ual2.add_animation(n, a)
		src.free()
	return _lib_ual2


static func _clean_library() -> AnimationLibrary:
	if _lib_clean == null:
		_lib_clean = (load(LIB_PATH) as AnimationLibrary).duplicate(true)
		for n in _lib_clean.get_animation_list():
			var a := _lib_clean.get_animation(n)
			for t in range(a.get_track_count() - 1, -1, -1):
				if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
	return _lib_clean


## Two hands on the grip (BoyOffHand): place the left wrist target on the
## handle, solve the left arm, turn the hand to wrap the grip.
var off_place: BoyOffHand
var off_align: BoyOffHand
var off_ik: BoyLimbIK
var off_weight := 0.0
var blade_ground: BoyBladeGround


func _build_off_hand() -> void:
	var tgt := Node3D.new()
	var pole := Node3D.new()
	add_child(tgt)
	add_child(pole)
	off_place = BoyOffHand.new()
	off_place.phase = BoyOffHand.Phase.PLACE
	off_ik = BoyLimbIK.new()
	off_align = BoyOffHand.new()
	off_align.phase = BoyOffHand.Phase.ALIGN
	# the sand stops the blade (after the off hand's chest turn, before the
	# left arm's IK follows the corrected grip)
	blade_ground = BoyBladeGround.new()
	blade_ground.hand_mount = HAND_SWORD
	blade_ground.tip_local = blade.tip_local
	blade_ground.off_hand = off_place
	for m in [off_place, blade_ground, off_ik, off_align]:
		skel.add_child(m)
	for o in [off_place, off_align]:
		o.model = self
		o.hand_mount = HAND_SWORD
		o.target = tgt
		o.pole = pole
	off_ik.set_setting_count(1)
	off_ik.set_root_bone_name(0, "LeftUpperArm")
	off_ik.set_middle_bone_name(0, "LeftLowerArm")
	off_ik.set_end_bone_name(0, "LeftHand")
	off_ik.set_target_node(0, off_ik.get_path_to(tgt))
	off_ik.set_pole_node(0, off_ik.get_path_to(pole))
	_set_off_hand(0.0)


func _set_off_hand(w: float) -> void:
	off_weight = w
	var on := w > 0.001
	blade_ground.active = armed and not surfing
	off_place.weight = w
	off_align.weight = w
	off_place.active = on
	off_align.active = on
	off_ik.active = on
	off_ik.influence = clampf(w, 0.0, 1.0)


## How much the left hand holds the grip, by state: both hands through every
## swing, the charge and the guard, and while standing or walking armed; it
## lets go to run, roll, fall, take a hit, cast or surf.
func _off_hand_want(state: String, speed: float) -> float:
	if not armed or surfing:
		return 0.0
	match state:
		"ATTACK", "HEAVY", "HEAVY_CHARGE", "GUARD":
			return 1.0
		"MOVE":
			return 1.0 - smoothstep(1.6, 2.6, speed)
	return 0.0


func _attach(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skel.add_child(a)
	return a


func _apply_materials() -> void:
	var outline := Color(0.12, 0.08, 0.07)
	var skin := CharacterArt.toon_material(outline, 0.005, "skin")
	# thinner hull on cloth: the folds are concave and a 5 mm hull poked
	# through them as dark scratches across the poncho
	var cloth := CharacterArt.toon_material(outline, 0.003, "fabric")
	cloth.shader = CharacterArt.TOON_DOUBLE
	cloth.set_shader_parameter("damask_strength", 0.0)
	# less cel, deeper cooler shadows and the baked fold AO at full strength:
	# the tailored daraa's folds must read (the old flat look came from here)
	cloth.set_shader_parameter("sheen_strength", 0.22)
	cloth.set_shader_parameter("toon_amount", 0.55)
	cloth.set_shader_parameter("band_softness", 0.3)
	cloth.set_shader_parameter("wrap", 0.3)
	cloth.set_shader_parameter("shadow_tint", Color(0.52, 0.56, 0.72))
	cloth.set_shader_parameter("ao_strength", 1.0)
	cloth.set_shader_parameter("rim_strength", 0.5)
	var metal := CharacterArt.toon_material(outline, 0.004, "skin")
	metal.set_shader_parameter("spec_strength", 0.9)
	# the face: the owner's painting projected onto the head (boy_face.py)
	# no ink outline on the face: the painting draws its own lines (the hull
	# outline inked the nose and mouth creases like a moustache)
	var face := CharacterArt.toon_material(outline, 0.0, "skin")
	face.shader = FACE_SHADER
	CharacterArt.preset(face, "skin")
	face.set_shader_parameter("paint_tex", FACE_PAINT)
	_mats = [skin, cloth, metal, face]
	for m in _mats:
		m.set_shader_parameter("vertex_color_linear", true)
		m.set_shader_parameter("pixel_detail_strength", 0.0)
	# painted eyes (sclera / iris / pupil in vertex colours, build_boy2.py)
	var eye := StandardMaterial3D.new()
	eye.vertex_color_use_as_albedo = true
	eye.albedo_color = Color(0.92, 0.9, 0.88)
	eye.roughness = 0.15
	eye.metallic_specular = 0.9
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var painted := m.mesh.get_surface_count() > 0 and m.mesh.surface_get_material(0) != null and m.mesh.surface_get_material(0).resource_name == "face"
		if m.name in ["Eyes", "Lashes"] and not painted:
			for s in m.mesh.get_surface_count():
				m.set_surface_override_material(s, eye)
		else:
			_assign(m)


func _assign(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var nm := mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else "skin"
		var m: ShaderMaterial = _mats[3] if nm == "face" else (_mats[1] if nm.begins_with("cloth") else (_mats[2] if nm.begins_with("metal") else _mats[0]))
		mi.set_surface_override_material(s, m)


func _build_sword() -> void:
	sword = (load(SWORD_PATH) as PackedScene).instantiate()
	# the scabbard comes out of the sword's scene: it stays on the back
	var scab := sword.find_child("Scabbard", true, false) as Node3D
	if scab:
		scab.get_parent().remove_child(scab)
		scab.transform = Transform3D.IDENTITY
		scabbard = scab
	# keep the KayKit blade's own painted texture; the takouba built here
	# takes the toon steel / brass / leather materials
	if not SWORD_PATH.contains("third_party"):
		for mi in sword.find_children("*", "MeshInstance3D", true, false):
			_assign(mi as MeshInstance3D)
		if scabbard:
			for mi in [scabbard] + scabbard.find_children("*", "MeshInstance3D", true, false):
				if mi is MeshInstance3D:
					_assign(mi as MeshInstance3D)
	_sword_back = _attach("UpperChest")
	_sword_hand = _attach("RightHand")
	var desired := Transform3D(Basis(Vector3.BACK, PI - BACK_ANGLE), BACK_GRIP)
	var chest_rest := _model_xform(skel) * skel.get_bone_global_rest(skel.find_bone("UpperChest"))
	BACK_SWORD = chest_rest.affine_inverse() * desired
	_sword_back.add_child(sword)
	sword.transform = BACK_SWORD
	if scabbard:
		# hangs where the sheathed blade sits (the blade inside it)
		_sword_back.add_child(scabbard)
		scabbard.transform = BACK_SWORD


func _model_xform(n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


func _build_scarf() -> void:
	var head := _attach("Head")
	var anchor := Node3D.new()
	head.add_child(anchor)
	anchor.position = Vector3(0, 0.08, -0.12)
	scarf = HawliScarf.new()
	scarf.segments = 10
	scarf.seg_len = 0.09
	scarf.width = 0.12
	scarf.head_node = head
	scarf.head_radius = 0.15
	scarf.daraa_rx = 0.26
	scarf.daraa_rz = 0.18
	scarf.daraa_cz = 0.0
	scarf.shoulder_y = 1.2
	scarf.color = HAWLI
	scarf.anchor = anchor
	scarf.body_root = self
	add_child(scarf)
	var rib := _mats[1].duplicate() as ShaderMaterial
	rib.next_pass = null
	# the cloth material reads vertex colours as LINEAR: convert, or the
	# indigo tail renders washed-out lavender next to the wrap
	scarf.set_cloth(rib, HAWLI.srgb_to_linear(), HAWLI_TRIM.srgb_to_linear())


func _build_dust() -> void:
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
	quad.size = Vector2(0.42, 0.42)
	quad.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.85))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	for i in 4:
		var p := CPUParticles3D.new()
		p.top_level = true
		p.mesh = quad
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.amount = 16
		p.lifetime = 1.1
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


func _build_trail() -> void:
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 50.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_trail.material_override = m
	add_child(_trail)


func _build_surf_ik() -> void:
	_foot_l = Node3D.new()
	_foot_r = Node3D.new()
	_knee_l = Node3D.new()
	_knee_r = Node3D.new()
	for n in [_foot_l, _foot_r, _knee_l, _knee_r]:
		add_child(n)
	_balance = BoyBalance.new()
	skel.add_child(_balance)
	# foot planting on slopes runs before the leg IK (it sets the targets)
	_plant = BoyFootPlant.new()
	_plant.model = self
	_plant.targets = [_foot_l, _foot_r]
	_plant.poles = [_knee_l, _knee_r]
	_plant.stepped.connect(_on_step)
	skel.add_child(_plant)
	_plant.active = false
	# the body's weight on foot: lean, heel-strike compression, gaze, breath
	weight = BoyWeight.new()
	weight.model = self
	skel.add_child(weight)
	_ik = BoyLimbIK.new()
	skel.add_child(_ik)
	_ik.set_setting_count(2)
	var sides := [["Left", _foot_l, _knee_l], ["Right", _foot_r, _knee_r]]
	for i in 2:
		var s: String = sides[i][0]
		_ik.set_root_bone_name(i, s + "UpperLeg")
		_ik.set_middle_bone_name(i, s + "LowerLeg")
		_ik.set_end_bone_name(i, s + "Foot")
		_ik.set_target_node(i, _ik.get_path_to(sides[i][1]))
		_ik.set_pole_node(i, _ik.get_path_to(sides[i][2]))
	_ik.active = false
	# the feet get their own angle back after the leg IK (soles on the sand)
	foot_keep = BoyFootKeep.new()
	foot_keep.plant = _plant
	foot_keep.model = self
	skel.add_child(foot_keep)
	foot_keep.active = false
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


func attack_trail(on: bool) -> void:
	_trail_on = on


## Hit frame of a clip: where the blade (its point at 70 % of the length)
## moves fastest while it is in front of the body, argmax over the clip of
##   |v_blade| * max(0, cos(bearing))
## sampled at 48 frames on the retargeted skeleton (the fastest-hand frame
## used before could fall on a follow-through behind the shoulder).
## Cached with the cut's bearing off the facing (rad, + = right; the model
## faces -Z): a right-handed diagonal chop lands ~45 deg front-right, so the
## attack faces left of the target by that much and the cut line crosses it
## (player._tick_attack), as a swordsman aims the cut, not the nose.
func impact_of(clip: String) -> float:
	if not _impact_cache.has(clip):
		_measure_cut(clip)
	return _impact_cache.get(clip, 0.45)


func impact_bearing(clip: String) -> float:
	if not _bearing_cache.has(clip):
		_measure_cut(clip)
	return _bearing_cache.get(clip, 0.0)


static var _bearing_cache := {}


func _measure_cut(clip: String) -> void:
	var a := anim.get_animation(clip) if anim else null
	if a == null or blade == null:
		return
	var prev_clip := anim.current_animation
	var prev_t := anim.current_animation_position
	var mx := _model_xform(skel)
	var hb := skel.find_bone("RightHand")
	var point := blade.base_local.lerp(blade.tip_local, 0.7)
	var n := 48
	var best := -1.0
	var best_f := 0.45
	var best_b := 0.0
	var last := Vector3.ZERO
	anim.play(clip, 0.0)
	for i in n + 1:
		anim.seek(a.length * float(i) / n, true)
		var p := mx * skel.get_bone_global_pose(hb) * HAND_SWORD * point
		if i > 0:
			var f := (float(i) - 0.5) / n
			var mid := (p + last) * 0.5
			var ang := atan2(mid.x, -mid.z)
			var sc := p.distance_to(last) * maxf(0.0, cos(ang))
			if f > 0.12 and f < 0.88 and sc > best:
				best = sc
				best_f = f
				best_b = ang
		last = p
	_impact_cache[clip] = best_f
	_bearing_cache[clip] = best_b
	if prev_clip != "":
		anim.play(prev_clip, 0.0)
		anim.seek(prev_t, true)


## The clip a light combo step or the heavy plays (for impact_bearing).
func attack_clip(heavy: bool, combo: int) -> String:
	return HEAVY_CLIP if heavy else ATTACK_CLIPS[posmod(combo, ATTACK_CLIPS.size())]


# --- Animation --------------------------------------------------------------------

func animate(delta: float, info: Dictionary) -> void:
	_t += delta
	var state: String = info.get("state", "MOVE")
	var move: float = info.get("move", 0.0)
	var t: float = info.get("t", 0.0)
	var sprinting: bool = info.get("sprinting", false)
	var vel: Vector3 = info.get("vel", Vector3.ZERO)
	_emote_t = maxf(0.0, _emote_t - delta)
	_set_surfing(state == "SURF" or (state == "AIR" and info.get("on_board", false)))
	_watch_reactions()
	var entered := state != _anim_state
	var prev := _anim_state
	_anim_state = state
	var combo: int = info.get("combo", 0)
	_react_t = maxf(0.0, _react_t - delta)
	# the legs face ahead unless a directional gait warps them (_gait)
	if orient:
		orient.delta = 0.0
		gait_dir = 0
	if clip_override != "":
		# a clip played directly (reels, cutscenes): the body layers still run
		if clip_time >= 0.0:
			_scrub(clip_override, clip_time, 0.1)
		else:
			_play(clip_override, 0.2, clip_speed_scale)
	elif surfing:
		# a crouched stance: the soft-landing pose held at its deepest point
		_scrub("LandSoft", 0.3 * anim.get_animation("LandSoft").length)
	elif _react_t > 0.0 and (state in ["GUARD", "MOVE"] or (state == "HITSTUN" and _react_clip == "Parried")):
		_play(_react_clip, 0.06, 2.4 if _react_clip == "Parried" else 1.25)
	else:
		match state:
			"ATTACK", "HEAVY":
				var clip := HEAVY_CLIP if state == "HEAVY" else ATTACK_CLIPS[posmod(combo, ATTACK_CLIPS.size())]
				var length := anim.get_animation(clip).length
				var w: float = info.get("windup_frac", 0.25)
				var a: float = info.get("active_frac", 0.45)
				var imp := impact_of(clip)
				var at: float
				if t < w:
					at = (t / maxf(w, 0.01)) * imp
				elif t < a:
					at = imp + (t - w) / maxf(a - w, 0.01) * 0.08
				else:
					# the follow-through plays out, then its last pose is held
					var hf: float = info.get("hold_frac", 0.0)
					at = imp + 0.08 + clampf((t - a) / maxf(1.0 - a - hf, 0.01), 0.0, 1.0) * (0.95 - imp - 0.08)
				_scrub(clip, at * length)
				attack_trail(t > w * 0.6 and t < a + 0.1)
			"HEAVY_CHARGE":
				var cl := anim.get_animation(CHARGE_CLIP).length
				_scrub(CHARGE_CLIP, minf(cl * 0.95, (_t - _charge_start(entered)) * 1.0))
			"GUARD", "DEFENSE":
				_play("Guarding", 0.08)
			"DODGE", "MOBILITY":
				if entered:
					anim_name = ""
				_play("Roll", 0.05, anim.get_animation("Roll").length * 0.95 / ROLL_TIME)
			"HITSTUN":
				if entered:
					_hit_flip = not _hit_flip
					anim_name = ""
				_play("Hurt1" if _hit_flip else "Hurt2", 0.04, 1.3)
			"SIGN":
				# the off hand comes up and throws the sign forward
				var sl := anim.get_animation("ThrowL").length
				_scrub("ThrowL", clampf(t, 0.0, 1.0) * sl * 0.9)
			"DEAD":
				_play("Die1", 0.1)
			"REST":
				_play("InjuredIdle", 0.4)
			"DRINK":
				_play("UsePotion", 0.2, 0.7)
			"AIR", "GLIDE":
				_fall_v = minf(_fall_v, vel.y)
				if entered and prev in ["MOVE", "DODGE"] and info.get("rising", false):
					anim_name = ""
					_play("Jump", 0.05, 1.2)
				elif anim_name != "Jump" or not anim.is_playing():
					_play("HeavyFalling" if armed else "LightFalling", 0.2)
			"CLIMB":
				_play("Ladder_Climbing02", 0.15, clampf(absf(t) * 0.7, 0.0, 1.4))
			"MANTLE":
				_play("LadderTop_dismount", 0.08, 1.5)
			_:
				if entered and prev in ["AIR", "GLIDE", "SURF"]:
					_land_t = 0.35
					_land_clip = "LandHard" if _fall_v < -9.0 else "LandSoft"
					_fall_v = 0.0
					anim_name = ""
				_land_t = maxf(0.0, _land_t - delta)
				if _land_t > 0.0 and move < 0.5:
					_play(_land_clip, 0.04, 1.4)
				elif move < 0.06:
					_play("HeavyIdle" if armed else "LightIdle", 0.25)
					_set_stride(1.0, vel)
				else:
					_gait(Vector2(vel.x, vel.z).length(), sprinting, vel)
	if not state in ["ATTACK", "HEAVY"]:
		attack_trail(false)
	if swing:
		swing.strength = lerpf(swing.strength, 1.0 if state in ["ATTACK", "HEAVY"] else 0.0, 1.0 - exp(-8.0 * delta))
	# grounded: plant the feet on the sand (slopes, dune crests); the same
	# two-bone IK carries the feet on the board while surfing
	var grounded := foot_plant and not surfing and state in ["MOVE", "ATTACK", "HEAVY", "GUARD", "HITSTUN", "CAST", "DEFENSE", "HEAVY_CHARGE"]
	if off_ik:
		var ow := _off_hand_want(state, Vector2(vel.x, vel.z).length())
		# grips fast (0.08 s) and lets go a touch faster
		_set_off_hand(lerpf(off_weight, ow, 1.0 - exp(-delta / (0.08 if ow > off_weight else 0.05))))
	if weight:
		weight.active = not surfing
		var ws: float = WEIGHT_BY_STATE.get(state, 0.0)
		weight.strength = lerpf(weight.strength, ws, 1.0 - exp(-6.0 * delta))
		weight.look_target = info.get("look_at", look_target)
		weight.idle = state == "MOVE" and move < 0.06 and _land_t <= 0.0
		weight.alert = armed
	if _plant:
		# planting off (a roll, the air, the board): the old locks are stale
		if _plant.active and not grounded:
			_plant.reset_contacts()
		_plant.active = grounded
		_plant.lock_feet = state in LOCK_STATES
		_plant.upright_knee = _upright_knee(state, Vector2(vel.x, vel.z).length())
		_ik.active = surfing or grounded
		foot_keep.active = grounded
	if surfing:
		_surf_pose(delta, info)
	elif not _streak_pts.is_empty():
		_tick_streak(delta, 0.0)      # off the board: the light fades out
	_update_trail()
	_flash = maxf(0.0, _flash - delta * 6.0)
	for m in _mats:
		m.set_shader_parameter("flash", _flash * 0.9)
		m.set_shader_parameter("flash_color", _flash_color)


var _charge_t0 := 0.0


func _charge_start(entered: bool) -> float:
	if entered:
		_charge_t0 = _t
	return _charge_t0


## Parries and blocks register in the player's stats; play the reaction.
func _watch_reactions() -> void:
	var body := get_parent()
	if body == null or not ("stats" in body):
		return
	var st: Dictionary = body.stats
	for key in ["parries", "blocks", "wall_bounces"]:
		var v := int(st.get(key, 0))
		if _last_stats.has(key) and v > int(_last_stats[key]):
			# a blade rebounding off a wall plays the being-deflected recoil
			_react_clip = {"parries": "GuardParry", "blocks": BLOCKED_CLIP, "wall_bounces": "Parried"}[key]
			_react_t = 0.45
			anim_name = ""
		_last_stats[key] = v


func _update_trail() -> void:
	# sample the blade (grip to tip) while the trail is on; between frames the
	# blade swings around the hand, so fill the gap with slerped substeps
	# (a straight lerp between two 30 fps samples reads as a flat card)
	const LIFE := 0.2
	if _trail_on and sword.is_inside_tree():
		var base := sword.global_transform * Vector3(0, 0.36, 0)
		var tip := sword.global_transform * Vector3(0, 1.3, 0)
		_trail_pts.append([base, tip, _t])
	while not _trail_pts.is_empty() and _t - float(_trail_pts[0][2]) > LIFE:
		_trail_pts.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _trail_pts.size()
	for i in n - 1:
		var p0: Array = _trail_pts[i]
		var p1: Array = _trail_pts[i + 1]
		var d0: Vector3 = p0[1] - p0[0]
		var d1: Vector3 = p1[1] - p1[0]
		var sub := 6 if i < n - 2 else 7
		for k in sub:
			var s := float(k) / 6.0
			var b: Vector3 = (p0[0] as Vector3).lerp(p1[0], s)
			var d := d0.slerp(d1, s) if d0.cross(d1).length() > 1e-5 else d0.lerp(d1, s)
			var tt := lerpf(float(p0[2]), float(p1[2]), s)
			var age := clampf((_t - tt) / LIFE, 0.0, 1.0)
			var a := (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.15, 1.0 - age)
			_trail_mesh.surface_set_color(Color(1.0, 0.86, 0.62, 0.0))
			_trail_mesh.surface_add_vertex(b + d * 0.25)
			_trail_mesh.surface_set_color(Color(1.0, 0.95, 0.85, a * 0.9))
			_trail_mesh.surface_add_vertex(b + d * (1.0 + 0.04 * (1.0 - age)))
	_trail_mesh.surface_end()


# --- Light streak behind the board at speed -------------------------------------
# A long ribbon of the blade's light laid along the path (light painting):
# soft cyan edges, a white-hot core, ~1 s of path so at 12 m/s it trails
# ~12 m; it only appears above ~6 m/s and grows with speed.
const STREAK_LIFE := 0.7
const STREAK_STEP := 0.12
var _streak_mesh := ImmediateMesh.new()
var _streak: MeshInstance3D
var _streak_pts: Array = []     # [pos, side, born, strength]
var _streak_t := 0.0


func _build_streak() -> void:
	_streak = MeshInstance3D.new()
	_streak.mesh = _streak_mesh
	_streak.top_level = true
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streak.extra_cull_margin = 200.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	# the trail runs back toward the chase camera: fade it out close to the
	# lens or a carve swings it past the camera as a screen-wide beam
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 1.5
	m.distance_fade_max_distance = 4.5
	_streak.material_override = m
	add_child(_streak)


var _boost_k := 0.0


## The boost lights the blade: a flash, then a hot glow and a full streak.
func boost_burst() -> void:
	_boost_k = 1.0


func _tick_streak(delta: float, speed: float) -> void:
	if _streak == null:
		_build_streak()
	_streak_t += delta
	var bst := 0.0
	var body := get_parent()
	if body is Player and (body as Player).surf.boosting():
		bst = 1.0
	_boost_k = lerpf(_boost_k, bst, 1.0 - exp(-6.0 * delta))
	var k := maxf(smoothstep(6.0, 13.0, speed), _boost_k) if surfing else 0.0
	if k > 0.01 and sword.is_inside_tree():
		# the board's rear: the guard end of the blade, at blade height
		var at := sword.global_transform * Vector3(0, 0.45, 0)
		var side := global_basis.x.normalized()
		if _streak_pts.is_empty() or (_streak_pts[_streak_pts.size() - 1][0] as Vector3).distance_to(at) > STREAK_STEP:
			_streak_pts.append([at, side, _streak_t, k])
		else:
			_streak_pts[_streak_pts.size() - 1][0] = at   # the head follows the blade
	while not _streak_pts.is_empty() and _streak_t - float(_streak_pts[0][2]) > STREAK_LIFE:
		_streak_pts.pop_front()
	_streak_mesh.clear_surfaces()
	var n := _streak_pts.size()
	if n < 2:
		return
	_streak_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in n:
		var p: Array = _streak_pts[i]
		var age := (_streak_t - float(p[2])) / STREAK_LIFE
		var head := clampf(float(n - 1 - i) / 2.0, 0.0, 1.0)
		var tail := 1.0 - age
		var a := float(p[3]) * tail * tail * maxf(head, 0.35)
		var w := 0.05 + 0.22 * (1.0 - tail * 0.5)        # spreads and softens as it ages
		var c := 0.022 * tail + 0.006
		var pos: Vector3 = p[0]
		var sd: Vector3 = p[1]
		rows.append([pos - sd * w, pos - sd * c, pos + sd * c, pos + sd * w, a])
	# the streak is the blade's light: same blackbody colour
	var glow := blade_col
	var core := Color.WHITE.lerp(blade_col, 0.2)
	for i in n - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		# columns: edge(0) -> core(1) -> core(2) -> edge(3)
		var cols := [Color(glow, 0.0), Color(core, 1.0), Color(core, 1.0), Color(glow, 0.0)]
		for j in 3:
			var ca0: Color = cols[j]
			var cb0: Color = cols[j + 1]
			var a0: float = r0[4]
			var a1: float = r1[4]
			var mid := 0.55 if j != 1 else 1.0
			var q := [[r0[j], ca0, a0], [r1[j], ca0, a1], [r1[j + 1], cb0, a1], [r0[j], ca0, a0], [r1[j + 1], cb0, a1], [r0[j + 1], cb0, a0]]
			for e in q:
				var cc: Color = e[1]
				_streak_mesh.surface_set_color(Color(cc.r, cc.g, cc.b, cc.a * float(e[2]) * mid))
				_streak_mesh.surface_add_vertex(e[0])
	_streak_mesh.surface_end()


# --- The takouba's light while it carries the boy -----------------------------
# Owner: "the boy shouldn't be glowing, just the sword", with light like the
# reference clip (red through skin, then a white-blue burst with rainbow
# diffraction spokes). The blade is a hot body: its colour is a blackbody
# temperature (Blackbody.color, Planck x CIE), its brightness rises steeply
# with temperature (Stefan-Boltzmann, compressed for the screen). Cruising it
# sits at 6500 K (white) rising to 10000 K with speed. A boost first drops it
# to an ember (1500 K, the red of the clip) and heats it toward 16000 K
# (blue-white) with a first-order lag (tau 0.18 s), so it passes red ->
# orange -> white -> blue in ~0.5 s; afterwards it cools back by Newton's
# law (tau 0.6 s). The light falls on the sand and the world but not on the
# boy (his meshes sit on BOY_LAYER, outside the light's cull mask); the lens
# flare is sword_flare.gdshader (crossed diffraction grating).

const BOY_LAYER := 1 << 11       # render layer 12: the boy, unlit by the blade
const T_CRUISE := 6500.0
const T_FAST := 10000.0
const T_EMBER := 1500.0
const T_BOOST := 16000.0
const TAU_HEAT := 0.18
const TAU_COOL := 0.6
var _glow_light: OmniLight3D
var _glow_motes: GPUParticles3D
var _mote_mat: StandardMaterial3D
var _glow_mats := {}       # MeshInstance3D -> Array[Material] (emissive copies; null = no glow)
var _glow_base := {}       # MeshInstance3D -> Array[Material] (its own materials, restored)
var _glow_t := 0.0
var _flare: SwordFlare
var blade_temp := T_CRUISE
var blade_bright := 0.0
var blade_col := Color(0.8, 0.88, 1.0)
var _was_boosting := false


func _build_glow() -> void:
	for mi in sword.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var arr: Array = []
		var base: Array = []
		for si in m.mesh.get_surface_count():
			var src := m.get_active_material(si)
			base.append(m.get_surface_override_material(si))
			# only the steel glows (the brass hilt and leather grip do not)
			var sname := m.mesh.surface_get_material(si).resource_name if m.mesh.surface_get_material(si) else ""
			if sname != "" and not sname.begins_with("metal_steel") and not SWORD_PATH.contains("third_party"):
				arr.append(null)
				continue
			var g: StandardMaterial3D = (src.duplicate() as StandardMaterial3D) if src is StandardMaterial3D else StandardMaterial3D.new()
			g.emission_enabled = true
			g.emission = Color.WHITE
			g.emission_energy_multiplier = 2.0
			arr.append(g)
		_glow_mats[m] = arr
		_glow_base[m] = base
	_glow_light = OmniLight3D.new()
	_glow_light.omni_range = 6.0
	_glow_light.omni_attenuation = 2.0      # inverse-square falloff
	_glow_light.light_energy = 0.0
	_glow_light.shadow_enabled = false
	_glow_light.light_cull_mask = 1          # the world, not the boy
	_glow_light.position = Vector3(0, 0.75, 0)
	sword.add_child(_glow_light)
	_glow_motes = GPUParticles3D.new()
	_glow_motes.amount = 40
	_glow_motes.lifetime = 0.7
	_glow_motes.local_coords = false
	_glow_motes.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.04, 0.6, 0.04)
	pm.emission_shape_offset = Vector3(0, 0.7, 0)
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, -1.2, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	_glow_motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	# a soft round glint: untextured quads drifted past the camera as big
	# flat white squares
	var mg := Gradient.new()
	mg.set_color(0, Color(1, 1, 1, 1))
	mg.add_point(0.35, Color(1, 1, 1, 0.5))
	mg.set_color(mg.get_point_count() - 1, Color(1, 1, 1, 0))
	var mt := GradientTexture2D.new()
	mt.gradient = mg
	mt.fill = GradientTexture2D.FILL_RADIAL
	mt.fill_from = Vector2(0.5, 0.5)
	mt.fill_to = Vector2(0.5, 0.0)
	mt.width = 32
	mt.height = 32
	mm.albedo_texture = mt
	mm.proximity_fade_enabled = true
	mm.proximity_fade_distance = 0.4
	q.material = mm
	_mote_mat = mm
	_glow_motes.draw_pass_1 = q
	_glow_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sword.add_child(_glow_motes)
	_flare = SwordFlare.new()
	add_child(_flare)


## The boy's own meshes leave render layer 1 for BOY_LAYER so the blade's
## light (cull mask 1) does not light him; every camera still draws him.
func _mark_boy_layer() -> void:
	for gi in find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g == _streak or g == _trail or sword.is_ancestor_of(g) or g is CPUParticles3D or g is GPUParticles3D:
			continue
		g.layers = (g.layers & ~1) | BOY_LAYER


func _set_glow(on: bool) -> void:
	if _glow_light == null:
		_build_glow()
		_mark_boy_layer()
	for m in _glow_mats:
		var arr: Array = _glow_mats[m]
		var base: Array = _glow_base.get(m, [])
		for si in arr.size():
			var keep: Material = base[si] if si < base.size() else null
			(m as MeshInstance3D).set_surface_override_material(si, arr[si] if (on and arr[si] != null) else keep)
	_glow_motes.emitting = on
	if not on:
		_glow_light.light_energy = 0.0
		blade_bright = 0.0
		_flare.brightness = 0.0


## Blade temperature (K) one step on: heat toward the target with TAU_HEAT,
## cool with TAU_COOL; a fresh boost starts from an ember.
static func blade_temp_step(t: float, target: float, dt: float) -> float:
	var tau := TAU_HEAT if target > t else TAU_COOL
	return target + (t - target) * exp(-dt / tau)


func _tick_glow(delta: float, speed: float) -> void:
	if _glow_light == null or not surfing:
		return
	_glow_t += delta
	var boosting := false
	var body := get_parent()
	if body is Player:
		boosting = (body as Player).surf.boosting()
	if boosting and not _was_boosting:
		blade_temp = T_EMBER
	_was_boosting = boosting
	var spd_k := smoothstep(4.0, 30.0, speed)
	var target := T_BOOST if boosting else lerpf(T_CRUISE, T_FAST, spd_k)
	blade_temp = blade_temp_step(blade_temp, target, delta)
	var c := Blackbody.color(blade_temp)
	blade_col = c
	# brightness ~ (T/T0)^1.6: steep like Stefan-Boltzmann's T^4, compressed
	var b := pow(blade_temp / T_CRUISE, 1.6) * (0.92 + 0.08 * sin(_glow_t * 5.0))
	blade_bright = b
	_glow_light.light_color = c
	_glow_light.light_energy = 1.1 * b * (0.6 + 0.4 * spd_k)
	_mote_mat.albedo_color = c
	for m in _glow_mats:
		for g in _glow_mats[m]:
			if g == null:
				continue
			(g as StandardMaterial3D).emission = c
			(g as StandardMaterial3D).emission_energy_multiplier = 1.4 * b
	# the lens flare: faint while cruising, full during the boost
	_flare.source = sword.global_transform * Vector3(0, 0.75, 0)
	_flare.blade_axis = sword.global_basis.y
	_flare.blade_normal = sword.global_basis.z
	_flare.temperature = blade_temp
	_flare.brightness = clampf(smoothstep(6.0, 20.0, speed) * 0.15 + (b - 1.0) * 0.25, 0.0, 0.9)


func _set_surfing(on: bool) -> void:
	if on == surfing:
		return
	surfing = on
	_v_prev = Vector3.INF
	_acc = Vector3.ZERO
	_fa = 0.0
	_fa_v = 0.0
	_fa_goal = 0.0
	_bank = 0.0
	_bank_v = 0.0
	_knee = surf_crouch
	_knee_v = 0.0
	_afwd_lp = 0.0
	_set_glow(on)
	_ik.active = on
	_balance.active = on
	if sword.get_parent():
		sword.get_parent().remove_child(sword)
	if on:
		add_child(sword)
		sword.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), BOARD_AT)
	else:
		rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var a := armed
		armed = not a
		set_armed(a, true)


func _surf_pose(delta: float, _info: Dictionary) -> void:
	var body := get_parent() as Node3D
	var v := Vector3.ZERO
	if body is CharacterBody3D:
		v = (body as CharacterBody3D).velocity
	if _v_prev == Vector3.INF or delta <= 0.0:
		_v_prev = v
	var a_raw := (v - _v_prev) / maxf(delta, 0.0001)
	_v_prev = v
	# measured acceleration, low-passed (~10 Hz: the terrain and the hover
	# substeps make the raw derivative noisy)
	_acc = _acc.lerp(a_raw.limit_length(60.0), 1.0 - exp(-10.0 * delta))
	var load := clampf((_acc.y + RIDER_G) / RIDER_G, 0.0, 3.5)
	var a_loc := global_basis.orthonormalized().inverse() * _acc
	var a_fwd := -a_loc.z          # models face -Z
	var a_right := a_loc.x
	var air := load < 0.5
	var g_eff := RIDER_G * maxf(load, 0.6)
	# 70% of the physical lean, capped: at gameplay camera height a full
	# 1.1 g carve angle (48 deg) read as falling over
	var bank_goal := 0.0 if air else clampf(atan2(a_right, g_eff) * 0.7, -0.56, 0.56)
	var fa_goal := 0.0 if air else clampf(atan2(a_fwd, g_eff) * 0.85, -0.4, 0.4)
	fa_goal -= 0.22 * surf_brake    # brake: sit back on the tail
	_fa_goal = lerpf(_fa_goal, fa_goal, 1.0 - exp(-delta / FA_REACT))
	# inertia acts on CHANGES of acceleration (high-pass, ~0.3 s): the snap
	# back on a kick, without cancelling the steady lean into a long push
	_afwd_lp = lerpf(_afwd_lp, a_fwd, 1.0 - exp(-delta / 0.3))
	var a_kick := a_fwd - _afwd_lp
	var knee_goal := clampf(surf_crouch, 0.0, 1.0) + (0.2 if air else 0.0)
	var n := 3
	var h := delta / n
	for i in n:
		var fa_acc := FA_W * FA_W * (_fa_goal - _fa) - 2.0 * FA_Z * FA_W * _fa_v - (0.0 if air else FA_PASSIVE * a_kick / RIDER_L)
		_fa_v += fa_acc * h
		_fa += _fa_v * h
		var b_acc := BANK_W * BANK_W * (bank_goal - _bank) - 2.0 * BANK_Z * BANK_W * _bank_v
		_bank_v += b_acc * h
		_bank += _bank_v * h
		# the load itself presses the knees (landings, crest compressions)
		var k_acc := KNEE_W * KNEE_W * (knee_goal - _knee) - 2.0 * KNEE_Z * KNEE_W * _knee_v + maxf(0.0, load - 1.0) * 2.2
		_knee_v += k_acc * h
		_knee += _knee_v * h
	_fa = clampf(_fa, -0.5, 0.5)
	_bank = clampf(_bank, -0.62, 0.62)
	_knee = clampf(_knee, 0.0, 1.0)
	var drop := 0.06 + _knee * 0.13
	var stance := Basis(Vector3.UP, -PI * 0.5)
	# whole body pivots about the feet: bank about the board (travel) axis,
	# fore-aft about the lateral axis; the trunk adds more on top (BoyBalance)
	var tilt := Basis(Vector3(0, 0, 1), -_bank) * Basis(Vector3.RIGHT, -_fa * 0.5)
	# +5 cm: the feet now stand ON the blade instead of 3 cm into it
	rig.transform = Transform3D(tilt * stance * Basis(Vector3.UP, PI), Vector3(0, 0.1 - drop, 0))
	# board directions in skeleton space for the upper-body layer
	var sk_inv := skel.global_basis.orthonormalized().inverse()
	_balance.nose = (sk_inv * -global_basis.z.normalized()).normalized()
	_balance.lean = _bank
	_balance.crouch = _knee
	_balance.brake = surf_brake
	_balance.pitch = _fa * 0.4
	_balance.flail_fa = clampf((_fa_goal - _fa) * 3.0, -1.0, 1.0)
	_balance.flail_bank = clampf(_bank_v * 0.12, -1.0, 1.0)
	# the board's attitude relative to the model (slope pitch/roll from the
	# sand or its flight), plus its edge roll in the carve; the feet stand on
	# it wherever it points
	var rel := global_basis.orthonormalized().inverse() * board_world if has_board else Basis.IDENTITY
	var edge_b := rel * Basis(Vector3(0, 0, 1), -_bank * 0.7)
	var centre := Vector3(0, BOARD_AT.y, 0)
	_foot_l.position = centre + edge_b * Vector3(FOOT_X, FOOT_Y - BOARD_AT.y, -STANCE)
	_foot_r.position = centre + edge_b * Vector3(FOOT_X, FOOT_Y - BOARD_AT.y, STANCE)
	_knee_l.position = centre + rel * Vector3(0.7, 0.5, -STANCE * 1.3)
	_knee_r.position = centre + rel * Vector3(0.7, 0.5, STANCE * 1.3)
	sword.transform = Transform3D(edge_b * Basis(Vector3.RIGHT, -_fa * 0.15) * Basis(Vector3.RIGHT, -PI / 2),
		centre + edge_b * Vector3(0, 0, BOARD_AT.z))
	var hb := skel.find_bone("Head")
	var head_m := to_local(skel.to_global(skel.get_bone_global_pose(hb).origin)) if hb >= 0 else Vector3.ZERO
	rider_debug = {"head_fwd": -head_m.z, "a_fwd": a_fwd, "a_right": a_right, "load": load, "fa": _fa, "fa_goal": _fa_goal, "bank": _bank, "knee": _knee}
	_tick_glow(delta, Vector3(v.x, 0, v.z).length())
	_tick_streak(delta, Vector3(v.x, 0, v.z).length())


# --- Gait: speed matching + stride warping ----------------------------------
# The feet only stay put if the clip's own ground speed matches the body's.
# Each gait clip's natural speed is measured from its planted foot (median
# backward speed of a foot on the ground in model space). The play rate takes
# up the difference within limits that still read naturally; the rest is
# stride warping (UE5 Animation Warping): the feet are spread along the
# velocity about the hips by r = v / (v_clip * rate), and BoyFootPlant pins
# them where they land.
## [clip family, play-rate min, max]; walk -> run switch, sprint by input.
const WALK_MAX := 1.45
const RATE_WALK := Vector2(0.75, 1.8)
const RATE_RUN := Vector2(0.62, 1.3)
const STRIDE_RANGE := Vector2(0.55, 1.4)
static var _speed_cache := {}
var gait_rate := 1.0
var gait_stride := 1.0


## Natural ground speed of a looping gait clip (m/s at play rate 1).
func clip_speed(clip: String) -> float:
	if _speed_cache.has(clip):
		return _speed_cache[clip]
	var a := anim.get_animation(clip) if anim else null
	if a == null:
		return 1.0
	var prev_clip := anim.current_animation
	var prev_t := anim.current_animation_position
	var mx := _model_xform(skel)
	var ids := [skel.find_bone("LeftFoot"), skel.find_bone("RightFoot")]
	var n := 96
	var vs: Array[float] = []
	var last := [Vector3.ZERO, Vector3.ZERO]
	anim.play(clip, 0.0)
	for i in n + 1:
		anim.seek(a.length * float(i) / n, true)
		for f in 2:
			var p := mx * skel.get_bone_global_pose(ids[f]).origin
			if i > 0 and p.y - BoyFootPlant.ANKLE_H < 0.02 and last[f].y - BoyFootPlant.ANKLE_H < 0.02:
				vs.append(Vector2(p.x - last[f].x, p.z - last[f].z).length() * n / a.length)
			last[f] = p
	vs.sort()
	var v := vs[vs.size() / 2] if vs.size() > 4 else 1.0
	_speed_cache[clip] = v
	if prev_clip != "":
		anim.play(prev_clip, 0.0)
		anim.seek(prev_t, true)
	return v


## Directional gaits: the travel direction relative to where he faces picks
## the nearest clip direction (forward, side step right / left, the forward
## walk played backward); BoyOrientWarp turns the legs by what is left.
## Quadrants switch with HYST of hysteresis so he does not dither.
const DIR_HYST := deg_to_rad(10.0)
var gait_dir := 0           # 0 fwd, 1 right, -1 left, 2 back
var gait_delta := 0.0


func _gait_dir(theta: float) -> int:
	var centres := {0: 0.0, 1: PI * 0.5, -1: -PI * 0.5, 2: PI}
	var keep := absf(angle_difference(theta, centres[gait_dir])) <= PI * 0.25 + DIR_HYST
	if keep:
		return gait_dir
	var best := 0
	var bd := INF
	for k in centres:
		var d := absf(angle_difference(theta, centres[k]))
		if d < bd:
			bd = d
			best = k
	return best


func _gait(speed: float, sprinting: bool, vel: Vector3) -> void:
	var clip: String
	var lim: Vector2
	# travel relative to facing: 0 ahead, + to his right
	var fwd := Combat.flat(-global_basis.z).normalized()
	var flat := Vector3(vel.x, 0, vel.z)
	var theta := 0.0
	if flat.length() > 0.05:
		theta = fwd.signed_angle_to(flat.normalized(), Vector3.DOWN)
	gait_dir = 0 if sprinting else _gait_dir(theta)
	var sign_ := 1.0
	if gait_dir == 1 or gait_dir == -1:
		clip = "HeavyStrafeR" if gait_dir == 1 else "HeavyStrafeL"
		# a side step is already wide: no stretching it (stride warping past
		# 1 splayed the leg out), and a measured cadence (owner: slower legs)
		lim = Vector2(RATE_WALK.x, 1.2)
	elif sprinting:
		clip = "Sprint"
		lim = RATE_RUN
	elif speed < WALK_MAX or gait_dir == 2:
		clip = "HeavyWalking" if armed else "LightWalking"
		lim = RATE_WALK if gait_dir == 0 else Vector2(RATE_WALK.x, 2.2)
	else:
		clip = "HeavyRunning" if armed else "LightRunning"
		lim = RATE_RUN
	if gait_dir == 2:
		sign_ = -1.0
	gait_delta = angle_difference({0: 0.0, 1: PI * 0.5, -1: -PI * 0.5, 2: PI}[gait_dir], theta)
	if orient:
		orient.delta = gait_delta
	var nat := clip_speed(clip)
	gait_rate = clampf(speed / maxf(nat, 0.05), lim.x, lim.y)
	_play(clip, 0.15 if speed >= WALK_MAX else 0.18, gait_rate * sign_)
	# in a fight (sword drawn, walking pace) the cadence stays slow and
	# heavy: the rate is held down and the steps lengthen a little instead
	if armed and speed < WALK_MAX and gait_dir != 1 and gait_dir != -1:
		gait_rate = minf(gait_rate, 1.05)
	var r := speed / maxf(nat * gait_rate, 0.05)
	if gait_dir == 1 or gait_dir == -1:
		r = minf(r, 1.0)
	_set_stride(r, vel)
	if not _real_steps():
		_footsteps(speed >= WALK_MAX)


func _set_stride(r: float, vel: Vector3) -> void:
	gait_stride = clampf(r, STRIDE_RANGE.x, STRIDE_RANGE.y)
	if _plant:
		_plant.stride = gait_stride
		var flat := Vector3(vel.x, 0, vel.z)
		_plant.stride_dir = flat.normalized() if flat.length() > 0.05 else Vector3.ZERO


## How much of BoyWeight each state takes (lean/compression/gaze/breath).
const WEIGHT_BY_STATE := {"MOVE": 1.0, "GUARD": 0.7, "DEFENSE": 0.7, "HEAVY_CHARGE": 0.6, "ATTACK": 0.35,
	"HEAVY": 0.35, "CAST": 0.5, "SIGN": 0.5, "HITSTUN": 0.5, "DODGE": 0.15, "REST": 0.8, "DRINK": 0.8}
## Knee bend wanted on the weight-bearing leg (BoyFootPlant stand tall),
## from normal human gait: ~5-10 deg standing, ~15-20 deg mid-stance in a
## walk, ~35-45 deg in a run. Sword drawn: a little readier. In a fight
## (attacks, guard, rolls...) 0: the clips' fighter crouch is right there.
func _upright_knee(state: String, speed: float) -> float:
	if state != "MOVE" or _land_t > 0.0:
		return 0.0
	var k: float
	if speed < 1.4:
		k = lerpf(8.0, 16.0, speed / 1.4)
	elif speed < 4.2:
		k = lerpf(16.0, 36.0, (speed - 1.4) / 2.8)
	else:
		k = lerpf(36.0, 42.0, clampf((speed - 4.2) / 2.5, 0.0, 1.0))
	return maxf(k, 20.0) if armed else k


## States in which planted feet are pinned (BoyFootPlant foot locking).
const LOCK_STATES: Array[String] = ["MOVE", "ATTACK", "HEAVY", "GUARD", "HEAVY_CHARGE", "CAST", "DEFENSE"]
var steps := 0


func _real_steps() -> bool:
	return foot_plant and _plant != null and _plant.active and _plant.lock_feet


## A heel strike from BoyFootPlant: the print goes where the foot actually
## landed, the dust and the thump scale with the speed he arrived at.
func _on_step(_side: int, at: Vector3, heading: Vector3, speed: float) -> void:
	if weight:
		weight.step(speed)
	var body := get_parent() as Node3D
	if body == null or not body.is_in_group("player") or surfing:
		return
	steps += 1
	var running := speed > 3.2
	if speed > 0.4:
		var sfx := get_tree().get_first_node_in_group("sand_fx")
		if sfx:
			sfx.footprint(at, heading, clampf(0.7 + speed * 0.12, 0.7, 1.35))
	if running:
		puff(at, 2)
	# a sand step: soft thump + crunch, louder and lower the harder he lands
	Juice.play("step%d" % (1 + steps % 3), at, lerpf(1.08, 0.9, clampf(speed / 6.0, 0.0, 1.0)), lerpf(-20.0, -9.0, clampf(speed / 6.0, 0.0, 1.0)))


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


## A clip change cuts straight to the new clip and BoyInertia carries the
## old pose's offset and velocity into it (halflife ~ 0.6 x the crossfade
## time it replaces): no floaty average of two clips.
func _play(clip: String, blend: float = 0.14, speed: float = 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if clip == anim_name and anim.is_playing():
		anim.speed_scale = speed
		return
	# a one-shot clip that has run out and is asked for again holds its last
	# frame: restarting it replayed it (a landing twice), and the frame in
	# between had nothing playing, so the mixer fell back to the rest pose
	if clip == anim_name and anim.get_animation(clip).loop_mode == Animation.LOOP_NONE:
		anim.play(clip, 0.0)
		anim.seek(anim.get_animation(clip).length, true)
		anim.speed_scale = 0.0
		return
	anim_name = clip
	if inertia and use_inertia:
		anim.play(clip, 0.0)
		inertia.transition(blend * 0.6)
	else:
		anim.play(clip, blend)
	anim.speed_scale = speed


func _scrub(clip: String, time: float, halflife: float = 0.07) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if clip != anim_name:
		anim_name = clip
		anim.play(clip, 0.0)
		if inertia and use_inertia:
			inertia.transition(halflife)
	anim.speed_scale = 0.0
	anim.seek(clampf(time, 0.0, anim.get_animation(clip).length - 0.01), true)
