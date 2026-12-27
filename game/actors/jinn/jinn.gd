class_name Jinn
extends CharacterBody3D
## Shadow jinn (ICO-style shadow creature, see ShadowLook). Telegraphed
## attacks; the golden rings flare to the attack colour:
##   swipe    (orange, 0.6 s): hook punch, close arc in front
##   lunge    (red, 0.9 s): dashing punch
##   burst    (violet, 1.2 s): smoke detonation around itself
##   fireball (amber, 0.85 s): wind-up throw, homing fireball
##   vanish   (grey, 0.5 s): melts into its pool, gone for 2 s; a pool opens
##            behind the player 0.5 s before it erupts into an ambush kick
## Facing locks at 70% of the telegraph so the player can read and react.

signal defeated(jinn: Jinn)
signal health_changed(hp: float, max_hp: float)
## A hit that could not harm this jinn (wrong element).
signal immune_hit(element: int)

enum S { IDLE, CHASE, CIRCLE, TELEGRAPH, ATTACK, RECOVER, STAGGER, DEAD, RETURN, SUBDUED }

const ATTACKS := {
	"swipe": {"telegraph": 0.6, "active": 0.15, "recovery": 0.6, "damage": 14.0, "range": 2.4, "arc": 120.0,
		"color": Color(1.0, 0.6, 0.1), "stun": 0.35, "knockback": 3.0},
	"lunge": {"telegraph": 0.9, "active": 0.35, "recovery": 0.9, "damage": 20.0, "range": 1.4, "arc": 360.0,
		"color": Color(1.0, 0.12, 0.1), "stun": 0.5, "knockback": 6.0, "dash_speed": 14.0},
	"burst": {"telegraph": 1.2, "active": 0.2, "recovery": 1.0, "damage": 24.0, "range": 3.4, "arc": 360.0,
		"color": Color(0.75, 0.35, 1.0), "stun": 0.6, "knockback": 7.0},
	"fireball": {"telegraph": 0.85, "active": 0.15, "recovery": 0.7, "damage": 16.0, "range": 14.0, "arc": 360.0,
		"color": Color(1.0, 0.45, 0.1), "stun": 0.4, "knockback": 4.0},
	"vanish": {"telegraph": 0.5, "active": 2.0, "recovery": 0.0, "damage": 0.0, "range": 0.0, "arc": 0.0,
		"color": Color(0.7, 0.7, 0.78), "stun": 0.0, "knockback": 0.0},
	"ambush": {"telegraph": 0.55, "active": 0.15, "recovery": 0.6, "damage": 18.0, "range": 2.4, "arc": 140.0,
		"color": Color(0.85, 0.75, 1.0), "stun": 0.45, "knockback": 5.0},
}
## Clip + impact fraction for each attack on the shadow rig. Their own moves
## ("ink/...") come out of recordings: a man being a bear, a pitcher.
const CLIPS := {"swipe": ["ink/InkRake", 0.41], "lunge": ["ink/InkDouble", 0.39],
	"burst": ["ink/InkSlam", 0.53], "fireball": ["ink/InkHurl", 0.52], "vanish": ["Spellcast_Long", 0.3],
	"ambush": ["Unarmed_Melee_Attack_Kick", 0.34], "slam": ["ink/InkSlam", 0.53],
	"summon": ["ink/InkSlam", 0.53]}
## The blow in these clips (s): the limb sets off, is at its fastest, stops, and
## how far the recording has got when the attack is over (BoyBlow: one swing in
## one piece; three straight lines in time made the strike slow and the way back
## one and a half times too fast).
const STRIKES := {"ink/InkRake": [0.417, 0.650, 0.850, 1.58],
	"ink/InkDouble": [0.133, 0.583, 0.850, 1.45],
	"ink/InkSlam": [0.667, 0.850, 1.000, 1.58],
	"Unarmed_Melee_Attack_Kick": [0.242, 0.325, 0.367, 0.80],
	"ink/InkHurl": [0.900, 1.140, 1.417, 2.15]}
## A rake with the claws has a step in it: [how far in front of it the claws are
## at their fastest, the longest step it takes (both in lengths of its skeleton,
## 0.85 m x visual_scale), the recording's moments between which the foot behind
## comes forward]. The body goes in WITH the arm and stands when the claws arrive.
## (It used to stand until the arm was through and slide in then, by how far an arm
## stuck out to any side. And it struck from the ring it keeps round the boy, 2.6 to
## 3.4 m: of thirteen rakes at a boy who only stood there none touched him.)
const STEPS_IN := {"ink/InkRake": [1.74, 1.25, 0.42, 0.65]}
const INTO_HIM := 0.15                    # so far the claws go past the middle of him (m)
const TO_BLADE := 0.16                    # so far before him they end when his blade is up (m)
## Before that it comes near enough: so fast (m/s), so long at the most (s); who
## keeps away from it that long is leapt at.
const CLOSES_IN := 2.5
const CLOSES_FOR := 1.5
## How it gets about: [clip, how far its feet carry it in a second], in lengths
## of its own skeleton (0.85 m x visual_scale). All begin with the left foot ahead.
const GAITS := {"walk": ["ink/InkWalk", 0.69], "heavy": ["ink/InkHeavy", 0.63], "lope": ["ink/InkLope", 2.76],
	"rush": ["ink/InkRush", 3.26], "left": ["ink/InkStalkL", 0.94], "right": ["ink/InkStalkR", 0.94]}
## What a cut does to it. (Owner: "I don't feel any weight to the hits of the
## character on the enemies". It walked on under the first two cuts, shoved back a
## little; a heavy one had it lean back.) Now its body takes every one of them: a
## light cut doubles it over the blade and drives it back, the third of a row, a
## heavy or a finishing one spins it round and sends it staggering away. [clip,
## how long it can do nothing (s): until the next cut of a row is there]. The
## clips carry their way over the ground ("way", sixty places a second, in
## lengths of its skeleton): its own steps take it there. Even a blow that is on
## its way is broken off, but not for ever: whom a heavy one has thrown, or three
## light ones one after the other, stands firm for a while (STEADY): then a light
## cut no longer stops what it has begun. Nothing moves the big ones.
const REELS := {"light": ["ink/InkFold", 1.25], "heavy": ["ink/InkSpin", 1.45]}
const REEL_BIG := Vector2(2.0, 3.0)       # from this visual_scale on nothing light, nothing heavy moves it
const REEL_LATE := 0.5                    # so far into its wind-up a light cut comes too late for one that stands firm
const STEADY := 2.4                       # (s)
const REEL_IN := 0.035                    # it has begun to give way when the blade meets it (s)
## Blade and body hold each other for a moment (Player._sinks_in): so slowly its
## own time goes on meanwhile.
const HOLD_PACE := 0.04
const VANISH_TIME := 2.0
const CHASE_SPEED := 3.2
const CIRCLE_SPEED := 2.0
const STAGGER_PARRIED := 1.4
const DEFAULT_VISUAL_SCALE := 1.25  # towers over the ~1.75 m adventurers

@export var ai_enabled: bool = true
@export var max_hp: float = 160.0

var hp: float = 160.0
var radius: float = 0.6
var attacks: Dictionary = ATTACKS.duplicate(true)
var visual_scale: float = DEFAULT_VISUAL_SCALE
var chase_speed: float = CHASE_SPEED
## Telegraph speed multiplier (>1 = faster tells; the Jinn King's rage phase).
var tempo: float = 1.0
## Guard behaviour: only engage players within aggro_radius of home, and walk
## back when they leave. Default = unlimited (the practice jinn).
var home: Vector3 = Vector3.ZERO
var aggro_radius: float = 1.0e9
var subdued: bool = false
var state: int = S.IDLE
## Attack token: only one jinn per target telegraphs or strikes at a time;
## the others keep their distance and circle, waiting their turn (the
## souls-like "one at a time" rule, so a pack reads instead of swarming).
static var _token: Dictionary = {}   # target instance id -> holder Jinn
## Breathing room between turns (God of War's aggression tokens rewarded
## offence with short windows of advantage): after a jinn gives up its turn
## the next may not start for TOKEN_GAP s, or TOKEN_GAP_PUNISHED s if the
## boy landed blows on it during its turn. Simulated time (physics frames).
static var _token_free_at: Dictionary = {}   # target id -> physics frame
const TOKEN_GAP := 0.35
const TOKEN_GAP_PUNISHED := 0.9
var _hit_on_turn := false
## Delayed strikes (souls-like): some swipes and lunges hold their wind-up
## longer, but never silently: a white glint flashes in the eyes
## DELAY_CUE s before the blow, so the late timing is readable, not memorised.
var delay_chance: float = 0.0
var _delay: float = 0.0
var _delay_cued := false
const DELAY_EXTRA := 0.45
const DELAY_CUE := 0.25
var _wait_time := 0.0
var state_time: float = 0.0
var current: String = ""
var attack_hit_done: bool = false
var last_result: String = ""
var target: Player
var circle_dir: float = 1.0
## tactics (JinnBrain, LimboAI): current tactic, retreat timer, ring slot
## angle, and what the jinn PERCEIVES of the boy (delayed by its reaction
## time: it never reads inputs, it sees the past ~0.25 s)
var tactic := "ring"
var retreat_t := 0.0
var ring_angle := NAN
var reaction_delay := 0.25
var _brain: BTPlayer
var _brain_acc := 0.0
var _seen: Array = []          # [time, position, state, stamina] samples
var _rolls: Array[float] = []  # side (+1/-1) of the boy's recent rolls
var _was_dodging := false
var circle_time: float = 1.0
var stagger_time: float = 0.0
var knock_velocity: Vector3 = Vector3.ZERO
var burn_time: float = 0.0
var burn_tick: float = 0.0
var chill_time: float = 0.0
var chill_multiplier: float = 1.0
var fx_parent: Node
var damage_taken_total: float = 0.0
var immune_hits: int = 0

