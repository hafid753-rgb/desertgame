class_name Player
extends CharacterBody3D
## The playable character. All rules live here so they can later move to the
## server unchanged: inputs in, state out. See README for the control table.
##
## Combat:  Attack tap = combo, hold = heavy.  Dodge tap = dodge, hold = block;
##          block started <=150 ms before a hit = parry.  Hold Special = charge;
##          while holding: Attack = elemental attack, Dodge = elemental mobility.
##          Block + tap Special = elemental defense.
## Travel:  Jump.  Push into a wall = climb (stamina).  Climb past the top =
##          mantle.  In the air, tap Special = open the daraa and glide.

signal health_changed(hp: float, max_hp: float)
signal stamina_changed(stamina: float, max_stamina: float)
signal announced(text: String, color: Color)
signal died
## His blade has gone into somebody: whom, how hard (0 a light cut, 1 the last of
## a row, 2 a heavy one). The camera answers it (CameraRig).
signal sank_in(j: Node3D, hard: int)
## Journey: "act" with nothing to interact with = stop and read the sky.
signal read_sky

enum State { MOVE, ATTACK, HEAVY_CHARGE, GUARD, DODGE, CAST, MOBILITY, DEFENSE, HITSTUN, DEAD, AIR, CLIMB, MANTLE, GLIDE, SURF, SIGN }

const GRAVITY := 24.0
const BASE_SPEED := 4.6
const SPRINT_MULT := 1.55
const SPRINT_DELAY := 0.5
const SPRINT_COST := 14.0
## Out of breath he runs until this much of it is back. (With the key held down
## he sprinted for three ticks out of every 45: a twitch, again and again.)
const BREATH_BACK := 0.9
const BASE_STAMINA := 100.0
const STAMINA_REGEN := 45.0        # DS3: 45 per second
const STAMINA_DELAY := 0.7
const INPUT_BUFFER := 0.10
const TAP_MAX := 0.18
const PARRY_WINDOW := 0.15
const HEAVY_HOLD := 0.40
const CHARGE_TIERS: Array[float] = [0.35, 0.8, 1.4]
const PERFECT_DODGE_WINDOW := 0.22
const COUNTER_TIME := 1.0
const DODGE_TIME := 0.42
const DODGE_SPEED := 9.0
const DODGE_COST := 18.0
## The boy's roll in the journey: slower and heavier than the Room's dodge
## (owner: "dodge is too fast", "Kid animations are too fast"). A second at half
## the burst's speed covers the same ~3 m (distance = v T 2/3; BoyModel.ROLL_TIME).
const JOURNEY_ROLL_TIME := 1.0
## With no way given, or an eye on somebody and straight away from him, he does
## not turn his back on him to roll: he hops back on his feet, the sword between
## them (moves/HopBack is made for exactly this pace; tools: hop.py). He flew
## round by 180 degrees in a tenth of a second before every such roll.
const HOP_TIME := 0.70
const HOP_V := 3.2                          # m/s, 1.3 m in all
const HOP_PUSH := 0.12                      # s: he is off
const HOP_LAND := 0.34                      # ... down again
const HOP_STILL := 0.60                     # ... and stands
const HOP_AWAY := 0.8                       # (so much of the way he is given leads away from where he looks)
var hops := false
## The boy's tempo in the journey (owner: "Kid animations are too fast"). At a
## sprint his legs made 4.9 steps a second, where the runner his steps were
## recorded from makes 3.1, he had his full speed within three pictures, and
## the tip of his blade went at 45 m/s. Now he runs at 3.9 m/s and sprints at 5.4,
## a start, a stop and a turn take a body's time, and a leap as high as before
## (1.08 m) hangs in the air a fifth longer.
const JOURNEY_SPEED := 0.74
const JOURNEY_SPRINT := 1.38
const JOURNEY_SPRINT_DELAY := 1.2       # s at a run before he sprints: a held key is a full stick, so on a
                                        # keyboard he was sprinting nearly all the time
const JOURNEY_ACCEL := 14.0
const JOURNEY_DECEL := 12.0             # (he had come to rest in a fifth of a second, before his braking foot was down)
const JOURNEY_SKID := 26.0
## On the run the same key is a roll or the guard: until that is decided he
## runs on, a little slower, and into the roll he pushes himself off. (He stopped
## dead within one step, 5.4 to 1.2 m/s, stood there for as long as the key was
## down, and was off again at full speed in the next.)
const JOURNEY_TAP_SLOWS := 8.0          # m/s in a second
const JOURNEY_ROLL_PUSH := 45.0
const JOURNEY_GUARD_GRIP := 8.0        # on guard, step by step: a new way takes him a quarter of a second
const JOURNEY_DOWN := 3.8               # beaten he lies there so long
const JOURNEY_JUMP := 5.35              # as high as before (1.1 m), but .82 s in the air, not .71:
const JOURNEY_GRAVITY := 13.0          # nearer to a real leap (.94)
const JOURNEY_AIR := 0.6               # how much he can steer or brake in the air, of the Room's: a body there keeps its way
const JOURNEY_FACE := 0.65             # how quickly he comes round, of the Room's
## Journey attacks: every phase this much longer, and the final pose held. (A
## light cut comes once a second: a greatsword's pace, see COMBO.)
const ATTACK_SLOW: Dictionary = {"windup": 1.45, "active": 1.65, "recovery": 1.4}
## (The light cuts of a row `gathers` a little longer still: he sank into the
## second one faster than he struck.)
const FINISH_WINDUP := 0.72            # (s; the finishing blow in the journey, and the one from behind: he raises the sword over the jinn)
const FINISH_REST := 0.3               # (s; and stays down over him so much longer, before he gets up)
## How much longer it was when the strength of the blows was balanced (_blade_hit).
const ATTACK_SLOW_THEN := 1.025
## ... and its strength in the table is so much more. Measured from 35 places
## round him a light cut takes a quarter more than it did: the blade is slower.
const ATTACK_WEIGHT := 1.35
## Journey, locked on: his pace as a fraction of move_speed (a guarded walk).
const FIGHT_PACE := 0.42
const ATTACK_HOLD := 0.3
const JOURNEY_ROLL_SPEED := 0.5
## If the stick is still pushed that way he runs on as soon as his feet are
## under him, this far through the roll. (He stood dead still at the end of
## every roll and set off anew.)
const ROLL_UP := 0.85
const IFRAME_START := 0.03
const IFRAME_END := 0.43            # DS3: a roll grants 12 i-frames = 0.4 s
## DS3 stamina: 1 point is enough to act; an action may drive it to -60, and
## you cannot act again until it is back above 0 (same regen rate).
const STAMINA_FLOOR := -60.0
## DS3: hits landed during the enemy's active frames do +30%.
const COUNTER_HIT := 1.3
## Critical attacks (DS3 ripostes / backstabs). The sheet gives the mechanism
## (a weapon-specific critical multiplier), not one number: ~3x the heavy
## blow for a riposte and ~2.5x for a backstab (straight-sword class).
const RIPOSTE: Dictionary = {"windup": 0.28, "active": 0.14, "recovery": 0.62, "damage": 96.0, "range": 2.8, "arc": 360.0, "cost": 0.0, "lunge": 2.0, "stagger": 2}
const BACKSTAB: Dictionary = {"windup": 0.24, "active": 0.14, "recovery": 0.55, "damage": 80.0, "range": 2.0, "arc": 360.0, "cost": 0.0, "lunge": 1.5, "stagger": 2}
const RIPOSTE_RANGE := 2.6
const BACKSTAB_RANGE := 1.7
const LOCK_RANGE := 18.0
const VERTICAL_REACH := 1.8

# Traversal
const JUMP_VELOCITY := 7.2
const COYOTE_TIME := 0.12
## Jump pressed this long before touching down still jumps on the landing
## frame (Celeste-style jump buffer; pairs with coyote time).
const JUMP_BUFFER := 0.13
## Holding jump near the apex (|vy| below this) halves gravity (Celeste).
const APEX_BAND := 2.2
const AIR_CONTROL := 0.7
const CLIMB_SPEED := 1.7
const CLIMB_COST := 10.0
const CLIMB_IDLE_COST := 1.5
const CLIMB_START_PUSH := 0.18
const WALL_JUMP_COST := 12.0
const REGRAB_DELAY := 0.6
const MANTLE_TIME := 0.35
const GLIDE_FALL := 1.6
const GLIDE_SPEED := 6.0
const GLIDE_COST := 7.0
## Sand surfing on the shield (Journey style): starts by itself when running
## downhill on a slope steeper than SURF_MIN_DEG; ramping off a crest opens
## the daraa into a glide.
const SURF_MIN_DEG := 13.0
const SURF_EXIT_DEG := 5.0
const SURF_MAX := 21.0
const SURF_FRICTION := 0.22
const SURF_STEER := 2.2

## Attack timeline (docs/COMBAT_PLAN.md). Every attack is one record and the
## single source of truth: phases in seconds (windup -> active -> recovery),
## when the combo may continue (combo_open, fraction of recovery), when a roll
## may cancel it (cancel_open), how fast he may still turn in each phase
## (turn: deg/s for [anticipation, windup, active, recovery]), the stamina, the
## motion value (mv), posture damage, root motion (metres travelled through
## windup + active) and the hyperarmour window (seconds into the attack).
## Timing anchor: Dark Souls III's own animation data (heyobi/ds3-frame-dps):
## a chained straight-sword R1 cycles in 0.633 s, a greatsword's in ~1.02 s;
## the oversized takouba sits between them (~0.8 s per light attack).
const COMBO: Array[Dictionary] = [
	# horizontal sweep
	{"windup": 0.28, "gathers": 1.15, "active": 0.14, "recovery": 0.36, "damage": 10.0, "range": 2.3, "arc": 110.0, "cost": 16.0,
		"root": 0.45, "combo_open": 0.45, "cancel_open": 0.5, "turn": [540.0, 240.0, 45.0, 120.0],
		"mv": 1.0, "posture": 1.0, "hyper": [], "lunge": 0.0, "stagger": 0},
	# thrust: narrow, long reach
	{"windup": 0.30, "gathers": 1.2, "active": 0.10, "recovery": 0.45, "damage": 11.0, "range": 3.2, "arc": 50.0, "cost": 18.0, "thrust": true,
		"root": 0.7, "combo_open": 0.45, "cancel_open": 0.5, "turn": [540.0, 200.0, 30.0, 120.0],
		"mv": 1.15, "posture": 1.2, "hyper": [], "lunge": 0.0, "stagger": 0},
	# spinning cut (he has to turn half round before it: in .32 s his body and the
	# sword whirled round once at the speed of the cut itself)
	{"windup": 0.42, "gathers": 1.2, "active": 0.16, "recovery": 0.50, "damage": 18.0, "range": 2.7, "arc": 360.0, "cost": 20.0,
		"root": 0.4, "combo_open": 0.5, "cancel_open": 0.55, "turn": [480.0, 180.0, 60.0, 100.0],
		"mv": 1.2, "posture": 1.5, "hyper": [], "lunge": 0.0, "stagger": 1},
]
# overhead heavy: long readable windup, hyperarmour through the swing
const HEAVY_ATTACK: Dictionary = {"windup": 0.55, "active": 0.18, "recovery": 0.62, "damage": 32.0, "range": 2.8, "arc": 160.0,
	"cost": 30.0, "root": 0.8, "combo_open": 1.0, "cancel_open": 0.6, "turn": [360.0, 150.0, 20.0, 90.0],
	"mv": 1.7, "posture": 2.5, "hyper": [0.15, 0.75], "lunge": 0.0, "stagger": 2}
# Guard counter (Elden Ring): right after a block, the attack button answers
# with a fast heavy from the guard. It is the block's reward: short windup
# (the guard was the anticipation), hyperarmour through the windup, and the
# heaviest posture damage of any normal attack, so a counter or two breaks a
# stance and opens a riposte. Window: 0.6 s after the block.
const GUARD_COUNTER_WINDOW := 0.6
const GUARD_COUNTER: Dictionary = {"windup": 0.30, "active": 0.18, "recovery": 0.58, "damage": 26.0, "range": 2.8, "arc": 160.0,
	"cost": 20.0, "root": 0.9, "combo_open": 1.0, "cancel_open": 0.6, "turn": [600.0, 300.0, 20.0, 90.0],
	"mv": 1.5, "posture": 3.4, "hyper": [0.0, 0.9], "lunge": 0.0, "stagger": 2, "guard_counter": true}
# a fully charged heavy: the charge was the anticipation, so a short windup
const CHARGED_HEAVY_T := 0.6
const CHARGED_EXTRA_COST := 10.0
const CHARGED_MV := 2.6

@export var species_id: String = "cat"
## Journey mode (the Mauritanian Sahara single-player demo): the boy model,
## sword surfing on SPECIAL, braking on DODGE, a heavier two-handed sword,
## no elements, no species switching, no daraa glide. Off = "The Room".
@export var journey_mode: bool = false
var surf := SwordSurf.new()
var air_on_board := false
## Scripted moments (drinking at a well, resting): the body holds still and
## plays busy_anim until busy_until.
var busy_until := -1.0
var busy_anim := ""
var _busy_from := -1.0                  # until then he is on his way to where he does it (play_busy_at)
var _busy_walk := Vector3.ZERO          # that way (m), over so many seconds, and how he turns
var _busy_way := 0.0
var busy_yaw := 0.0                     # the way he looks while he does it

var species: Dictionary
var max_hp: float = 100.0
var hp: float = 100.0
var max_stamina: float = BASE_STAMINA
var stamina: float = BASE_STAMINA
var move_speed: float = BASE_SPEED
var sprint_mult := SPRINT_MULT
var sprint_delay := SPRINT_DELAY
var jump_velocity := JUMP_VELOCITY
var gravity := GRAVITY                 # (on foot; the riding sword has its own)
var climb_mult: float = 1.0
var element: int = Combat.Element.WATER

var state: int = State.MOVE
var state_time: float = 0.0
var now: float = 0.0

var combo_step: int = 0
var current_attack: Dictionary = {}
var is_heavy: bool = false
var attack_hit_done: bool = false
var queued_attack: bool = false
var attack_held: bool = false
var attack_press_time: float = -10.0
var buffered_attack_t: float = -10.0
var buffered_dodge_t: float = -10.0
var buffered_jump_t: float = -10.0

var dodge_held: bool = false
var guard_start: float = -10.0
var guard_absorbed: bool = false
var dodge_dir: Vector3 = Vector3.FORWARD
var dodge_started_at: float = -10.0
var perfect_used: bool = false

var special_held: bool = false
var special_start: float = -10.0
var charge_cancelled: bool = true
var cast_tier: int = 0
var cast_done: bool = false
var mobility_hits: Array = []
var _last_tier_sound: int = 0

