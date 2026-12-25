extends RefCounted
## Plays a stretch of the game by itself, for a video (film_play.gd: auto=... skip=1 home=... bot=1): along a crest, down its face on the sword, and against the
## jinn that wait at its foot. It has what a player has, a stick and buttons, and leaves the camera to itself (CameraRig).
## way="x,y;x,y;..." the crest, ride="x,y;..." where he rides to, jumps="x,y;..." where he jumps on the way, boosts= where the sword is driven on, brake=metres before the end he brakes,
## foes="x,y,size[,hp[,after]];..." where they come up (film metres); with `after` that many must have fallen first: it rises behind the last of them,
## in the middle of the picture. Or, instead of all that, stroll="x,y,stick[,seconds[,button]];...": he goes from place to place, stands there, presses something there
## (with meets=1 those of foes= come up from the start; with fights=1 he takes them on when he has got there)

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
var jumps := []
var boosts := []
var where := []
var hands := []                       # buttons to let go: [when, which]
var stroll := []
var _stood := 0.0
var _tap_at := 0.0
var _roll_at := -9.0
var _hops_at := -9.0
var _dives := Vector2.ZERO
var _side := 1.0
var _cuts := 0
var _breath := 0.0
var _said := ""
var _giant := ""
var _thumb := Vector2.ZERO
var _seen := {}
var _sky: Array = []
var answers := ["parry", "parry", "roll", "roll"]        ## what he does about a blow while so many of them stand (last one: parry)
var _answered := 0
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
	jumps = _places("jumps")
	boosts = _places("boosts")
	if play.A.has("answers"):
		answers = Array(str(play.A.answers).split(","))
	where = _numbers("foes")
	stroll = Array(str(play.A.get("stroll", "")).split(";", false)).map(func(q: String) -> Array: return Array(q.split(",")))
	if not stroll.is_empty():
		part = "stroll"
		way = stroll.map(func(q: Array) -> Vector2: return Vector2(float(q[0]), float(q[1])))


func _numbers(n: String) -> Array:
	return Array(str(play.A.get(n, "")).split(";", false)).map(func(q: String) -> Array: return Array(q.split(",")).map(func(s: String) -> float: return float(s)))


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