var _smoke_mat: ShaderMaterial
var _veil_mat: ShaderMaterial
var _veil: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _visual: Node3D
var _flash: float = 0.0
var _rng := RandomNumberGenerator.new()
var _arm_r: Node3D
var _arm_l: Node3D
var _gold_rings: Array[Node3D] = []
var _ring_gold := Color(1.0, 0.8, 0.3)
var _wisps: CPUParticles3D
## Golden rings orbiting the smoke (the King has more).
var ring_count: int = 3
var _immune_popup_at: int = -10000
var _recent: Array[String] = []
var _anim: AnimationPlayer
var _anim_clip := ""
var _exag: Exaggerate
var _gait := ""
var _pace := Vector2.ZERO
var _inertia: BoyInertia
var _pool: MeshInstance3D
var _pool_mat: StandardMaterial3D
var _emitters: Array = []
var _eyes: Array = []
var _skel: Skeleton3D
## Head bone anchor (crowns etc. ride on it).
var head_anchor: Node3D
var hidden := false
var _vanish_cd := 0.0
var _ambush_at := Vector3.ZERO
var _range_cd := 0.0
## Posture (Sekiro-style, big jinn only; 0 = off): parries and heavy blows
## fill it, it drains when the jinn is left alone. Full = the smoke buckles
## (long stagger) and the next blade hit is a deathblow.
## Climbable (Shadow of the Colossus): a solid body on the world layer that
## moves with the jinn, so the boy can climb it and stab; it shakes him.
var climbable := false
var shaking := false
var _climb_body: AnimatableBody3D
var _shake_t := 0.0
const SHAKE_EVERY := 3.2
const SHAKE_FOR := 0.9
## DS3: a parried attacker is open to a riposte for its parry stagger.
var riposte_open := false
var max_posture: float = 0.0
var posture: float = 0.0
var broken := false
var _posture_idle := 0.0
const POSTURE_PARRY := 34.0
const POSTURE_HEAVY := 18.0
const POSTURE_LIGHT := 4.0
const POSTURE_DRAIN := 9.0        # per second, after POSTURE_GRACE
const POSTURE_GRACE := 2.5
const BROKEN_TIME := 2.6
const DEATHBLOW_HEAL := 18.0
const DEATHBLOW_STAMINA := 35.0


func _ready() -> void:
	add_to_group("jinn")
	hp = max_hp
	collision_layer = Combat.LAYER_JINN
	collision_mask = Combat.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = 2.2 * visual_scale / DEFAULT_VISUAL_SCALE
	shape.shape = cap
	shape.position = Vector3(0, cap.height * 0.5, 0)
	add_child(shape)
	home = global_position if is_inside_tree() else position
	if climbable:
		_build_climb_body(cap)
	_build_visual()
	if fx_parent == null:
		fx_parent = get_parent()
	_rng.seed = hash(get_instance_id())


func _build_climb_body(cap: CapsuleShape3D) -> void:
	_climb_body = AnimatableBody3D.new()
	_climb_body.sync_to_physics = false
	_climb_body.collision_layer = Combat.LAYER_WORLD
	_climb_body.collision_mask = 0
	_climb_body.set_meta("climb_carrier", true)
	_climb_body.set_meta("jinn", self)
	var cs := CollisionShape3D.new()
	var c2 := CapsuleShape3D.new()
	c2.radius = cap.radius + 0.12
	c2.height = cap.height + 0.2
	cs.shape = c2
	cs.position = Vector3(0, c2.height * 0.5, 0)
	_climb_body.add_child(cs)
	add_child(_climb_body)
	add_collision_exception_with(_climb_body)


## Someone is clinging to this jinn's body.
func carrying_player() -> bool:
	return target != null and target.climb_carrier == _climb_body and target.state == Player.State.CLIMB


func _tick_shake(delta: float) -> void:
	if _climb_body == null:
		return
	if carrying_player() and state != S.DEAD and state != S.STAGGER:
		_shake_t += delta
		shaking = fmod(_shake_t, SHAKE_EVERY) > SHAKE_EVERY - SHAKE_FOR
		if shaking:
			# a violent twist and lurch: the carried boy swings with it
			rotate_y(sin(_shake_t * 22.0) * 2.2 * delta)
	else:
		_shake_t = 0.0
		shaking = false


func is_dead() -> bool:
	return state == S.DEAD


func _target_in_territory(margin: float = 0.0) -> bool:
	if target == null:
		return false
	return Combat.flat(target.global_position - home).length() <= aggro_radius + margin


func telegraph_time(name: String) -> float:
	return float(attacks[name]["telegraph"]) / tempo + (_delay if name == current else 0.0)


## The Jinn King has fallen: stop fighting, kneel, become recruitable.
func subdue() -> void:
	if state == S.DEAD:
		return
	subdued = true
	ai_enabled = false
	remove_from_group("jinn")
	add_to_group("subdued_jinn")
	collision_layer = 0
	burn_time = 0.0
	_enter(S.SUBDUED)
	_eye_mat.albedo_color = Color(0.7, 0.95, 1.0)
	# The shadow lifts: core softens, rim turns pale turquoise.
	_smoke_mat.set_shader_parameter("core_color", Color(0.1, 0.1, 0.22))
	_smoke_mat.set_shader_parameter("rim_color", Color(0.5, 0.85, 0.95))
	_eye_mat.albedo_color = Color(0.6, 0.95, 1.0)


func state_name() -> String:
	return S.keys()[state]


## Start an attack immediately (used by tests and scripted encounters).
func force_attack(name: String) -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Player
	_face(Combat.flat(target.global_position - global_position), 1.0)
	_begin_telegraph(name)


## Water slows movement without changing telegraph durations. Server-friendly
## numeric status effect; no physical particle simulation required.
func apply_chill(seconds: float, speed_multiplier: float = 0.6) -> void:
	chill_time = maxf(chill_time, seconds)
	chill_multiplier = minf(chill_multiplier, speed_multiplier)


## A blade has gone into it: where, how fast, how hard ("point", "velocity",
## "amount", "impact", "stagger"), whatever it does about it.
signal struck(info: Dictionary)


