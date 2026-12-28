class_name AglsMan
extends BoyModel
## The shooter's man: a Mauritanian man in a T-shirt, built by
## tools/vitruvian/ from VitruvianGodot (CC0 body/head, MIT code) and
## CharMorph-Vitruvian's CC0 morphs, retargeted to the humanoid profile on
## import (man_body.glb.import). He plays AGLS animation ONLY: idle, walk,
## run and sprint are AGLS's directional loops, jumps, falls and landings are
## ALS V4's in-air clips (agls_loco), and every action (climbing, cover,
## rifle, rolls, deaths) comes from the other AGLS sets as before.
##
## It keeps BoyModel's interface (clip_override / clip_time, the modifier
## slots the shooter brackets) so ShooterHero, Raider, AglsClimbing and
## AglsRifleLayer drive it unchanged. None of the boy's own clips, sword,
## scarf or procedural body layers (weight, balance, orient warp) are built:
## only the inertialization and the ground layer (foot planting + leg IK).

const DIR := "res://game/art/third_party/vitruvian/"
const BODY := DIR + "man_body.glb"
const HEAD := DIR + "man_head.glb"
const HAIR := DIR + "man_hair.glb"
const LOCO := "agls_loco/"
const IDLE := LOCO + "MM_Neutral_Stand_Idle_Loop"
## Directional loops (AGLS motion matching set): their own root travel gives
## each one's heading and natural speed (measured once, _measure).
const WALKS := ["F", "FL", "FR", "LL", "RR", "B", "BL", "BR"]
const SPRINT_CLIP := LOCO + "ALS_N_Sprint_F"
const SPRINT_SPEED := 6.4
const JUMPS := {"walk": [LOCO + "ALS_N_JumpWalk_LF", LOCO + "ALS_N_JumpWalk_RF"],
	"run": [LOCO + "ALS_N_JumpRun_LF", LOCO + "ALS_N_JumpRun_RF"]}
const JUMP_LOOP := LOCO + "ALS_N_JumpLoop"
const FALL_LOOP := LOCO + "ALS_N_FallLoop"
const LAND_LIGHT := LOCO + "ALS_N_Land_Light"
const LAND_HEAVY := LOCO + "ALS_N_Land_Heavy"
## Walk below this speed, run above (with hysteresis); m/s.
const RUN_AT := 2.6
const RUN_HYST := 0.25
const LOCO_DIR_HYST := 0.35

const IK_LAYER_BLEND := 0.2     # GraphBlendOptions, Locomotion_ControlIK
static var _SWAP_CUT := OS.get_cmdline_user_args().has("ikswap=cut")  # audit
static var _CRAWL_STRIDE := OS.get_cmdline_user_args().has("crawlstride=on")  # audit
var shirt_color := Color(0.86, 0.83, 0.76)
var pants_color := Color(0.16, 0.15, 0.14)
var head_rig: Node3D
## The IK correction layer (AglsContactIK): kept the last modifier.
var contact: AglsContactIK
## AGLS motion matching (starts, stops, pivots, turns in place, loops) for
## standing idle/walk/run; null if agls_mm isn't built.
var mm: AglsMotionMatching
## The body's lead/lag on the capsule from the clip's root motion (parent
## space). The owner adds it to model.position (ShooterHero, Raider); the
## model doesn't write its own position, because climbing reads it back.
var mm_offset := Vector3.ZERO
## UE Orientation Warping (AGLS's settings): the legs onto the travel line.
var warp: AglsOrientationWarp
## AGLS rewrite (spec phase 4): chooser + UE motion matching + blend stack
## for grounded locomotion. Set before build(); the old matcher (mm) is then
## not built.
var mm_v2 := false
var core: AglsAnimCore
## Blend-space output over the playing clip (AglsClimbing sets its sources).
var clip_mix: AglsClipMix
## Stride Warping (AGLS's blend-stack Stride Warping node).
var stride: AglsStrideWarp
## The short ledge jump's hand IK (AglsClimbing drives it).
var hands_ik: AglsHandsIK
## AGLS's crawl IK layer (ALS_IK_Control_Crawl: ALS_CrawlingFullBodyIK).
var crawl_ik: AglsCrawlIK
## AGLS's climbing feet (FootsIK_ClimbingMode).
var climb_feet: AglsClimbFeetIK
var climb_hands: AglsClimbHandsIK
## The traversal clips' hands on the ledge (AGLS's IK retargeter)
var source_hands: AglsClimbHandsIK
var stack: AglsBlendStack
const V2 := "<agls_mm_v2>"
var _gaits := {}            # clip -> {"dir": rad, "speed": m/s}
var _running := false
var _cur_dir := ""
var _jump_flip := false
var _air_clip := ""
static var _gait_cache := {}


const NORTH := "res://game/art/survivor/North.glb"
## North on AGLS's own skeleton (tools/north/): local too, used when present.
## Audit: -- north=old, classic_hero.
const NORTH_RIG := "res://game/art/survivor/NorthRig.glb"
## The scavenger (tools/scavenger/), the player since North was replaced: on the
## same skeleton, local for the AGLS joints in it. Audit: -- man=north.
const SCAVENGER := "res://game/art/survivor/Scavenger.glb"
## The people round him (tools/people/cast.py): build({"person": "nomad"}).
const PERSON := "res://game/art/people/Person_%s.glb"
const ScavFinish := preload("res://game/art/survivor/scav_finish.gd")
var joints: NorthJoints
var coat: ScavCoat
var cloth_swing: ScavSwing
## [mesh, blend shape] of the eyelids
var _lids := []
const LIDS := 0.15                 # how far his lids are down in the desert's light
var _blink_in := randf_range(0.4, 4.0)
var _blink_t := 0.0