var stamina_delay: float = 0.0
var sprint_time: float = 0.0
## Ground momentum (v2.0): speed builds up and bleeds off instead of
## snapping, sharp reversals skid, and hard landings cost a beat.
const GROUND_ACCEL := 30.0
const GROUND_DECEL := 38.0
const SKID_DECEL := 60.0
## Thrown right back at a run he brakes on one foot and pushes off the other
## way: that takes a body its time (it was over in 0.3 s, and the recorded
## runner had to be played two and a half times as fast as he is)
const TURN_FROM := 2.6                 # m/s
const TURN_TIME := Vector2(0.42, 0.062) # s, and s more for each m/s he had
const TURN_MOST := 1.5
const TURN_BRAKES := 0.42              # of that time he brakes, the rest he pushes off
var _turn_to := Vector3.ZERO           # the way he is turning back to (zero: he is not)
var _turn_rate := Vector2.ZERO         # how hard he brakes and pushes off (m/s2)
const LAND_LAG := 0.14
var ground_vel := Vector3.ZERO
var _went := Vector3.ZERO                # his own speed over the ground in the step before (without a blow's push)
var heading_for := 0.0                 # the speed he is about to have (m/s), for his model
var land_lag := 0.0
var _skid_puffed := false
var sprinting: bool = false
var winded := false
var hitstun_time: float = 0.0
## Struck, in the journey: the blow takes him with it, away from where it came
## from, and two or three steps catch him (the moves "Struck..." of the boy;
## each knows the way it goes). Before, whatever struck him, he ducked on the
## spot and was pushed along the sand.
var struck := ""                          # which of them ("" = none)
const STRUCK_HARD := 4.5                  # a blow that pushes harder than this (m/s) is a hard one
const STRUCK_PACE := 0.92
const STRUCK_STUN := Vector2(0.42, 0.68)  # he answers again once he has his feet under him (s: a light blow, a hard one)
const STRUCK_ASIDE := Vector2(62.0, 128.0)  # (deg from ahead: from here to there a blow comes from the side)
## Where it meets him both are held for a moment (s: a light blow, a hard one):
## he gives way under it, slowly, and then it throws him.
const STRUCK_HELD := Vector2(0.06, 0.11)
const STRUCK_HELD_PACE := 0.12
const STRUCK_REACH := 3.6                 # (m; a fire thrown from farther away holds nobody)
signal was_struck(push: Vector3, hard: bool)
var last_struck := -99.0                   # (player clock)
var _struck_yaw := 0.0
const STRUCK_TURN := Vector2(20.0, 8.0)    # how quickly it turns him (1/s): standing, down in a lunge
var _struck_turn := 20.0
var _struck_pace := 1.0
var knock_velocity: Vector3 = Vector3.ZERO
var _braced := 0.0                        # s: a blow is on his blade and has not moved him yet
var _braced_by := Vector3.ZERO
var counter_window: float = 0.0
var element_cooldown: float = 0.0
var last_input_usec: int = 0
var spawn_point: Vector3 = Vector3.ZERO

# Traversal state
var jump_requested: bool = false
var air_time: float = 0.0
var last_floor_time: float = 0.0
var wall_push_time: float = 0.0
var regrab_at: float = 0.0
var climb_normal: Vector3 = Vector3.BACK
var climb_velocity: Vector3 = Vector3.ZERO
## Climbing on something that moves (Shadow of the Colossus: the walker jinn
## is a level): the boy is carried by the body's motion each frame.
var climb_carrier: Node3D = null
## The jinn a riposte / backstab is aimed at (only it takes the critical).
var critical_target: Node3D = null
var _carrier_xf := Transform3D.IDENTITY
var _stab_cd := 0.0
var _carrier_vel := Vector3.ZERO
const WALL_KICK_REACH := 0.95
const STAB_COST := 9.0
const STAB_DAMAGE := 26.0
const STAB_POSTURE := 22.0
var mantle_from: Vector3 = Vector3.ZERO
var mantle_to: Vector3 = Vector3.ZERO
var air_horizontal: Vector3 = Vector3.ZERO
var surf_vel := Vector3.ZERO
var surf_vy := 0.0
var air_from_surf := false
var _surf_air_t := 0.0
var _surf_groove := Vector3.INF
var highest_y: float = 0.0

## Sword and shield come out for fights and go on the back after a calm spell.
const SHEATHE_AFTER := 5.0
const STEP_OFF := 2.0                  # m/s, up, off the riding sword
const DRAW_RANGE := 9.0
var last_combat_time: float = -100.0
var _hint_at: float = -100.0

## Nearest usable Interactable in range (shown on the HUD's ACT button).
var current_interactable: Interactable = null

var camera_rig: CameraRig
var lock_target: Node3D = null
var model: Node3D   # CreatureModel ("The Room") or BoyModel (journey)
var fx_parent: Node

## Session stats for the playtest report and the pause screen.
var stats: Dictionary = {
	"parries": 0, "perfect_dodges": 0, "hits_taken": 0, "blocks": 0, "casts": 0,
	"special_cancels": 0, "deaths": 0, "climb_m": 0.0, "glide_s": 0.0, "max_height_m": 0.0,
}


func _ready() -> void:
	add_to_group("player")
	collision_layer = Combat.LAYER_PLAYER
	collision_mask = Combat.LAYER_WORLD | Combat.LAYER_JINN
	floor_snap_length = 0.3
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.75
	shape.shape = cap
	shape.position = Vector3(0, 0.875, 0)
	add_child(shape)
	set_species(species_id)
	if fx_parent == null:
		fx_parent = get_parent()
	spawn_point = global_position


# --- Public API -------------------------------------------------------------

func set_species(id: String) -> void:
	species_id = id
	species = Species.get_data(id)
	max_stamina = BASE_STAMINA * float(species["stamina"])
	stamina = max_stamina
	move_speed = BASE_SPEED * float(species["speed"])
	if journey_mode:
		move_speed *= JOURNEY_SPEED
		sprint_mult = JOURNEY_SPRINT
		sprint_delay = JOURNEY_SPRINT_DELAY
		jump_velocity = JOURNEY_JUMP
		gravity = JOURNEY_GRAVITY
	climb_mult = float(species["climb"])
	if model:
		model.queue_free()
	model = BoyModel.new() if journey_mode else CreatureModel.new()
	add_child(model)
	model.build(species)
	if model is BoyModel:
		# where the jinn's limbs can land (same swept system as the blade)
		hurtboxes = Hurtbox.add_to_skeleton(self, (model as BoyModel).skel, BOY_HURTBOXES)
	stamina_changed.emit(stamina, max_stamina)


func next_species() -> void:
	if journey_mode:
		return
	var ids: Array = Species.DATA.keys()
	set_species(ids[(ids.find(species_id) + 1) % ids.size()])
	announced.emit(str(species["name"]), species["fur"])
	emote("peace")


func is_dead() -> bool:
	return state == State.DEAD


func charge_tier() -> int:
	if not is_charging():
		return 0
	var t := now - special_start
	var tier := 0
	for i in CHARGE_TIERS.size():
		if t >= CHARGE_TIERS[i]:
			tier = i + 1
	return tier


func charge_progress() -> float:
	if not is_charging():
		return 0.0
	var t := now - special_start
	var prev := 0.0
	for i in CHARGE_TIERS.size():
		if t < CHARGE_TIERS[i]:
			return i + (t - prev) / (CHARGE_TIERS[i] - prev)
		prev = CHARGE_TIERS[i]
	return 3.0


func is_charging() -> bool:
	return special_held and not charge_cancelled and state == State.MOVE


func is_invulnerable() -> bool:
	if state == State.ATTACK and critical_target != null:
		return true             # DS: ripostes and backstabs cannot be interrupted
	if state == State.DODGE:
		return state_time >= IFRAME_START and state_time <= IFRAME_END
	if state == State.MOBILITY:
		return element == Combat.Element.WIND or state_time < 0.25
	return state == State.MANTLE


func is_airborne() -> bool:
	return state == State.AIR or state == State.GLIDE


func state_name() -> String:
	return State.keys()[state]


func respawn() -> void:
	air_on_board = false
	busy_until = -1.0
	hp = max_hp
	stamina = max_stamina
	global_position = spawn_point
	velocity = Vector3.ZERO
	knock_velocity = Vector3.ZERO
	reset_physics_interpolation()
	_enter(State.MOVE)
	health_changed.emit(hp, max_hp)
	stamina_changed.emit(stamina, max_stamina)


## Called by enemies when their attack's active frames reach the player.
## Returns: "hit", "blocked", "parried", "deflected", "guard_break",
## "dodged", "perfect_dodge", "none".
func receive_attack(atk: Dictionary, attacker: Node3D) -> String:
	if state == State.DEAD:
		return "none"
	var dmg: float = atk.get("damage", 10.0)
	var from := attacker.global_position if attacker else global_position + _forward()
	if absf(from.y - global_position.y) > VERTICAL_REACH:
		return "none"
	var to_attacker := Combat.flat(from - global_position).normalized()
	var facing_ok := _forward().angle_to(to_attacker) < deg_to_rad(100.0)

	if is_invulnerable():
		if now - dodge_started_at <= PERFECT_DODGE_WINDOW and not perfect_used:
			perfect_used = true
			counter_window = COUNTER_TIME
			stats["perfect_dodges"] += 1
			announced.emit("PERFECT DODGE", Color(0.6, 1.0, 1.0))
			Fx.ring(fx_parent, global_position, Color(0.6, 1.0, 1.0, 0.6), 2.5)
			Juice.play("perfect", global_position)
			Juice.hitstop(0.1)
			return "perfect_dodge"
		return "dodged"

	if state == State.DEFENSE and facing_ok:
		if element == Combat.Element.WIND:
			Fx.burst(fx_parent, global_position + Vector3(0, 0.8, 0), Color(0.6, 0.95, 1.0, 0.5), 1.8)
			Juice.play("wind", global_position, 1.3)
			return "deflected"
		if element == Combat.Element.WATER:
			# Water absorbs one frontal strike and chills its attacker.
			if attacker and attacker.has_method("apply_chill"):
				attacker.apply_chill(2.0, 0.55)
			Fx.ring(fx_parent, global_position, Color(0.48, 0.85, 1.0, 0.75), 2.0)
			return "ice_block"
		if element == Combat.Element.EARTH:
			# Earth is sustain-focused: dampen damage rather than granting immunity.
			_take_damage(dmg * 0.5, -to_attacker * 1.2, 0.2)
			return "earth_guard"

	if (state == State.GUARD or state == State.DEFENSE) and facing_ok:
		guard_absorbed = true
		if state == State.GUARD and now - guard_start <= PARRY_WINDOW:
			counter_window = COUNTER_TIME
			_restore_stamina(10.0)
			stats["parries"] += 1
			announced.emit("PARRY!", Color(1.0, 0.95, 0.5))
			Fx.burst(fx_parent, global_position + _forward() * 0.6 + Vector3(0, 0.8, 0), Color(1, 0.95, 0.6, 0.9), 1.2, 0.2)
			if journey_mode:
				SlashFx.parry(fx_parent, global_position + _forward() * 0.7 + Vector3(0, 1.1, 0), _forward())
			Juice.play("parry", global_position)
			Juice.hitstop(0.12)
			Juice.shake(0.3)
			return "parried"
		var cost := dmg * 1.1
		if stamina >= cost:
			_spend(cost)
			stats["blocks"] += 1
			guard_counter_until = now + GUARD_COUNTER_WINDOW
			# (blade and claws hold each other for a moment; then it moves him)
			_braced = Jinn.CAUGHT if journey_mode and Juice.enabled_hitstop else 0.0
			_braced_by = -to_attacker * 2.5
			knock_velocity = Vector3.ZERO if _braced > 0.0 else _braced_by
			Fx.burst(fx_parent, global_position + _forward() * 0.5 + Vector3(0, 0.8, 0), Color(1, 1, 1, 0.6), 0.6, 0.15)
			Juice.play("block", global_position)
			Juice.shake(0.12)
			return "blocked"
		_spend(stamina)
		_take_damage(dmg * 0.5, -to_attacker * 4.0, 0.9, attacker)
		announced.emit("GUARD BROKEN", Color(1, 0.5, 0.4))
		return "guard_break"

	if in_hyperarmour():
		# hyperarmour: the blow lands but does not interrupt the swing
		_take_damage(dmg, -to_attacker * 0.3, 0.0)
		return "hyperarmour"
	_take_damage(dmg, -to_attacker * float(atk.get("knockback", 3.0)), float(atk.get("stun", 0.4)), attacker)
	return "hit"


## His blade while he holds it in the way of a blow, from its pommel to its point
## (what a jinn's claws meet first); empty when he does not.
func blade_in_the_way() -> Array:
	if state != State.GUARD or not (model is BoyModel):
		return []
	var tr: BladeTracker = model.get("blade")
	if tr == null or tr.valid < 1:
		return []
	return [tr.b1 - (tr.t1 - tr.b1) * 0.35, tr.t1]


func toggle_lock() -> void:
	if lock_target and is_instance_valid(lock_target):
		_set_lock(null)
		return
	var cands := _lock_candidates()
	_set_lock(cands[0] if not cands.is_empty() else null)


## Lock onto the nearest other candidate on one side of the screen
## (side = -1 left, +1 right), from a stick flick or a swipe.
func switch_target(side: float) -> void:
	if camera_rig == null or lock_target == null:
		return
	var cam := camera_rig.camera
	var cur_x := cam.unproject_position(lock_target.global_position).x
	var best: Node3D = null
	var best_dx := 1e9
	for c in _lock_candidates():
		if c == lock_target or cam.is_position_behind(c.global_position):
			continue
		var dx: float = (cam.unproject_position(c.global_position).x - cur_x) * side
		if dx > 4.0 and dx < best_dx:
			best_dx = dx
			best = c
	if best:
		_set_lock(best)


func cycle_target() -> void:
	var cands := _lock_candidates()
	if cands.is_empty():
		_set_lock(null)
		return
	var idx := cands.find(lock_target)
	_set_lock(cands[(idx + 1) % cands.size()])


## Tap on an enemy on screen to lock it.
func lock_at_screen(screen_pos: Vector2) -> bool:
	if camera_rig == null:
		return false
	var cam := camera_rig.camera
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var best: Node3D = null
	var best_d := 1.6
	for j in get_tree().get_nodes_in_group("jinn"):
		if j.is_dead():
			continue
		var p: Vector3 = j.global_position + Vector3(0, 1.0, 0)
		var along := (p - origin).dot(dir)
		if along < 0.0:
			continue
		var d := (origin + dir * along).distance_to(p)
		if d < best_d:
			best_d = d
			best = j
	if best:
		_set_lock(best)
		return true
	return false