func take_damage(info: Dictionary) -> void:
	if state == S.DEAD or hidden:
		return
	var amount: float = info.get("amount", 0.0)
	var element: int = info.get("element", Combat.Element.NONE)
	var stagger: int = info.get("stagger", 0)
	if not Combat.harms_jinn(element):
		_pass_through(info, element)
		return
	if element == Combat.Element.WATER:
		# Water extinguishes burn and reduces movement temporarily.
		burn_time = 0.0
		apply_chill(float(info.get("chill_seconds", 2.0)), 0.6)
	if state == S.STAGGER:
		amount *= 1.25
	var deathblow := false
	if target and _token.get(target.get_instance_id()) == self:
		_hit_on_turn = true
	if broken and info.get("melee", false):
		# deathblow: the blade finds the heart of the buckled smoke
		amount = maxf(amount * 3.0, max_hp * 0.35)
		broken = false
		posture = 0.0
		deathblow = true
		# Doom Eternal's aggressive resources: the finisher pays out
		if target and is_instance_valid(target) and not target.is_dead():
			target._heal(DEATHBLOW_HEAL)
			target._restore_stamina(DEATHBLOW_STAMINA)
		Fx.ring(fx_parent, global_position, Color(1.0, 0.9, 0.55, 0.9), 3.2, 0.35)
		Juice.hitstop(0.16)
		Juice.shake(0.55)
	elif info.has("posture_dmg"):
		# the blade's own posture damage (CombatMath: MV_posture x K x A)
		add_posture(float(info["posture_dmg"]))
	elif info.get("melee", false):
		add_posture(POSTURE_HEAVY if stagger >= 2 else POSTURE_LIGHT)
	hp = maxf(0.0, hp - amount)
	damage_taken_total += amount
	health_changed.emit(hp, max_hp)
	_flash = 1.0
	var from: Vector3 = info.get("from", global_position)
	var push := Combat.flat(global_position - from).normalized()
	var knock: float = info.get("knockback", 1.5)
	knock_velocity = push * knock
	# a directional flinch from where the blade came from (additive spring)
	if _flinch and info.has("velocity"):
		var hv: Vector3 = info["velocity"]
		if hv.length() > 0.01:
			var h_local := global_basis.inverse() * hv.normalized()
			var arm := global_basis.inverse() * ((info.get("point", global_position) as Vector3) - global_position)
			_flinch.hit(h_local, float(info.get("impact", 1.0)) * clampf(pow(60.0 / mass, 1.0 / 3.0), 0.3, 1.5), clampf(arm.cross(h_local).y * 3.0, -1.0, 1.0))
		struck.emit(info)
	var col := Color(1, 1, 1)
	if element == Combat.Element.FIRE:
		col = Color(1, 0.55, 0.2)
	elif element == Combat.Element.WIND:
		col = Color(0.6, 0.95, 1.0)
	elif element == Combat.Element.WATER:
		col = Combat.ELEMENT_COLORS[Combat.Element.WATER]
	if info.get("counter", false):
		col = Color(1, 0.95, 0.4)
	if deathblow:
		col = Color(1.0, 0.85, 0.35)
	Fx.popup(fx_parent, global_position + Vector3(0, 2.3, 0), str(roundi(amount)), col, 84 if deathblow else (72 if amount >= 25 else 56))
	if hp <= 0.0:
		_die()
		_hurled(info, push)
		return
	# Stagger >= 2, or wind stagger >= 1 during a telegraph, interrupts it (what
	# a blade does: _reel).
	var interrupts := stagger >= 2 or (stagger >= 1 and (state == S.TELEGRAPH and element == Combat.Element.WIND or state == S.RECOVER or state == S.CIRCLE))
	if interrupts and not broken:
		_stagger(0.6 + 0.15 * stagger)
	if info.has("velocity"):
		_reel(info, stagger)


## Steel, Wind and Fire pass through the smoke: no damage, no burn.
## Wind still pushes the jinn back (crowd control, not harm).
func _pass_through(info: Dictionary, element: int) -> void:
	immune_hits += 1
	if info.get("sign", false):
		# the Fire sign: no harm (smokeless fire), but the blast throws the
		# jinn back, strains its posture and breaks a wind-up
		var src: Vector3 = info.get("from", global_position)
		knock_velocity = Combat.flat(global_position - src).normalized() * float(info.get("knockback", 4.0)) * clampf(pow(60.0 / mass, 1.0 / 3.0), 0.3, 1.5)
		add_posture(float(info.get("posture_dmg", 10.0)))
		if state == S.TELEGRAPH and not broken:
			_stagger(0.5)
		return
	if element == Combat.Element.WIND:
		var from: Vector3 = info.get("from", global_position)
		knock_velocity = Combat.flat(global_position - from).normalized() * float(info.get("knockback", 1.5))
	Fx.burst(fx_parent, global_position + Vector3(0, 1.2, 0), Color(0.3, 0.2, 0.45, 0.4), 1.0, 0.35)
	if Time.get_ticks_msec() - _immune_popup_at > 600:
		_immune_popup_at = Time.get_ticks_msec()
		Fx.popup(fx_parent, global_position + Vector3(0, 2.3, 0), "immune", Color(0.75, 0.7, 0.85), 40)
	immune_hit.emit(element)


func _physics_process(delta: float) -> void:
	var pace := 1.0
	if held > 0.0:
		if _held_in > 0:
			_held_in -= 1
		else:
			held -= delta
			pace = HOLD_PACE
	delta *= pace
	_row_for = maxf(_row_for - delta, 0.0)
	_steady = maxf(_steady - delta, 0.0)
	state_time += delta
	_vanish_cd = maxf(0.0, _vanish_cd - delta)
	_range_cd = maxf(0.0, _range_cd - delta)
	if chill_time > 0.0:
		chill_time = maxf(0.0, chill_time - delta)
		if chill_time <= 0.0:
			chill_multiplier = 1.0
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player") as Player
	_tick_burn(delta)
	_tick_posture(delta)
	_tick_shake(delta)
	_perceive(delta)
	retreat_t = maxf(0.0, retreat_t - delta)
	_unaware = maxf(0.0, _unaware - delta)
	var stands := _unaware > 0.0 and state != S.STAGGER and state != S.DEAD
	if ai_enabled and state in [S.CIRCLE, S.CHASE] and not stands:
		if _brain == null:
			_brain = JinnBrain.build_player(self)
		_brain_acc += delta
		if _brain_acc >= 1.0 / JinnBrain.HZ:
			_brain_acc = 0.0
			_brain.update(1.0 / JinnBrain.HZ)
	var h := Vector3.ZERO
	match S.SUBDUED if stands else state:
		S.IDLE:
			if ai_enabled and target and not target.is_dead() and _target_in_territory():
				_enter(S.CHASE)
		S.CHASE:
			h = _tick_chase(delta)
			if ai_enabled and not _target_in_territory(4.0):
				_enter(S.RETURN)
		S.RETURN:
			var back := Combat.flat(home - global_position)
			if back.length() < 0.6:
				_enter(S.IDLE)
			else:
				_face(back, 1.0 - exp(-6.0 * delta))
				h = back.normalized() * chase_speed
		S.SUBDUED:
			pass
		S.CIRCLE:
			h = _tick_circle(delta)
			if ai_enabled and not _target_in_territory(4.0):
				_enter(S.RETURN)
		S.TELEGRAPH:
			h = _tick_telegraph(delta)
		S.ATTACK:
			h = _tick_attack(delta)
		S.RECOVER:
			var rec: float = attacks[current]["recovery"]
			if state_time >= rec:
				_enter(S.CIRCLE if ai_enabled else S.IDLE)
		S.STAGGER:
			h = _thrown(delta)
			if state_time >= stagger_time:
				_enter(S.CIRCLE if ai_enabled else S.IDLE)
		S.DEAD:
			_smoke_mat.set_shader_parameter("dissolve", clampf(state_time / 1.2, 0.0, 1.0))
			if _veil_mat:
				_veil_mat.set_shader_parameter("dissolve", clampf(state_time / 0.85, 0.0, 1.0))
			for r in _gold_rings:
				r.scale = Vector3.ONE * maxf(0.01, 1.0 + state_time * 1.5)
			for e in _emitters:
				(e as CPUParticles3D).emitting = false
			if _pool_mat:
				_pool_mat.albedo_color.a = 0.85 * (1.0 - clampf(state_time / 1.2, 0.0, 1.0))
			_drive_anim(1.0 / 60.0)
			if _reels != "":
				_flies(delta, pace)
			if state_time > 1.3:
				defeated.emit(self)
				queue_free()
			return
	knock_velocity = knock_velocity.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * delta))
	velocity = (h + knock_velocity) * pace
	velocity.y = 0.0
	move_and_slide()
	_separate_from_player()
	_animate(delta)
	if _anim and pace < 1.0:
		_anim.speed_scale *= pace


func _has_token() -> bool:
	if target == null:
		return true
	var h: Variant = _token.get(target.get_instance_id())
	if h != self and (h == null or not is_instance_valid(h)) and Engine.get_physics_frames() < int(_token_free_at.get(target.get_instance_id(), 0)):
		return false
	return h == self or h == null or not is_instance_valid(h) or (h as Jinn).is_dead() or not (h as Jinn)._fighting()


func _fighting() -> bool:
	return state == S.TELEGRAPH or state == S.ATTACK or state == S.RECOVER or state == S.STAGGER and _token.values().has(self)


func _take_token() -> bool:
	if not _has_token():
		return false
	if target:
		_token[target.get_instance_id()] = self
	return true


func _release_token() -> void:
	for k in _token.keys():
		if _token[k] == self:
			_token.erase(k)
			var gap := TOKEN_GAP_PUNISHED if _hit_on_turn else TOKEN_GAP
			_token_free_at[k] = Engine.get_physics_frames() + int(gap * Engine.physics_ticks_per_second)
	_hit_on_turn = false