func build(_data: Dictionary = {}) -> void:
	# The owner's local models carry AGLS's joints (and North his likeness) and
	# stay out of the public repo (.gitignore): the first that is there is
	# loaded, and nothing else. (North.glb's .import is in the repo, so exists()
	# holds for it even where the GLB is missing: then load() gives null.)
	var ps: PackedScene = null
	var args := OS.get_cmdline_user_args()
	var who := String(_data.get("person", ""))
	if who != "" and ResourceLoader.exists(PERSON % who):
		ps = load(PERSON % who) as PackedScene
	elif bool(_data.get("survivor", false)) or who != "":
		for p: String in [SCAVENGER, NORTH_RIG, NORTH]:
			if (p == SCAVENGER and (args.has("man=north") or args.has("north=old"))) or (p == NORTH_RIG and args.has("north=old")):
				continue
			if ps == null and ResourceLoader.exists(p):
				ps = load(p) as PackedScene
	var survivor := ps != null
	if ps == null:
		survivor = false
		ps = load(BODY) as PackedScene
	rig = ps.instantiate()
	add_child(rig)
	# glTF faces +Z; the body faces -Z (as the boy)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	anim = AnimationPlayer.new()
	rig.add_child(anim)
	anim.root_node = anim.get_path_to(rig)
	anim.playback_default_blend_time = 0.15
	AglsLibrary.attach(self)
	for n in [IDLE, JUMP_LOOP, FALL_LOOP, SPRINT_CLIP]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_measure()
	if mm_v2 and AglsAnimCore.available() and not OS.get_cmdline_user_args().has("mm2=off"):
		core = AglsAnimCore.new()
		for fam in ["normalidle", "relaxedrun", "normalrun", "normalwalk", "normalturns"]:
			AglsBlendStack.preload_family(fam)
	elif AglsMotionMatching.available() and anim.has_animation_library("agls_mm") \
			and not OS.get_cmdline_user_args().has("mm=off"):
		mm = AglsMotionMatching.new()
		if OS.get_cmdline_user_args().has("mmpos=off"):
			mm.pos_max = 0.0
		var d := AglsMotionMatching.db()
		for n in d["clips"]:
			var a := anim.get_animation(AglsMotionMatching.anim_key(n))
			if a:
				a.loop_mode = Animation.LOOP_LINEAR if d["clips"][n]["loop"] else Animation.LOOP_NONE
	if survivor:
		# The portrait and hair are already weighted to Head in this skin.
		if ScavFinish.is_him(rig):
			_flash_mats.assign(ScavFinish.apply(rig))
			_lids = ScavFinish.lids(rig)
			if who == "":
				AglsRifleLayer.on_pack = ScavFinish.ON_PACK
		else:
			_flash_mats.assign(preload("res://game/art/survivor/finish.gd").apply(rig))
	else:
		PhoneLite.slim(rig, "man_body")
		_dress()
		_build_head()
	hand_r = _attach("RightHand")
	hand_l = _attach("LeftHand")
	_build_dust()
	_build_surf_ik()
	# the ground layer only: no procedural lean/breath, no balance
	if weight:
		weight.queue_free()
		weight = null
	if _balance:
		_balance.queue_free()
		_balance = null
	# clip changes carry their momentum (inertialization, first modifier)
	inertia = BoyInertia.new()
	skel.add_child(inertia)
	skel.move_child(inertia, 0)
	if core:
		# the blend stack writes the base pose first; everything else layers on it
		stack = AglsBlendStack.new()
		stack.name = "AglsBlendStack"
		stack.active = false
		skel.add_child(stack)
		skel.move_child(stack, 0)
		var tb := Transform3D.IDENTITY
		var nd: Node = skel
		while nd != self:
			tb = (nd as Node3D).transform * tb
			nd = nd.get_parent()
		stack.to_body = tb
		stack.history = core.history
		core.stack = stack
		# UE FootPlacement (AGLS IK layer) in place of the Boy foot plant
		if _plant:
			var fp := AglsFootPlacement.new()
			fp.name = "AglsFootPlacement"
			fp.model = self
			fp.targets = _plant.targets
			fp.poles = _plant.poles
			fp.stepped.connect(_on_step)
			var at := _plant.get_index()
			skel.add_child(fp)
			skel.move_child(fp, at)
			fp.active = false
			_plant.queue_free()
			_plant = fp
	if not OS.get_cmdline_user_args().has("warp=off"):
		stride = AglsStrideWarp.new()
		stride.name = "StrideWarp"
		skel.add_child(stride)
		warp = AglsOrientationWarp.new()
		warp.name = "OrientationWarp"
		skel.add_child(warp)
		skel.move_child(warp, 1)
	# BoyFootKeep (the boy's sole flattening) is not AGLS: Foot Placement
	# aligns the planted feet; the keep only patched the old A-pose retarget.
	if foot_keep:
		skel.remove_child(foot_keep)
		foot_keep.free()
		foot_keep = null
	# UE LegIK sets the foot to the IK foot transform, whose rotation Foot
	# Placement leaves at the animated one. Audit: -- footrot=shin.
	if _ik and not OS.get_cmdline_user_args().has("footrot=shin"):
		_ik.keep_end_rotation = true
	# AGLS's ledge-jump hand IK (CMC_HandsIK_Global Full Body IK)
	hands_ik = AglsHandsIK.new()
	hands_ik.name = "HandsIK"
	skel.add_child(hands_ik)
	# AGLS's crawling IK layer (Control Rig ALS_CrawlingFullBodyIK)
	crawl_ik = AglsCrawlIK.new()
	crawl_ik.name = "CrawlIK"
	skel.add_child(crawl_ik)
	# weighted clip mixes (UE blend space players/evaluators: climbing)
	clip_mix = AglsClipMix.new()
	clip_mix.name = "ClipMix"
	skel.add_child(clip_mix)
	contact = AglsContactIK.new()
	contact.name = "ContactIK"
	skel.add_child(contact)
	if NorthJoints.fits(skel):
		joints = NorthJoints.new()
		joints.name = "NorthJoints"
		skel.add_child(joints)
		joints.setup(skel)
	if ScavCoat.fits(skel):
		coat = ScavCoat.new()
		coat.name = "ScavCoat"
		skel.add_child(coat)
		coat.setup(skel)
	if ScavSwing.fits(skel):
		cloth_swing = ScavSwing.new()
		cloth_swing.name = "ScavSwing"
		skel.add_child(cloth_swing)
		cloth_swing.setup(skel)
	# DLC_V3_Climbing NormalClimbing's hand IK (IdleHandIK + TwoBoneIK)
	climb_hands = AglsClimbHandsIK.new()
	climb_hands.name = "ClimbHandsIK"
	skel.add_child(climb_hands)
	source_hands = AglsClimbHandsIK.new()
	source_hands.source_only = true
	source_hands.name = "SourceHandsIK"
	skel.add_child(source_hands)
	climb_feet = AglsClimbFeetIK.new()
	climb_feet.name = "ClimbFeetIK"
	skel.add_child(climb_feet)
	_play(IDLE, 0.0)


## Orders the skeleton's modifiers as AGLS's AnimBP evaluates its nodes
## (rewrite spec §2): base pose (blend stack + montage slot) -> Orientation
## Warping -> dead blending -> ALS layering (rifle overlay, aim) -> IK layer
## (Foot Placement, leg IK) -> hand IK (retarget hand goals, VB grip). Each
## optional fade pair stays around its own group only. Called once the owner
## has added its layers (rifle, fades, post-inertia).
func finish_stack() -> void:
	var by_phase := {}
	for c in skel.get_children():
		if c is AglsRifleLayer:
			by_phase[(c as AglsRifleLayer).phase] = c
	var post: Node = skel.get_node_or_null("PostInertia")
	var order := []
	for n in [stack, clip_mix, hands_ik, stride, warp, inertia, climb_hands]:
		if n:
			order.append(n)
	if OS.get_cmdline_user_args().has("audit_ik_first"):   # audit only
		order += _faded([_plant, _ik])
		order += _faded([by_phase.get(AglsRifleLayer.Phase.OVERLAY)])
	else:
		order += _faded([by_phase.get(AglsRifleLayer.Phase.OVERLAY)])
		order += _faded([_plant, _ik])
	# the crawl IK layer takes the IK slot while crawling (its own alpha)
	if crawl_ik:
		order.append(crawl_ik)
	order += _faded([by_phase.get(AglsRifleLayer.Phase.HANDS)])
	for n in [post, source_hands, by_phase.get(AglsRifleLayer.Phase.GRIP), contact, climb_feet, skel.get_node_or_null("DriveHands"), skel.get_node_or_null("Looting"), joints, coat, cloth_swing]:
		if n:
			order.append(n)
	var others := []
	for c in skel.get_children():
		if c is SkeletonModifier3D and not order.has(c) and not c.is_queued_for_deletion():
			others.append(c)
	assert(others.is_empty(), "modifier outside AGLS's order: %s" % [others])
	if _plant is AglsFootPlacement:
		var ov: AglsRifleLayer = by_phase.get(AglsRifleLayer.Phase.OVERLAY)
		var fade := _faded([ov]).back() as PoseFade if ov else null
		(_plant as AglsFootPlacement).overlay = ov
		(_plant as AglsFootPlacement).overlay_fade = fade
	for i in order.size():
		skel.move_child(order[i], i)