func _stroll(dt: float, him: Vector2) -> void:
	if since < float(play.A.get("stand", "0.5")):
		return
	if play.A.has("fights") and foes.living().any(func(k: Node3D) -> bool: return k.state_name() in ["TELEGRAPH", "ATTACK"] and Combat.flat(k.global_position - player.global_position).length() < 6.5):
		_next("fight")
		return
	if stroll.is_empty():
		if play.A.has("fights") and not foes.living().is_empty():
			_next("meet")
			return
		_stood += dt
		over = _stood > float(play.A.get("rest", "1.0"))
		return
	var q: Array = stroll[0]
	var to := Vector2(float(q[0]), float(q[1])) - him
	var stay := float(q[3]) if q.size() > 3 else 0.0
	if _stood <= 0.0 and to.length() > (0.35 if stay > 0.0 else 0.9):
		_toward(to, float(q[2]) * (clampf(to.length() / 0.9, 0.4, 1.0) if stay > 0.0 else 1.0))
		return
	if _stood <= 0.0 and q.size() > 4:
		_tap(q[4], 0.10)
		print("      %.2f s: at %s he presses %s" % [t, him, q[4]])
	_stood += dt
	if _stood >= stay:
		stroll.pop_front()
		_stood = 0.0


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
	if play.A.has("weak") and t > float(play.A.weak):                           # (weak=5: the next blow fells him)
		player.hp = minf(player.hp, 1.0)
	if play.A.has("falls") and t > float(play.A.falls):                         # (falls=12: then he is beaten; does he wake where he should?)
		play.A.erase("falls")
		player._enter(Player.State.DEAD)
	match part:
		"stroll":
			_stroll(dt, him)
			if play.A.has("meets"):                                           # (somebody waits for him there)
				_call()
		"run":
			while way.size() > 1 and (way[0] as Vector2).distance_to(him) < 2.0:
				way.pop_front()
			var to: Vector2 = way[0] - him
			if since > float(play.A.get("stand", "0.5")):
				_toward(to)
			if way.size() == 1 and to.length() < 2.6:
				_next("mount")
		"mount":
			_toward(ride[0] - him)
			var go: Vector2 = play.him_go
			if since > 0.32 and go.length() > 3.0 and hands.is_empty() and player.state == Player.State.MOVE:
				_tap("special")
			if player.state == Player.State.SURF:
				_next("ride")
			if since > 4.0:
				_next("ride")
		"ride":
			while ride.size() > 1 and ((ride[0] as Vector2).distance_to(him) < 3.4 or ((ride[0] as Vector2) - him).dot((ride[1] as Vector2) - (ride[0] as Vector2)) < 0.0):
				ride.pop_front()
			var to: Vector2 = ride[0] - him
			# the keel holds about one g sideways: he leans the stick only so far that the sword carves and does not skid (a skid costs the speed)
			var fast: float = (play.him_go as Vector2).length() / FilmMirror.K
			_toward(to, clampf(float(play.A.get("carve", "0.85")) * 1.1 * 9.81 / (maxf(fast, 1.0) * 2.5), 0.17, 1.0))
			if not jumps.is_empty() and ((jumps[0] as Vector2).distance_to(him) < 1.6 or ((jumps[0] as Vector2) - him).dot(play.him_go) < 0.0):
				jumps.pop_front()
				_tap("jump", 0.30)
			if not boosts.is_empty() and ((boosts[0] as Vector2).distance_to(him) < 1.6 or ((boosts[0] as Vector2) - him).dot(play.him_go) < 0.0):
				boosts.pop_front()
				_tap("element", 0.12)
			if ride.size() == 1 and to.length() < float(play.A.get("brake", "0")) and (play.him_go as Vector2).length() > 7.0 and hands.is_empty():
				_tap("dodge", 0.10)
			if ride.size() <= 2 and foes.all.is_empty() and foes.felled == 0:
				_call()
			if ride.size() == 1 and to.length() < 3.0 or player.state != Player.State.SURF:
				if player.state == Player.State.SURF:
					_tap("special")
				_next("meet")
		"meet":                                                              # off the sword and straight at the nearest of them
			var l: Array = foes.living()
			if player.stats.hits_taken < int(play.A.get("takes", "0")):
				_next("fight")
			elif not l.is_empty():
				l.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
				var d: Vector3 = l[0].global_position - player.global_position
				var near := float(play.A.get("near", "2.9")) + 0.35 * (float(l[0].visual_scale) / 0.75 - 1.0)
				if play.A.has("waits") and d.length() < 4.6:                     # (he lets it come)
					player._set_lock(l[0])
					_next("fight")
				elif d.length() > near:
					_toward(Vector2(d.x, -d.z))
				elif player.state == Player.State.MOVE:                          # the first cut comes straight out of the run
					player._set_lock(l[0])
					_tap("attack")
					_tap_at = t + 0.62
					_cuts = 1
					_next("fight")
			if since > 6.0:
				_next("fight")
		"fight":
			_fight(dt, him)
			_thumb = play.stick if _roll_at == t or player.state != Player.State.MOVE else _thumb.lerp(play.stick, 1.0 - exp(-dt / 0.11))       # (a thumb takes a moment to get round)
			play.stick = _thumb
		"after":
			if play.A.has("leave"):                                           # seconds,heading,stick;...: he goes on his way
				var l := _numbers("leave")
				if since > l[0][0]:
					var k := 0
					while k + 1 < l.size() and since > l[k + 1][0]:
						k += 1
					var n: Array = l[mini(k + 1, l.size() - 1)]
					var e := smoothstep(l[k][0], maxf(n[0], l[k][0] + 0.01), since)
					var w := deg_to_rad(lerpf(l[k][1], n[1], e))
					_toward(Vector2(sin(w), -cos(w)), lerpf(l[k][2], n[2], e))
			if since > float(play.A.get("rest", "4.0")):
				over = true
	if play.A.has("dodges"):                                                 # (dodges=1: he sees a fireball come and rolls aside in the last moment)
		_from_fire()
	if part in ["meet", "fight"]:
		_call()
	for k: int in foes.all.size():                                              # what happened, for the log
		var j: Variant = foes.all[k][0]
		if is_instance_valid(j):
			var s := "%s %s" % [j.state_name(), j.current if j.state_name() in ["TELEGRAPH", "ATTACK"] else ""]
			var was: Array = _seen.get(j, ["", j.hp])
			if j.hp != was[1] or s != was[0] and (s.begins_with("ATT") or s.begins_with("DEAD") or s.begins_with("STAG")):
				print("      %.2f s: jinn %d (%.1f high) %s, hp %.0f, %.2f m from him; he: %s, hp %.0f, stamina %.0f" % [t, k, j.visual_scale / 0.75, s, j.hp, Combat.flat(j.global_position - player.global_position).length(), player.state_name(), player.hp, player.stamina])
			_seen[j] = [s, j.hp]
	if not foes.giant.is_empty() and is_instance_valid(foes.giant[0]):
		var j: Node3D = foes.giant[0]
		var g := Vector2(j.global_position.x, -j.global_position.z) * FilmMirror.K
		var is_: String = "%s %s" % [j.state_name(), j.current if j.state_name() in ["TELEGRAPH", "ATTACK"] else ""]
		if is_ != _giant and not (is_.begins_with("CIRCLE") or is_.begins_with("CHASE") and _giant.begins_with("CIRCLE")):
			_giant = is_
			print("      %.2f s: the giant at (%.1f, %.1f), %.1f m from him: %s; he has %.0f" % [t, g.x, g.y, g.distance_to(him), is_, player.hp])
	if play.A.has("sky"):                                                       # (sky="4.2:ICE;9.3:GOLD": the film's own stars stay away, these fall)
		if _sky.is_empty():
			for i in FilmNight.EV.size():
				FilmNight.EV[i] = {"t": -99.0, "d": 1.0, "a": Vector2.ZERO, "b": Vector2.ONE, "c": FilmNight.ICE, "p": 0.0}
				play.scene.look.learn(i)
			_sky = Array(str(play.A.sky).split(";")) + [""]
			play.next_fire = 1e9
		if _sky[0] != "" and t >= float(str(_sky[0]).get_slice(":", 0)):
			var c: Vector3 = {"ICE": FilmNight.ICE, "GOLD": FilmNight.GOLD, "ROSE": FilmNight.ROSE, "VIOLET": FilmNight.VIOLET}[str(_sky[0]).get_slice(":", 1)]
			var right := _sky.size() % 2 == 0
			var from: float = rad_to_deg(play._view_heading()) + (-9.0 if right else 12.0)
			var a := Vector2(-from, 25.0)
			play.slot = (play.slot + 1) % 6
			FilmNight.EV[play.slot] = {"t": play.night + 0.05, "d": 1.05, "a": a, "b": a + Vector2((1.0 if right else -1.0) * 21.0, -15.0), "c": c, "p": 2.9, "soft": 0.045, "mine": true}
			play.scene.look.learn(play.slot)
			play._play("star_%d" % (_sky.size() % 3), -7.0)
			_sky.pop_front()
	for w: String in ["blocks", "parries", "guard_counters", "hits_taken"]:
		var n := int(player.stats.get(w, 0))
		if n != int(_seen.get(w, 0)):
			print("      %.2f s: %s %d, he plays %s" % [t, w, n, player.model.anim_name if player.get("model") else ""])
			_seen[w] = n
	if part != _said:
		_said = part
		print("%.2f s: %s, he is at (%.1f, %.1f)" % [t, part, him.x, him.y])