func _exit_tree() -> void:
	_release_token()


func _enter(s: int) -> void:
	if s != S.STAGGER:
		riposte_open = false
	if _strike_exception and s != S.ATTACK and target and is_instance_valid(target):
		remove_collision_exception_with(target)
		_strike_exception = false
	state = s
	state_time = 0.0
	means = ""
	_caught_at = -1.0
	if s != S.TELEGRAPH and s != S.ATTACK and s != S.RECOVER and s != S.STAGGER:
		_release_token()
	_ring.visible = s == S.TELEGRAPH
	if s == S.CIRCLE:
		circle_time = _rng.randf_range(0.8, 1.8)
		circle_dir = -1.0 if _rng.randf() < 0.5 else 1.0
	if s != S.TELEGRAPH and s != S.ATTACK:
		_eye_mat.albedo_color = JinnLook.GOLD


func _tick_chase(delta: float) -> Vector3:
	if target == null or target.is_dead():
		_enter(S.IDLE)
		return Vector3.ZERO
	var to := Combat.flat(target.global_position - global_position)
	_face(to, 1.0 - exp(-6.0 * delta))
	if to.length() < (5.2 if not _has_token() else 3.2):
		_enter(S.CIRCLE)
		return Vector3.ZERO
	# from range: throw fire or step into the shadows
	if ai_enabled and state_time > 1.0 and to.length() > 5.0 and to.length() < 13.0 and _range_cd <= 0.0 and attacks.has("fireball") and _take_token():
		_range_cd = 2.5
		_begin_telegraph("vanish" if attacks.has("vanish") and _vanish_cd <= 0.0 and _rng.randf() < 0.3 else "fireball")
		return Vector3.ZERO
	return to.normalized() * chase_speed * chill_multiplier


func _tick_circle(delta: float) -> Vector3:
	if target == null or target.is_dead():
		_enter(S.IDLE)
		return Vector3.ZERO
	var to := Combat.flat(target.global_position - global_position)
	var dist := to.length()
	_face(to, 1.0 - exp(-8.0 * delta))
	if means != "":
		_means_t += delta
		if dist <= blow_from(means):
			_begin_telegraph(means)
			return Vector3.ZERO
		if _means_t > CLOSES_FOR:
			_begin_telegraph("lunge" if attacks.has("lunge") else means)
			return Vector3.ZERO
		return to.normalized() * CLOSES_IN * chill_multiplier
	var tangent := Vector3(-to.z, 0, to.x).normalized() * circle_dir
	# waiting for the token: hold a wider ring and drift around the boy
	var waiting := not _has_token()
	var near := 4.6 if waiting else 2.6
	var far := 5.6 if waiting else 3.4
	var radial := 0.0
	if dist > far:
		radial = 1.0
	elif dist < near:
		radial = -0.7
	if tactic == "retreat" and retreat_t > 0.0:
		radial = -1.0
	# a ring slot: steer round the boy toward the assigned angle
	if waiting and not is_nan(ring_angle):
		var my_a := atan2(-to.z, -to.x)
		var off := angle_difference(my_a, ring_angle)
		if absf(off) > 0.2:
			tangent = Vector3(-to.z, 0, to.x).normalized() * -signf(off)
	var h := (tangent + to.normalized() * radial).normalized() * CIRCLE_SPEED * chill_multiplier * (0.75 if waiting else 1.0)
	if dist > (9.0 if waiting else 6.0):
		_enter(S.CHASE)
	elif state_time >= circle_time and ai_enabled:
		if _brain != null:
			pass       # JinnBrain decides when and what to attack
		elif _take_token():
			go_for(_choose_attack(dist))
		else:
			# feint now and then while waiting: a step in, then back to the ring
			_wait_time += delta
			if _wait_time > 1.6:
				_wait_time = 0.0
				circle_dir = -circle_dir
	return h