signal trod(at: Vector3)                # a foot has come down


func _on_step(side: int, at: Vector3, heading: Vector3, speed: float) -> void:
	super(side, at, heading, speed)
	trod.emit(at)


## Moves its body on (AglsStepUp), the hips after it.
func walk(body: CharacterBody3D, delta: float, most := AglsStepUp.MAX_STEP) -> void:
	var h := AglsStepUp.slide(body, delta, most)
	if h != 0.0 and _plant is AglsFootPlacement:
		(_plant as AglsFootPlacement).lifted(h)


## [snapshot, group..., blend] for a group bracketed by PoseFade.bracket.
func _faded(group: Array) -> Array:
	group = group.filter(func(n): return n != null)
	if group.is_empty():
		return []
	var snap: PoseFade = null
	var blend: PoseFade = null
	for c in skel.get_children():
		if c is PoseFade and (c as PoseFade).mode == PoseFade.Mode.SNAPSHOT and c.name == "FadeSnap_" + group[0].name:
			snap = c
	for c in skel.get_children():
		if c is PoseFade and snap and (c as PoseFade).partner == snap:
			blend = c
	return ([snap] if snap else []) + group + ([blend] if blend else [])


## CreatureModel._animate_face's blink, on his eyelids: every 2-5 s, sometimes
## twice; shut when dead.
func _blink(delta: float, state: String) -> void:
	if _lids.is_empty():
		return
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink_t = 0.14
		_blink_in = randf_range(2.0, 5.0) if randf() > 0.2 else 0.25
	_blink_t = maxf(0.0, _blink_t - delta)
	var shut := 1.0 if state == "DEAD" else maxf(LIDS, sin(_blink_t / 0.14 * PI))
	for l in _lids:
		(l[0] as MeshInstance3D).set_blend_shape_value(l[1], shut)


## The IK correction layer's inputs for this frame.
func contact_frame(body: CharacterBody3D, hang_ledge: Dictionary, is_braced: bool) -> void:
	contact.feet_on = not (_plant and _plant.active) or (_in_roll and ground_feet_alpha() < 0.01)
	contact.in_roll = _in_roll
	contact.sole_floor = (String(body.get("state")) == "MOVE" and contact.crawl_weight <= 0.0) or clip_override.ends_with("CMC_Climb_Drop_To_Ledge_01")
	contact.forward = -body.global_basis.z
	contact.exclude = [body.get_rid()]
	if cloth_swing:
		cloth_swing.follow(body.global_position, body.get_physics_process_delta_time())
	_blink(body.get_physics_process_delta_time(), String(body.get("state")))
	contact.braced = is_braced
	if crawl_ik:
		if crawl_ik.trace == null or crawl_ik.trace.body != body:
			crawl_ik.trace = AglsTrace.new(body)
			crawl_ik.trace.sand = true
		_crawl_inputs()
		contact.crawl_weight = crawl_ik.alpha
	if climb_feet:
		if climb_feet.trace == null or climb_feet.trace.body != body:
			climb_feet.trace = AglsTrace.new(body)
		climb_feet.forward = -body.global_basis.z
		_climb_feet_inputs()
		contact.climb_feet_weight = climb_feet.weight
		if climb_hands and source_hands and not OS.get_cmdline_user_args().has("oldhands"):
			contact.climb_hands_weight = climb_hands.alpha.max(source_hands.source_w)
	if hang_ledge.is_empty():
		contact.ledge = {}
	else:
		var o: Dictionary = hang_ledge["origin"]
		var into: Vector3 = o["normal"]
		contact.ledge = {"point": o["location"], "into": into, "along": into.cross(Vector3.UP).normalized()}


func set_armed(_on: bool, _force: bool = false) -> void:
	armed = false


func _set_surfing(_on: bool) -> void:
	surfing = false


## Heading (body-local, 0 ahead, + to his right) and natural speed of each
## directional loop, from its root track.
func _measure() -> void:
	if not _gait_cache.is_empty():
		_gaits = _gait_cache
		return
	for kind in ["Walk", "Run"]:
		for d in WALKS:
			var n: String = LOCO + "MM_Neutral_%s_Loop_%s" % [kind, d]
			var a := anim.get_animation(n)
			if a == null:
				continue
			a.loop_mode = Animation.LOOP_LINEAR
			var ti := a.find_track(NodePath("%GeneralSkeleton:Root"), Animation.TYPE_POSITION_3D)
			if ti < 0:
				continue
			var r0 := a.position_track_interpolate(ti, 0.0)
			var r1 := a.position_track_interpolate(ti, a.length)
			var v := Vector3(-(r1.x - r0.x), 0.0, -(r1.z - r0.z)) / a.length
			if v.length() < 0.2:
				continue
			_gaits[n] = {"dir": Vector3.FORWARD.signed_angle_to(v.normalized(), Vector3.DOWN),
				"speed": v.length(), "run": kind == "Run"}
	_gait_cache = _gaits


