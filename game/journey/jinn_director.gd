class_name JinnDirector
extends Node
## Night in the desert. At dusk the jinn announce themselves first (a still
## silhouette on a far crest that is gone when you look again); once night
## falls they hunt. Three fictional archetypes, all built on the existing
## Jinn AI (telegraphed swipe / lunge / smoke ring) and its ICO-style shadow
## body:
##   shade   knee-to-waist high, quick, comes in twos and threes, frail
##   walker  a tall, thin humanoid spirit: slow, deliberate, wide attacks
##   watcher enormous and untouchable; it drifts over the dunes and is best
##           avoided — break its line of sight or reach the light of a well
## The lantern of a working well is a refuge: jinn will not follow you into
## its light. At dawn every jinn comes apart in the first sun.

signal jinn_defeated(kind: String)

var player: Player
var day_night: DayNight
var terrain: JourneyTerrain
var safe_zones: Array = []
var enabled := true
var jinn_kills := 0

var _active: Array[Jinn] = []
var _night_t := 0.0
var _omen: Jinn
var _omen_t := 0.0
var _watcher: Jinn
var _spawn_cd := 4.0
var _rng := RandomNumberGenerator.new()

const MAX_SHADES := 3

# --- Pacing (Left 4 Dead's AI Director, Booth GDC 2009) ----------------------
# Intensity is the boy's stress: it jumps when he is hurt, rises while jinn
# are close and with each fight, and decays only when nothing is near. The
# night cycles BUILD (jinn come) -> PEAK (intensity maxed: no more spawns) ->
# RELAX (a breather until intensity has fallen and some time has passed).
# Struggling (low HP) stretches the spawn interval: fewer jinn, not more.
enum Pace { BUILD, PEAK, RELAX }
var pace: int = Pace.BUILD
var intensity := 0.0
var _pace_t := 0.0
var _last_hp := -1.0
const PEAK_AT := 1.0
const PEAK_HOLD := 3.0
const RELAX_MIN := 22.0
const RELAX_UNTIL := 0.35


func _ready() -> void:
	_rng.seed = 909


func in_safe_zone(p: Vector3) -> bool:
	for z in safe_zones:
		if Combat.flat(p - (z[0] as Vector3)).length() < float(z[1]):
			return true
	return false


func update_pacing(delta: float) -> void:
	# stress inputs
	if _last_hp < 0.0:
		_last_hp = player.hp
	if player.hp < _last_hp:
		intensity += (_last_hp - player.hp) / maxf(player.max_hp, 1.0) * 2.5
	_last_hp = player.hp
	var near := 0
	for j in _active:
		if is_instance_valid(j) and not j.is_dead() and j.get_meta("kind", "") != "watcher" \
				and Combat.flat(j.global_position - player.global_position).length() < 9.0:
			near += 1
	intensity += 0.035 * near * delta
	if near == 0:
		intensity -= 0.08 * delta       # only decays when nothing is close
	intensity = clampf(intensity, 0.0, 1.5)
	_pace_t += delta
	match pace:
		Pace.BUILD:
			if intensity >= PEAK_AT:
				pace = Pace.PEAK
				_pace_t = 0.0
		Pace.PEAK:
			if _pace_t >= PEAK_HOLD:
				pace = Pace.RELAX
				_pace_t = 0.0
		Pace.RELAX:
			if _pace_t >= RELAX_MIN and intensity <= RELAX_UNTIL:
				pace = Pace.BUILD
				_pace_t = 0.0


func _process(delta: float) -> void:
	if not enabled or player == null or day_night == null:
		return
	_prune()
	update_pacing(delta)
	var night := day_night.night_amount()
	var safe := in_safe_zone(player.global_position)
	# dusk omen
	if night > 0.2 and night < 0.85 and _omen == null and _omen_t <= 0.0:
		_spawn_omen()
	if _omen:
		_omen_t -= delta
		var d := Combat.flat(_omen.global_position - player.global_position).length()
		if d < 32.0 or _omen_t <= 0.0:
			_omen.queue_free()
			_omen = null
			_omen_t = 999.0
	if night < 0.15:
		_omen_t = 0.0
	if day_night.is_night():
		_night_t += delta
		_spawn_cd -= delta
		if _spawn_cd <= 0.0 and not safe and pace == Pace.BUILD:
			_spawn_cd = _rng.randf_range(9.0, 15.0)
			if player.hp < player.max_hp * 0.35:
				_spawn_cd *= 1.6          # struggling: give him room
			var shades := _active.filter(func(j: Jinn) -> bool: return j.get_meta("kind", "") == "shade").size()
			if shades < MAX_SHADES:
				for k in mini(_rng.randi_range(1, 2), MAX_SHADES - shades):
					_spawn("shade")
			if _night_t > 40.0 and not _has("walker"):
				_spawn("walker")
		if _night_t > 20.0 and _watcher == null:
			_watcher = _spawn("watcher")
	elif _night_t > 0.0 and night < 0.3:
		# first light: every jinn dissolves
		_night_t = 0.0
		for j in _active:
			if is_instance_valid(j) and not j.is_dead():
				j._die()
		_watcher = null
	# keep them on the sand, and out of the lantern light
	for j in _active:
		if not is_instance_valid(j) or j.is_dead():
			continue
		var g := terrain.height(j.global_position.x, j.global_position.z)
		j.global_position.y = lerpf(j.global_position.y, g, 1.0 - exp(-10.0 * delta))
		j.aggro_radius = 0.0 if safe else float(j.get_meta("aggro", 40.0))
		if in_safe_zone(j.global_position):
			var z: Array = _nearest_zone(j.global_position)
			var out := Combat.flat(j.global_position - (z[0] as Vector3)).normalized()
			j.global_position += out * 6.0 * delta


