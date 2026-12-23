extends RefCounted
## Plays a stretch of the game by itself, for a video (film_play.gd: auto=... skip=1 home=... bot=1): along a crest, down its face on the sword, and against the
## jinn that wait at its foot. It has what a player has: a stick, buttons and the hand on the camera.
## way="x,y;x,y;..." the crest, ride="x,y;..." where he rides to, foes="x,y,size[,hp];..." where they come up (film metres)

var play: Control
var hero: RefCounted
var foes: Node
var player: Player
var over := false
var part := "run"
var t := 0.0                          ## since he stands
var since := 0.0                      ## since this part began
var way := []
var ride := []
var where := []
var hands := []                       # buttons to let go: [when, which]
var _tap_at := 0.0
var _roll_at := -9.0
var _side := 1.0
var _cuts := 0
var _breath := 0.0
var _said := ""
var _seen := {}
var answers := ["parry", "parry", "roll", "roll"]        ## what he does about a blow while so many of them stand (last one: parry)
var lens := []                        ## the way of the lens, if somebody has planned it: [when, heading, how far from him]
var _far := 3.0
var _parried := -9.0
var _through := -9.0


func _init(p: Control, h: RefCounted) -> void:
	play = p
	hero = h
	foes = h.foes
	player = h.player
	player.announced.connect(func(w: String, _c: Color) -> void: print("      %.2f s: %s" % [t, w]))
	way = _places("way")
	ride = _places("ride")
	if play.A.has("answers"):
		answers = Array(str(play.A.answers).split(","))
	if play.A.has("view"):
		for l: String in FileAccess.get_file_as_string(play.A.view).split("\n", false):
			lens.append(Array(l.split(" ", false)).map(func(s: String) -> float: return float(s)))
	for q: String in str(play.A.get("foes", "")).split(";", false):
		where.append(Array(q.split(",")).map(func(s: String) -> float: return float(s)))


func _places(n: String) -> Array:
	return Array(str(play.A.get(n, "")).split(";", false)).map(func(q: String) -> Vector2: return Vector2(float(q.get_slice(",", 0)), float(q.get_slice(",", 1))))


func _tap(what: String, long := 0.06) -> void:
	GameInput.press(what)
	hands.append([t + long, what])


func _next(p: String) -> void:
	part = p
	since = 0.0


## the stick so that he goes that way over the sand, wherever the lens looks from
func _toward(d: Vector2, hard := 1.0) -> void:
	var w := atan2(d.x, -d.y)
	var a := wrapf(hero.eye.yaw + PI - w, -PI, PI)
	play.stick = Vector2(sin(a), cos(a)) * hard