func animate(delta: float, info: Dictionary) -> void:
	_t += delta
	_last_bp = base_pose_curves().duplicate() if anim_name == V2 and not _in_cover and core and stack and stack.active and not stack.players.is_empty() else {}
	var state: String = info.get("state", "MOVE")
	var move: float = info.get("move", 0.0)
	var sprinting: bool = info.get("sprinting", false)
	var vel: Vector3 = info.get("vel", Vector3.ZERO)
	var entered := state != _anim_state
	var prev := _anim_state
	_anim_state = state
	var speed := Vector2(vel.x, vel.z).length()
	if clip_override != "":
		if clip_time >= 0.0:
			# crossfaded in: the inertialization has only what the run's stride
			# and orientation warping, now off, had moved
			_scrub(clip_override, clip_time, clip_blend if _montage_in.is_empty() else 0.06)
		else:
			_play(clip_override, 0.2, clip_speed_scale)
	elif state == "AIR":
		_fall_v = minf(_fall_v, vel.y)
		if entered and prev == "MOVE" and info.get("rising", vel.y > 1.0):
			_jump_flip = not _jump_flip
			var set_: Array = JUMPS["run" if speed > RUN_AT else "walk"]
			_air_clip = set_[1 if _jump_flip else 0]
			anim_name = ""
			_play(_air_clip, 0.08)
		elif anim_name == _air_clip and anim.is_playing() and anim.current_animation_position < anim.current_animation_length - 0.05:
			pass
		else:
			_play(JUMP_LOOP if vel.y > 0.5 else FALL_LOOP, 0.25)
	else:
		if entered and prev == "AIR":
			_land_clip = LAND_HEAVY if _fall_v < -9.0 else LAND_LIGHT
			_land_t = anim.get_animation(_land_clip).length * (0.6 if _land_clip == LAND_LIGHT else 0.8)
			_fall_v = 0.0
			anim_name = ""
		_land_t = maxf(0.0, _land_t - delta)
		if _land_t > 0.0 and move < 0.5:
			_play(_land_clip, 0.05)
		elif core:
			_matched_v2(delta, info)
		elif mm and not (sprinting and speed > SPRINT_SPEED * 0.85):
			_matched(delta, info)
		elif speed < 0.25:
			_play(IDLE, 0.3)
			_cur_dir = ""
		else:
			_locomote(speed, sprinting, vel)
	_tick_montage_out(delta)
	_tick_montage_in(delta)
	if core and anim_name != V2:
		if stack.active:
			stack.active = false
			core.release()
		# the offset root releases to the capsule while another system owns
		# the pose (UE OffsetRootBone Release mode): a roll, climb or mantle
		# plays in the capsule's direction, and matching resumes from where the
		# visual root actually is instead of snapping it back to 0
		rotation.y *= exp(-8.0 * delta)
		var body := (get_parent() as Node3D).global_transform if get_parent() is Node3D else global_transform
		var cap_yaw: float = info.get("capsule_yaw", body.basis.get_euler().y)
		core.observe(delta, {"pos": body.origin, "vel": vel, "input": info.get("move_input", Vector3.ZERO),
			"params": info.get("move_params", {}), "max_accel": float(info.get("accel", 0.0)),
			"capsule_yaw": cap_yaw, "visual_yaw": body.basis.get_euler().y + rotation.y,
			"control_yaw": float(info.get("cam_yaw", cap_yaw)), "rotation_mode": int(info.get("rotation_mode", 0)),
			"grounded": state == "MOVE"}, skel, stack.to_body)
	if warp and anim_name != V2 and (mm == null or not anim_name.begins_with(AglsMotionMatching.LIB)):
		warp.target = 0.0
	if mm and not anim_name.begins_with(AglsMotionMatching.LIB):
		if _plant:
			_plant.contact_curve = [-1.0, -1.0]
		mm.clip = ""
		mm.group = ""
		mm.yaw_offset *= exp(-8.0 * delta)
		mm.pos_offset *= exp(-8.0 * delta)
	if mm:
		rotation.y = mm.yaw_offset
		mm_offset = (get_parent() as Node3D).global_basis.inverse() * mm.pos_offset if get_parent() is Node3D else Vector3.ZERO
	_cover_curves(delta)
	var by_clip := _in_cover and _plant is AglsFootPlacement
	if _plant is AglsFootPlacement:
		(_plant as AglsFootPlacement).fk_poles = _in_roll or montage_out_weight() > 0.0
	var grounded := foot_plant and ((state == "MOVE" and (clip_override == "" or by_clip)) or (_in_roll and by_clip))
	if grounded and by_clip:
		var fpl := _plant as AglsFootPlacement
		fpl.foot_speed = [_clip_curve("footspeed_l"), _clip_curve("footspeed_r")]
		fpl.disable_lock = [_clip_curve("disable_footlock_l"), _clip_curve("disable_footlock_r")]
		fpl.disable_leg = _clip_curve("disable_footik_r")
		fpl.pivots_or_stops = false
		for i in 2:
			fpl.contact_curve[i] = 1.0 if float(fpl.foot_speed[i]) < (90.0 if float(fpl.contact_curve[i]) > 0.5 else 60.0) else 0.0
	if _plant:
		if _plant.active and not grounded:
			_plant.reset_contacts()
		_plant.active = grounded
		_plant.lock_feet = true
		_plant.upright_knee = 0.0
		_plant.stride = 1.0
		_plant.stride_dir = Vector3.ZERO
		_ik.active = grounded
	if stride:
		# Get_BlendStackStrideAlpha: only while Grounded (MovementState 1)
		stride.active = grounded and anim_name == V2
		if not stride.active:
			stride.alpha = 0.0
			stride.stride_scale = 1.0
	_flash = maxf(0.0, _flash - delta * 6.0)
	for m in _flash_mats:
		m.emission = _flash_color * _flash * 0.6


## Standing idle/walk/run by AGLS motion matching: the matcher picks the
## database (AGLS's predicates) and the best frame; a new clip or a jump in
## time is inertialized. Loops play at the rate that matches the capsule's
## speed (0.8-1.2, as AGLS's play rate range); everything else at 1.
func _matched(delta: float, info: Dictionary) -> void:
	var body := (get_parent() as Node3D).global_transform if get_parent() is Node3D else global_transform
	var vel: Vector3 = info.get("vel", Vector3.ZERO)
	var want: Vector3 = info.get("want_vel", vel)
	var want_yaw: float = info.get("want_yaw", body.basis.get_euler().y)
	var entering := not anim_name.begins_with(AglsMotionMatching.LIB)
	mm.accel = float(info.get("accel", 0.0))
	mm.sim_params = info.get("move_params", {})
	mm.sim_input = info.get("move_input", Vector3.ZERO)
	mm.gait_state = int(info.get("gait", -1))
	var r := mm.update(delta, body, vel, want, want_yaw, bool(info.get("aiming", false)))
	_clamp_offset(body, bool(info.get("aiming", false)))
	var name_: String = r["clip"]
	if not anim.has_animation(name_):
		return
	var rate := 1.0
	# moving clips play at the rate that matches the capsule's speed (the
	# clip's own root speed at this moment; 0.8-1.2, AGLS's play rate range)
	if mm.group.ends_with("_loop") or mm.group.ends_with("_gait") or mm.group.ends_with("_pivot"):
		var nat := mm.local_speed()
		if nat > 1.0:
			rate = clampf(Vector2(vel.x, vel.z).length() / nat, 0.85, 1.15)
	if r["jump"] or anim_name != name_:
		anim_name = name_
		anim.play(name_, 0.0)
		anim.seek(float(r["time"]), true)
		if inertia and use_inertia:
			# a switch inside the matcher is quick; coming in from another
			# state (cover, a roll, a landing) settles a little longer
			inertia.transition(0.18 if entering else 0.1)
	elif not anim.is_playing():
		# a one-shot ran out (a stop): hold its last frame
		anim.play(name_, 0.0)
		anim.seek(anim.get_animation(name_).length, true)
		rate = 0.0
	anim.speed_scale = rate
	mm.rate = rate
	# Orientation Warping: the clip's own direction against where he goes
	# (AGLS GetOrientationForWarping), in the model's frame
	if warp:
		var mv := global_basis.inverse() * Vector3(vel.x, 0.0, vel.z)
		var cv := mm.local_velocity()
		var moving := not (mm.group in ["idle", "turn"])
		warp.target = AglsOrientationWarp.angle_for(Vector3(cv.x, 0.0, cv.y), mv) if moving else 0.0
	# AGLS's own foot speed drives the foot locking (as its FootPlacement node:
	# planted under 60 cm/s), not the foot's height. The clips' contact_l/r
	# curves are not usable (all 0 in the loops, all 1 in some stops).
	if _plant:
		var fr := anim.current_animation_position * 30.0
		var ck := AglsMotionMatching.LIB + mm.clip      # curves keep the full name
		var cv := AglsLibrary.curves(ck)
		for i in 2:
			var cn := ""
			for name_try in [["FootSpeed_L", "footspeed_l"], ["FootSpeed_R", "footspeed_r"]][i]:
				if cv.has(name_try):
					cn = name_try
			if cn == "":
				_plant.contact_curve[i] = -1.0
				continue
			var fs := AglsLibrary.curve_at(ck, cn, fr)
			var was: bool = float(_plant.contact_curve[i]) > 0.5
			_plant.contact_curve[i] = 1.0 if fs < (90.0 if was else 60.0) else 0.0
	# the matcher keeps its own clock in step with the player's
	mm.time = anim.current_animation_position
	_cur_dir = ""


