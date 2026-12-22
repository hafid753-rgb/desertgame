class_name ShooterDemo
extends Node
## Scripted play for reels and tests: the boy crosses the open sand to the
## first broken wall, fights from cover (pops up when a raider shows, fires
## short bursts, ducks when hit or after a few seconds up, reloads down),
## then advances to the middle wall and finishes the camp. Drives only
## `hero.ctl` and the camera's yaw/pitch, like a player's hands.
##
## Command-line (after --): demo, quit (exit when done, prints a summary).

var main: Node
var hero: ShooterHero
var cam: ShooterCamera
var t := 0.0
var phase := "open"
var phase_t := 0.0
var finished := false
var summary := {}
var _target: Raider
var _up_t := 0.0
var _duck_t := 0.0
var _burst_t := 0.0
var _gap_t := 0.0
var _covers_used := 0
var _quit := false
var _no_shot := 0.0     # s since he last fired: past 4, whoever he sees will do
var _off := Vector3.ZERO      # a human's aim error, settling while he holds

## Cover stops: where to stand (dx, dz from the ksar centre) and the wall's side.
const STOPS := [
	{"at": Vector3(-1.3, 0, -35.35), "wall": Vector3(0, 0, 1), "min_kills": 2, "max_t": 26.0},
	{"at": Vector3(4.6, 0, -28.85), "wall": Vector3(0, 0, 1), "min_kills": 99, "max_t": 60.0},
]
var _stop := 0


func _ready() -> void:
	hero = main.hero
	cam = main.cam
	_quit = OS.get_cmdline_user_args().has("quit")
	# the same fight every run (spread, aim error and bursts use randf)
	# (-- seed=N: another one)
	var sd := 4242
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			sd = int(a.trim_prefix("seed="))
	seed(sd)


func _go(p: String) -> void:
	phase = p
	phase_t = 0.0


func _physics_process(delta: float) -> void:
	t += delta
	phase_t += delta
	var c := hero.ctl
	c["move"] = Vector2.ZERO
	c["fire"] = false
	c["cover"] = false
	c["reload"] = false
	c["sprint"] = false
	if hero.dead:
		_finish("dead")
		return
	if t > 95.0:
		_finish("timeout")
	if Engine.get_physics_frames() % 90 == 0:
		print("[demo] t=%.1f phase=%s state=%s pos=%s kills=%d hp=%.0f ammo=%d raiders=%s" % [t, phase, hero.state,
			str(hero.global_position - main.ksar_center).substr(0, 40), hero.kills, hero.health, hero.ammo,
			str(main.raiders.map(func(r): return r.state))])
	match phase:
		"open":
			# a beat to take in the ruins, the camera drifting onto the camp
			_look_at(main.ksar_center + Vector3(0, 2.0, -21.0), 2.5, delta)
			c["aim"] = false
			if phase_t > 2.2:
				_go("run")
		"run":
			var stop: Dictionary = STOPS[_stop]
			var at: Vector3 = main.ksar_center + stop["at"]
			var to := Vector3(at.x - hero.global_position.x, 0, at.z - hero.global_position.z)
			c["aim"] = false
			_look_at(main.ksar_center + Vector3(0, 1.5, -21.0), 3.0, delta)
			if to.length() > 0.45:
				c["move"] = _cam_move(to.normalized())
				c["sprint"] = to.length() > 3.0
			else:
				# into cover: push toward the wall and take it
				c["move"] = _cam_move(stop["wall"])
				c["cover"] = true
				if phase_t > 0.2:
					_covers_used += 1
					_go("cover")
			if phase_t > 14.0:
				_go("cover")
		"cover":
			if hero.state != "COVER" and phase_t < 1.0:
				c["move"] = _cam_move(STOPS[_stop]["wall"])
				c["cover"] = int(phase_t * 10) % 3 == 0
			_fight(delta)
			var stop: Dictionary = STOPS[_stop]
			if main.alive_raiders() == 0:
				_go("clear")
			elif (hero.kills >= int(stop["min_kills"]) or phase_t > float(stop["max_t"])) and _stop + 1 < STOPS.size() and hero.aim_w < 0.3:
				_stop += 1
				c["cover"] = true      # leave this wall
				_go("run")
		"clear":
			c["aim"] = false
			if hero.state == "COVER" and phase_t < 0.1:
				c["cover"] = true
			_look_at(main.ksar_center + Vector3(0, 6.0, 10.0), 1.2, delta)
			if phase_t > 0.05 and phase_t < 0.1:
				main.shud.announce("KSAR CLEARED", Color(1.0, 0.86, 0.6), 4.0)
			if phase_t > 4.5:
				_finish("cleared")