# --- Main loop --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	now += delta
	state_time += delta
	counter_window = maxf(0.0, counter_window - delta)
	sign_cd = maxf(0.0, sign_cd - delta)
	element_cooldown = maxf(0.0, element_cooldown - delta)
	if lock_target and (not is_instance_valid(lock_target) or lock_target.is_dead()):
		_set_lock(null)
	if is_on_floor():
		last_floor_time = now

	current_interactable = _find_interactable()
	if now < busy_until:
		GameInput.consume_events()
		velocity = Vector3(0, minf(velocity.y, 0.0) - gravity * delta, 0)
		if now < _busy_from:
			var u := clampf(1.0 - (_busy_from - now) / _busy_way, 0.0, 1.0)
			var go := _busy_walk / _busy_way * 6.0 * u * (1.0 - u)
			velocity += go
			rotation.y = lerp_angle(rotation.y, busy_yaw, 1.0 - exp(-7.0 * delta))
			move_and_slide()
			_tick_stamina(delta)
			_animate(delta, go)
			return
		move_and_slide()
		_tick_stamina(delta)
		model.animate(delta, {"state": busy_anim, "move": 0.0, "vel": Vector3.ZERO})
		return
	for e in GameInput.consume_events():
		_handle_input(e)

	var horizontal := Vector3.ZERO
	match state:
		State.MOVE:
			horizontal = _tick_move(delta)
		State.ATTACK:
			horizontal = _tick_attack(delta)
		State.HEAVY_CHARGE:
			horizontal = _move_vector() * move_speed * 0.35
			_face_target_or(horizontal, delta, 8.0)
		State.GUARD:
			horizontal = _move_vector() * move_speed * 0.3
			if journey_mode:
				horizontal = _went.move_toward(horizontal, (JOURNEY_TAP_SLOWS if state_time < TAP_MAX and not guard_absorbed else JOURNEY_DECEL) * delta)
			_face_target_or(Vector3.ZERO, delta, 12.0)
			if not dodge_held and state_time > TAP_MAX:
				_enter(State.MOVE)
		State.DODGE:
			horizontal = _tick_dodge()
			if journey_mode:
				horizontal = _went.move_toward(horizontal, JOURNEY_ROLL_PUSH * delta)
		State.CAST:
			horizontal = _tick_cast(delta)
		State.SIGN:
			horizontal = _tick_sign(delta)
		State.MOBILITY:
			horizontal = _tick_mobility()
		State.DEFENSE:
			horizontal = _tick_defense()
		State.HITSTUN:
			_struck_pace = 1.0
			if struck != "":
				if _held > 0.0 and _held_in > 0:
					_held_in -= 1
				elif _held > 0.0:
					_held -= delta
					_struck_pace = STRUCK_HELD_PACE
					state_time -= delta * (1.0 - _struck_pace)
				horizontal = _struck_along(delta)
			if state_time >= hitstun_time:
				if struck != "":
					knock_velocity = horizontal          # (the little that is left of it)
					horizontal = Vector3.ZERO
				_enter(State.AIR if not is_on_floor() else State.MOVE)
		State.DEAD:
			if state_time > (JOURNEY_DOWN if journey_mode else 2.5):
				respawn()
		State.AIR:
			horizontal = _tick_air(delta)
		State.GLIDE:
			horizontal = _tick_glide(delta)
		State.SURF:
			horizontal = _tick_sword_surf(delta) if journey_mode else _tick_surf(delta)
		State.CLIMB:
			_carry_climb()
			_tick_climb(delta)
		State.MANTLE:
			_tick_mantle()
			_tick_stamina(delta)
			_animate(delta, Vector3.ZERO)
			return

	if state == State.CLIMB:
		velocity = climb_velocity
	else:
		if _braced > 0.0:
			_braced -= delta
			if _braced <= 0.0 and state != State.HITSTUN:
				knock_velocity = _braced_by
		knock_velocity = knock_velocity.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
		velocity.x = horizontal.x + knock_velocity.x
		velocity.z = horizontal.z + knock_velocity.z
		if jump_requested:
			if air_on_board:
				velocity.y = JUMP_VELOCITY * 0.75 + maxf(surf.vy, 0.0)
			else:
				velocity.y = jump_velocity + (maxf(surf_vy, 0.0) if air_from_surf else 0.0)
			jump_requested = false
		elif state == State.SURF and hovering():
			velocity.y = _hover_vy
		elif state == State.SURF and journey_mode and is_on_floor():
			velocity.y = surf.vy
		elif state == State.SURF and is_on_floor():
			velocity.y = surf_vy          # follow the slope; at a lip we fly on
		elif is_on_floor() and velocity.y <= 0.0:
			velocity.y = -0.5
		else:
			var g := SwordSurf.AIR_G if air_on_board else gravity
			# Celeste: holding jump, the top of the jump hangs at half gravity
			if state == State.AIR and not air_on_board and absf(velocity.y) < APEX_BAND and GameInput.is_held("jump"):
				g *= 0.5
			velocity.y -= g * delta
			if state == State.GLIDE:
				velocity.y = maxf(velocity.y, -GLIDE_FALL)
	var was_airborne := is_airborne()
	var fall_speed := -velocity.y
	move_and_slide()
	if global_position.y < -10.0:
		respawn()
	if was_airborne and is_on_floor() and state_time > 0.05:
		_land(fall_speed)
	if state == State.SURF and hovering():
		_hover_after_move()
	highest_y = maxf(highest_y, global_position.y)
	stats["max_height_m"] = maxf(float(stats["max_height_m"]), global_position.y)

	_tick_stamina(delta)
	PerfLogger.player_state = state_name()
	_update_armed()
	_went = horizontal
	_animate(delta, horizontal)


# --- Input ------------------------------------------------------------------

func _handle_input(e: Dictionary) -> void:
	var action: String = e["action"]
	var pressed: bool = e["pressed"]
	var t_usec: int = e["t_usec"]
	match action:
		"attack":
			attack_held = pressed
			if pressed:
				last_input_usec = t_usec
				attack_press_time = now
				_on_attack_pressed()
			elif state == State.HEAVY_CHARGE:
				_start_attack(_heavy_release(state_time), true)
		"dodge":
			dodge_held = pressed
			if pressed:
				last_input_usec = t_usec
				_on_dodge_pressed()
			elif state == State.GUARD:
				if state_time < TAP_MAX and not guard_absorbed:
					_start_dodge()
				else:
					_enter(State.MOVE)
		"special":
			if journey_mode:
				if pressed:
					last_input_usec = t_usec
					_toggle_sword_surf()
				return
			special_held = pressed
			if pressed:
				last_input_usec = t_usec
				_on_special_pressed()
			else:
				if is_charging():
					stats["special_cancels"] += 1
				charge_cancelled = true
		"jump":
			if pressed:
				last_input_usec = t_usec
				_on_jump_pressed()
		"act":
			if pressed and current_interactable and state == State.MOVE:
				current_interactable.interact(self)
			elif pressed and journey_mode and state == State.MOVE:
				read_sky.emit()
		"lock":
			if pressed:
				toggle_lock()
		"cycle_target":
			if pressed:
				cycle_target()
		"element":
			if pressed and not journey_mode:
				_toggle_element()
			elif pressed and journey_mode and state == State.SURF and hovering():
				if surf.try_boost():
					stats["boosts"] = int(stats.get("boosts", 0)) + 1
					Juice.play("wind", global_position, 1.4)
					if model and model.has_method("boost_burst"):
						model.boost_burst()
		"species":
			if pressed and state == State.MOVE:
				next_species()
		"sign":
			if pressed:
				last_input_usec = t_usec
				_start_sign()


## DS3 critical attacks: a riposte on a parried jinn in front of you, or a
## backstab on one that is not attacking with its back to you.
func _try_critical() -> bool:
	if stamina <= 0.0:
		return false
	for j in _jinn_in_reach():
		var to: Vector3 = Combat.flat(j.global_position - global_position)
		var d := to.length()
		var jf: Vector3 = Combat.flat(-(j as Node3D).global_basis.z).normalized()
		var kind := ""
		if j.riposte_open and d < RIPOSTE_RANGE + j.radius:
			kind = "riposte"
		elif d < BACKSTAB_RANGE + j.radius and jf.dot(-to.normalized()) < -0.7 \
				and j.state != Jinn.S.ATTACK and j.state != Jinn.S.TELEGRAPH and not j.is_dead():
			kind = "backstab"
		if kind == "":
			continue
		critical_target = j
		_face(Combat.yaw_for(to))
		current_attack = RIPOSTE if kind == "riposte" else BACKSTAB
		is_heavy = true
		attack_hit_done = false
		queued_attack = false
		if journey_mode:
			# (what was left of the run into some earlier blow pushed him off at 3.9 m/s
			# from where he stood)
			_runs = Combat.flat(velocity)
			current_attack = slowly(current_attack)
			current_attack["recovery"] = float(current_attack["recovery"]) + FINISH_REST
			current_attack["windup"] = FINISH_WINDUP
			if j.has_method("await_blow"):
				j.await_blow(float(current_attack["windup"]) + float(current_attack["active"]) + 0.1)
		_enter(State.ATTACK)
		stats[kind + "s"] = int(stats.get(kind + "s", 0)) + 1
		announced.emit("RIPOSTE" if kind == "riposte" else "BACKSTAB", Color(1.0, 0.85, 0.4))
		Juice.play("swing", global_position, 0.7)
		return true
	return false


func _on_attack_pressed() -> void:
	if state in [State.MOVE, State.GUARD] and _try_critical():
		return
	if state in [State.MOVE, State.GUARD] and now <= guard_counter_until:
		guard_counter_until = -10.0
		stats["guard_counters"] = int(stats.get("guard_counters", 0)) + 1
		_start_attack(GUARD_COUNTER, true)
		return
	if is_charging():
		var tier := charge_tier()
		if tier >= 1:
			_start_cast(tier)
			return
		charge_cancelled = true
	match state:
		State.MOVE:
			_start_attack(COMBO[0], false)
		State.CLIMB:
			_climb_stab()
		State.ATTACK:
			if not is_heavy and state_time >= float(current_attack["windup"]) - INPUT_BUFFER:
				queued_attack = true
		_:
			buffered_attack_t = now


func _on_dodge_pressed() -> void:
	if is_charging():
		_start_mobility(maxi(1, charge_tier()))
		return
	match state:
		State.MOVE, State.HEAVY_CHARGE:
			_start_guard()
		State.ATTACK:
			var strike := float(current_attack["windup"]) + float(current_attack["active"])
			var rec_u := (state_time - strike) / maxf(float(current_attack["recovery"]), 0.001)
			if state_time >= strike and rec_u >= float(current_attack.get("cancel_open", 0.5)):
				_start_guard()
			else:
				buffered_dodge_t = now
		State.CLIMB:
			_let_go(false)
		State.GLIDE:
			_enter(State.AIR)
		State.SURF:
			if journey_mode:
				return      # held DODGE = brake (read in _tick_sword_surf)
			ground_vel = surf_vel * 0.6
			floor_snap_length = 0.3
			_enter(State.MOVE)
		_:
			buffered_dodge_t = now


func _on_special_pressed() -> void:
	special_start = now
	_last_tier_sound = 0
	match state:
		State.GUARD:
			charge_cancelled = true
			_start_defense()
			return
		State.AIR:
			charge_cancelled = true
			if not journey_mode:
				_start_glide()
			return
		State.GLIDE:
			charge_cancelled = true
			_enter(State.AIR)
			return
	charge_cancelled = state != State.MOVE


func _on_jump_pressed() -> void:
	match state:
		State.SURF when journey_mode and hover_ground != null:
			# hover ollie: a kick along the sand normal; the field does the rest
			_hover_jump = true
			Juice.play("jump", global_position, 1.1)
		State.SURF when journey_mode:
			# ollie: pop off the sand with the board under the feet
			jump_requested = true
			air_horizontal = surf.vel
			air_on_board = true
			air_from_surf = false
			last_floor_time = -10.0
			_enter(State.AIR)
			Juice.play("jump", global_position, 1.1)
		State.SURF:
			# hop off the board, carrying the speed (and the slope's lift)
			jump_requested = true
			air_horizontal = surf_vel
			air_from_surf = true
			last_floor_time = -10.0
			_enter(State.AIR)
			Juice.play("jump", global_position)
		State.MOVE:
			if now - last_floor_time <= COYOTE_TIME:
				_push_off()
		State.AIR:
			# Celeste: a wall within reach (not touching) still gives a kick
			if not _wall_kick():
				buffered_jump_t = now
		State.CLIMB:
			_let_go(true)
		State.GLIDE:
			_enter(State.AIR)


func _toggle_element() -> void:
	if element_cooldown > 0.0 or state != State.MOVE:
		return
	var idx := Combat.PLAYABLE_ELEMENTS.find(element)
	element = Combat.PLAYABLE_ELEMENTS[(idx + 1) % Combat.PLAYABLE_ELEMENTS.size()]
	element_cooldown = 0.5
	announced.emit("%s element" % Combat.ELEMENT_NAMES[element], Combat.ELEMENT_COLORS[element])


# --- Ground states ----------------------------------------------------------

func _enter(s: int) -> void:
	state = s
	state_time = 0.0
	_held = 0.0
	_dip = -1.0
	if s != State.ATTACK:
		critical_target = null
	if s == State.MOVE:
		ground_vel = Combat.flat(velocity)
		combo_step = 0 if not queued_attack else combo_step
		if now - buffered_dodge_t <= INPUT_BUFFER and dodge_held:
			buffered_dodge_t = -10.0
			_start_guard()
		elif now - buffered_dodge_t <= INPUT_BUFFER:
			buffered_dodge_t = -10.0
			_start_dodge()
		elif now - buffered_attack_t <= INPUT_BUFFER:
			buffered_attack_t = -10.0
			_start_attack(COMBO[0], false)


func _tick_move(delta: float) -> Vector3:
	var input := GameInput.get_move()
	var dir := _move_vector()
	if not is_on_floor() and now - last_floor_time > COYOTE_TIME:
		air_horizontal = Combat.flat(velocity)
		_enter(State.AIR)
		return air_horizontal
	if _dip >= 0.0:
		_dip += delta
		if _dip >= JUMP_DIP:
			_jump()
			return air_horizontal
	if not journey_mode and _can_surf(dir):
		_start_surf()
		return surf_vel
	if input.length() > 0.92 and not is_charging() and lock_target == null:
		sprint_time += delta
	else:
		sprint_time = 0.0
	if stamina <= 1.0:
		winded = true
	elif stamina >= max_stamina * BREATH_BACK:
		winded = false
	sprinting = sprint_time > sprint_delay and not winded
	var spd := move_speed * (sprint_mult if sprinting else 1.0) * (0.5 if is_charging() else 1.0)
	# owner: in a fight the boy moves with weight: locked on (circling,
	# stepping in and out) he walks at FIGHT_PACE of his speed, no sprint
	if journey_mode and lock_target and is_instance_valid(lock_target):
		spd = move_speed * FIGHT_PACE
	if sprinting:
		_spend(SPRINT_COST * delta)
	land_lag = maxf(0.0, land_lag - delta)
	if land_lag > 0.0 or _dip >= 0.0:
		spd *= 0.3
	var want := dir * spd
	heading_for = spd * input.length()
	var rate := _grip(want.length() > 0.1, ground_vel.length())
	var skid := ground_vel.length() > move_speed * 0.6 and want.length() > 0.1 and ground_vel.normalized().dot(want.normalized()) < -0.25
	_turns_to(want)
	if _turn_to != Vector3.ZERO:
		rate = _turn_rate.x if ground_vel.dot(_turn_to) < 0.0 else _turn_rate.y
	elif skid:
		rate = maxf(rate, JOURNEY_SKID) if journey_mode else SKID_DECEL
	if skid:
		if not _skid_puffed and model and model.has_method("puff"):
			model.puff(global_position, 8)
			_skid_puffed = true
	else:
		_skid_puffed = false
	ground_vel = ground_vel.move_toward(want, rate * delta)
	var h := ground_vel
	# steered: face the way he goes; standing: face the threat (if any)
	_face_target_or(want, delta, 12.0 * (JOURNEY_FACE if journey_mode else 1.0))
	_play_charge_ticks()
	# Push into a wall for a moment to start climbing.
	if dir.length() > 0.5 and not is_charging() and now >= regrab_at:
		var wall := _wall_ray(dir.normalized())
		if not wall.is_empty() and dir.normalized().dot(-wall["normal"]) > 0.7:
			wall_push_time += delta
			if wall_push_time >= CLIMB_START_PUSH:
				_start_climb(wall["normal"])
		else:
			wall_push_time = 0.0
	else:
		wall_push_time = 0.0
	return h


## How hard he speeds up or slows down (m/s2). In the journey a body takes its
## time for it; only what he brings along from the riding sword the sand brakes
## as hard as ever.
func _grip(goes: bool, speed: float) -> float:
	var full := GROUND_ACCEL if goes else GROUND_DECEL
	if journey_mode and lock_target != null and speed < 2.5:
		return JOURNEY_GUARD_GRIP
	return full if not journey_mode else lerpf(JOURNEY_ACCEL if goes else JOURNEY_DECEL, full, smoothstep(6.0, 12.0, speed))


## Thrown back at a run he turns on a planted foot, from the stick's going over
## until he runs the other way.
func _turns_to(want: Vector3) -> void:
	var way := want.normalized()
	if want.length() < 0.1 or lock_target != null:
		_turn_to = Vector3.ZERO
	elif _turn_to != Vector3.ZERO:
		if way.dot(_turn_to) < 0.5 or ground_vel.distance_to(want) < 0.05:
			_turn_to = Vector3.ZERO
	elif ground_vel.length() > TURN_FROM and ground_vel.normalized().dot(way) < -0.5:
		_turn_to = way
		var time := turn_time(ground_vel.length())
		_turn_rate = Vector2(ground_vel.length() / TURN_BRAKES, want.length() / (1.0 - TURN_BRAKES)) / time


static func turn_time(speed: float) -> float:
	return minf(TURN_TIME.x + TURN_TIME.y * speed, TURN_MOST)