## The blend time of the next switch back to motion matching (a montage's
## blend-out sets it, e.g. the rolls' BP_NotifyState_MontageBlendOut 0.25 s;
## 0: no inertialization, a montage blending out crossfades instead).
var next_blend := 0.18
## A montage blending out over motion matching. UE Montage_Stop with the
## montage's BlendOut in Standard mode (EMontageBlendMode's default): the
## montage keeps playing while its weight falls to 0 over the blend time by
## its EAlphaBlendOption, the locomotion running under it; the clip mix
## crossfades the two. {anim, t, blend, e, opt}. Audit: -- montageout=inertia
## (the inertialization this replaced).
var _montage_out := {}
static var _montage_out_off := OS.get_cmdline_user_args().has("montageout=inertia")


## Starts the blend out of a montage clip at time t (s): blend time and the
## montage's BlendOut option ("Linear", "Sinusoidal", ...). False when the
## audit keeps the old inertialized hand-back.
func blend_out_montage(clip: String, t: float, blend: float, option: String) -> bool:
	var a := anim.get_animation(clip)
	if a == null or blend <= 0.0 or _montage_out_off:
		return false
	_montage_out = {"anim": a, "t": t, "blend": blend, "e": 0.0, "opt": option}
	next_blend = 0.0
	return true


## FAlphaBlend::AlphaToBlendOption for the options the montages use.
static func alpha_blend(x: float, option: String) -> float:
	x = clampf(x, 0.0, 1.0)
	match option:
		"Sinusoidal":
			return clampf((sin(x * PI - PI * 0.5) + 1.0) * 0.5, 0.0, 1.0)
		"Cubic":
			return x * x * (3.0 - 2.0 * x)
		"HermiteCubic":
			return x * x * (3.0 - 2.0 * x)
		"QuadraticInOut":
			return 2.0 * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 2.0) * 0.5
		"CubicInOut":
			return 4.0 * x * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5
		_:
			return x


func _tick_montage_out(delta: float) -> void:
	if _montage_out.is_empty():
		return
	# a new clip (a climb, another roll) takes over: the old one is gone
	if clip_override != "" or anim_name != V2:
		_montage_out = {}
		clip_mix.groups = []
		return
	var m := _montage_out
	m["e"] = float(m["e"]) + delta
	m["t"] = float(m["t"]) + delta
	var x := float(m["e"]) / float(m["blend"])
	if x >= 1.0:
		_montage_out = {}
		clip_mix.groups = []
		return
	var w := 1.0 - alpha_blend(x, String(m["opt"]))
	clip_mix.groups = [[[], [], 1.0 - w], [[[m["anim"], float(m["t"]), 1.0]], [], w]]


## A montage blending in over motion matching: Montage_Play with the BlendIn in
## Standard mode, a plain crossfade: the locomotion's clips run on under it while
## its weight rises. The inertialization this replaced (audit: montagein=inertia)
## threw the run's leg on into the roll: the foot went 8 cm under the ground and
## dragged 80 cm over it. False when there is no locomotion to blend from.
var _montage_in := {}
static var _montage_in_off := OS.get_cmdline_user_args().has("montagein=inertia")


func blend_in_montage(clip: String, blend: float, option: String) -> bool:
	if _montage_in_off or blend <= 0.0 or anim_name != V2 or not _montage_out.is_empty() or not (stack and stack.active) or stack.players.is_empty():
		return false
	var from := []
	for p in stack.players:
		from.append({"clip": String(p["clip"]), "anim": p["anim"], "time": float(p["time"]), "rate": float(p["rate"]),
			"loop": bool(p["loop"]), "length": float(p["length"]), "w": float(p["w"])})
	_montage_in = {"clip": clip, "from": from, "e": 0.0, "blend": blend, "opt": option}
	return true


func _tick_montage_in(delta: float) -> void:
	if _montage_in.is_empty():
		return
	var m := _montage_in
	m["e"] = float(m["e"]) + delta
	var x := float(m["e"]) / float(m["blend"])
	if x >= 1.0 or clip_override != String(m["clip"]):
		_montage_in = {}
		clip_mix.groups = []
		return
	var srcs := []
	for f in m["from"]:
		var t := float(f["time"]) + delta * float(f["rate"])
		f["time"] = fposmod(t, float(f["length"])) if f["loop"] and float(f["length"]) > 0.0 else minf(t, float(f["length"]))
		srcs.append([f["anim"], f["time"], f["w"]])
	var w := alpha_blend(x, String(m["opt"]))
	clip_mix.groups = [[[], [], w], [srcs, [], 1.0 - w]]


## The weight a blending-out montage still has (0 when none).
func montage_out_weight() -> float:
	if _montage_out.is_empty():
		return 0.0
	return 1.0 - alpha_blend(float(_montage_out["e"]) / float(_montage_out["blend"]), String(_montage_out["opt"]))
## The blend time into the next scrubbed clip_override (the climbing moves;
## a montage's BlendIn when it is one, e.g. the climb up's 0.25 s).
var clip_blend := 0.1