## What the jinn perceives of the boy, delayed by its reaction time.
func _perceive(_delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var now_t := Time.get_ticks_msec() / 1000.0 if Engine.get_physics_frames() == 0 else Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	_seen.append([now_t, target.global_position, target.state, target.stamina])
	while _seen.size() > 2 and now_t - float(_seen[1][0]) > reaction_delay:
		_seen.pop_front()
	# the side of each new roll (relative to this jinn), to punish repetition
	var dodging: bool = target.state == Player.State.DODGE
	if dodging and not _was_dodging:
		var to := Combat.flat(target.global_position - global_position)
		_rolls.append(signf(to.cross(target.dodge_dir).y))
		if _rolls.size() > 3:
			_rolls.pop_front()
	_was_dodging = dodging


func perceived() -> Array:
	return _seen[0] if not _seen.is_empty() else [0.0, target.global_position if target else global_position, 0, 100.0]


## Utility choice over this jinn's attacks (JinnUtility), from what it saw.
func utility_pick() -> String:
	var seen := perceived()
	var pos: Vector3 = seen[1]
	var to := Combat.flat(pos - global_position)
	var facing_away := 0.0
	if target:
		facing_away = clampf(0.5 + 0.5 * target._forward().dot(to.normalized()), 0.0, 1.0)
	var repeat := 0.0
	if _rolls.size() >= 3 and _rolls[0] == _rolls[1] and _rolls[1] == _rolls[2]:
		repeat = 1.0
	var ctx := {
		"dist": to.length(), "facing_away": facing_away,
		"recovering": int(seen[2]) in [Player.State.ATTACK, Player.State.HITSTUN], "stamina_low": float(seen[3]) < 15.0,
		"roll_repeat": repeat, "cooldown": {"vanish": 1.0 if _vanish_cd > 0.0 else 0.0, "fireball": 1.0 if _range_cd > 0.0 else 0.0},
		"recent": _recent,
	}
	var names: Array = []
	for n in attacks.keys():
		if n == "vanish" and _vanish_cd > 0.0:
			continue
		names.append(n)
	var pick := JinnUtility.pick(names, ctx, _rng)
	_recent.append(pick)
	if _recent.size() > 3:
		_recent.pop_front()
	return pick


## Range decides the options; never the same attack three times in a row,
## so the player has to read the telegraph instead of memorising a rhythm.
func _choose_attack(dist: float) -> String:
	var pick: String
	var r := _rng.randf()
	var can_vanish := attacks.has("vanish") and _vanish_cd <= 0.0
	var can_fire := attacks.has("fireball")
	if dist > 3.6:
		pick = "fireball" if can_fire and r < 0.45 else ("vanish" if can_vanish and r < 0.65 else "lunge")
	elif dist < 2.0:
		pick = "vanish" if can_vanish and r < 0.12 else ("burst" if r < 0.5 else "swipe")
	else:
		if can_vanish and r < 0.15:
			pick = "vanish"
		elif can_fire and r < 0.32:
			pick = "fireball"
		else:
			pick = "swipe" if _rng.randf() < 0.65 else "burst"
	if _recent.size() >= 2 and _recent[-1] == pick and _recent[-2] == pick:
		pick = "burst" if pick == "swipe" else "swipe"
	_recent.append(pick)
	if _recent.size() > 3:
		_recent.pop_front()
	return pick


## What it has in mind while it still goes nearer for it ("" = nothing), how long.
var means := ""
var _means_t := 0.0
var _step := -1.0                         # this blow's step (m; below 0: not decided yet)


## The farthest it strikes this blow from (m); 0 = from anywhere.
func blow_from(name: String) -> float:
	var s: Array = STEPS_IN.get((CLIPS.get(name, CLIPS["swipe"]) as Array)[0], [])
	return 0.0 if s.is_empty() else (float(s[0]) + float(s[1])) * 0.85 * visual_scale - INTO_HIM


## It strikes, or goes where it can strike from first.
func go_for(name: String) -> void:
	var from := blow_from(name)
	if state == S.CIRCLE and from > 0.0 and target and Combat.flat(target.global_position - global_position).length() > from:
		means = name
		_means_t = 0.0
	else:
		_begin_telegraph(name)


## The moment of the recording that is shown so long after the wind-up began.
func _blow_at(t: float) -> float:
	var clip: String = (CLIPS.get(current, CLIPS["swipe"]) as Array)[0]
	var tel := telegraph_time(current)
	var act: float = attacks[current]["active"]
	# it lands in the middle of the live time; the fire leaves the hand at its beginning
	var lands := tel if current == "fireball" else tel + act * 0.5
	return BoyBlow.at(t, lands, tel + act + float(attacks[current]["recovery"]), PackedFloat32Array(STRIKES[clip]))


## The way the blow's own step carries it in this tick (m/s). How long the step is
## is settled as the foot leaves the ground: who is out of reach by then is out of it.
func _steps_in(delta: float) -> Vector3:
	var s: Array = STEPS_IN.get((CLIPS.get(current, CLIPS["swipe"]) as Array)[0], [])
	if s.is_empty() or target == null or attack_hit_done or delta <= 0.0:
		return Vector3.ZERO
	var t := state_time + (telegraph_time(current) if state == S.ATTACK else 0.0)
	var now := smoothstep(float(s[2]), float(s[3]), _blow_at(t))
	if now <= 0.0:
		return Vector3.ZERO
	var gap := Combat.flat(target.global_position - global_position).length() - float(s[0]) * 0.85 * visual_scale + (INTO_HIM if _his_blade().is_empty() else -TO_BLADE)
	if _step < 0.0:
		_step = clampf(gap, 0.0, float(s[1]) * 0.85 * visual_scale)
	return _forward() * clampf(_step * (now - smoothstep(float(s[2]), float(s[3]), _blow_at(t - delta))), 0.0, maxf(gap, 0.0)) / delta


func _begin_telegraph(name: String) -> void:
	_limb_prev.clear()
	_step = -1.0
	if target:
		_token[target.get_instance_id()] = self
	current = name
	_delay = 0.0
	_delay_cued = false
	if (name == "swipe" or name == "lunge") and _rng.randf() < delay_chance:
		_delay = DELAY_EXTRA
	attack_hit_done = false
	last_result = ""
	_enter(S.TELEGRAPH)
	var col: Color = attacks[name]["color"]
	_eye_mat.albedo_color = col
	_smoke_mat.set_shader_parameter("warning_color", col)
	Juice.play("tel_" + name, global_position)
	_ring_mat.albedo_color = Color(col, 0.35)


func _tick_telegraph(delta: float) -> Vector3:
	var atk: Dictionary = attacks[current]
	var tel: float = telegraph_time(current)
	var p := clampf(state_time / tel, 0.0, 1.0)
	if p < 0.7 and target:
		_face(Combat.flat(target.global_position - global_position), 1.0 - exp(-10.0 * delta))
	var r: float = atk["range"]
	if current == "lunge":
		r = 1.2
	_ring.scale = Vector3(r * p, 1, r * p)
	_ring_mat.albedo_color.a = 0.2 + 0.5 * p
	var h := Vector3.ZERO
	if current == "lunge":
		h = -_forward() * 0.8 * (1.0 - p)  # pull back
	else:
		h = _steps_in(delta)
	if current == "vanish":
		_smoke_mat.set_shader_parameter("dissolve", smoothstep(0.35, 1.0, p))
	if _delay > 0.0 and not _delay_cued and state_time >= tel - DELAY_CUE:
		_delay_cued = true
		_eye_mat.albedo_color = Color(2.0, 2.0, 2.0)
		Fx.burst(fx_parent, global_position + Vector3(0, 1.9 * visual_scale / DEFAULT_VISUAL_SCALE, 0) + _forward() * 0.2, Color(1, 1, 1, 0.9), 0.5, 0.12)
		Juice.play("tel_swipe", global_position, 1.6)
	if state_time >= tel:
		_enter(S.ATTACK)
		_eye_mat.albedo_color = Color(1, 1, 1)
	return h


func _tick_attack(delta: float) -> Vector3:
	var atk: Dictionary = attacks[current]
	var active: float = atk["active"]
	var h := Vector3.ZERO
	match current:
		"swipe":
			if _limbs_reach_target():
				if state_time <= delta_guard():
					Fx.burst(fx_parent, global_position + _forward() * 1.3 + Vector3(0, 1.0, 0), Color(0.2, 0.1, 0.3, 0.7), 1.4, 0.2, Vector3(1.5, 0.4, 1))
				h = _steps_in(delta)
				_sweep_limbs(atk, LIMBS_ARMS)
			elif not attack_hit_done:
				attack_hit_done = true
				Fx.burst(fx_parent, global_position + _forward() * 1.3 + Vector3(0, 1.0, 0), Color(0.2, 0.1, 0.3, 0.7), 1.4, 0.2, Vector3(1.5, 0.4, 1))
				_try_hit(atk)
		"lunge":
			var dash: float = atk["dash_speed"] * chill_multiplier
			h = _forward() * dash
			if not attack_hit_done:
				_try_hit(atk)
		"burst":
			if not attack_hit_done:
				attack_hit_done = true
				Fx.ring(fx_parent, global_position, Color(0.5, 0.25, 0.8, 0.7), float(atk["range"]))
				Fx.burst(fx_parent, global_position + Vector3(0, 1.0, 0), Color(0.02, 0.01, 0.04, 0.85), float(atk["range"]) * 0.8, 0.45)
				_try_hit(atk)
		"fireball":
			if not attack_hit_done:
				attack_hit_done = true
				# out of the hand that throws it
				var from := _bone_at("hand.r") if _posed.has("hand.r") else global_position + Vector3(0, 1.7, 0) * visual_scale / DEFAULT_VISUAL_SCALE + _forward() * 0.6
				from.y = maxf(from.y, global_position.y + 0.9)
				var aim := _forward()
				if target:
					aim = (target.global_position + Vector3(0, 0.9, 0) - from).normalized()
				Fireball.spawn(fx_parent, from, aim, atk, target, visual_scale / DEFAULT_VISUAL_SCALE)
		"vanish":
			return _tick_vanish()
		"ambush":
			if _limbs_reach_target():
				if state_time <= delta_guard():
					Fx.burst(fx_parent, global_position + _forward() * 1.2 + Vector3(0, 0.8, 0), Color(0.02, 0.01, 0.04, 0.8), 1.4, 0.25)
				h = _limb_lunge(atk, LIMBS_LEGS)
				_sweep_limbs(atk, LIMBS_LEGS)
			elif not attack_hit_done:
				attack_hit_done = true
				Fx.burst(fx_parent, global_position + _forward() * 1.2 + Vector3(0, 0.8, 0), Color(0.02, 0.01, 0.04, 0.8), 1.4, 0.25)
				_try_hit(atk)
	if state_time >= active:
		_enter(S.RECOVER)
	return h


## Melted into the ground for VANISH_TIME: intangible and invisible. Half a
## second before it returns, a pool opens behind the player (the tell).
func _tick_vanish() -> Vector3:
	if not hidden:
		_set_hidden(true)
		Fx.burst(fx_parent, global_position + Vector3(0, 0.5, 0), Color(0.02, 0.01, 0.04, 0.8), 1.6, 0.4)
		_vanish_cd = 7.0
	var warn_at := VANISH_TIME - 0.5
	if state_time >= warn_at and _ambush_at == Vector3.ZERO:
		var back := Vector3(0, 0, 1)
		if target:
			back = target.global_transform.basis.z
			back.y = 0.0
			back = back.normalized()
			_ambush_at = target.global_position + back * 2.0
			_ambush_at.y = global_position.y
		else:
			_ambush_at = global_position
		global_position = _ambush_at
		_pool.visible = true
		_pool_mat.albedo_color.a = 0.0
		Juice.play("tel_burst", _ambush_at, 0.7)
	if _ambush_at != Vector3.ZERO and _pool:
		_pool_mat.albedo_color.a = 0.85 * clampf((state_time - warn_at) / 0.4, 0.0, 1.0)
	if state_time >= VANISH_TIME:
		_set_hidden(false)
		_ambush_at = Vector3.ZERO
		if target:
			_face(Combat.flat(target.global_position - global_position), 1.0)
		_begin_telegraph("ambush" if attacks.has("ambush") else "swipe")
	return Vector3.ZERO


func _set_hidden(on: bool) -> void:
	hidden = on
	collision_layer = 0 if on else Combat.LAYER_JINN
	if on:
		remove_from_group("jinn")
	elif not subdued:
		add_to_group("jinn")
	if _visual:
		_visual.visible = not on
	if _pool:
		_pool.visible = not on
	for e in _emitters:
		(e as CPUParticles3D).emitting = not on
	if not on:
		_smoke_mat.set_shader_parameter("dissolve", 0.0)


# --- the jinn's limbs use the same swept collision as the boy's blade ---------
# (plan step 6): the forearm-to-claw segments for the swipe, shin-to-foot for
# the kick, swept between physics ticks against the boy's hurtboxes.
## [from bone, to bone, extension past the last bone (the ink claws)]
const LIMBS_ARMS := [["lowerarm.l", "hand.l", 1.25], ["lowerarm.r", "hand.r", 1.25]]
const LIMBS_LEGS := [["lowerleg.l", "foot.l", 1.3], ["lowerleg.r", "foot.r", 1.3]]
const CLAW_RADIUS := 0.14
const HAND := 0.20                        # the claws spread: so near the blade they are on it (m)
var _limb_prev := {}
var _strike_exception := false


func delta_guard() -> float:
	return 1.0 / Engine.physics_ticks_per_second + 1e-4


func _limbs_reach_target() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var hb = target.get("hurtboxes")
	return hb is Array and not (hb as Array).is_empty()


## World segment of a limb: from bone `a` to bone `b`, extended by `ext`
## (claws / toes past the last bone).
func _limb_segment(spec: Array) -> Array:
	var ia := _skel.find_bone(String(spec[0]))
	var ib := _skel.find_bone(String(spec[1]))
	if ia < 0 or ib < 0:
		return []
	var pa := _bone_at(spec[0])
	var pb := _bone_at(spec[1])
	return [pa, pa + (pb - pa) * float(spec[2])]


## Where a joint of its finished body is (stretched, stooping). The skeleton only
## knows that at the moment it is done; at any other it tells the clip's.
var _posed := {}


func _catch_pose() -> void:
	for b: String in _posed:
		_posed[b] = _skel.get_bone_global_pose(_skel.find_bone(b)).origin


func _bone_at(b: String) -> Vector3:
	return _skel.global_transform * (_posed.get(b, _skel.get_bone_global_pose(_skel.find_bone(b)).origin) as Vector3)


## A limb strike carries the body in: close the gap between the claws'
## reach and the boy over the active frames (like the boy's root motion),
## capped at 8 m/s. Returns the step velocity.
func _limb_lunge(atk: Dictionary, limbs: Array) -> Vector3:
	if target == null or attack_hit_done:
		return Vector3.ZERO
	# the claws' actual reach this tick (measured on the skeleton, not assumed)
	var reach := 0.3
	for spec in limbs:
		var seg := _limb_segment(spec)
		if not seg.is_empty():
			reach = maxf(reach, Combat.flat((seg[1] as Vector3) - global_position).length())
	var gap := Combat.flat(target.global_position - global_position).length() - reach - 0.1
	if gap <= 0.0:
		return Vector3.ZERO
	return _forward() * minf(gap / maxf(float(atk["active"]) * 0.6, 0.05), 9.0)


func _sweep_limbs(atk: Dictionary, limbs: Array) -> void:
	if attack_hit_done:
		return
	# the strike's contact: the two movement capsules may overlap for its
	# active frames (removed when the attack ends, _enter)
	if target and not _strike_exception:
		add_collision_exception_with(target)
		_strike_exception = true
	var space := get_world_3d().direct_space_state
	var dt := 1.0 / Engine.physics_ticks_per_second
	var blade := _his_blade()
	for spec in limbs:
		var seg := _limb_segment(spec)
		if seg.is_empty():
			continue
		var key := String(spec[1])
		var prev: Array = _limb_prev.get(key, seg)
		_limb_prev[key] = seg
		# he holds his blade in its way: that is what it meets first
		for k in 4 if not blade.is_empty() else 0:
			var u := (k + 1) / 4.0
			var g := Geometry3D.get_closest_points_between_segments((prev[0] as Vector3).lerp(seg[0], u), (prev[1] as Vector3).lerp(seg[1], u), blade[0], blade[1])
			if g[0].distance_to(g[1]) < HAND and Combat.in_arc(global_position, _forward(), target.global_position, float(atk["range"]) + 2.0, float(atk["arc"])):
				attack_hit_done = true
				clash_at = g[1]
				last_result = target.receive_attack(atk, self)
				_resolve_hit_result()
				return
		var chest := global_position + Vector3.UP * 0.9 * visual_scale / DEFAULT_VISUAL_SCALE
		for hit in BladeSweep.sweep(space, prev[0], prev[1], seg[0], seg[1], dt, [], Combat.LAYER_WORLD, chest, CLAW_RADIUS):
			if (hit["hurtbox"] as Hurtbox).target != target:
				continue
			# (his left arm is up beside the blade: the blade takes it, not the elbow)
			if not blade.is_empty() and (hit["hurtbox"] as Hurtbox).region == "arm":
				continue
			attack_hit_done = true
			last_result = target.receive_attack(atk, self)
			_resolve_hit_result()
			return


func _try_hit(atk: Dictionary) -> void:
	if target == null or target.is_dead():
		return
	if not Combat.in_arc(global_position, _forward(), target.global_position, float(atk["range"]) + 0.4, float(atk["arc"])):
		return
	attack_hit_done = true
	last_result = target.receive_attack(atk, self)
	_resolve_hit_result()


## How the boy met the blow decides what the jinn does next.
func _resolve_hit_result() -> void:
	if last_result in ["blocked", "parried"]:
		clash = [clash_at if clash_at != Vector3.INF else _meets_him(), _forward(), last_result, Engine.get_physics_frames()]
	clash_at = Vector3.INF
	if last_result in ["blocked", "parried", "dodged", "perfect_dodge", "deflected", "ice_block"]:
		retreat_t = 1.1
	match last_result:
		"blocked":
			if STRIKES.has(CLIPS.get(current, CLIPS["swipe"])[0]) and not current in ["fireball", "burst"] and visual_scale < REEL_BIG.y:
				_springs_back()
		"parried":
			_stagger(STAGGER_PARRIED)
			riposte_open = true
			add_posture(POSTURE_PARRY)
			knock_velocity = -_forward() * 4.0
		"deflected":
			_stagger(0.6)
			knock_velocity = -_forward() * 5.0
		"perfect_dodge":
			pass


## Its blow has been caught on his blade. (The claws used to go on through blade
## and boy and came out behind him.) They stay on it for a moment, then the arm
## flies back the way it came, and the foot that had come forward goes back with
## it: the recording runs backwards, fast at first and slower and slower.
const CAUGHT := 0.07                      # so long the two hold each other (s)
const SPRINGS := Vector2(0.42, 0.85)      # so long it takes (s), so much of the way back to where the arm set off
const THROWN_BACK := 2.4                  # m/s
var clash := []                           # the last one: [where, which way the blow went, "blocked" or "parried", the tick]
var clash_at := Vector3.INF
var _caught_at := -1.0                    # the moment of the recording it was stopped at (below 0: nothing did)


func _springs_back() -> void:
	var at := _blow_at(state_time + telegraph_time(current))
	_enter(S.RECOVER)
	_caught_at = at
	hold(CAUGHT)
	knock_velocity = -_forward() * THROWN_BACK * clampf(pow(60.0 / mass, 1.0 / 3.0), 0.5, 1.2)


## His blade, if he holds it between himself and this one.
func _his_blade() -> Array:
	if target == null or target._forward().dot(Combat.flat(global_position - target.global_position).normalized()) < 0.35:
		return []
	return target.blade_in_the_way()


## The raking arm goes for the blade that is held up to it (ClawAim).
const AIMS := Vector2(0.50, 0.59)         # between these moments of the recording it is drawn to it


func _aims(delta: float) -> void:
	if _aim == null:
		return
	var w := 0.0
	if CLIPS.get(current, CLIPS["swipe"])[0] == "ink/InkRake":
		if state == S.TELEGRAPH or state == S.ATTACK:
			var blade := _his_blade()
			if not blade.is_empty():
				_aim.line = blade
				w = smoothstep(AIMS.x, AIMS.y, _blow_at(state_time + (telegraph_time(current) if state == S.ATTACK else 0.0)))
		elif state == S.RECOVER and _caught_at >= 0.0:
			w = 1.0 - smoothstep(0.0, 0.5, state_time / SPRINGS.x)
	_aim.share = move_toward(_aim.share, w, delta / 0.07)


## Where the two of them touch, when nothing better is known: before his chest.
func _meets_him() -> Vector3:
	return target.global_position + (global_position - target.global_position).normalized() * 0.35 + Vector3.UP * 0.95


func add_posture(amount: float) -> void:
	if max_posture <= 0.0 or state == S.DEAD or broken:
		return
	posture = minf(max_posture, posture + amount)
	_posture_idle = 0.0
	if posture >= max_posture:
		broken = true
		_stagger(BROKEN_TIME)
		Fx.burst(fx_parent, global_position + Vector3(0, 1.4 * visual_scale / DEFAULT_VISUAL_SCALE, 0), Color(1.0, 0.85, 0.4, 0.9), 2.0, 0.3)
		Fx.popup(fx_parent, global_position + Vector3(0, 2.8 * visual_scale / DEFAULT_VISUAL_SCALE, 0), "BROKEN", Color(1.0, 0.85, 0.4), 60)
		Juice.play("parry", global_position)


func _tick_posture(delta: float) -> void:
	if max_posture <= 0.0:
		return
	if broken and state != S.STAGGER:
		broken = false          # the window closed: the smoke pulls itself together
		posture = max_posture * 0.5
	_posture_idle += delta
	if not broken and _posture_idle > POSTURE_GRACE:
		posture = maxf(0.0, posture - POSTURE_DRAIN * delta)


func _stagger(duration: float) -> void:
	_reels = ""
	stagger_time = duration
	_enter(S.STAGGER)
	_eye_mat.albedo_color = Color(0.35, 0.3, 0.4)


var _reels := ""                          # what throws it just now
var _row := 0                             # so many light ones one after the other
var _row_for := 0.0
var _steady := 0.0
var _way := PackedVector2Array()
var _way_yaw := 0.0


## The cut throws it: which way the blade went and which way he pushes.
func _reel(info: Dictionary, stagger: int) -> void:
	var heavy := stagger >= 1
	if visual_scale >= (REEL_BIG.y if heavy else REEL_BIG.x):
		return
	if not heavy and _steady > 0.0 and (state == S.ATTACK or state == S.TELEGRAPH and state_time > telegraph_time(current) * REEL_LATE):
		return
	var away := Combat.flat(global_position - (info["from"] as Vector3)).normalized()
	var cut := Combat.flat(info["velocity"]).normalized()
	var push := away * (0.6 if heavy else 0.75) + cut * (0.8 if heavy else 0.65)
	if push.length() < 0.3:
		push = away
	var what: Array = REELS["heavy" if heavy else "light"]
	var clip: String = what[0] + ("R" if (global_basis.inverse() * push).x > 0.0 else "L")
	if _anim == null or not _anim.has_animation(clip):
		return
	_row = _row + 1 if _row_for > 0.0 else 1
	_row_for = 2.5
	if heavy or _row >= 3:
		_row_for = 0.0
		_steady = float(what[1]) + STEADY
	var open_ := maxf(stagger_time - state_time, 0.0) if state == S.STAGGER and (riposte_open or broken) else 0.0
	_stagger(maxf(float(what[1]), open_))
	_reels = clip
	_anim_clip = ""                                                    # (thrown once more: from the beginning)
	_way = _anim.get_animation(clip).get_meta("way", PackedVector2Array())
	if _way.size() > 1:
		var end := _way[_way.size() - 1]
		_way_yaw = Combat.yaw_for(push) - Combat.yaw_for(Vector3(-end.x, 0, -end.y))
		knock_velocity = Vector3.ZERO
	state_time = REEL_IN


## The blow that fells it throws it on its back, the way the blade went.
const HURLED := 3.4                       # (m/s: the best part of a metre)
const HURLED_IN := 0.15                   # so far into its fall it begins (the blow has already bent it)
const COMES_DOWN := 0.45                  # and it lies on its back so much later (s, by its own clock)
var _down := false


func _hurled(info: Dictionary, push: Vector3) -> void:
	if visual_scale >= REEL_BIG.y or not info.has("velocity"):
		return
	var way := push * 0.8 + Combat.flat(info["velocity"]).normalized() * 0.55
	if way.length() > 0.3:
		push = way.normalized()
	knock_velocity = push * HURLED * (1.0 if int(info.get("stagger", 0)) < 1 else 1.25)
	_way_yaw = Combat.yaw_for(-push)
	_reels = "ink/InkFall"


func _flies(delta: float, pace: float) -> void:
	rotation.y = rotate_toward(rotation.y, _way_yaw, 9.0 * delta)
	_anim.speed_scale = pace                                               # (the blade still holds it)
	knock_velocity = knock_velocity.lerp(Vector3.ZERO, 1.0 - exp(-(2.2 if state_time < COMES_DOWN else 9.0) * delta))
	if state_time >= COMES_DOWN and not _down:
		_down = true
		Juice.play("fall", global_position, clampf(1.10 - 0.12 * visual_scale, 0.75, 1.05), 2.0)
	velocity = knock_velocity * pace
	move_and_slide()
	if is_instance_valid(target) and target.hover_ground:
		global_position.y = target.hover_ground.height(global_position.x, global_position.z)


## Where its steps take it while it is thrown (m/s).
func _thrown(delta: float) -> Vector3:
	if _reels == "" or _way.size() < 2 or delta <= 0.0:
		return Vector3.ZERO
	rotation.y = rotate_toward(rotation.y, _way_yaw, 9.0 * delta)
	var d := (_way_at(state_time) - _way_at(state_time - delta)) * (0.85 * visual_scale)
	return Basis(Vector3.UP, _way_yaw) * Vector3(-d.x, 0, -d.y) / delta


func _way_at(t: float) -> Vector2:
	var f := clampf(t * 60.0, 0.0, _way.size() - 1.0)
	var i := mini(int(f), _way.size() - 2)
	return _way[i].lerp(_way[i + 1], f - i)


var held := 0.0
var _held_in := 0


## The blade is held in it for so long (s), from the next tick but one on.
func hold(seconds: float) -> void:
	held = maxf(held, seconds)
	_held_in = 1


## The finishing blow is on its way: open as it stands, it stays so until that
## has landed. One he has got behind has not noticed: it stands where it is.
func await_blow(seconds: float) -> void:
	if state == S.STAGGER:
		stagger_time = maxf(stagger_time, state_time + seconds)
	else:
		_unaware = seconds


var _unaware := 0.0


func _die() -> void:
	_enter(S.DEAD)
	_reels = ""
	if _climb_body:
		_climb_body.collision_layer = 0
	Juice.play("banish", global_position)
	Juice.shake(0.3)
	collision_layer = 0
	_eye_mat.albedo_color = Color(0.2, 0.2, 0.2)
	Fx.burst(fx_parent, global_position + Vector3(0, 1.0, 0), Color(0.3, 0.15, 0.45, 0.8), 2.2, 0.8)


func _tick_burn(delta: float) -> void:
	if burn_time <= 0.0 or state == S.DEAD:
		_smoke_mat.set_shader_parameter("burn", 0.0)
		return
	burn_time -= delta
	burn_tick += delta
	_smoke_mat.set_shader_parameter("burn", 0.8)
	if burn_tick >= 1.0:
		burn_tick = 0.0
		hp = maxf(0.0, hp - 3.0)
		damage_taken_total += 3.0
		health_changed.emit(hp, max_hp)
		Fx.popup(fx_parent, global_position + Vector3(0, 2.1, 0), "3", Color(1, 0.5, 0.2), 44)
		if hp <= 0.0:
			_die()


func _separate_from_player() -> void:
	if target == null:
		return
	var to := Combat.flat(global_position - target.global_position)
	var min_d := radius + 0.45
	# during a limb strike the bodies may close to their physical size (the
	# claws reach ~0.5 m from the body; the normal spacing would keep them
	# from ever touching)
	if state == S.ATTACK and current in ["swipe", "ambush"]:
		min_d = radius * 0.5 + 0.3
	if to.length() < min_d and to.length() > 0.001:
		global_position += to.normalized() * (min_d - to.length())


func _forward() -> Vector3:
	return Combat.flat(-global_transform.basis.z).normalized()


func _face(dir: Vector3, weight: float) -> void:
	if dir.length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, Combat.yaw_for(dir), weight)