# --- The Fire sign (like the Witcher's Igni; its own button) ------------------
# Jinn are smokeless fire: by the existing rules fire passes through them
# (no damage, no burn). The sign is therefore a SPACE-MAKER: the blast throws
# them back, hurts their posture and interrupts a wind-up; it ignites props.
## The times are his arm's (the clip "Cast"): back beside his shoulder, out, and
## the fire bursts when the open hand is there.
const SIGN := {"windup": 0.56, "active": 0.35, "recovery": 0.6, "cost": 35.0, "range": 4.2, "half_angle": 25.0,
	"turn": [540.0, 240.0, 30.0, 120.0], "knockback": 5.5, "posture": 14.0}
const SIGN_COOLDOWN := 1.2
var sign_cd := 0.0
var _sign_hit := {}


func _start_sign() -> void:
	if state != State.MOVE or sign_cd > 0.0:
		return
	if stamina < 1.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		return
	_spend(float(SIGN["cost"]))
	sign_cd = SIGN_COOLDOWN
	_sign_hit.clear()
	_aim_node = _aim_candidate()
	current_attack = SIGN
	_runs = Combat.flat(velocity)
	_enter(State.SIGN)


func _tick_sign(delta: float) -> Vector3:
	var w0: float = SIGN["windup"]
	var act: float = SIGN["active"]
	var turn: Array = SIGN["turn"]
	var w: float = turn[0] if state_time < w0 * 0.3 else (turn[1] if state_time < w0 else (turn[2] if state_time < w0 + act else turn[3]))
	if _aim_node and is_instance_valid(_aim_node):
		var want := Combat.flat(_aim_node.global_position - global_position)
		if want.length() > 0.05:
			rotation.y += clampf(attack_turn_angle(_forward(), want.normalized()), -deg_to_rad(w) * delta, deg_to_rad(w) * delta)
	var hand := sign_hand()
	if state_time >= w0 and state_time - delta < w0:
		FireSignFx.spawn(fx_parent, hand, _forward())
		Juice.play("fire", hand)             # (heard when it bursts, not when the arm goes back)
	if state_time >= w0 and state_time <= w0 + act:
		for t in sign_targets(hand, _forward()):
			if _sign_hit.has(t):
				continue
			_sign_hit[t] = true
			var d: float = Combat.flat(t.global_position - global_position).length()
			var f := 1.0 - 0.5 * clampf(d / float(SIGN["range"]), 0.0, 1.0)
			if t.has_method("take_damage"):
				t.take_damage({"amount": 0.0, "element": Combat.Element.FIRE, "from": global_position, "sign": true,
					"knockback": float(SIGN["knockback"]) * f, "posture_dmg": float(SIGN["posture"]) * f, "stagger": 2})
			elif t.has_method("receive_element"):
				t.receive_element(Combat.Element.FIRE, _forward(), 10.0 * f)
	if state_time >= w0 + act + float(SIGN["recovery"]):
		_enter(State.MOVE)
	return _run_out(delta) if journey_mode else Vector3.ZERO      # (at a run he stood still within one step)


## Where the palm of his left hand is when the fire comes out of it.
func sign_hand() -> Vector3:
	return global_position + Vector3.UP * 1.17 + _forward() * 0.5 + Vector3.UP.cross(_forward()) * 0.13


## Everything inside the sign's cone that the hand can see: jinn and
## elemental props within range and half-angle, line of sight to the hand.
func sign_targets(hand: Vector3, fwd: Vector3) -> Array:
	var out: Array = []
	var space := get_world_3d().direct_space_state
	var cands: Array = get_tree().get_nodes_in_group("jinn") + get_tree().get_nodes_in_group("elemental_props")
	for t in cands:
		if t.has_method("is_dead") and t.is_dead():
			continue
		var c: Vector3 = (t as Node3D).global_position + Vector3.UP * 0.8
		var to := c - hand
		if to.length() > float(SIGN["range"]) + 0.5:
			continue
		if rad_to_deg(Combat.flat(to).angle_to(Combat.flat(fwd))) > float(SIGN["half_angle"]):
			continue
		var ray := PhysicsRayQueryParameters3D.create(hand, c, Combat.LAYER_WORLD)
		ray.exclude = [get_rid()]
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit["collider"] != t:
			continue
		out.append(t)
	return out


## The heavy released after holding `held` seconds: a full charge swaps the
## windup for the charge itself and hits harder (and costs more).
func _heavy_release(held: float) -> Dictionary:
	var a := HEAVY_ATTACK.duplicate()
	if held >= CHARGED_HEAVY_T:
		a["windup"] = 0.3
		a["mv"] = CHARGED_MV
		a["damage"] = float(a["damage"]) * CHARGED_MV / float(HEAVY_ATTACK["mv"])
		a["posture"] = 4.0
		a["cost"] = float(a["cost"]) + CHARGED_EXTRA_COST
		a["hyper"] = [0.0, 0.5]
	return a


var _aim_node: Node3D = null


const BITES_SAND := 6.0                  # (m/s, the blade where it meets the sand)
var _bite_c := 0.0
var _bite_t := 0.0
var guard_counter_until := -10.0


## The live blade met the world. Sand under a chop: it bites in, throws a
## spray and leaves a gash. A wall (a steep face) struck with the outer blade
## before the swing is through: the blade rebounds (Dark Souls' wall
## bounce): sparks, a ring, a short recoil, and the swing is lost. Returns
## true if the attack ended.
func _blade_meets_world(h: Dictionary, swinging: bool) -> bool:
	var at: Vector3 = h["point"]
	var n: Vector3 = h["normal"]
	var dir: Vector3 = h["dir"]
	if n.y > 0.55:
		var speed := (h["v"] as Vector3).length()
		if speed < BITES_SAND:
			# (it only lies on the sand yet: it bites as the cut sweeps through)
			(model.get("blade") as BladeTracker).world_hit = {}
			return false
		if model and model.has_method("puff"):
			model.puff(at, clampi(int(speed * 1.4), 6, 20))
		var sfx := get_tree().get_first_node_in_group("sand_fx")
		if sfx:
			sfx.footprint(at, Combat.flat(dir).normalized(), 1.8)
		Juice.play("land", at, 0.75)
		Juice.hitstop(2.0 / 60.0)
		stats["sand_strikes"] = int(stats.get("sand_strikes", 0)) + 1
		return false
	if not swinging or float(h["s"]) < 0.25 or absf(n.y) > 0.5:
		return false
	SlashFx.parry(fx_parent, at, n)
	Juice.play("block", at, 0.9)
	Juice.hitstop(4.0 / 60.0)
	stats["wall_bounces"] = int(stats.get("wall_bounces", 0)) + 1
	var tracker: BladeTracker = model.get("blade") if model else null
	if tracker:
		tracker.armed = false
	knock_velocity = Combat.flat(n) * 1.2
	hitstun_time = 0.42
	_enter(State.HITSTUN)
	return true


func _start_attack(atk: Dictionary, heavy: bool) -> void:
	_bite_c = 0.0
	var cost: float = atk["cost"]
	if stamina < 1.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		_enter(State.MOVE)
		return
	if not heavy:
		# (struck in the middle of a row, with the next cut already pressed, he
		# went on counting: the next first cut was shown as the spinning one, half
		# a second too short for it)
		combo_step = maxi(COMBO.find(atk), 0)
	if journey_mode:
		atk = _heavy_sword(atk)
	critical_target = null
	_spend(cost)
	current_attack = atk
	is_heavy = heavy
	attack_hit_done = false
	queued_attack = false
	# no snap: the attack turns toward its target at a bounded rate (_tick_attack)
	_aim_node = _aim_candidate()
	if journey_mode or combo_step > 0 and not heavy:
		current_attack = _go_after(atk)
	_runs = Combat.flat(velocity)
	_blade_hit_set.clear()
	var tracker: BladeTracker = model.get("blade") if model else null
	if tracker:
		tracker.armed = false
		tracker.take_hits()
	_enter(State.ATTACK)
	Juice.play("swing", global_position, (0.8 if heavy else 1.0 + combo_step * 0.08) * (0.88 if journey_mode else 1.0))
	PerfLogger.record_latency(last_input_usec)


## A blow out of a run does not nail him to the spot (from the riding sword he
## stood still within one tick, and the camera ran into his back): the speed he
## has runs out under it as it does when he stops, short of whom he aims at.
var _runs := Vector3.ZERO


func _run_out(delta: float) -> Vector3:
	_runs = _runs.move_toward(Vector3.ZERO, _grip(false, _runs.length()) * delta)
	var whom := critical_target if critical_target != null else _aim_node
	if whom and is_instance_valid(whom):
		var to := Combat.flat(whom.global_position - global_position).normalized()
		var on := maxf(_runs.dot(to), 0.0)
		return _runs - to * on * (1.0 - clampf((_gap_to(whom) - 0.55) / 1.2, 0.0, 1.0))
	return _runs


## A cut throws whom it meets back by almost a metre, more than the next one
## steps in: the second and the third cut the air before him. So a blow that
## follows another goes after him, up to FOLLOW metres farther than its own
## step, until the blade reaches him. (In the journey every blow: the first of a
## row fell short of whoever just took a step back.)
const FOLLOW := 0.95
const FOLLOW_TO := 0.75                  # so far from its body (m)


func _go_after(atk: Dictionary) -> Dictionary:
	if _aim_node == null or not is_instance_valid(_aim_node):
		return atk
	var step: float = atk.get("root", 0.0)
	var far := _gap_to(_aim_node) - FOLLOW_TO
	if far <= step:
		return atk
	var a := atk.duplicate()
	a["root"] = minf(far, step + FOLLOW)
	a["after"] = true
	return a


## From him to its body (m).
func _gap_to(j: Node3D) -> float:
	return Combat.flat(j.global_position - global_position).length() - float(j.get("radius") if j.get("radius") != null else 0.5)


func _tick_attack(delta: float) -> Vector3:
	# the blade is held in a body, a moment after it has met it
	var sticks := 1.0
	if _held > 0.0:
		if _held_in > 0:
			_held_in -= 1
		else:
			_held -= delta
			sticks = HOLDS
			state_time -= delta * (1.0 - HOLDS)
			delta *= HOLDS
	# cut resistance: give back part of this frame while the blade is in a body
	if _bite_c > 0.0:
		state_time -= delta * (1.0 - CombatMath.bite_rate(_bite_t, _bite_c))
		_bite_t += delta
		if _bite_t > CombatMath.BITE_TAU * 5.0:
			_bite_c = 0.0
	var windup: float = current_attack["windup"]
	var active: float = current_attack["active"]
	var recovery: float = current_attack["recovery"]
	var strike := windup + active
	# commitment: bounded turning, fast in the anticipation, almost none
	# while the blade is live: dyaw = clamp(theta, -w dt, +w dt)
	var turn: Array = current_attack.get("turn", [540.0, 240.0, 45.0, 120.0])
	var w: float = turn[0] if state_time < windup * 0.3 else (turn[1] if state_time < windup else (turn[2] if state_time < strike else turn[3]))
	var want := Vector3.ZERO
	if _aim_node and is_instance_valid(_aim_node) and not (_aim_node.has_method("is_dead") and _aim_node.is_dead()):
		# aim the cut, not the nose: a diagonal chop lands ~55 deg front-right
		# (BoyModel.impact_bearing), so face left of the target by that much
		want = Combat.flat(_aim_node.global_position - global_position).rotated(Vector3.UP, cut_bearing())
	elif _move_vector().length() > 0.3:
		want = _move_vector()
	if want.length() > 0.05:
		rotation.y += clampf(attack_turn_angle(_forward(), want.normalized()), -deg_to_rad(w) * delta, deg_to_rad(w) * delta)
	# root motion: the body travels `root` metres through windup + active on a
	# smooth velocity profile (6u(1-u)/T), stopping short at sword reach
	var h := Vector3.ZERO
	var root: float = current_attack.get("root", 0.0)
	if state_time < strike and root > 0.0:
		var u := state_time / strike
		var spd := root * 6.0 * u * (1.0 - u) / strike
		h = _forward()
		if _aim_node and is_instance_valid(_aim_node):
			spd *= clampf((_gap_to(_aim_node) - 0.55) / 0.5, 0.0, 1.0)
			if current_attack.get("after", false):
				h = Combat.flat(_aim_node.global_position - global_position).normalized()
		h *= spd
	h = (h + _run_out(delta)) * sticks
	var tracker: BladeTracker = model.get("blade") if model else null
	if tracker:
		# the sword's real swept path decides what is hit (BladeSweep), only
		# while the attack is live; one hit per target per swing
		var lead: float = model.blow_lead() if model.has_method("blow_lead") else 0.02
		tracker.armed = state_time >= windup - lead and state_time <= strike + 0.02
		for hit in tracker.take_hits():
			_blade_hit(hit, current_attack)
		if tracker.world_hit.get("fresh", false):
			tracker.world_hit["fresh"] = false
			if _blade_meets_world(tracker.world_hit, state_time < strike):
				return Vector3.ZERO
	elif not attack_hit_done and state_time >= windup:
		attack_hit_done = true
		_melee_hit(current_attack)
	var rec_u := (state_time - strike) / maxf(recovery, 0.001)
	if state_time >= strike:
		# a roll pressed earlier waits for the cancel window (still buffered)
		if rec_u >= float(current_attack.get("cancel_open", 0.5)) and now - buffered_dodge_t <= 0.35:
			buffered_dodge_t = -10.0
			_start_guard() if dodge_held else _start_dodge()
			return h
		if queued_attack and not is_heavy and combo_step < COMBO.size() - 1 and rec_u >= float(current_attack.get("combo_open", 0.45)):
			combo_step += 1
			queued_attack = false
			_start_attack(COMBO[combo_step], false)
			return h
		if attack_held and not is_heavy and now - attack_press_time >= HEAVY_HOLD:
			_enter(State.HEAVY_CHARGE)
			return h
	if state_time >= strike + recovery:
		queued_attack = false
		_enter(State.MOVE)
	return h


## Bearing of the current swing's cut off the facing (rad, + = right).
func cut_bearing() -> float:
	if model and model.has_method("impact_bearing"):
		return model.impact_bearing(model.attack_clip(is_heavy, combo_step))
	return 0.0


## Signed angle from `fwd` to `to` about +Y (both flat, unit):
## theta = atan2((fwd x to) . up, fwd . to)
static func attack_turn_angle(fwd: Vector3, to: Vector3) -> float:
	return atan2(fwd.cross(to).dot(Vector3.UP), fwd.dot(to))


## True while the current attack's hyperarmour window is open.
func in_hyperarmour() -> bool:
	if state != State.ATTACK:
		return false
	var hy: Array = current_attack.get("hyper", [])
	return hy.size() == 2 and state_time >= float(hy[0]) and state_time <= float(hy[1])


## Who an attack would turn toward: the lock target; else the nearest jinn
## within 3.5 m in a 150 deg cone about the stick (or about his facing);
## with the stick at rest, the threat at hand in any direction (a jinn at
## his side or back is not swung past).
func _aim_candidate() -> Node3D:
	if lock_target and is_instance_valid(lock_target):
		return lock_target
	var mv := _move_vector()
	var ref := mv.normalized() if mv.length() > 0.3 else _forward()
	var best: Node3D = null
	var best_d := 3.5
	for j in _jinn_in_reach():
		var to := Combat.flat(j.global_position - global_position)
		if to.length() < best_d and ref.angle_to(to.normalized()) < deg_to_rad(75.0):
			best_d = to.length()
			best = j
	if best == null and mv.length() <= 0.3:
		var th := _threat()
		if th and Combat.flat(th.global_position - global_position).length() < 3.5 + float(th.get("radius") if th.get("radius") != null else 0.5):
			best = th
	return best


## The blade carries the chosen element only for Water and Earth; those are
## the enchantments that can cut through jinn smoke.
func sword_element() -> int:
	return element if Combat.harms_jinn(element) else Combat.Element.NONE