## Grounded locomotion by the AGLS rewrite (spec phase 4): AglsAnimCore runs
## the AnimBP's trajectory, predicates, chooser and motion matching; the blend
## stack (first skeleton modifier) writes the pose. The capsule drives the
## root (offset root and steering come in phase 5).
func _matched_v2(delta: float, info: Dictionary) -> void:
	var body := (get_parent() as Node3D).global_transform if get_parent() is Node3D else global_transform
	var cap_yaw: float = info.get("capsule_yaw", body.basis.get_euler().y)
	if anim_name != V2:
		# continue from the shown pose: the visual root keeps its yaw (the
		# offset root then blends it back), the trajectory and pose history
		# carry on (fed by observe() while another system played)
		if is_nan(core.mesh_yaw):
			core.reset()
		else:
			# the model's world yaw as last drawn (the body node's yaw can differ
			# from the capsule yaw the matching steers by, e.g. after a mantle)
			core.resume(body.basis.get_euler().y + rotation.y)
		anim_name = V2
		anim.pause()
		stack.active = true
		if inertia and use_inertia and next_blend > 0.0:
			inertia.transition(next_blend)
			_curve_cut = next_blend
		next_blend = 0.18
	core.update(delta, {"pos": body.origin, "vel": info.get("vel", Vector3.ZERO),
		"input": info.get("move_input", Vector3.ZERO), "params": info.get("move_params", {}),
		"max_accel": float(info.get("accel", 0.0)), "capsule_yaw": cap_yaw,
		"control_yaw": float(info.get("cam_yaw", cap_yaw)), "rotation_mode": int(info.get("rotation_mode", 0)),
		"gait": int(info.get("gait", 1)), "direction": int(info.get("direction", 0)), "grounded": true,
		"aim_yaw_rate": float(info.get("aim_yaw_rate", 0.0)),
		"stance": int(info.get("stance", 0)), "movement_state": int(info.get("movement_state", 1))})
	# the depth cap dropped a player still carrying weight: inertialize the
	# cut instead of snapping to the remaining blend
	if stack.dropped_weight > 0.02:
		if inertia and use_inertia:
			inertia.transition(0.12)
			_curve_cut = 0.12
		stack.dropped_weight = 0.0
	_blend_curves(delta)
	# OffsetRootBone: the visual root's yaw against the capsule (translation
	# radius 0: no positional offset)
	rotation.y = angle_difference(cap_yaw, core.mesh_yaw)
	mm_offset = Vector3.ZERO
	# OrientationWarping (Graph mode): the clip's root direction onto the
	# locomotion direction (LastNonZeroVelocity), alpha from the playing clip's
	# Enable_OrientationWarping curve; under 10 cm/s of root motion it rests
	if warp:
		# the blend stack's curve (UE reads it from the blended pose), so the
		# warp follows the pose it is applied to, not the clip still blending in
		var alpha := stack.curve("enable_orientationwarping") if not stack.players.is_empty() else 0.0
		var clip_v := stack.root_velocity
		var move_v := Basis(Vector3.UP, core.mesh_yaw).inverse() * core.traj.last_non_zero_velocity
		var a := 0.0
		if clip_v.length() > 0.1 and move_v.length() > 0.1:
			a = clip_v.signed_angle_to(move_v, Vector3.UP)
			a = 0.0 if absf(a) > AglsOrientationWarp.THRESHOLD else clampf(a, -AglsOrientationWarp.MAX_ANGLE, AglsOrientationWarp.MAX_ANGLE)
		warp.target = a * clampf(alpha, 0.0, 1.0)
	# StrideWarping: SpeedC against the pose's root-motion speed, alpha
	# Get_BlendStackStrideAlpha (Grounded: 1 - clamp(Disable_FootIK_L + _R))
	if stride:
		var cv := stack.root_velocity
		stride.root_velocity = (skel.global_basis.inverse() * global_basis) * cv
		var hv := Vector3(get_parent().velocity.x, 0.0, get_parent().velocity.z) if get_parent() is CharacterBody3D else Vector3.ZERO
		stride.locomotion_speed = hv.length()
		stride.alpha_target = 1.0 - clampf(stack.curve("disable_footik_l") + stack.curve("disable_footik_r"), 0.0, 1.0)
		# Grounded is MovementState 1: not the crawl (5). There the stop's scale
		# of 0 drew the feet, a metre behind the root, under the body.
		if core.movement_state != AglsAnimCore.STATE_GROUNDED and not _CRAWL_STRIDE:
			stride.alpha_target = 0.0
	# FootPlacement reads AGLS's FootSpeed and disable curves
	if _plant is AglsFootPlacement:
		var fpl := _plant as AglsFootPlacement
		fpl.foot_speed = [stack.curve("footspeed_l"), stack.curve("footspeed_r")]
		var mw := montage_out_weight()
		if mw > 0.0 and roll_seq != "" and not _roll_off:      # UE blends the montage's curves with its pose
			for i in 2:
				fpl.foot_speed[i] = lerpf(fpl.foot_speed[i], AglsMMData.get_data().curve(roll_seq, ["footspeed_l", "footspeed_r"][i], float(_montage_out["t"])), mw)
		fpl.disable_lock = [stack.curve("disable_footlock_l"), stack.curve("disable_footlock_r")]
		fpl.disable_leg = stack.curve("disable_footik_r")
		fpl.pivots_or_stops = core.db_tags.has("Pivots") or core.db_tags.has("Stops")
	# foot locking from AGLS's FootSpeed curves (planted under 60 cm/s)
	if _plant:
		for i in 2:
			var fs := stack.curve(["footspeed_l", "footspeed_r"][i])
			var was: bool = float(_plant.contact_curve[i]) > 0.5
			_plant.contact_curve[i] = 1.0 if fs < (90.0 if was else 60.0) else 0.0


## Set by the climbing while DLC_V3_Climbing's NormalClimbing state plays:
## the curves its graph gives the pose ({lower-case curve name: value}):
## BasePose_CMC_Climbing 1 (NormalClimbing's ModifyCurve), Enable_FootIK_L/R
## 1 in the Idle and MoveLeft/Right states (their ModifyCurve), a jump's
## blended clips', a move's clip's. Empty: the playing clip's own curves.
var climb_curves := {}


## FootsIK_ClimbingMode's curves: the climbing layer's (climb_curves), else
## the clip playing (its Enable_FootIK_L/R and BasePose_CMC_Climbing; the
## traversal ledge grabs carry them). Off when the clip has none.
func _climb_feet_inputs() -> void:
	if not climb_curves.is_empty():
		climb_feet.running = true
		var cc := {}
		for n in ["enable_footik_l", "enable_footik_r", "basepose_cmc_climbing", "cmc-narrowflooralpha", "cmc-corneralpha", "basepose_ladder"]:
			cc[n] = float(climb_curves.get(n, 0.0))
		climb_feet.curves = cc
		return
	var clip := String(clip_override)
	var cv := AglsLibrary.curves(clip) if clip != "" else {}
	var keys := {}
	for k in cv:
		keys[str(k).to_lower()] = k
	climb_feet.running = keys.has("enable_footik_l") and keys.has("basepose_cmc_climbing")
	if not climb_feet.running:
		return
	var t := clip_time if clip_time >= 0.0 else anim.current_animation_position
	var out := {}
	for n in ["enable_footik_l", "enable_footik_r", "basepose_cmc_climbing", "cmc-narrowflooralpha", "cmc-corneralpha", "basepose_ladder"]:
		out[n] = AglsLibrary.curve_at(clip, keys[n], t * 30.0) if keys.has(n) else 0.0
	climb_feet.curves = out


## ALS_IK_Control_Crawl's inputs. The layer itself: AGLS_PlayerAnimBP's
## LinkSkeletalControlGraph links ALS_IK_Control_Crawl while the pose's
## BasePose_Crawl > 0.5, else AGLS_PlayerDefaultIK_Layer, blended
## over 0.2 s (the rig node's Alpha is 1). Then the disable curves of the playing clips
## and the pose's Layering_Arm_L / _R (the rifle overlay's, 0 without it).
func _crawl_inputs() -> void:
	var on := core and stack and stack.active and not stack.players.is_empty()
	var was_linked := crawl_ik.alpha > 0.5
	crawl_ik.alpha = 1.0 if on and stack.curve("basepose_crawl") > 0.5 else 0.0
	if OS.get_cmdline_user_args().has("crawlik=off"):   # audit: the layer before the port
		crawl_ik.alpha = 0.0
	# both layers' GraphBlendOptions: BlendInTime / BlendOutTime 0.2 s, taken by
	# the DeadBlending node right after the layer (here PostInertia): halfway
	# at 0.1 s
	if was_linked != (crawl_ik.alpha > 0.5) and not _SWAP_CUT:
		var post := skel.get_node_or_null("PostInertia") as BoyInertia
		if post:
			post.transition(IK_LAYER_BLEND * 0.5)
	var cv := {}
	for n in ["disable_footik_l", "disable_footik_r", "disablecrawlhandik_l", "disablecrawlhandik_r"]:
		cv[n] = stack.curve(n) if on else 0.0
	crawl_ik.curves = cv
	var arm := [0.0, 0.0]
	for c in skel.get_children():
		if c is AglsRifleLayer and (c as AglsRifleLayer).phase == AglsRifleLayer.Phase.OVERLAY and (c as AglsRifleLayer).active:
			var lay := (c as AglsRifleLayer).last_layering()
			arm = [float(lay.get("Layering_Arm_L", 0.0)), float(lay.get("Layering_Arm_R", 0.0))]
	crawl_ik.layering_arm = arm