func _finish(how: String) -> void:
	if finished:
		return
	finished = true
	summary = {"result": how, "time": snappedf(t, 0.1), "kills": hero.kills, "shots": hero.shots_fired,
		"hits": hero.shots_hit, "health": snappedf(hero.health, 0.1), "covers": _covers_used}
	print("[demo] ", JSON.stringify(summary))
	if _quit:
		get_tree().quit()


## In cover: pop up when a raider shows, burst while the crosshair is on him,
## duck.
func _fight(delta: float) -> void:
	var c := hero.ctl
	_duck_t -= delta
	_no_shot += delta
	if _target == null or _target.dead or not _visible(_target):
		_target = _pick_target()
		_off = Vector3(randf_range(-1, 1), randf_range(-0.3, 1.0), randf_range(-1, 1)) * 1.0
	if hero._since_hurt < 0.15 and _up_t > 0.6:
		_duck_t = randf_range(0.8, 1.3) + (1.5 if hero.health < 45.0 else 0.0)
		_off += Vector3(randf_range(-1, 1), randf_range(0, 0.6), randf_range(-1, 1)) * 0.4
	if _target == null or _duck_t > 0.0:
		c["aim"] = false
		_up_t = 0.0
		if hero.ammo < 12 and hero._reload_t < 0.0:
			c["reload"] = true
		if _target != null:
			_look_at(_aim_spot(_target), 4.0, delta)
		return
	c["aim"] = true
	_up_t += delta
	var off := _off * exp((-0.65 if OS.get_cmdline_user_args().has("bot=old") else -1.6) * _up_t)
	var err := _look_at(_aim_spot(_target) + off, 9.0, delta)
	if hero.aim_w > 0.85 and err < 0.03:
		if _gap_t > 0.0:
			_gap_t -= delta
		elif OS.get_cmdline_user_args().has("bot=old") or cam.aim_collider == _target:
			c["fire"] = true
			_no_shot = 0.0
			_burst_t += delta
			if _burst_t > randf_range(0.3, 0.5):
				_burst_t = 0.0
				_gap_t = randf_range(0.18, 0.35)
	if _up_t > randf_range(2.4, 3.2):
		_duck_t = randf_range(0.9, 1.5)
		_up_t = 0.0


## The chest if it shows, else the head over the wall.
func _aim_spot(r: Raider) -> Vector3:
	var chest := r.global_position + Vector3.UP * (1.18 - r._crouch)
	if _clear(chest):
		return chest
	# (on the head, not over it: a crosshair ray that misses him sends the
	# shot parallel to it, past him by the muzzle's offset from the camera)
	return r.global_position + Vector3.UP * (r.head_height() - 0.02)


## In his eyes' line and in the gun's: aimed at `p` the muzzle is about 1 m
## out along the aim, 1.24 m up, beside the eyes when he aims across himself.
func _clear(p: Vector3) -> bool:
	var flat := Vector3(p.x - hero.global_position.x, 0, p.z - hero.global_position.z).normalized()
	return _line(hero.global_position + Vector3.UP * 1.5, p) \
			and (OS.get_cmdline_user_args().has("bot=old") or _no_shot > 4.0 or _line(hero.global_position + flat + Vector3.UP * 1.24, p))


func _line(from: Vector3, p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, p)
	q.collision_mask = 1
	return hero.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _visible(r: Raider) -> bool:
	if r == null or r.dead:
		return false
	return _clear(_aim_spot(r))


func _pick_target() -> Raider:
	var best: Raider = null
	var bs := INF
	var fwd := Basis.from_euler(Vector3(cam.pitch, cam.yaw, 0)) * Vector3.FORWARD
	for r in main.raiders:
		if r == null or r.dead or not _visible(r):
			continue
		var d := (_aim_spot(r) - cam.camera.global_position)
		var s := fwd.angle_to(d.normalized()) * 4.0 + d.length() * 0.05
		if s < bs:
			bs = s
			best = r
	return best


## Turn the camera so the crosshair goes onto `p`; returns the angle left.
func _look_at(p: Vector3, rate: float, delta: float) -> float:
	var from := cam.camera.global_position
	var d := (p - from).normalized()
	var wy := atan2(-d.x, -d.z)
	var wp := asin(clampf(d.y, -1.0, 1.0))
	var k := 1.0 - exp(-rate * delta)
	cam.yaw = lerp_angle(cam.yaw, wy, k)
	cam.pitch = lerpf(cam.pitch, clampf(wp, -1.0, 0.7), k)
	var fwd := Basis.from_euler(Vector3(cam.pitch, cam.yaw, 0)) * Vector3.FORWARD
	return fwd.angle_to(d)


## A world direction as the stick (camera-relative).
func _cam_move(dir: Vector3) -> Vector2:
	var f := cam.flat_forward()
	var r := f.cross(Vector3.UP)
	return Vector2(dir.dot(r), dir.dot(f)).limit_length(1.0)