func step(dt: float) -> void:
	t += dt
	since += dt
	for h: Array in hands.duplicate():
		if t >= h[0]:
			GameInput.release(h[1])
			hands.erase(h)
	play.stick = Vector2.ZERO
	play.spin = Vector2.ZERO
	var him: Vector2 = play.him
	var eye: Array = {"run": [-0.05, -0.17], "mount": [-0.02, -0.17], "ride": [0.05, -0.168], "meet": [0.04, -0.11], "fight": [0.10, -0.085], "after": [0.0, -0.06]}[part]
	play.round_ = lerpf(play.round_, {"fight": 0.50, "after": 0.35}.get(part, 0.0), 1.0 - exp(-dt * 1.1))
	hero.eye.pitch = lerpf(hero.eye.pitch, -eye[0], 1.0 - exp(-dt * 1.8))                   # how far the lens looks down on him, and past him
	play.nod = lerpf(play.nod, eye[1], 1.0 - exp(-dt * 1.8)) if t > 0.1 else eye[1]
	if part != "run":
		_look_on(him)
	var slow := 1.0 - exp(-dt * 1.6)
	play.haste = lerpf(play.haste, {"fight": 3.8, "after": 3.8}.get(part, 5.5), slow)
	play.along = lerpf(play.along, {"run": 0.80, "fight": 0.66, "after": 0.80}.get(part, 1.0), slow)
	match part:
		"run":
			play.want_dist = 2.6
			play.beside = 0.0
			while way.size() > 1 and (way[0] as Vector2).distance_to(him) < 2.0:
				way.pop_front()
			var to: Vector2 = way[0] - him
			if since > 0.5:
				_toward(to)
			if way.size() == 1 and to.length() < 2.6:
				_next("mount")
		"mount":
			play.want_dist = 2.7
			_toward(ride[0] - him)
			var go: Vector2 = play.him_go
			if since > 0.32 and go.length() > 3.0 and hands.is_empty() and player.state == Player.State.MOVE:
				_tap("special")
			if player.state == Player.State.SURF:
				_next("ride")
			if since > 4.0:
				_next("ride")
		"ride":
			play.want_dist = 3.25
			while ride.size() > 1 and ((ride[0] as Vector2).distance_to(him) < 3.4 or ((ride[0] as Vector2) - him).dot((ride[1] as Vector2) - (ride[0] as Vector2)) < 0.0):
				ride.pop_front()
			var to: Vector2 = ride[0] - him
			_toward(to)
			play.beside = 0.42 * sin(since * 0.55 + 0.6)
			if ride.size() <= 2 and foes.all.is_empty() and foes.felled == 0:
				for w: Array in where:
					foes.rise(Vector2(w[0], w[1]), w[2], w[3] if w.size() > 3 else 1.0)
			if ride.size() == 1 and to.length() < 3.0 or player.state != Player.State.SURF:
				if player.state == Player.State.SURF:
					_tap("special")
				_next("meet")
		"meet":                                                                # off the sword and straight at the nearest of them
			play.beside = 0.0
			play.want_dist = 3.0
			var l: Array = foes.living()
			if not l.is_empty():
				l.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
				var d: Vector3 = l[0].global_position - player.global_position
				if d.length() > 3.1:
					_toward(Vector2(d.x, -d.z))
				elif player.state == Player.State.MOVE:
					player._set_lock(l[0])
					_next("fight")
			if since > 6.0:
				_next("fight")
		"fight":
			_fight(dt, him)
		"after":
			play.want_dist = 3.4
			play.spin.x = -0.10 * dt * smoothstep(0.6, 2.0, since)
			if since > float(play.A.get("rest", "4.0")):
				over = true
	if play.exact:
		play.want_dist = _far
	for k: int in foes.all.size():                                              # what happened, for the log
		var j: Variant = foes.all[k][0]
		if is_instance_valid(j):
			var s := "%s %s" % [j.state_name(), j.current if j.state_name() in ["TELEGRAPH", "ATTACK"] else ""]
			var was: Array = _seen.get(j, ["", j.hp])
			if j.hp != was[1] or s != was[0] and (s.begins_with("ATT") or s.begins_with("DEAD") or s.begins_with("STAG")):
				print("      %.2f s: jinn %d (%.1f high) %s, hp %.0f, %.2f m from him; he: %s, hp %.0f, stamina %.0f" % [t, k, j.visual_scale / 0.75, s, j.hp, Combat.flat(j.global_position - player.global_position).length(), player.state_name(), player.hp, player.stamina])
			_seen[j] = [s, j.hp]
	if part != _said:
		_said = part
		print("%.2f s: %s, he is at (%.1f, %.1f)" % [t, part, him.x, him.y])


## In the fight the lens stands to the side and stays there: towards the moon and the Milky Way, so that all of them stand against the light, and never so
## that the one he fights is between it and him, or hidden behind him.
const AGAINST := -0.87


func _look_on(him: Vector2) -> void:
	play.view = AGAINST
	if not lens.is_empty() and t >= lens[0][0]:                                    # planned beforehand, knowing what comes
		while lens.size() > 2 and t > lens[1][0]:
			lens.pop_front()
		var u := clampf((t - lens[0][0]) / (lens[1][0] - lens[0][0]), 0.0, 1.0)
		play.view = lerp_angle(lens[0][1], lens[1][1], u)
		_far = lerpf(lens[0][2], lens[1][2], u)
		play.exact = true
		return
	match part:
		"mount", "ride":                                                         # while he rides it looks across his way, so that the blade under his feet is seen; it comes round when they rise out of the sand
			play.view = -0.60 if foes.all.is_empty() and foes.felled == 0 else -0.98
			return
		"meet":
			play.view = -0.98
			return
		"after":
			play.view = AGAINST + 0.30 * smoothstep(0.5, 4.0, since)
	var foe: Node3D = player.lock_target
	if foe == null or not is_instance_valid(foe):
		return
	var f := FilmBoy.to_film(foe.global_position) * FilmMirror.K
	var w := atan2(f.x - him.x, -(f.y - him.y))
	var o := wrapf(w - AGAINST, -PI, PI)
	var side := 1.0 if wrapf(w - play.side_yaw, -PI, PI) >= 0.0 else -1.0
	if absf(o) > 2.05:
		if absf(wrapf(w - side * 2.05 - AGAINST, -PI, PI)) > 1.65:
			side = -side
		play.view = w - side * 2.05
	elif absf(o) < 0.28:
		play.view = w - side * 0.28