## In cover the cover clip is the base layer: its BasePose_N / _CLF (a low
## wall's clips are crouched ones) and its foot speeds, as the matched clips'
## while moving (AGLS keeps Foot Placement on: Disable_FootIK_X 0 in them).
## Eased over the clips' 0.2 s crossfade. Audit: coverfeet=off.
## A roll (roll_seq, its AGLS sequence, set by the hero) the same way: its
## curves keep the foot IK on until the take-off and from the landing on
## (Disable_FootIK_X 1 between). Audit: rollfeet=off.
var roll_seq := ""
var _in_cover := false       # the curves come from clip_override (cover, roll)
var _in_roll := false
var _cover_bp := {}
static var _cover_off := OS.get_cmdline_user_args().has("coverfeet=off")
static var _roll_off := OS.get_cmdline_user_args().has("rollfeet=off")
func _clip_curve(cname: String) -> float:
	if _in_roll:
		var v := AglsMMData.get_data().curve(roll_seq, cname, clip_time)
		if _montage_in.is_empty():
			return v
		# UE blends the montage's curves in with its pose: at full strength from
		# the first frame the roll's FootSpeed planted a foot still swinging
		var under := 0.0
		for f in _montage_in["from"]:
			under += AglsMMData.get_data().curve(f["clip"], cname, float(f["time"])) * float(f["w"])
		return lerpf(under, v, alpha_blend(float(_montage_in["e"]) / float(_montage_in["blend"]), String(_montage_in["opt"])))
	return AglsLibrary.curve_ci(clip_override, cname, anim.current_animation_position * 30.0)


var _last_bp := {}          # base_pose_curves() of the last matched frame, {} after another system
static var _OLD_BASE := OS.get_cmdline_user_args().has("rollbase=old")


func _cover_curves(delta: float) -> void:
	_in_roll = roll_seq != "" and clip_override.ends_with(roll_seq) and clip_time >= 0.0 and not _roll_off
	var on := _in_roll or (clip_override.begins_with("agls_cover/") and clip_time < 0.0 and not _cover_off)
	if not on:
		_in_cover = false
		return
	if not _in_cover:
		# from the locomotion's values as last drawn: its clips are released by
		# now, and the defaults moved the overlay's feet 12 cm in one frame at
		# every roll's start. Audit: rollbase=old.
		_cover_bp = (base_pose_curves() if _last_bp.is_empty() or _OLD_BASE else _last_bp).duplicate()
		_in_cover = true
	var want := {"n": "basepose_n", "clf": "basepose_clf", "gait": "weight_gait", "crawl": "basepose_crawl",
		"in_air": "weight_inair", "move_speed": "movedata_speed"}
	for k in want:
		var v := _clip_curve(want[k])
		var span := maxf(absf(v - float(_cover_bp.get(k, 0.0))), 1.0 if k != "move_speed" else 100.0)
		_cover_bp[k] = move_toward(float(_cover_bp.get(k, 0.0)), v, span * delta / (0.25 if _in_roll else 0.2))
	_cover_bp["clf_found"] = true


## UE's DeadBlending / Inertialization blend the pose's curves with the pose
## (AGLS filters out only BasePose_CLF / _N / _Crawl: those cut). The arm
## swing's Weight_Gait and MoveData_Speed cut with a dropped player and threw
## the rifle ~10 cm. Audit: curvecut=on.
const BLENDED_CURVES := {"gait": "weight_gait", "in_air": "weight_inair", "move_speed": "movedata_speed"}
var _curve_out := {"gait": 0.0, "in_air": 0.0, "move_speed": 0.0}
var _curve_off := {}            # name -> [offset, rate] as Vector3.x
var _curve_cut := 0.0
var _curve_h := 0.1
static var _CURVE_CUT := OS.get_cmdline_user_args().has("curvecut=on")

func _blend_curves(delta: float) -> void:
	for k in BLENDED_CURVES:
		var raw := stack.curve(BLENDED_CURVES[k])
		if _curve_cut > 0.0 and not _CURVE_CUT:
			_curve_h = _curve_cut
			_curve_off[k] = [Vector3(float(_curve_out[k]) - raw, 0, 0), Vector3.ZERO]
		var o: Array = _curve_off.get(k, [])
		if not o.is_empty():
			o = BoyInertia.decay(o[0], o[1], _curve_h, delta)
			_curve_off[k] = o
			raw += (o[0] as Vector3).x
		_curve_out[k] = raw
	_curve_cut = 0.0


## The base layer's pose curves the overlay and layering read (AGLS:
## UpdateLayeringValues with MakeBasePoseAlphaFromState false, and the rifle
## overlay's GetBasePoseCLF): BasePose_N / _CLF / _Crawl from the playing
## matched clips; clf_found false when no clip carries BasePose_CLF.
func base_pose_curves() -> Dictionary:
	if _in_cover:
		return _cover_bp
	if core and stack and stack.active and not stack.players.is_empty():
		return {"n": stack.curve("basepose_n"), "clf": stack.curve("basepose_clf"),
			"crawl": stack.curve("basepose_crawl"), "clf_found": stack.curve_found("basepose_clf"),
			"gait": _curve_out["gait"], "in_air": _curve_out["in_air"], "move_speed": _curve_out["move_speed"]}
	_curve_out = {"gait": 0.0, "in_air": 0.0, "move_speed": 0.0}
	_curve_off.clear()
	return {"n": 1.0, "clf": 0.0, "crawl": 0.0, "clf_found": false, "gait": 0.0, "in_air": 0.0, "move_speed": 0.0}


## GroundFootsAlpha (AGLS_PlayerDefaultIK_Layer): the grounded foot IK's
## alpha (FootPlacement, LegIK, SlopeWarping, StrideWarping) =
## Lerp(Clamp((1 - Disable_FootIK_L) + (1 - Disable_FootIK_R)), 0,
## BasePose_Ladder + BasePose_Crawl): off while crawling.
func ground_feet_alpha() -> float:
	if _in_cover:
		return clampf((1.0 - _clip_curve("disable_footik_l")) + (1.0 - _clip_curve("disable_footik_r")), 0.0, 1.0)
	if not (core and stack and stack.active and not stack.players.is_empty()):
		return 1.0
	var a := clampf((1.0 - stack.curve("disable_footik_l")) + (1.0 - stack.curve("disable_footik_r")), 0.0, 1.0)
	return lerpf(a, 0.0, clampf(stack.curve("basepose_ladder") + stack.curve("basepose_crawl"), 0.0, 1.0))


## AGLS anim curves that feed the movement component (spec 4.1):
## Modify_Deceleration (cm/s^2) and Modify_GroundFriction, from the playing
## matched clip. Names are case-insensitive, as UE curve names.
func curve_mods() -> Dictionary:
	if core and stack and stack.active and not stack.players.is_empty():
		return {"modify_deceleration": stack.curve("modify_deceleration"),
			"modify_groundfriction": stack.curve("modify_groundfriction")}
	if not mm or mm.clip == "":
		return {}
	var ck := AglsMotionMatching.LIB + mm.clip
	var cv := AglsLibrary.curves(ck)
	var out := {}
	var fr := anim.current_animation_position * 30.0
	for key in cv:
		var lk := str(key).to_lower()
		if lk == "modify_deceleration" or lk == "modify_groundfriction":
			out[lk] = AglsLibrary.curve_at(ck, key, fr)
	return out