func _nearest_zone(p: Vector3) -> Array:
	var best: Array = safe_zones[0]
	for z in safe_zones:
		if p.distance_to(z[0]) < p.distance_to(best[0]):
			best = z
	return best


func _prune() -> void:
	_active.assign(_active.filter(func(j) -> bool: return is_instance_valid(j)))


func _has(kind: String) -> bool:
	for j in _active:
		if j.get_meta("kind", "") == kind and not j.is_dead():
			return true
	return false


func _spawn_point(min_d: float, max_d: float) -> Vector3:
	# out of view if possible: behind or beside the boy
	var cam_fwd := -player.camera_rig.camera.global_basis.z if player.camera_rig else Vector3.FORWARD
	for i in 12:
		var a := _rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		if dir.dot(Vector3(cam_fwd.x, 0, cam_fwd.z).normalized()) > 0.3 and i < 10:
			continue
		var p := player.global_position + dir * _rng.randf_range(min_d, max_d)
		if not in_safe_zone(p):
			p.y = terrain.height(p.x, p.z)
			return p
	var q := player.global_position + Vector3(min_d, 0, 0)
	q.y = terrain.height(q.x, q.z)
	return q


func _spawn(kind: String) -> Jinn:
	var j: Jinn = WatcherJinn.new() if kind == "watcher" else Jinn.new()
	match kind:
		"shade":
			j.visual_scale = 0.75
			j.max_hp = 55.0
			j.radius = 0.4
			j.chase_speed = 4.4
			j.tempo = 1.25
			j.attacks = Jinn.ATTACKS.duplicate(true)
			for a in j.attacks:
				j.attacks[a]["damage"] = float(j.attacks[a]["damage"]) * 0.6
			j.set_meta("aggro", 34.0)
		"walker":
			j.visual_scale = 2.0
			j.max_hp = 240.0
			j.max_posture = 100.0
			j.climbable = false    # owner: no Shadow of the Colossus system for now
			j.delay_chance = 0.3
			j.radius = 0.75
			j.chase_speed = 2.3
			j.tempo = 0.78
			j.attacks = Jinn.ATTACKS.duplicate(true)
			for a in j.attacks:
				j.attacks[a]["range"] = float(j.attacks[a]["range"]) * 1.45
				j.attacks[a]["damage"] = float(j.attacks[a]["damage"]) * 1.3
			j.set_meta("aggro", 40.0)
		"watcher":
			j.set_meta("aggro", 46.0)
	# owner: in the journey the jinn fight straight and throw fire; no
	# vanishing into the pool and reappearing behind the boy
	if kind != "watcher":
		j.attacks.erase("vanish")
		j.attacks.erase("ambush")
		if not j.attacks.has("fireball"):
			j.attacks["fireball"] = Jinn.ATTACKS["fireball"].duplicate(true)
	j.set_meta("kind", kind)
	j.position = _spawn_point(46.0 if kind == "watcher" else 20.0, 64.0 if kind == "watcher" else 32.0)
	j.fx_parent = get_parent()
	get_parent().add_child(j)
	j.home = j.global_position
	j.aggro_radius = float(j.get_meta("aggro", 40.0))
	j.defeated.connect(func(_jj: Jinn) -> void:
		if kind != "watcher":
			jinn_kills += 1
			jinn_defeated.emit(kind))
	_active.append(j)
	return j


func _spawn_omen() -> void:
	_omen = Jinn.new()
	_omen.ai_enabled = false
	_omen.visual_scale = 2.4
	# on a crest ahead, far away
	var fwd := -player.global_basis.z
	var p := player.global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 70.0 + Vector3(_rng.randf_range(-20, 20), 0, 0)
	p.y = terrain.height(p.x, p.z)
	_omen.position = p
	get_parent().add_child(_omen)
	_omen.collision_layer = 0
	_omen_t = 10.0
	Juice.play("tel_burst", p, 0.5, -10.0)


## For tests.
func active_kinds() -> Array:
	_prune()
	return _active.filter(func(j: Jinn) -> bool: return not j.is_dead()).map(func(j: Jinn) -> String: return j.get_meta("kind", ""))