## how a good player fights them: he runs in and cuts, rolls past the small ones' blows, and catches the big one's on his blade
func _fight(_dt: float, _him: Vector2) -> void:
	play.low = 0.12                                                              # (the lens at his shoulder: the sky stays in the picture)
	play.want_dist = 3.7
	var l: Array = foes.living()
	if l.is_empty():
		_next("after")
		return
	var far := func(k: Node3D) -> float: return Combat.flat(k.global_position - player.global_position).length()
	l.sort_custom(func(a: Node3D, b: Node3D) -> bool: return far.call(a) < far.call(b))
	var j: Variant = player.lock_target
	if j == null or not is_instance_valid(j) or j.is_dead():
		j = null
	for k: Node3D in l:                                                          # its guard is broken: the sword goes through
		if k.riposte_open and far.call(k) < 3.4 and t - _parried > 0.10 and t >= _through:
			player._set_lock(k)
			if t - _parried > 0.20 and hands.any(func(h: Array) -> bool: return h[1] == "dodge"):
				GameInput.release("dodge")
				hands = hands.filter(func(h: Array) -> bool: return h[1] != "dodge")
			if far.call(k) > 1.08 + 0.35 * float(k.radius) and k.state_time < 0.95 or k.state_time < 0.30:        # (it was thrown back: one step after it)
				play.stick = Vector2(0, 1)
				return
			_tap("attack")
			_through = t + 1.3
			_tap_at = t + 1.15
			_cuts = 0
			return
	if t < _through - 0.3:
		return
	# whoever is about to strike, not only the one he looks at
	for k: Node3D in l:
		var now_: String = k.state_name()
		if not now_ in ["TELEGRAPH", "ATTACK"] or t - _roll_at < 0.8 or player.stamina < 20.0:
			continue
		var kd: float = far.call(k)
		var left: float = k.telegraph_time(k.current) - k.state_time
		if answers[l.size() % answers.size()] == "parry" or float(k.visual_scale) > 0.9 and not answers.has("roll"):
			if kd > 4.4 or player.state == Player.State.ATTACK:
				continue
			player._set_lock(k)                                                  # he waits for it, and catches it at the last moment
			play.stick = Vector2(0, 0.5) if kd > 2.6 else Vector2.ZERO
			if now_ == "ATTACK" and k.state_time < 0.10:
				_tap("dodge", 0.34)
				_roll_at = t
				_parried = t
				_tap_at = t + 0.55
				_cuts = 0
			return
		if now_ == "TELEGRAPH" and kd < (6.0 if k.current == "lunge" else 3.4) and left < 0.24:
			if player.state == Player.State.ATTACK and k == j and k.hp < 14.0:
				continue                                                           # (his blow is quicker)
			var side := player.global_basis.x.dot(Combat.flat(k.global_position - player.global_position))
			_side = -1.0 if side > 0.4 else (1.0 if side < -0.4 else -_side)
			play.stick = Vector2(_side, 0.75 if kd > 2.2 else 0.35).normalized()
			_tap("dodge")
			_roll_at = t
			_tap_at = t + 0.44
			_cuts = 0
			player._set_lock(k)
			return
	if t - _roll_at < 0.40 and _parried < _roll_at:
		play.stick = Vector2(_side, 0.6).normalized()
		return
	if player.stamina < 18.0:
		_breath = t + 0.5
	if t < _breath and player.state == Player.State.MOVE:
		play.stick = Vector2(_side * 0.8, -0.4 if j != null and far.call(j) < 3.0 else 0.0)
		return
	var next: Node3D = j if j != null and far.call(j) < 3.6 else l[0]
	var d: float = far.call(next)
	if d > 3.3 and player.state == Player.State.MOVE:                            # too far to look at it over the blade: he runs
		if player.lock_target != null:
			player._set_lock(null)
		var way_ := Combat.flat(next.global_position - player.global_position)
		_toward(Vector2(way_.x, -way_.z))
		_cuts = 0
		return
	if j != next:
		player._set_lock(next)
	var reach := 2.35 + 0.35 * (float(next.visual_scale) / 0.75 - 1.0) + (0.5 if _cuts % 3 == 1 else 0.0)
	if d > reach:
		play.stick = Vector2(0.10 * _side, 1.0)
		if player.state == Player.State.MOVE:
			_cuts = 0
		return
	play.stick = Vector2(0.0, 0.4)
	if t >= _tap_at and hands.is_empty():
		_tap("attack")
		_tap_at = t + 0.62
		_cuts += 1