func _animate(delta: float) -> void:
	var tel_p := 0.0
	if state == S.TELEGRAPH:
		tel_p = clampf(state_time / telegraph_time(current), 0.0, 1.0)
	if _visual:
		# (its feet stand on the sand: it hovers no more)
		_visual.position.y = lerpf(_visual.position.y, 0.0, 1.0 - exp(-8.0 * delta))
	_drive_anim(delta)
	_flash = maxf(0.0, _flash - delta * 6.0)
	_smoke_mat.set_shader_parameter("flash", _flash * 0.8)
	_smoke_mat.set_shader_parameter("warning", tel_p * 0.55)
	# eyes flare to the attack colour during a telegraph
	var eye_col := Color(1, 1, 1)
	if state == S.TELEGRAPH:
		eye_col = Color(1, 1, 1).lerp(attacks[current]["color"], tel_p)
	for e in _eyes:
		((e as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = eye_col
	# posture you can read: the golden rings heat toward white-hot and spin
	# faster as posture fills (big jinn only); broken = they gutter dark
	var pf := posture / max_posture if max_posture > 0.0 else 0.0
	if max_posture > 0.0 and (state == S.IDLE or state == S.CHASE or state == S.CIRCLE or state == S.RECOVER):
		_eye_mat.albedo_color = _ring_gold.lerp(Color(1.7, 1.5, 1.15), pf * pf)
	var excite := tel_p if state == S.TELEGRAPH else (0.6 if state == S.ATTACK else 0.0)
	JinnLook.spin(_gold_rings, delta, maxf(excite, pf * 0.45))


## `phase` (0..1): where in the clip it starts, when it was not playing yet.
func _jplay(clip: String, blend: float = 0.2, speed: float = 1.0, phase: float = 0.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if clip == _anim_clip and _anim.is_playing():
		_anim.speed_scale = speed
		return
	_anim_clip = clip
	if _inertia:
		_anim.play(clip, 0.0)
		_inertia.transition(blend * 0.6)
	else:
		_anim.play(clip, blend)
	if phase > 0.0:
		_anim.seek(phase * _anim.get_animation(clip).length)
	_anim.speed_scale = speed


## The gait that fits how it really moves over the ground: its feet carry it
## there, they do not slide. From one gait into the next in step.
func _go(delta: float) -> void:
	var v := Combat.flat(velocity - knock_velocity) / maxf(visual_scale * 0.85, 0.05)
	_pace = _pace.lerp(Vector2(v.dot(global_basis.x), v.dot(_forward())), 1.0 - exp(-9.0 * delta))
	var u := _pace.length()
	if u < 0.12:
		_stand()
		return
	var gait := "heavy" if visual_scale > 3.0 else "walk"
	if absf(_pace.x) > absf(_pace.y) * 0.7:
		gait = "right" if _pace.x > 0.0 else "left"
	elif visual_scale <= 3.0 and _pace.y > (1.15 if _gait in ["lope", "rush"] else 1.4):
		gait = "rush" if u > (2.9 if _gait == "rush" else 3.3) else "lope"
	var g: Array = GAITS[gait]
	var phase := fposmod(_anim.current_animation_position / maxf(_anim.current_animation_length, 0.01), 1.0) if _gait != "" and _anim.is_playing() else 0.0
	_gait = gait
	_jplay(g[0], 0.4, clampf(u / float(g[1]), 0.55, 2.0) * (-1.0 if gait in ["walk", "heavy"] and _pace.y < 0.0 else 1.0), phase)


## It waits, swaying: no two of them in step.
func _stand() -> void:
	_gait = ""
	_jplay("ink/InkStand", 0.6, 0.9 if visual_scale < 3.0 else 0.65, fposmod(home.x * 0.31 + home.z * 0.17, 1.0))


func _jscrub(clip: String, frac: float) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if clip != _anim_clip:
		_anim_clip = clip
		_anim.play(clip, 0.0)
		if _inertia:
			_inertia.transition(0.09)
	_anim.speed_scale = 0.0
	var length := _anim.get_animation(clip).length
	_anim.seek(clampf(frac, 0.0, 0.98) * length)


## Skeletal animation for every state. Attacks are scrubbed from the state
## timers so the hit lands on the clip's impact frame.
func _drive_anim(delta: float) -> void:
	if _anim == null:
		return
	_aims(delta)
	# (what was recorded needs no exaggerating)
	var ex := 0.0
	var clip_info: Array = CLIPS.get(current, CLIPS["swipe"])
	var clip: String = clip_info[0]
	var imp: float = clip_info[1]
	if state == S.RECOVER and _caught_at >= 0.0:
		var p := clampf(state_time / SPRINGS.x, 0.0, 1.0)
		if p >= 1.0:
			_go(delta)
			return
		_jscrub(clip, lerpf(_caught_at, minf(float(STRIKES[clip][0]), _caught_at), SPRINGS.y * (1.0 - pow(1.0 - p, 2.2))) / _anim.get_animation(clip).length)
		_gait = ""
		return
	if state in [S.TELEGRAPH, S.ATTACK, S.RECOVER] and STRIKES.has(clip):
		var tel := telegraph_time(current)
		var t := state_time + (0.0 if state == S.TELEGRAPH else (tel if state == S.ATTACK else tel + float(attacks[current]["active"])))
		_jscrub(clip, _blow_at(t) / _anim.get_animation(clip).length)
		_gait = ""
		if _exag:
			_exag.amount = lerpf(_exag.amount, ex, 1.0 - exp(-12.0 * delta))
		return
	match state:
		S.TELEGRAPH:
			var p := clampf(state_time / telegraph_time(current), 0.0, 1.0)
			_jscrub(clip, p * imp * 0.85)
			ex = 0.3 + 0.7 * p
		S.ATTACK:
			if current == "vanish":
				return
			var active: float = attacks[current]["active"]
			_jscrub(clip, imp * 0.85 + clampf(state_time / maxf(active, 0.01), 0.0, 1.0) * imp * 0.3)
			ex = 1.0
		S.RECOVER:
			var rec: float = attacks[current]["recovery"]
			var r := clampf(state_time / maxf(rec, 0.01), 0.0, 1.0)
			_jscrub(clip, imp * 1.15 + r * (0.95 - imp * 1.15))
			ex = lerpf(1.0, 0.3, r)
		S.CHASE, S.RETURN, S.CIRCLE:
			_go(delta)
		S.STAGGER:
			_gait = ""
			if _reels != "" and state_time > _anim.get_animation(_reels).length - 0.03:
				_stand()                                                    # (it gets its breath back)
			elif _reels != "":
				var new := _anim_clip != _reels
				_jplay(_reels, 0.055)
				if new:
					_anim.seek(state_time)
			else:
				_jplay("ink/InkReel", 0.08, 1.1)
		S.DEAD:
			_gait = ""
			if _reels == "":
				_jplay("ink/InkFall", 0.12, 0.8)
			elif _anim_clip != _reels:
				_jplay(_reels, 0.055)
				_anim.seek(HURLED_IN)
		S.SUBDUED:
			_gait = ""
			_jplay("Sit_Floor_Idle", 0.4, 0.8)
		_:
			_stand()
	if _exag:
		_exag.amount = lerpf(_exag.amount, ex, 1.0 - exp(-12.0 * delta))


var mass := 60.0
var resistance := 0.0
var _flinch: Flinch
var _aim: ClawAim


## [bone, child bone, radius (m, in the model's scale), region, damage x]
const HURTBOXES := [
	["head", "", 0.22, "head", 1.2], ["chest", "head", 0.26, "torso", 1.0], ["hips", "chest", 0.24, "torso", 1.0],
	["upperarm.l", "lowerarm.l", 0.09, "arm", 0.8], ["lowerarm.l", "wrist.l", 0.08, "arm", 0.8],
	["upperarm.r", "lowerarm.r", 0.09, "arm", 0.8], ["lowerarm.r", "wrist.r", 0.08, "arm", 0.8],
	["upperleg.l", "lowerleg.l", 0.11, "leg", 0.8], ["lowerleg.l", "foot.l", 0.09, "leg", 0.8],
	["upperleg.r", "lowerleg.r", 0.11, "leg", 0.8], ["lowerleg.r", "foot.r", 0.09, "leg", 0.8],
]


func _build_visual() -> void:
	var look := ShadowLook.build(self, visual_scale, ring_count)
	_visual = look["visual"]
	_smoke_mat = look["smoke_mat"]
	# _eye_mat drives the golden rings: they carry the attack colours.
	_eye_mat = look["ring_mat"]
	_ring_gold = _eye_mat.albedo_color
	_gold_rings = look["rings"]
	_wisps = look["wisps"]
	_emitters = look["emitters"]
	_eyes = look["eyes"]
	_anim = look["anim"]
	_exag = look["exag"]
	_inertia = look["inertia"]
	_pool = look["pool"]
	_pool_mat = look["pool_mat"]
	_skel = look["skel"]
	for spec: Array in LIMBS_ARMS + LIMBS_LEGS:
		for b: String in [spec[0], spec[1]]:
			_posed[b] = _skel.get_bone_global_pose(_skel.find_bone(b)).origin
	_skel.skeleton_updated.connect(_catch_pose)
	# where the blade can land (Hurtbox, bone-attached; movement collider apart)
	Hurtbox.add_to_skeleton(self, _skel, HURTBOXES, 1.0)
	# mass grows with the cube of size: a walker or the King barely moves
	mass = CombatMath.mass_for_scale(visual_scale / DEFAULT_VISUAL_SCALE)
	_flinch = Flinch.new()
	_skel.add_child(_flinch)
	_aim = ClawAim.new()
	_skel.add_child(_aim)
	head_anchor = BoneAttachment3D.new()
	(head_anchor as BoneAttachment3D).bone_name = "head"
	_skel.add_child(head_anchor)
	_jplay("Unarmed_Idle", 0.0, 0.6)
	# Telegraph ring on the ground.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 4
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring = MeshInstance3D.new()
	_ring.mesh = ring
	_ring.material_override = _ring_mat
	_ring.position = Vector3(0, 0.06, 0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