var _blade_hit_set := {}
var hurtboxes: Array = []
const BOY_HURTBOXES := [
	["Head", "", 0.13, "head", 1.0], ["Chest", "Neck", 0.17, "torso", 1.0], ["Hips", "Chest", 0.16, "torso", 1.0],
	["LeftUpperArm", "LeftLowerArm", 0.06, "arm", 1.0], ["LeftLowerArm", "LeftHand", 0.05, "arm", 1.0],
	["RightUpperArm", "RightLowerArm", 0.06, "arm", 1.0], ["RightLowerArm", "RightHand", 0.05, "arm", 1.0],
	["LeftUpperLeg", "LeftLowerLeg", 0.08, "leg", 1.0], ["LeftLowerLeg", "LeftFoot", 0.06, "leg", 1.0],
	["RightUpperLeg", "RightLowerLeg", 0.08, "leg", 1.0], ["RightLowerLeg", "RightFoot", 0.06, "leg", 1.0],
]


## One contact of the swept blade (BladeSweep): damage with the hurtbox's
## location multiplier; the handle barely hurts; the same target is hit once
## per swing; criticals still only hit their critical target.
func _blade_hit(hit: Dictionary, atk: Dictionary) -> void:
	var hb: Hurtbox = hit["hurtbox"]
	var j = hb.target
	if j == self:
		return          # the boy's own hurtboxes
	if j == null or not is_instance_valid(j) or _blade_hit_set.has(j) or j.is_dead():
		return
	if critical_target != null and j != critical_target:
		return
	_blade_hit_set[j] = true
	var s: float = hit["s"]
	# physically informed damage (CombatMath): how fast and how squarely the
	# blade met the target, where on the body, and the counter state
	var tracker: BladeTracker = model.get("blade")
	var bdir := (tracker.t1 - tracker.b1).normalized() if tracker else _forward()
	var v_target: Vector3 = j.get("velocity") if j.get("velocity") is Vector3 else Vector3.ZERO
	# the blade's speed as the blow was balanced on, whatever pace it is shown at
	var tempo: float = model.blow_tempo() * float(ATTACK_SLOW["active"]) / ATTACK_SLOW_THEN if model.has_method("blow_tempo") else 1.0
	var v_rel: Vector3 = velocity + ((hit["v"] as Vector3) - velocity) * tempo - v_target
	var thrust: bool = atk.get("thrust", false)
	var v_cut := CombatMath.cut_speed(v_rel, bdir, thrust)
	var k := CombatMath.impact_strength(v_cut)
	var a := CombatMath.alignment(v_rel, v_cut)
	if thrust and s > 0.85:
		a *= 1.1
	var counter := 1.5 if counter_window > 0.0 and critical_target == null else 1.0
	if critical_target == null and j.state == Jinn.S.ATTACK:
		counter *= COUNTER_HIT
	# (close to the hand it cuts badly; in the journey he is often as close as
	# that, and his heaviest blow scratched a jinn at arm's length: 13 of 65)
	var where := hb.mult * ((0.8 if journey_mode else 0.3) if s < 0.12 else 1.0)
	if critical_target != null:
		where = maxf(where, 1.0)        # (the finishing blow goes home, whatever the blade has touched on its way)
	var d_raw: float = float(atk["damage"]) * k * a * where * counter
	var hit_dmg := CombatMath.resisted(d_raw, float(j.get("resistance") if j.get("resistance") != null else 0.0))
	var mass: float = float(j.get("mass")) if j.get("mass") != null else 60.0
	var blade := sword_element()
	j.take_damage({
		"amount": hit_dmg, "element": blade, "from": global_position,
		"knockback": CombatMath.knockback(v_cut, is_heavy, mass), "stagger": int(atk["stagger"]), "counter": counter_window > 0.0, "melee": true,
		"chill_seconds": 0.0 if journey_mode else 2.0, "point": hit["point"], "velocity": v_rel, "region": hb.region,
		"posture_dmg": float(atk.get("posture", 1.0)) * k * a * 4.0, "impact": k,
	})
	stats["blade_hits"] = int(stats.get("blade_hits", 0)) + 1
	if Combat.harms_jinn(blade):
		var at: Vector3 = hit["point"]
		if journey_mode:
			SlashFx.spawn(fx_parent, at, _forward(), is_heavy, 1.0 if combo_step % 2 == 0 else -1.0)
		# the freeze grows with the damage dealt, then the blade bites: the swing
		# slows through the body (_tick_attack)
		var seconds := CombatMath.hitstop_frames(hit_dmg, critical_target != null) / 60.0
		_bite_c = CombatMath.bite_depth(mass)
		_bite_t = 0.0
		if journey_mode:
			_sinks_in(j, seconds, int(atk["stagger"]), at)
		else:
			# (heavier blows ring lower)
			Juice.play("hit", at, lerpf(1.08, 0.78, clampf(hit_dmg / 40.0, 0.0, 1.0)))
			Juice.hitstop(seconds)
	elif now - _hint_at > 6.0:
		_hint_at = now
		announced.emit("Steel passes through smoke: enchant with Water or Earth (ELM)", Color(0.8, 0.9, 1.0))


## A cut of the journey that lands (owner: "I don't feel any weight to the hits
## of the character on the enemies"). He and whom he hits are held in it, each by
## his own clock (Jinn.hold): the whole world used to stand still, cloth, sand,
## smoke and all, and that looked like a picture that hangs. Then the blade drags
## through what is left of the body and comes free. A blow that fells somebody
## gets the time to be seen.
const BITES := Vector2(0.60, 0.78)        # how much slower the blade goes in it: a light cut, a heavy one
const HOLDS := 0.04                       # so slowly his own time goes on while it is held (Jinn.HOLD_PACE)
const FELLS := Vector2(0.38, 0.42)        # the world's pace when somebody falls, for how long (s)
const HELD := [0.10, 0.16, 0.22]          # so long at least they hold each other: a light cut, the last of a row, a heavy one (s)
const HIT_SOUNDS := ["cut1", "cut2", "cut3"]
var _held := 0.0
var _held_in := 0


func _sinks_in(j: Node3D, seconds: float, stagger: int, at: Vector3) -> void:
	var hard := clampi(stagger, 0, 2)
	_bite_c = maxf(_bite_c, BITES.x if hard < 1 else BITES.y)
	Juice.play(HIT_SOUNDS[hard], at)
	sank_in.emit(j, hard)
	if not Juice.enabled_hitstop:
		return
	_held = maxf(seconds, HELD[hard])
	_held_in = 1
	if j.has_method("hold"):
		j.hold(_held)
	if j.is_dead():
		Juice.slow(FELLS.y, FELLS.x)


func _melee_hit(atk: Dictionary) -> void:
	var mult := 1.5 if counter_window > 0.0 and critical_target == null else 1.0
	var dmg: float = float(atk["damage"]) * mult
	var hit_any := false
	var blade := sword_element()
	for j in _jinn_in_reach():
		if critical_target != null and j != critical_target:
			continue
		if Combat.in_arc(global_position, _forward(), j.global_position, float(atk["range"]) + j.radius, float(atk["arc"])):
			var hit_dmg := dmg
			if critical_target == null and j.state == Jinn.S.ATTACK:
				hit_dmg *= COUNTER_HIT
			j.take_damage({
				"amount": hit_dmg, "element": blade, "from": global_position,
				"knockback": 5.0 if is_heavy else 1.5, "stagger": int(atk["stagger"]), "counter": counter_window > 0.0, "melee": true,
				# journey: the old takouba itself cuts smoke (no element, no chill)
				"chill_seconds": 0.0 if journey_mode else 2.0,
			})
			if Combat.harms_jinn(blade):
				hit_any = true
			elif now - _hint_at > 6.0:
				_hint_at = now
				announced.emit("Steel passes through smoke: enchant with Water or Earth (ELM)", Color(0.8, 0.9, 1.0))
	if hit_any:
		if journey_mode:
			SlashFx.spawn(fx_parent, global_position + _forward() * 1.1 + Vector3(0, 1.0, 0), _forward(), is_heavy,
				1.0 if combo_step % 2 == 0 else -1.0)
		else:
			Fx.burst(fx_parent, global_position + _forward() * 1.4 + Vector3(0, 0.9, 0), Color(1, 1, 0.9, 0.8), 0.7, 0.12)
		Juice.play("hit", global_position, 0.85 if is_heavy else 1.0)
		Juice.hitstop(0.09 if is_heavy else 0.045)
		Juice.shake(0.25 if is_heavy else 0.1)


func _start_guard() -> void:
	guard_start = now
	guard_absorbed = false
	_enter(State.GUARD)
	PerfLogger.record_latency(last_input_usec)


func _start_dodge() -> void:
	if stamina <= 0.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		_enter(State.MOVE)
		return
	_spend(DODGE_COST)
	var dir := _move_vector()
	dodge_dir = dir.normalized() if dir.length() > 0.2 else -_forward()
	dodge_started_at = now
	perfect_used = false
	hops = false
	if journey_mode:
		var runs := _went.dot(_forward()) > HOP_V * 0.5
		if dir.length() <= 0.2 and runs:
			dodge_dir = _forward()            # (he is still on his way: he rolls on)
		elif dodge_dir.dot(-_forward()) > HOP_AWAY and (dir.length() <= 0.2 or lock_target) and not runs:
			hops = true
			dodge_dir = -_forward()
	if journey_mode and not hops:
		# the boy rolls the way he dodges (the roll clip is a forward roll)
		_face(Combat.yaw_for(dodge_dir))
	_enter(State.DODGE)
	Juice.play("dodge", global_position)


var _groove_from := Vector3.INF

func _tick_dodge() -> Vector3:
	if hops:
		if state_time >= HOP_TIME:
			_enter(State.MOVE)
		return dodge_dir * HOP_V * smoothstep(0.0, HOP_PUSH, state_time) * (1.0 - smoothstep(HOP_LAND, HOP_STILL, state_time))
	var dodge_time := JOURNEY_ROLL_TIME if journey_mode else DODGE_TIME
	var k := clampf(1.0 - state_time / dodge_time, 0.0, 1.0)
	# the roll ploughs a short groove through the sand
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and is_on_floor():
		if _groove_from == Vector3.INF or state_time < 0.02:
			_groove_from = global_position
		elif global_position.distance_to(_groove_from) > 0.12:
			sfx.groove(_groove_from, global_position, 0.26, 0.7 * k + 0.2)
			_groove_from = global_position
	var back := dodge_dir.dot(_forward()) < -0.7
	var spd := DODGE_SPEED * (0.75 if back else 1.0) * sqrt(k) * (JOURNEY_ROLL_SPEED if journey_mode else 1.0)
	if state_time >= dodge_time or _runs_on(state_time / dodge_time):
		_enter(State.MOVE)
	return dodge_dir * spd


func _runs_on(through: float) -> bool:
	if not journey_mode or through < ROLL_UP or now - maxf(buffered_attack_t, buffered_dodge_t) <= INPUT_BUFFER:
		return false
	return _move_vector().dot(dodge_dir) > 0.3


func _play_charge_ticks() -> void:
	var tier := charge_tier()
	if tier > _last_tier_sound:
		_last_tier_sound = tier
		Juice.play("tier%d" % tier, null)


func _start_cast(tier: int) -> void:
	var cost := 10.0 * tier
	while tier > 1 and stamina < cost:
		tier -= 1
		cost = 10.0 * tier
	if stamina < cost * 0.5:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		charge_cancelled = true
		return
	_spend(cost)
	cast_tier = tier
	cast_done = false
	charge_cancelled = true
	stats["casts"] += 1
	_soft_aim()
	_enter(State.CAST)
	PerfLogger.record_latency(last_input_usec)


func _tick_cast(delta: float) -> Vector3:
	var windup := 0.12 + 0.05 * cast_tier
	_face_target_or(Vector3.ZERO, delta, 16.0)
	if not cast_done and state_time >= windup:
		cast_done = true
		_release_element(cast_tier)
	if state_time >= windup + 0.35:
		_enter(State.MOVE)
	return Vector3.ZERO


func _heal(amount: float) -> float:
	var before := hp
	hp = minf(max_hp, hp + amount)
	var restored := hp - before
	if restored > 0.0:
		health_changed.emit(hp, max_hp)
		Fx.popup(fx_parent, global_position + Vector3(0, 1.9, 0), "+%d" % roundi(restored), Combat.ELEMENT_COLORS[Combat.Element.EARTH])
	return restored


func _release_element(tier: int) -> void:
	var fwd := _forward()
	var mult := 1.5 if counter_window > 0.0 else 1.0
	var color: Color = Combat.ELEMENT_COLORS[element]
	var radius := 0.0
	var arc := 0.0
	var dmg := 0.0
	var knock := 0.0
	var stagger := 0
	match element:
		Combat.Element.FIRE:
			radius = 3.0 + tier * 0.8
			arc = 70.0 + tier * 20.0
			dmg = [0.0, 18.0, 30.0, 55.0][tier]
			knock = 2.0 + tier
			stagger = maxi(0, tier - 1)
			Fx.burst(fx_parent, global_position + fwd * radius * 0.5 + Vector3(0, 0.7, 0), Color(color, 0.8), radius * 0.6, 0.35, Vector3(1, 0.5, 1))
			Juice.play("fire", global_position, 1.1 - tier * 0.08)
		Combat.Element.WIND:
			radius = 5.0 + tier * 2.0
			arc = 40.0 + tier * 10.0
			dmg = [0.0, 8.0, 14.0, 24.0][tier]
			knock = 6.0 + tier * 4.0
			stagger = tier
			for i in 3:
				Fx.burst(fx_parent, global_position + fwd * (1.2 + i * radius * 0.3) + Vector3(0, 0.8, 0), Color(color, 0.5), 0.8 + i * 0.3, 0.3)
			Juice.play("wind", global_position, 1.0 + tier * 0.1)
		Combat.Element.WATER:
			# Water is crowd control, not a second damage-focused fire spell.
			radius = 3.5 + tier * 0.8
			arc = 100.0 + tier * 15.0
			dmg = [0.0, 6.0, 10.0, 15.0][tier]
			knock = 0.5
			Fx.ring(fx_parent, global_position + fwd * 1.2, Color(color, 0.75), radius, 0.4)
			Juice.play("wind", global_position, 0.65)
		Combat.Element.EARTH:
			# Prototype heals the caster; party healing comes with multiplayer.
			var restored := _heal([0.0, 18.0, 32.0, 48.0][tier])
			Fx.ring(fx_parent, global_position, Color(color, 0.7), 1.5 + tier * 0.6)
			announced.emit("Earth restored %d HP" % roundi(restored), color)
			_affect_physics_props(Combat.Element.EARTH, 2.0 + tier, 3.0 * tier, fwd, 360.0)
			return
	Juice.shake(0.1 * tier)
	for j in _jinn_in_reach():
		if Combat.in_arc(global_position, fwd, j.global_position, radius + j.radius, arc):
			j.take_damage({
				"amount": dmg * mult, "element": element, "from": global_position,
				"knockback": knock, "stagger": stagger,
				"chill_seconds": 1.0 + tier * 0.7 if element == Combat.Element.WATER else 0.0,
				"counter": counter_window > 0.0,
			})
	_affect_physics_props(element, radius, (8.0 + 6.0 * tier), fwd, arc)


## Server-friendly element/rigid-body interface. Only nearby props are touched.
func _affect_physics_props(e: int, radius: float, force: float, forward: Vector3, arc: float) -> void:
	for node in get_tree().get_nodes_in_group("elemental_props"):
		var prop := node as ElementalProp
		if prop == null:
			continue
		if Combat.in_arc(global_position, forward, prop.global_position, radius, arc):
			prop.receive_element(e, Combat.flat(prop.global_position - global_position) + Vector3.UP * 0.25, force)