## The body may lead or trail the capsule (the clip's root motion), but not
## into a wall: a ray from the capsule along the offset stops it a body's
## width short. Aiming keeps it close, so the rifle is where the aim is.
func _clamp_offset(body: Transform3D, aiming: bool) -> void:
	var off := mm.pos_offset
	var cap := 0.15 if aiming else AglsMotionMatching.POS_MAX
	off = off.limit_length(cap)
	var n := off.length()
	if n > 0.01:
		var from := body.origin + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, from + off / n * (n + 0.35))
		q.collision_mask = 1
		var par := get_parent()
		if par is CollisionObject3D:
			q.exclude = [(par as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var room := maxf(0.0, from.distance_to(hit["position"]) - 0.35)
			off = off.limit_length(room)
	mm.pos_offset = off


## Walk/run/sprint: the AGLS loop nearest the travel direction (with
## hysteresis), played at the rate that matches the ground speed.
func _locomote(speed: float, sprinting: bool, vel: Vector3) -> void:
	var fwd := Combat.flat(-global_basis.z).normalized()
	var theta := fwd.signed_angle_to(Vector3(vel.x, 0, vel.z).normalized(), Vector3.DOWN)
	_running = speed > RUN_AT + (-RUN_HYST if _running else RUN_HYST)
	if sprinting and absf(theta) < 0.6 and anim.has_animation(SPRINT_CLIP):
		_play(SPRINT_CLIP, 0.2, clampf(speed / SPRINT_SPEED, 0.75, 1.3))
		_cur_dir = SPRINT_CLIP
		return
	var best := ""
	var bd := INF
	for n in _gaits:
		var g: Dictionary = _gaits[n]
		if g["run"] != _running:
			continue
		var d := absf(angle_difference(theta, g["dir"]))
		if n == _cur_dir:
			d -= LOCO_DIR_HYST
		if d < bd:
			bd = d
			best = n
	if best == "":
		_play(IDLE, 0.3)
		return
	_cur_dir = best
	var nat: float = _gaits[best]["speed"]
	_play(best, 0.22, clampf(speed / maxf(nat, 0.1), 0.6, 1.5))


# --- looks ------------------------------------------------------------------------

var _flash_mats: Array[StandardMaterial3D] = []


func flash(color: Color, amount: float = 1.0) -> void:
	_flash = amount
	_flash_color = color


func _tex(n: String) -> Texture2D:
	return load(DIR + n) as Texture2D


func _skin_mat(face: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex("man_face_bc.png" if face else "man_body_bc.png")
	m.normal_enabled = true
	m.normal_texture = _tex("man_face_n.png" if face else "man_body_n.png")
	m.normal_scale = 0.8
	m.roughness_texture = _tex("man_face_rough.png" if face else "man_body_rough.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.metallic_specular = 0.35
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.35
	m.subsurf_scatter_skin_mode = true
	m.emission_enabled = true
	m.emission = Color.BLACK
	_flash_mats.append(m)
	return m


func _cloth_mat(c: Color, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.normal_enabled = true
	m.normal_texture = _tex("vit_fabric_n.png")
	m.normal_scale = 0.5
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color.BLACK
	_flash_mats.append(m)
	return m


func _dress() -> void:
	var skin := _skin_mat(false)
	var shirt := _cloth_mat(shirt_color, 26.0)
	var pants := _cloth_mat(pants_color, 40.0)
	var shoes := StandardMaterial3D.new()
	shoes.albedo_color = Color(0.09, 0.075, 0.06)
	shoes.roughness = 0.6
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var n := src.resource_name.get_slice(".", 0) if src else ""
			m.set_surface_override_material(s, {"VitShirt": shirt, "VitPants": pants, "VitShoes": shoes}.get(n, skin))


## A node placed from the drawn pose (the rifle, the head) must be drawn with
## that pose. The body above it is physics-interpolated already; Godot would
## smooth the node's own transform too, half a turn behind in a fast spin, and
## a top_level one loses the body's interpolation as well. Godot's docs: child
## mode Off = moves with the interpolated parent, own transform as set.
## Audit: -- ride=old.
static func ride(n: Node3D) -> void:
	if OS.get_cmdline_user_args().has("ride=old"):
		n.top_level = n is Rifle
		return
	n.top_level = false
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Head, eyes and hair are separate meshes in the body's bind space: they ride
## the Head bone with its bind pose (as a vertex skinned fully to it would).
func _build_head() -> void:
	var hi := skel.find_bone("Head")
	var bind := Transform3D.IDENTITY
	var body_mi := rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var sk := body_mi.skin
	for b in sk.get_bind_count():
		if sk.get_bind_name(b) == &"Head" or (sk.get_bind_bone(b) == hi and sk.get_bind_name(b) == &""):
			bind = sk.get_bind_pose(b)
	var att := BoneAttachment3D.new()
	att.bone_name = "Head"
	skel.add_child(att)
	head_rig = Node3D.new()
	att.add_child(head_rig)
	head_rig.transform = bind
	var head := (load(HEAD) as PackedScene).instantiate()
	head_rig.add_child(head)
	PhoneLite.slim(head, "man_head")
	var face := _skin_mat(true)
	var mouth := ShaderMaterial.new()
	mouth.shader = load(DIR + "mouth_interior.gdshader")
	mouth.set_shader_parameter("tex_albedo", _tex("vit_mouth.png"))
	for mi in head.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m.name.begins_with("Eye") else m.cast_shadow
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var n := src.resource_name.get_slice(".", 0) if src else ""
			var mat: Material = null
			match n:
				"VitSkin": mat = face
				"VitMouth": mat = mouth
				"VitSclera": mat = _plain(Color(0.93, 0.9, 0.88), 0.18, "vit_sclera.png", true)
				"VitIris": mat = _plain(Color(0.55, 0.42, 0.32), 0.5, "vit_iris.png")
				"VitEyeBack": mat = _plain(Color(0.01, 0.01, 0.01), 1.0)
				"VitCaruncle": mat = _plain(Color(0.45, 0.24, 0.2), 0.4)
				_: mat = _plain(Color(1, 1, 1, 0.0), 0.05, "", true)   # cornea, tearline, eyeshadow: clear
			m.set_surface_override_material(s, mat)
	if PhoneLite.on():
		ride(att)
		return
	var hair := (load(HAIR) as PackedScene).instantiate()
	head_rig.add_child(hair)
	var hm := ShaderMaterial.new()
	hm.shader = load(DIR + "hair_card.gdshader")
	hm.set_shader_parameter("hair_color", Color(0.025, 0.02, 0.018))
	hm.set_shader_parameter("coverage_atlas", _tex("vit_hair_atlas.png"))
	hm.set_shader_parameter("use_red_mask", true)
	hm.set_shader_parameter("alpha_threshold", 0.12)
	hm.set_shader_parameter("root_darkening", 0.6)
	hm.set_shader_parameter("roughness_val", 0.85)
	hm.set_shader_parameter("specular_val", 0.12)
	for mi in hair.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # (217 thousand triangles, drawn again for every split: the head's own shadow does)
		for s in m.mesh.get_surface_count():
			m.set_surface_override_material(s, hm)
	ride(att)


func _plain(c: Color, rough: float, tex := "", alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if tex != "":
		m.albedo_texture = _tex(tex)
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