func _from_fire() -> void:
	if player.state != Player.State.MOVE or t - _roll_at < 0.8:
		if t - _roll_at < 0.30 and _dives != Vector2.ZERO:
			play.stick = _dives
		return
	_dives = Vector2.ZERO
	for f: Node3D in play.get_tree().get_nodes_in_group("fireball"):
		var d := Combat.flat(player.global_position - f.global_position)
		if not f._done and d.length() < 3.6 and d.length() > 0.8 and Combat.flat(f.dir).normalized().dot(d.normalized()) > 0.6:
			_side = -_side
			_dives = Vector2(_side, 0.55).normalized()
			play.stick = _dives
			_tap("dodge")
			_roll_at = t
			_tap_at = t + 0.44
			_cuts = 0
			print("      %.2f s: he rolls out of the fire's way" % t)
			return


## those whose turn it is come up out of the sand
func _call() -> void:
	var l: Array = foes.living()
	for w: Array in where.duplicate():
		var after := int(w[4]) if w.size() > 4 else 0
		if after > foes.felled and not (after == foes.felled + 1 and l.size() == 1 and l[0].hp < 0.45 * l[0].max_hp):
			continue
		where.erase(w)
		var at := Vector2(w[0], w[1])
		if after > 0:
			var y: float = hero.eye.yaw + hero.eye._swing + PI
			at = play.him + Vector2(sin(y), -cos(y)) * at.y + Vector2(-cos(y), -sin(y)) * at.x        # (then x, y are: so far to the right, so far ahead)
		foes.rise(at, w[2], w[3] if w.size() > 3 else 1.0)