func _start_mobility(tier: int) -> void:
	var cost := 22.0
	match element:
		Combat.Element.FIRE: cost = 25.0
		Combat.Element.WATER: cost = 18.0
		Combat.Element.EARTH: cost = 20.0
	if stamina < cost * 0.5:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		charge_cancelled = true
		return
	_spend(cost)
	charge_cancelled = true
	var dir := _move_vector()
	dodge_dir = dir.normalized() if dir.length() > 0.2 else _forward()
	cast_tier = tier
	mobility_hits = []
	dodge_started_at = now
	perfect_used = false
	_enter(State.MOBILITY)
	if element == Combat.Element.WIND or element == Combat.Element.WATER:
		Juice.play("wind", global_position, 1.4)
	elif element == Combat.Element.FIRE:
		Juice.play("fire", global_position, 1.4)
	PerfLogger.record_latency(last_input_usec)


func _tick_mobility() -> Vector3:
	# Water slide / Earth sand-wave are greybox bursts until equipment and terrain
	# material systems exist; no persistent ice or sand geometry is created.
	var duration := 0.35
	var base := 15.0
	match element:
		Combat.Element.FIRE:
			duration = 0.3
			base = 13.0
		Combat.Element.WATER:
			duration = 0.5
			base = 11.0
		Combat.Element.EARTH:
			duration = 0.65
			base = 9.0
	var spd := base * (1.0 + 0.15 * (cast_tier - 1))
	var color: Color = Combat.ELEMENT_COLORS[element]
	if Engine.get_physics_frames() % 3 == 0:
		Fx.burst(fx_parent, global_position + Vector3(0, 0.6, 0), Color(color, 0.45), 0.7, 0.3)
	if element == Combat.Element.FIRE:
		for j in _jinn_in_reach():
			if mobility_hits.has(j):
				continue
			if global_position.distance_to(j.global_position) < 1.3 + j.radius:
				mobility_hits.append(j)
				j.take_damage({"amount": 12.0, "element": Combat.Element.FIRE, "from": global_position, "knockback": 3.0, "stagger": 0})
	if state_time >= duration:
		_enter(State.MOVE)
	return dodge_dir * spd


func _start_defense() -> void:
	var cost := 25.0 if element == Combat.Element.FIRE else 20.0
	if stamina < cost * 0.5:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		return
	_spend(cost)
	cast_done = false
	_enter(State.DEFENSE)
	PerfLogger.record_latency(last_input_usec)


func _tick_defense() -> Vector3:
	var color: Color = Combat.ELEMENT_COLORS[element]
	match element:
		Combat.Element.WIND:
			if not cast_done:
				cast_done = true
				Fx.ring(fx_parent, global_position, Color(color, 0.6), 3.0)
				Juice.play("wind", global_position, 1.5)
				for j in _jinn_in_reach():
					if global_position.distance_to(j.global_position) < 3.0 + j.radius:
						j.take_damage({"amount": 4.0, "element": Combat.Element.WIND, "from": global_position, "knockback": 7.0, "stagger": 1})
		Combat.Element.FIRE:
			if not cast_done and state_time >= 0.25:
				cast_done = true
				Fx.burst(fx_parent, global_position + Vector3(0, 0.6, 0), Color(color, 0.7), 2.6, 0.35, Vector3(1, 0.5, 1))
				Juice.play("fire", global_position, 1.2)
				for j in _jinn_in_reach():
					if global_position.distance_to(j.global_position) < 2.6 + j.radius:
						j.take_damage({"amount": 20.0, "element": Combat.Element.FIRE, "from": global_position, "knockback": 4.0, "stagger": 1})
		Combat.Element.WATER:
			if not cast_done:
				cast_done = true
				Fx.ring(fx_parent, global_position, Color(color, 0.75), 1.8, 0.45)
		Combat.Element.EARTH:
			if not cast_done:
				cast_done = true
				_heal(8.0)
				Fx.ring(fx_parent, global_position, Color(color, 0.7), 1.6, 0.5)
	if state_time >= 0.55:
		_enter(State.GUARD if dodge_held else State.MOVE)
	return Vector3.ZERO

# --- Traversal --------------------------------------------------------------

## A jump on the spot, in the journey: he goes into his knees first and pushes
## himself off (s; the beginning of the boy's move "JumpUp", up to its "push").
## On the run the step does that, and he is off at once.
const JUMP_DIP := 0.30
const DIPS_BELOW := 2.0                   # (m/s)
var _dip := -1.0                          # how long he has been at it (< 0: he is not)


## He is in his knees, about to jump.
func dips() -> bool:
	return _dip >= 0.0


func _push_off() -> void:
	if not journey_mode or not (model is BoyModel) or not is_on_floor() or Combat.flat(velocity).length() > DIPS_BELOW:
		_jump()
	elif _dip < 0.0:
		_dip = 0.0


func _jump() -> void:
	jump_requested = true
	air_horizontal = _move_vector() * move_speed * (sprint_mult if sprinting else 1.0)
	last_floor_time = -10.0
	_enter(State.AIR)
	Juice.play("jump", global_position)


func _tick_air(delta: float) -> Vector3:
	var dir := _move_vector()
	floor_snap_length = 0.3
	# off a dune at speed: open the daraa and glide instead of dropping
	if air_on_board:
		surf.air_step(dir, air_horizontal, delta)
		_face_target_or(surf.heading, delta, 10.0)
		return air_horizontal
	if air_from_surf and not journey_mode and velocity.y < -0.5 and state_time > 0.12 and stamina > 3.0:
		air_from_surf = false
		_start_glide()
		return air_horizontal
	var target := dir * move_speed
	if air_horizontal.length() > target.length() and dir.dot(air_horizontal) > 0.0:
		target = dir.normalized() * air_horizontal.length() if dir.length() > 0.1 else air_horizontal
	air_horizontal = air_horizontal.lerp(target, 1.0 - exp(-AIR_CONTROL * 4.0 * (JOURNEY_AIR if journey_mode else 1.0) * delta))
	_face_target_or(air_horizontal, delta, 8.0 * (JOURNEY_FACE if journey_mode else 1.0))
	# Grab a wall we are flying into.
	if now >= regrab_at and dir.length() > 0.4 and stamina > 1.0:
		var wall := _wall_ray(dir.normalized())
		if not wall.is_empty() and dir.normalized().dot(-wall["normal"]) > 0.6:
			_start_climb(wall["normal"])
	return air_horizontal


func _land(fall_speed: float) -> void:
	air_from_surf = false
	if air_on_board:
		_land_on_board(fall_speed)
		return
	if state == State.AIR or state == State.GLIDE:
		ground_vel = air_horizontal
		_enter(State.MOVE)
		if now - buffered_jump_t <= JUMP_BUFFER:
			buffered_jump_t = -10.0
			last_floor_time = now
			_push_off()
			return
	if fall_speed > 7.5:
		land_lag = LAND_LAG
	# landing impression + dust burst in the sand (spec 06/07)
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and fall_speed > 3.0:
		sfx.crater(global_position, clampf(0.25 + fall_speed * 0.02, 0.25, 0.55), clampf(fall_speed / 10.0, 0.3, 1.0))
	if model and model.has_method("puff") and fall_speed > 3.0:
		model.puff(global_position + Vector3(0, 0.05, 0), clampi(int(8 + fall_speed * 1.5), 12, 24))
	if fall_speed > 6.0:
		Juice.play("land", global_position, 1.0, -4.0 + minf(6.0, fall_speed * 0.3))
		Fx.ring(fx_parent, global_position, Color(0.9, 0.8, 0.6, 0.5), 1.2, 0.25)
	# Long unbroken falls hurt (gliding avoids it).
	if fall_speed > 17.0:
		var dmg := (fall_speed - 17.0) * 6.0
		_take_damage(dmg, Vector3.ZERO, 0.5)


# --- Sand surfing --------------------------------------------------------------

func _slope_deg() -> float:
	if not is_on_floor():
		return 0.0
	return rad_to_deg(acos(clampf(get_floor_normal().y, -1.0, 1.0)))


func _downhill() -> Vector3:
	var n := get_floor_normal()
	return Combat.flat(Vector3.DOWN - n * Vector3.DOWN.dot(n)).normalized()


func _can_surf(dir: Vector3) -> bool:
	if not is_on_floor() or is_charging() or lock_target != null or _slope_deg() < SURF_MIN_DEG:
		return false
	var dh := _downhill()
	var going := ground_vel if ground_vel.length() > 0.5 else dir
	return going.length() > 0.3 and going.normalized().dot(dh) > 0.35


func _start_surf() -> void:
	surf_vel = ground_vel if ground_vel.length() > 1.0 else _downhill() * 3.0
	_enter(State.SURF)
	_surf_groove = global_position
	if model and model.has_method("puff"):
		model.puff(global_position, 12)
	announced.emit("Sand surfing", Color(1.0, 0.85, 0.6))


func _tick_surf(delta: float) -> Vector3:
	var dir := _move_vector()
	if not is_on_floor():
		_surf_air_t += delta
		if _surf_air_t > 0.08:
			# flew off a crest or lip: keep the speed, the daraa will open;
			# a real kicker (rising fast) pops the rider higher
			air_horizontal = surf_vel
			air_from_surf = true
			if velocity.y > 2.0:
				velocity.y += surf_vel.length() * 0.32
			_enter(State.AIR)
		return surf_vel
	_surf_air_t = 0.0
	# walls and collisions bleed speed off the board
	var real := Combat.flat(get_real_velocity())
	if is_on_wall() or real.length() < surf_vel.length() * 0.6:
		surf_vel = surf_vel.lerp(real, 0.5)
	var n := get_floor_normal()
	var slope := acos(clampf(n.y, -1.0, 1.0))
	var dh := _downhill()
	# gravity along the slope, light friction, steer toward the stick
	surf_vel += dh * GRAVITY * sin(slope) * 0.75 * delta
	# sand drag: light on the slope, strong once the ground flattens out
	surf_vel *= exp(-(SURF_FRICTION if slope > deg_to_rad(SURF_EXIT_DEG) else 1.6) * delta)
	if dir.length() > 0.1 and surf_vel.length() > 0.5:
		var heading := surf_vel.normalized().slerp(dir.normalized(), 1.0 - exp(-SURF_STEER * delta)).normalized()
		surf_vel = heading * surf_vel.length()
	if surf_vel.length() > SURF_MAX:
		surf_vel = surf_vel.normalized() * SURF_MAX
	# vertical speed that keeps us on the surface (and launches us at a lip)
	surf_vy = -(n.x * surf_vel.x + n.z * surf_vel.z) / maxf(n.y, 0.2)
	floor_snap_length = 0.0 if surf_vy > 0.5 else 0.6
	_face_target_or(surf_vel, delta, 10.0)
	stats["surf_s"] = float(stats.get("surf_s", 0.0)) + delta
	# groove ploughed by the shield
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and global_position.distance_to(_surf_groove) > 0.15:
		sfx.groove(_surf_groove, global_position, 0.42, 0.9)
		_surf_groove = global_position
	# run out of slope and speed: step off the shield
	if slope < deg_to_rad(SURF_EXIT_DEG) and surf_vel.length() < 3.0 or surf_vel.length() < 0.8:
		ground_vel = surf_vel
		floor_snap_length = 0.3
		_enter(State.MOVE)
	return surf_vel


func _start_glide() -> void:
	if stamina < 3.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		return
	air_horizontal = _forward() * GLIDE_SPEED if air_horizontal.length() < 1.0 else air_horizontal
	_enter(State.GLIDE)
	Juice.play("glide", global_position)


func _tick_glide(delta: float) -> Vector3:
	var dir := _move_vector()
	var heading := air_horizontal.normalized() if air_horizontal.length() > 0.1 else _forward()
	if dir.length() > 0.1:
		heading = heading.slerp(dir.normalized(), 1.0 - exp(-2.5 * delta)).normalized()
	# a glide launched at speed (off a dune lip) keeps most of it, bleeding
	# off slowly; a slow glide eases up to cruising speed
	var cruise := GLIDE_SPEED * (1.0 + 0.3 * dir.length())
	var cur := air_horizontal.length()
	var speed := lerpf(cur, cruise, 1.0 - exp(-(0.35 if cur > cruise else 2.0) * delta))
	air_horizontal = heading * speed
	_face_target_or(air_horizontal, delta, 6.0)
	_spend(GLIDE_COST * delta)
	stats["glide_s"] += delta
	if stamina <= 0.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		_enter(State.AIR)
	if Engine.get_physics_frames() % 6 == 0:
		var side := heading.cross(Vector3.UP) * (0.9 if Engine.get_physics_frames() % 12 == 0 else -0.9)
		Fx.burst(fx_parent, global_position + Vector3(0, 1.0, 0) + side - heading * 0.6, Color(0.75, 0.92, 1.0, 0.2), 0.25, 0.5)
	if now >= regrab_at and dir.length() > 0.4:
		var wall := _wall_ray(dir.normalized())
		if not wall.is_empty() and dir.normalized().dot(-wall["normal"]) > 0.6:
			_start_climb(wall["normal"])
	return air_horizontal


func _hold(col: Object) -> void:
	var c := col as Node3D
	if c != null and c.has_meta("climb_carrier"):
		if c != climb_carrier:
			climb_carrier = c
			_carrier_xf = c.global_transform
	else:
		climb_carrier = null


func _start_climb(normal: Vector3) -> void:
	if stamina < 1.0:
		return
	climb_carrier = null
	_carrier_vel = Vector3.ZERO
	climb_normal = Combat.flat(normal).normalized()
	wall_push_time = 0.0
	velocity = Vector3.ZERO
	rotation.y = Combat.yaw_for(-climb_normal)
	_set_lock(null)
	_enter(State.CLIMB)
	Juice.play("grab", global_position)


## Ride the climbed body: apply its motion since last frame to the boy and
## to the wall normal (it walks, turns and shakes under him).
func _carry_climb() -> void:
	_stab_cd = maxf(0.0, _stab_cd - get_physics_process_delta_time())
	if climb_carrier == null or not is_instance_valid(climb_carrier):
		climb_carrier = null
		return
	var nx := climb_carrier.global_transform
	var d := nx * _carrier_xf.affine_inverse()
	var before := global_position
	global_position = d * global_position
	var dt := get_physics_process_delta_time()
	if dt > 0.0:
		_carrier_vel = _carrier_vel.lerp((global_position - before) / dt, 0.5).limit_length(12.0)
	climb_normal = Combat.flat(d.basis * climb_normal).normalized()
	_carrier_xf = nx
	# a shaking creature costs grip
	if climb_carrier.has_meta("jinn"):
		var jn: Jinn = climb_carrier.get_meta("jinn")
		if is_instance_valid(jn) and jn.shaking:
			_spend(CLIMB_COST * 1.2 * get_physics_process_delta_time())


## Drive the takouba into the creature you are clinging to.
func _climb_stab() -> void:
	if _stab_cd > 0.0 or stamina < STAB_COST or climb_carrier == null or not climb_carrier.has_meta("jinn"):
		return
	var jn: Jinn = climb_carrier.get_meta("jinn")
	if not is_instance_valid(jn) or jn.is_dead():
		return
	_stab_cd = 0.7
	_spend(STAB_COST)
	jn.take_damage({"amount": STAB_DAMAGE, "element": sword_element(), "from": global_position, "knockback": 0.0,
		"stagger": 0, "melee": true, "chill_seconds": 0.0})
	jn.add_posture(STAB_POSTURE)
	if journey_mode:
		SlashFx.spawn(fx_parent, global_position + Vector3(0, 1.1, 0) - climb_normal * 0.4, -climb_normal, true)
	Juice.play("hit", global_position, 0.8)
	Juice.hitstop(0.08)
	stats["stabs"] = int(stats.get("stabs", 0)) + 1