## a small one crouches and throws itself at him: he stands and waits for it, and in the last moment he catches it on the blade or rolls out from under it
func _leapt(k: InkCrawler, now_: String, kd: float) -> bool:
	if kd > 5.6 or player.state == Player.State.ATTACK:
		return false
	if now_ == "TELEGRAPH" and k.state_time < 0.30 and foes.living().any(func(o: Node3D) -> bool: return o != k and o.state_name() == "STAGGER" and Combat.flat(o.global_position - player.global_position).length() < 2.6):
		return false                                                              # (time enough for one more cut at the one that lies there)
	player._set_lock(k)
	play.stick = Vector2(_side * 0.35, 0.0)
	if now_ == "TELEGRAPH":
		return true
	var left: float = k._leap_T - k._leap_t
	if answers[foes.living().size() % answers.size()] == "parry":
		if left < 0.10:
			_tap("dodge", 0.34)
			_roll_at = t
			_parried = t
			_tap_at = t + 0.50
			_cuts = 0
	elif left < 0.20:
		_side = -_side
		play.stick = Vector2(_side, 0.45).normalized()
		_tap("dodge")
		_roll_at = t
		_tap_at = t + 0.44
		_cuts = 0
	return true


## how a good player fights them: he runs in and cuts, rolls past the small ones' blows, and catches the big one's on his blade
func _fight(_dt: float, _him: Vector2) -> void:
	var l: Array = foes.living()
	if l.is_empty():
		if where.is_empty():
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
	if player.stats.hits_taken < int(play.A.get("takes", "0")):                    # (takes=N[,metres]: he only watches them, from so far, until he has been struck so many times)
		player._set_lock(l[0])
		var gap: float = far.call(l[0])
		var from := float((String(play.A.takes) + ",1.75").get_slice(",", 1))
		var quiet_: bool = player.state == Player.State.MOVE and (player.now - player.last_struck > 1.2)
		play.stick = Vector2(_side * 0.35, clampf((gap - from) * 0.8, -0.5, 0.6)) if quiet_ else Vector2.ZERO
		_tap_at = t + 0.45
		_cuts = 0
		return
	if player.now - player.last_struck < 0.70:                                    # (he has to catch himself first)
		play.stick = Vector2.ZERO
		return
	# whoever is about to strike, not only the one he looks at
	for k: Node3D in l:
		var now_: String = k.state_name()
		if not now_ in ["TELEGRAPH", "ATTACK"] or t - _roll_at < 0.8 or player.stamina < 20.0:
			continue
		var kd: float = far.call(k)
		if k is InkCrawler:
			if _leapt(k, now_, kd):
				return
			continue
		var left: float = k.telegraph_time(k.current) - k.state_time
		if play.A.has("weak") and t > float(play.A.weak):                          # (he is too tired to do anything about it)
			play.stick = Vector2(_side * 0.35, 0.0)
			return
		var does: String = answers[(l.size() + (_answered if play.A.has("turns") else 0)) % answers.size()]       # (turns=1: one after the other, also with a single enemy)
		if does == "hold":                                                         # (he puts the blade up in good time, takes the blow on it and strikes back)
			if kd > 4.4 or player.state == Player.State.ATTACK:
				continue
			player._set_lock(k)
			play.stick = Vector2(_side * 0.55, 0.5) if kd > float(play.A.get("gap", "2.6")) else Vector2(_side * 0.5, 0.0)
			if now_ == "TELEGRAPH" and left < 0.42 or now_ == "ATTACK" and k.state_time < 0.05:
				play.stick = Vector2.ZERO
				_tap("dodge", maxf(left, 0.0) + 0.75)
				_roll_at = t
				_parried = t + 0.4
				_answered += 1
				_tap_at = t + maxf(left, 0.0) + 0.95
				_cuts = 0
			return
		if does == "hop":                                                          # (he lets go of the stick and hops back out of its reach)
			if kd > 3.6 or player.state == Player.State.ATTACK:
				continue
			player._set_lock(k)
			play.stick = Vector2(_side * 0.3, 0.4) if kd > 2.0 and left > 0.5 else Vector2.ZERO
			if now_ == "TELEGRAPH" and left < 0.20 or now_ == "ATTACK" and k.state_time < 0.05:
				play.stick = Vector2.ZERO
				_tap("dodge")
				_roll_at = t
				_parried = t
				_hops_at = t
				_answered += 1
				_tap_at = t + 0.80
				_cuts = 0
			return
		if does == "parry" or float(k.visual_scale) > 0.9:
			if kd > 4.4 or player.state == Player.State.ATTACK:
				continue
			player._set_lock(k)                                                  # he waits for it, circling, and catches it at the last moment
			play.stick = Vector2(_side * 0.55, 0.6) if kd > 2.6 else Vector2(_side * 0.85, 0.0)
			if now_ == "ATTACK" and k.state_time < 0.10:
				_tap("dodge", 0.34)
				_roll_at = t
				_parried = t
				_answered += 1
				_tap_at = t + 0.55
				_cuts = 0
			return
		if now_ == "TELEGRAPH" and kd < (6.0 if k.current == "lunge" else 3.4) and left < 0.24:
			if player.state == Player.State.ATTACK and k == j and k.hp < 14.0:
				continue                                                           # (his blow is quicker)
			var side := player.global_basis.x.dot(Combat.flat(k.global_position - player.global_position))
			_answered += 1
			_side = -1.0 if side > 0.4 else (1.0 if side < -0.4 else -_side)
			play.stick = Vector2(_side, 0.75 if kd > 2.2 else 0.35).normalized()
			_tap("dodge")
			_roll_at = t
			_tap_at = t + 0.44
			_cuts = 0
			player._set_lock(k)
			return
	if t - _hops_at < 0.40:
		play.stick = Vector2.ZERO
		return
	if t - _roll_at < 0.40 and _parried < _roll_at:
		play.stick = Vector2(_side, 0.6).normalized()
		return
	if _answered < int(play.A.get("waits", "0")) and player.state == Player.State.MOVE:      # (waits=N: he lets the other one strike so many times before he does)
		if j == null:
			player._set_lock(l[0])
		var gap_: float = far.call(l[0])
		play.stick = Vector2(_side * 0.6, clampf((gap_ - float(play.A.get("gap", "2.7"))) * 0.8, -0.5, 0.6))
		_cuts = 0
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
	for k: Node3D in l:                                                          # somebody is about to strike: he begins no blow he can't finish
		if k is InkCrawler and k != next and k.state_time < 0.30:
			continue
		if k.state_name() == "TELEGRAPH" and far.call(k) < (6.0 if k.current == "lunge" else 3.8) and not (k == next and k.hp < 10.0 and k.telegraph_time(k.current) - k.state_time > 0.36):
			play.stick = Vector2(_side * 0.7, 0.1)
			return
	if t >= _tap_at and hands.is_empty():
		_tap("attack")
		_tap_at = t + 0.62
		_cuts += 1