func _tick_climb(delta: float) -> void:
	var input := GameInput.get_move()
	rotation.y = lerp_angle(rotation.y, Combat.yaw_for(-climb_normal), 1.0 - exp(-12.0 * delta))
	var right := (-climb_normal).cross(Vector3.UP).normalized()
	var spd := CLIMB_SPEED * climb_mult
	var up_in := -input.y
	climb_velocity = right * input.x * spd + Vector3.UP * up_in * spd - climb_normal * 0.8
	var moving := input.length() > 0.15
	_spend((CLIMB_COST if moving else CLIMB_IDLE_COST) * delta)
	if up_in > 0.0:
		stats["climb_m"] += up_in * spd * delta
	if stamina <= 0.0:
		announced.emit("Out of stamina", Color(1, 0.6, 0.5))
		_let_go(false)
		return
	# Keep the wall under our hands; follow its normal around corners.
	var chest := _wall_ray(-climb_normal)
	if chest.is_empty():
		var head_low := _wall_ray(-climb_normal, 0.3)
		if head_low.is_empty():
			_let_go(false)
		return
	climb_normal = Combat.flat(chest["normal"]).normalized()
	_hold(chest.get("collider"))
	# Reached the top: the head ray finds no wall but the chest ray does.
	if up_in > 0.1 and _wall_ray(-climb_normal, 1.55).is_empty():
		_try_mantle()
		return
	# Back on the ground and pulling down: step off.
	if is_on_floor() and up_in < -0.5:
		_enter(State.MOVE)


func _try_mantle() -> void:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 2.4 - climb_normal * 0.7
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.6, Combat.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit["normal"].y < 0.7:
		return
	mantle_from = global_position
	mantle_to = hit["position"] + Vector3(0, 0.05, 0)
	_enter(State.MANTLE)
	Juice.play("grab", global_position, 1.2)


func _tick_mantle() -> void:
	var p := clampf(state_time / MANTLE_TIME, 0.0, 1.0)
	var up := clampf(p / 0.6, 0.0, 1.0)
	var fwd := clampf((p - 0.4) / 0.6, 0.0, 1.0)
	var pos := mantle_from
	pos.y = lerpf(mantle_from.y, mantle_to.y, up)
	pos.x = lerpf(mantle_from.x, mantle_to.x, fwd)
	pos.z = lerpf(mantle_from.z, mantle_to.z, fwd)
	global_position = pos
	velocity = Vector3.ZERO
	if p >= 1.0:
		last_floor_time = now
		_enter(State.MOVE)


## Kick off a wall within WALL_KICK_REACH while airborne (no grab needed).
func _wall_kick() -> bool:
	if stamina < WALL_JUMP_COST * 0.5 or now < regrab_at:
		return false
	var dirs := [_forward(), -_forward(), _forward().cross(Vector3.UP), -_forward().cross(Vector3.UP)]
	var space := get_world_3d().direct_space_state
	for d in dirs:
		var from := global_position + Vector3.UP * 0.9
		var q := PhysicsRayQueryParameters3D.create(from, from + (d as Vector3) * WALL_KICK_REACH, Combat.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.3:
			continue
		var n := Combat.flat(hit["normal"]).normalized()
		_spend(WALL_JUMP_COST)
		air_horizontal = n * 4.0 + Combat.flat(air_horizontal) * 0.3
		velocity.y = 5.5
		regrab_at = now + REGRAB_DELAY
		stats["wall_kicks"] = int(stats.get("wall_kicks", 0)) + 1
		Juice.play("jump", global_position)
		return true
	return false


func _let_go(jump_off: bool) -> void:
	regrab_at = now + REGRAB_DELAY
	# momentum storage (Celeste): leaving a moving body keeps its velocity
	var carried := Combat.flat(_carrier_vel) if climb_carrier != null else Vector3.ZERO
	var carried_y := _carrier_vel.y if climb_carrier != null else 0.0
	climb_carrier = null
	_carrier_vel = Vector3.ZERO
	if jump_off and stamina >= WALL_JUMP_COST * 0.5:
		_spend(WALL_JUMP_COST)
		air_horizontal = climb_normal * 4.0 + carried
		velocity.y = 5.0 + maxf(carried_y, 0.0)
		Juice.play("jump", global_position)
	else:
		air_horizontal = climb_normal * 1.2 + carried
		velocity.y = maxf(carried_y, 0.0)
	_enter(State.AIR)


## Ray from the player's body along `dir` against the world. `height_offset`
## raises the ray above chest height (0.9 m). Returns {} or the hit with a
## mostly vertical surface.
func _wall_ray(dir: Vector3, height_offset: float = 0.0) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * (0.9 + height_offset)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 0.75, Combat.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or absf(hit["normal"].y) > 0.3:
		return {}
	return hit


# --- Damage & stamina -------------------------------------------------------

func _take_damage(amount: float, knock: Vector3, stun: float, by: Node3D = null) -> void:
	hp = maxf(0.0, hp - amount)
	stats["hits_taken"] += 1
	health_changed.emit(hp, max_hp)
	knock_velocity = knock
	model.flash(Color(1, 0.2, 0.2))
	Fx.popup(fx_parent, global_position + Vector3(0, 1.8, 0), str(roundi(amount)), Color(1, 0.4, 0.35))
	if not (journey_mode and model is BoyModel):
		Juice.play("hurt", global_position)
	Juice.shake(0.35)
	if hp <= 0.0:
		stats["deaths"] += 1
		_enter(State.DEAD)
		died.emit()
		announced.emit("Defeated", Color(1, 0.4, 0.4))
		return
	if stun <= 0.0 and state == State.ATTACK:
		return          # hyperarmour: the swing carries on
	hitstun_time = stun
	last_struck = now
	charge_cancelled = true
	_struck_by(knock)
	_enter(State.HITSTUN)
	if struck != "":
		var hard := struck.ends_with("Hard")
		_held = STRUCK_HELD.y if hard else STRUCK_HELD.x
		_held_in = 2
		if by and by.has_method("hold") and Combat.flat(by.global_position - global_position).length() < STRUCK_REACH:
			by.hold(_held)
		Juice.play("struck2" if hard else "struck1", global_position)
		was_struck.emit(knock, hard)


## Which way the blow throws him, and how hard. He is turned so that it goes
## straight back, ahead or to one side of him.
func _struck_by(knock: Vector3) -> void:
	struck = ""
	var push := Combat.flat(knock)
	if not journey_mode or push.length() < 1.0 or not (model is BoyModel) or not is_on_floor():
		return
	var hard := push.length() >= STRUCK_HARD or hitstun_time >= 0.8
	push = push.normalized()
	var from := rad_to_deg(_forward().signed_angle_to(-push, Vector3.UP))      # (to his left +)
	var way := push
	if absf(from) <= STRUCK_ASIDE.x:
		struck = "StruckBack"
		way = -push
	elif absf(from) >= STRUCK_ASIDE.y:
		struck = "StruckFore"
	elif from > 0.0:
		struck = "StruckRight"
		way = push.rotated(Vector3.UP, PI * 0.5)
	else:
		struck = "StruckLeft"
		way = push.rotated(Vector3.UP, -PI * 0.5)
	if hard:
		struck += "Hard"
	if (model as BoyModel).struck_way(struck).is_empty():
		struck = ""
		return
	_struck_yaw = Combat.yaw_for(way)
	_struck_turn = lerpf(STRUCK_TURN.x, STRUCK_TURN.y, (model as BoyModel).crouches("moves/" + struck))
	hitstun_time = maxf(hitstun_time, STRUCK_STUN.y if hard else STRUCK_STUN.x)
	knock_velocity = Vector3.ZERO


## The way of the move he is in: what it went in this step (m/s).
func _struck_along(delta: float) -> Vector3:
	rotation.y = lerp_angle(rotation.y, _struck_yaw, 1.0 - exp(-_struck_turn * delta))
	var way := (model as BoyModel).struck_way(struck)
	var at := func(t: float) -> Vector2:
		var u := clampf(t * STRUCK_PACE * 60.0, 0.0, way.size() - 1.0)
		var i := mini(int(u), way.size() - 2)
		return way[i].lerp(way[i + 1], u - i)
	var d: Vector2 = (at.call(state_time) - at.call(maxf(state_time - delta * _struck_pace, 0.0))) / delta
	# (the move looks along +z with its left at +x)
	return Basis(Vector3.UP, _struck_yaw) * Vector3(-d.x, 0.0, -d.y)


func _spend(amount: float) -> void:
	stamina = maxf(STAMINA_FLOOR, stamina - amount)
	stamina_delay = STAMINA_DELAY
	stamina_changed.emit(stamina, max_stamina)


func _restore_stamina(amount: float) -> void:
	stamina = minf(max_stamina, stamina + amount)
	stamina_changed.emit(stamina, max_stamina)


func _tick_stamina(delta: float) -> void:
	if stamina_delay > 0.0:
		stamina_delay -= delta
		return
	if sprinting or stamina >= max_stamina or state in [State.CLIMB, State.GLIDE, State.MANTLE]:
		return
	if state == State.AIR:
		return
	var rate := STAMINA_REGEN * (0.4 if state == State.GUARD else 1.0)
	_restore_stamina(rate * delta)


# --- Helpers ----------------------------------------------------------------

func _forward() -> Vector3:
	return Combat.flat(-global_transform.basis.z).normalized()


func _move_vector() -> Vector3:
	var input := GameInput.get_move()
	var yaw := camera_rig.yaw if camera_rig else 0.0
	return Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y)


func emote(pose: String, seconds: float = 1.6) -> void:
	if model:
		model.emote(pose, seconds)


func _update_armed() -> void:
	if state in [State.ATTACK, State.HEAVY_CHARGE, State.GUARD, State.CAST, State.DEFENSE, State.HITSTUN] or lock_target:
		last_combat_time = now
	var near := false
	for j in _jinn_in_reach():
		if global_position.distance_to(j.global_position) < DRAW_RANGE:
			near = true
			break
	var fighting := near or now - last_combat_time < SHEATHE_AFTER
	var hands_busy := state in [State.CLIMB, State.MANTLE, State.GLIDE, State.SURF]
	if model:
		model.set_enchant(Combat.harms_jinn(element), Combat.ELEMENT_COLORS[element])
		# Celebrating puts the sword away so the hand is free to gesture.
		model.set_armed(fighting and not hands_busy and not model.is_emoting())


func _find_interactable() -> Interactable:
	var best: Interactable = null
	var best_d := INF
	for it in get_tree().get_nodes_in_group("interactables"):
		var i := it as Interactable
		if i == null or not i.is_visible_in_tree():
			continue
		if not i.show_when_unavailable and not i.can_interact():
			continue
		var d := Combat.flat(i.global_position - global_position).length()
		if d <= i.radius and d < best_d:
			best_d = d
			best = i
	return best


## The jinn within 40 m of him, looked up once a tick. (A dozen places ask,
## the camera too, and each went through every jinn of the world.)
var _about: Array[Node3D] = []
var _about_at := -1


func foes_about() -> Array[Node3D]:
	if _about_at != Engine.get_physics_frames():
		_about_at = Engine.get_physics_frames()
		_about.clear()
		for j: Node3D in get_tree().get_nodes_in_group("jinn"):
			if j.global_position.distance_squared_to(global_position) < 1600.0:
				_about.append(j)
	return _about


func _jinn_in_reach() -> Array:
	var out: Array = []
	for j in foes_about():
		if is_instance_valid(j) and not j.is_dead() and absf(j.global_position.y - global_position.y) <= VERTICAL_REACH:
			out.append(j)
	return out


## Face the lock target; else the way he is steered; else, with nothing to
## steer by (standing, guarding, casting, after a roll), the threat at hand:
## a fighter keeps his eyes on the jinn closing on him.
func _face_target_or(dir: Vector3, delta: float, rate: float) -> void:
	var look := Vector3.ZERO
	if lock_target and is_instance_valid(lock_target):
		look = Combat.flat(lock_target.global_position - global_position)
	elif dir.length() > 0.1:
		look = dir
	else:
		var th := _threat()
		if th:
			look = Combat.flat(th.global_position - global_position)
	if look.length() > 0.05:
		if journey_mode and (lock_target != null or dir.length() <= 0.1):
			_comes_round(Combat.yaw_for(look), delta)
		else:
			rotation.y = lerp_angle(rotation.y, Combat.yaw_for(look), 1.0 - exp(-rate * delta))


## Round to the one he looks at he goes on his feet: no quicker than they carry
## him (rad/s), setting off (rad/s2) and ending (s) softly. (He was round in a
## quarter of a second, whether by 40 degrees or by 180, and one foot was
## dragged 60 cm over the sand.)
const ROUND_MOST := 4.8
const ROUND_STARTS := 34.0
const ROUND_ENDS := 0.12
var _round_v := 0.0
var _round_at := -1.0
## What is still to go of such a turn (rad, + to his left): his feet go ahead.
var round_rest := 0.0


func _comes_round(yaw: float, delta: float) -> void:
	if now - _round_at > 0.05:
		_round_v = 0.0
	_round_at = now
	var to := angle_difference(rotation.y, yaw)
	# (one right behind him: he goes on round the way he has begun)
	if absf(to) > 2.6 and absf(_round_v) > 0.5 and signf(to) != signf(_round_v):
		to += TAU * signf(_round_v)
	round_rest = to
	# (a spring that just does not swing over)
	var w := 2.0 / ROUND_ENDS
	var x := -clampf(to, -ROUND_MOST * ROUND_ENDS, ROUND_MOST * ROUND_ENDS)
	var c := (_round_v + w * x) * delta
	var e := exp(-w * delta)
	var goes := (x + c) * e - x
	var v := (_round_v - w * c) * e
	if absf(v) > absf(_round_v) + ROUND_STARTS * delta:
		v = signf(v) * (absf(_round_v) + ROUND_STARTS * delta)
		goes = v * delta
	_round_v = v
	rotation.y = wrapf(rotation.y + goes, -PI, PI)


const FOCUS_RANGE := 6.0


## Whom he watches without a lock: the lock target, else the jinn within
## FOCUS_RANGE, nearest first, one winding up or striking counted 3 m nearer
## (the blow coming is the one to face).
func _threat() -> Node3D:
	if lock_target and is_instance_valid(lock_target) and not lock_target.is_dead():
		return lock_target
	var best: Node3D = null
	var best_s := INF
	for j in _jinn_in_reach():
		var d := Combat.flat(j.global_position - global_position).length()
		if d > FOCUS_RANGE or j.get("hidden") == true:
			continue     # (a vanished jinn is not seen)
		var st = j.get("state")
		var sc := d - (3.0 if st == Jinn.S.TELEGRAPH or st == Jinn.S.ATTACK else 0.0)
		if sc < best_s:
			best_s = sc
			best = j
	return best


## From one step to the next he faces another way. For the game that is so at once;
## his body turns into it (BoyModel.turns).
func _face(yaw: float) -> void:
	var by := angle_difference(rotation.y, yaw)
	rotation.y = yaw
	if model and model.has_method("turns"):
		model.turns(by)


## Snap toward the lock target, or the nearest jinn in front within 3.5 m.
func _soft_aim() -> void:
	var target: Node3D = lock_target
	if target == null:
		var best_d := 3.5
		for j in _jinn_in_reach():
			var to := Combat.flat(j.global_position - global_position)
			if to.length() < best_d and _forward().angle_to(to.normalized()) < deg_to_rad(75.0):
				best_d = to.length()
				target = j
	if target:
		_face(Combat.yaw_for(Combat.flat(target.global_position - global_position)))


func _lock_candidates() -> Array:
	var fwd := -camera_rig.camera.global_transform.basis.z if camera_rig else _forward()
	var list: Array = []
	for j in get_tree().get_nodes_in_group("jinn"):
		if j.is_dead():
			continue
		var to: Vector3 = j.global_position - global_position
		if to.length() <= LOCK_RANGE:
			list.append(j)
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var sa := Combat.flat(fwd).angle_to(Combat.flat(a.global_position - global_position)) + global_position.distance_to(a.global_position) * 0.03
		var sb := Combat.flat(fwd).angle_to(Combat.flat(b.global_position - global_position)) + global_position.distance_to(b.global_position) * 0.03
		return sa < sb)
	return list


func _set_lock(target: Node3D) -> void:
	lock_target = target
	if camera_rig:
		camera_rig.lock_target = target


func _animate(delta: float, horizontal: Vector3) -> void:
	var t := 0.0
	var anim_state := state_name()
	if state == State.ATTACK:
		var total: float = float(current_attack["windup"]) + float(current_attack["active"]) + float(current_attack["recovery"])
		t = clampf(state_time / total, 0.0, 1.0)
		if is_heavy:
			anim_state = "HEAVY"
	elif state == State.SIGN:
		t = clampf(state_time / (float(SIGN["windup"]) + float(SIGN["active"]) + float(SIGN["recovery"])), 0.0, 1.0)
	elif state == State.CLIMB:
		t = climb_velocity.y
	if journey_mode and model is BoyModel:
		var bm := model as BoyModel
		bm.surf_crouch = surf.compression
		bm.surf_lean = surf.lean
		bm.surf_brake = 1.0 if (surf.braking and state == State.SURF) else 0.0
		bm.has_board = state == State.SURF and hovering()
		bm.board_world = surf.board
	model.animate(delta, {
		"move": clampf(horizontal.length() / (move_speed * sprint_mult), 0.0, 1.0),
		"state": anim_state,
		"since": state_time,
		"hops": hops and state == State.DODGE,
		"struck": struck if state == State.HITSTUN else "",
		"round": round_rest if now - _round_at < 0.03 else 0.0,
		"struck_pace": STRUCK_PACE * _struck_pace,
		"t": t,
		"combo": combo_step,
		"charge": charge_progress(),
		"element_color": Combat.ELEMENT_COLORS[element],
		"sprinting": sprinting and state == State.MOVE,
		"vel": velocity,
		"want": _move_vector() if state == State.MOVE else Vector3.ZERO,
		"heading_for": heading_for if state == State.MOVE else 0.0,
		"rising": velocity.y > 0.5,
		"dips": _dip if state == State.MOVE else -1.0,
		"windup_frac": _phase_frac(0) if state == State.ATTACK else 0.25,
		"active_frac": _phase_frac(1) if state == State.ATTACK else 0.45,
		"hold_frac": _phase_frac(2) if state == State.ATTACK else 0.0,
		"on_board": air_on_board and state == State.AIR,
		"look_at": _look_point(),
		"foe": _foe_near(),
		"locked": lock_target != null and is_instance_valid(lock_target),
		"windup": float(current_attack["windup"]) if state == State.ATTACK else 0.28,
	})


## How far the nearest living foe is (m), INF if there is none: near one the
## boy brings his sword up on guard (BoyModel).
func _foe_near() -> float:
	var near := INF
	if lock_target and is_instance_valid(lock_target):
		near = global_position.distance_to(lock_target.global_position)
	for j in foes_about():
		if is_instance_valid(j) and not j.is_dead():
			near = minf(near, global_position.distance_to(j.global_position))
	return near


## Where his head turns (BoyWeight): the lock target or the threat at hand,
## else the thing he could interact with; INF = straight ahead.
func _look_point() -> Vector3:
	var t: Node3D = lock_target if lock_target and is_instance_valid(lock_target) else _threat()
	if t:
		return t.global_position + Vector3(0, 1.2, 0)
	var it := _find_interactable()
	if it:
		return it.global_position + Vector3(0, 0.8, 0)
	return Vector3.INF


## End of the wind-up (0) or the active window (1) as a fraction of the
## whole attack (wind-up + active + recovery), for animation timing.
func _phase_frac(which: int) -> float:
	var w: float = current_attack["windup"]
	var a: float = current_attack["active"]
	var r: float = current_attack["recovery"]
	if which == 2:
		return float(current_attack.get("hold", 0.0)) / maxf(w + a + r, 0.001)
	return (w if which == 0 else w + a) / maxf(w + a + r, 0.001)


# --- Journey: sword surfing ------------------------------------------------------

## SPECIAL: drop the sword under the feet (anywhere on the ground; on flat
## sand it barely moves) or step off it.
## Journey: the terrain the hovering board reads (height(x, z), normal_at(x, z)).
var hover_ground: Node = null
var _hover_jump := false
var _hover_vy := 0.0
var _hover_air := false
var _hover_peak := 0.0


func hovering() -> bool:
	return journey_mode and hover_ground != null


func _toggle_sword_surf() -> void:
	if state == State.SURF:
		_step_off_board()
		return
	if state != State.MOVE or not is_on_floor() or lock_target != null:
		return
	if hovering():
		surf.hover_start(ground_vel, _forward())
		_hover_air = false
		floor_snap_length = 0.0
		_enter(State.SURF)
		_surf_groove = global_position
		Juice.play("glide", global_position, 0.8, -6.0)
		if model and model.has_method("puff"):
			model.puff(global_position, 10)
		return
	surf.start(ground_vel, _forward(), get_floor_normal())
	surf.surface = _surface_type()
	_enter(State.SURF)
	_surf_groove = global_position
	floor_snap_length = 0.6
	Juice.play("glide", global_position, 0.8, -6.0)
	if model and model.has_method("puff"):
		model.puff(global_position, 8)


func _step_off_board() -> void:
	ground_vel = surf.vel * 0.5
	if hovering():
		velocity.y += STEP_OFF     # he springs off (from the slope he rides) as the sword comes up to his hand
	floor_snap_length = 0.3
	air_on_board = false
	_enter(State.MOVE)


func _tick_sword_surf(delta: float) -> Vector3:
	if hovering():
		return _tick_hover(delta)
	if not is_on_floor():
		_surf_air_t += delta
		if _surf_air_t > 0.1:
			_launch_board(velocity.y)
		return surf.vel
	_surf_air_t = 0.0
	# walls and rocks bleed speed off the board
	var real := Combat.flat(get_real_velocity())
	if is_on_wall() or (surf.vel.length() > 2.0 and real.length() < surf.vel.length() * 0.5):
		surf.vel = surf.vel.lerp(real, 0.6)
	surf.surface = _surface_type()
	var res: Dictionary = surf.step(get_floor_normal(), _move_vector(), dodge_held, GRAVITY, delta)
	surf_vel = surf.vel
	floor_snap_length = 0.0 if surf.vy > 0.5 else 0.6
	_face_target_or(surf.heading, delta, 14.0)
	stats["surf_s"] = float(stats.get("surf_s", 0.0)) + delta
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and surf.surface == "sand" and global_position.distance_to(_surf_groove) > 0.12:
		_carve_trail(sfx)
		_surf_groove = global_position
	var spd: float = surf.speed()
	# sand plumes: SandSpray (journey) reads surf speed and curvature
	if res["launch"]:
		_launch_board(surf.vy)
		return surf.vel
	if res["exit"]:
		_step_off_board()
	return surf.vel


## Hovering takouba (SwordSurf.hover_step): the board's own integrator moves it;
## the body follows with move_and_slide so walls and rocks still stop it.
func _tick_hover(delta: float) -> Vector3:
	var p := global_position
	var gy: float = hover_ground.height(p.x, p.z)
	var n: Vector3 = hover_ground.normal_at(p.x, p.z)
	# walls and rocks bleed speed off the board
	var real := get_real_velocity()
	if is_on_wall() and surf.v3.length() > 1.0:
		surf.v3 = surf.v3.lerp(real, 0.6)
	var res: Dictionary = surf.hover_step(p, gy, n, _move_vector(), dodge_held, _hover_jump, delta)
	_hover_jump = false
	var to: Vector3 = res["pos"]
	_hover_vy = (to.y - p.y) / maxf(delta, 0.0001)
	surf_vel = surf.vel
	floor_snap_length = 0.0
	_face_target_or(surf.heading, delta, 14.0)
	stats["surf_s"] = float(stats.get("surf_s", 0.0)) + delta
	# the cushion blows a shallow groove in the sand under the blade
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	var under := Vector3(p.x, gy, p.z)
	if sfx and surf.ride < 0.9 and under.distance_to(_surf_groove) > 0.12:
		_carve_hover(sfx, under)
		_surf_groove = under
	elif surf.ride >= 0.9:
		_surf_groove = under
	# airborne bookkeeping and landing verdicts from the field's catch
	if surf.airborne and not _hover_air:
		_hover_air = true
		_hover_peak = p.y
		stats["airs"] = int(stats.get("airs", 0)) + 1
	_hover_peak = maxf(_hover_peak, p.y)
	var impact: float = res["impact"]
	if _hover_air and not surf.airborne:
		_hover_air = false
		var verdict := "clean" if impact < 9.0 else ("rough" if impact < 14.0 else "fall")
		stats["landings_" + verdict] = int(stats.get("landings_" + verdict, 0)) + 1
		if sfx and impact > 3.0:
			sfx.crater(under, clampf(0.3 + impact * 0.02, 0.3, 0.6), clampf(impact / 10.0, 0.3, 1.0))
		if model and model.has_method("puff"):
			model.puff(under, clampi(int(8 + impact), 8, 24))
		if verdict == "rough":
			Juice.shake(0.25)
			surf.v3 *= 0.7
		elif verdict == "fall":
			Juice.shake(0.45)
			ground_vel = surf.vel * 0.3
			land_lag = 0.6
			if impact > 17.0:
				_take_damage((impact - 17.0) * 6.0, Vector3.ZERO, 0.5)
			_enter(State.MOVE)
			floor_snap_length = 0.6
			return ground_vel
	if res["exit"]:
		_step_off_board()
	var h := surf.v3
	return Vector3(h.x, 0, h.z)


func _hover_after_move() -> void:
	# keep the integrator in step with where the body actually ended up
	var moved := global_position
	if moved.y < hover_ground.height(moved.x, moved.z) + 0.05:
		global_position.y = hover_ground.height(moved.x, moved.z) + 0.08


func _carve_hover(sfx: Node, at: Vector3) -> void:
	var spd := surf.speed()
	var k := clampf(1.0 - (surf.ride - 0.1) / 0.8, 0.0, 1.0)      # closer = deeper
	var edge := clampf(absf(surf.lean) * 1.5 + (0.6 if surf.braking else 0.0), 0.0, 1.2)
	var width := (0.16 + 0.22 * cos(edge)) * (0.7 + 0.6 * k)
	var depth := clampf(0.012 * surf.hover_load * k * (1.0 + 0.8 * edge) + (0.03 if surf.braking else 0.0), 0.003, 0.06)
	var berm := clampf(0.004 + 0.001 * spd * spd * surf.curvature * k, 0.002, 0.03)
	if sfx.has_method("carve"):
		sfx.carve(_surf_groove, at, width, depth, berm, signf(surf.lean) * clampf(edge, 0.0, 1.0))


## The blade cuts a continuous trail: an edged carve is narrow and deep, a
## flat glide wide and shallow; depth follows the load (gravity into the slope
## plus the turn's centripetal pull); the berm is thrown to the outside.
func _carve_trail(sfx: Node) -> void:
	var spd := surf.speed()
	var edge := clampf(absf(surf.lean) * 1.7 + (0.6 if surf.braking else 0.0), 0.0, 1.25)
	var width := 0.07 + 0.17 * cos(edge)
	var n := get_floor_normal()
	var load := (SwordSurf.G * maxf(n.y, 0.2) + spd * spd * surf.curvature) / SwordSurf.G
	var depth := clampf(0.022 * load * (1.0 + 0.7 * edge), 0.01, 0.075)
	var berm := clampf(0.006 + 0.0012 * spd * spd * surf.curvature + (0.01 if surf.braking else 0.0), 0.004, 0.04)
	var side := signf(surf.lean) * clampf(edge, 0.0, 1.0)
	if sfx.has_method("carve"):
		sfx.carve(_surf_groove, global_position, width, depth, berm, side)
	else:
		sfx.groove(_surf_groove, global_position, width, depth / 0.03)


func _launch_board(vy: float) -> void:
	air_horizontal = surf.vel
	air_on_board = true
	velocity.y = vy
	floor_snap_length = 0.0
	_enter(State.AIR)


func _land_on_board(fall_speed: float) -> void:
	var verdict: String = surf.land(fall_speed, air_horizontal)
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and fall_speed > 3.0:
		sfx.crater(global_position, clampf(0.25 + fall_speed * 0.02, 0.25, 0.55), clampf(fall_speed / 10.0, 0.3, 1.0))
	if model and model.has_method("puff"):
		model.puff(global_position, clampi(int(6 + fall_speed), 6, 24))
	stats["landings_" + verdict] = int(stats.get("landings_" + verdict, 0)) + 1
	match verdict:
		"clean", "rough":
			air_on_board = false
			_enter(State.SURF)
			_surf_groove = global_position
			floor_snap_length = 0.6
			if verdict == "rough":
				Juice.play("land", global_position, 0.9, 0.0)
				Juice.shake(0.25)
		_:
			air_on_board = false
			ground_vel = surf.vel
			land_lag = 0.6
			_enter(State.MOVE)
			Juice.play("land", global_position, 0.8, 2.0)
			Juice.shake(0.45)
			if fall_speed > 17.0:
				_take_damage((fall_speed - 17.0) * 6.0, Vector3.ZERO, 0.5)


## Floor material under the player: colliders in group "rock" or "pan",
## otherwise soft sand.
func _surface_type() -> String:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i).get_collider()
		if c is Node:
			if (c as Node).is_in_group("rock"):
				return "rock"
			if (c as Node).is_in_group("pan"):
				return "pan"
	return "sand"


## The oversized takouba: slower wind-up and recovery, more reach and damage.
func _heavy_sword(atk: Dictionary) -> Dictionary:
	# the table's timings and costs are already the takouba's (COMBO doc);
	# only its reach and bite are larger than the village sword's
	var a := atk.duplicate()
	a["damage"] = float(atk["damage"]) * 1.4 * ATTACK_WEIGHT
	a["posture"] = float(atk.get("posture", 1.0)) * ATTACK_WEIGHT
	a["range"] = float(atk["range"]) * 1.2
	# (the table's second blow is a stab; the boy's is a cut across. Counted as a
	# stab, along the blade, it hardly scratched: 2 of its 20)
	a["thrust"] = false
	return slowly(a)


## Owner: slower (ATTACK_SLOW), and the follow-through held 0.3 s at the end of
## the swing (a chained attack still cuts in before the hold). The finishing
## blow and the stab in the back as well: they had been forgotten, and the
## heaviest cut of all landed 0.28 s after the button.
static func slowly(atk: Dictionary) -> Dictionary:
	var a := atk.duplicate()
	for k: String in ATTACK_SLOW:
		a[k] = float(atk[k]) * float(ATTACK_SLOW[k])
	a["windup"] = float(a["windup"]) * float(atk.get("gathers", 1.0))
	a["recovery"] = float(a["recovery"]) + ATTACK_HOLD
	a["hold"] = ATTACK_HOLD
	return a


## Hold the body still and play a clip (well ritual, resting).
func play_busy(anim: String, seconds: float) -> void:
	busy_anim = anim
	busy_until = now + seconds
	busy_yaw = rotation.y
	velocity = Vector3.ZERO
	ground_vel = Vector3.ZERO
	if state != State.MOVE:
		_enter(State.MOVE)


## The same a few steps from here: he goes to `spot`, turning towards `yaw`, and
## does it there. Returns the seconds he needs to get there.
func play_busy_at(spot: Vector3, yaw: float, anim: String, seconds: float) -> float:
	_busy_walk = Combat.flat(spot - global_position)
	var far := _busy_walk.length()
	_busy_way = maxf((0.35 + far / 1.25) if far > 0.06 else 0.0, absf(wrapf(yaw - rotation.y, -PI, PI)) * 0.28)
	play_busy(anim, _busy_way + seconds)
	busy_yaw = yaw
	_busy_from = now + _busy_way
	return _busy_way


## Put the body back into plain ground movement (tests, scripted moments).
func reset_motion() -> void:
	air_on_board = false
	air_from_surf = false
	velocity = Vector3.ZERO
	ground_vel = Vector3.ZERO
	busy_until = -1.0
	_busy_from = -1.0
	floor_snap_length = 0.3
	_enter(State.MOVE)


func heal_full() -> void:
	hp = max_hp
	stamina = max_stamina
	health_changed.emit(hp, max_hp)
	stamina_changed.emit(stamina, max_stamina)
