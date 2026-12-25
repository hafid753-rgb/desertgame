extends Node
## The game's jinn on the film's dunes: Jinn as it is (what it wants, its blows, how it is hurt), kept on this sand, and round its bones the film's ink (film_jinn.gd).
## (No class_name: this is only loaded where the game is.)

const INK := "res://game/film/live/film_jinn.gd"
const INK_SMALL := "res://game/film/live/film_crawler.gd"
const K := FilmMirror.K
var play: Control                     ## film_play.gd
var hero: RefCounted                  ## film_hero.gd
var north: RefCounted                 ## film_north.gd, on the journey
var all := []                         ## [the game's jinn, its ink]
var giant := []                       ## the enormous one, [the game's, its ink] too: it stands apart from the others and their turns
var felled := 0
var leapt := -9.0                     ## when a small one last crouched for a leap
var _n := 0


var _inks := {INK: load(INK), INK_SMALL: load(INK_SMALL)}
var _asleep: Array[Node] = []         ## one of each that never comes: what they are made of stays loaded with them


func _init(p: Control, h: RefCounted) -> void:
	play = p
	hero = h


## Before anybody plays: one of each kind is made, far off, and put to sleep. Whatever is loaded and worked out for the first of them is there from then on; else the game
## would halt for it when he meets the first, and again each time they have all gone. -> what of theirs is drawn: [a mesh, its shader]
func make_ready() -> Array:
	if _asleep.is_empty():
		var one := Jinn.new()
		one.climbable = false
		var small := Spider.new()
		small.sand = hero.ground
		small.pack = self
		var fire := Fireball.new()
		for n: Node3D in [one, small, fire]:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.position = Vector3(0, -900, 0)
			play.add_child(n)
			play.remove_child(n)
			_asleep.append(n)
		JinnBrain.build_player(one)
	return _inks[INK].first_seen()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n in _asleep:
			if is_instance_valid(n):
				n.free()


## The small one with eight legs (InkCrawler as it is), on this sand; it answers what the big ones are asked.
class Spider extends InkCrawler:
	var sand: FilmGround
	var visual_scale := 0.6            ## (how large the lens takes it for)
	var max_hp := HP
	var aggro_radius := 60.0
	var current := "leap"
	var ai_enabled := false            ## not before it is there
	var pack: Node                     ## the others: they leap one after the other
	var state_time: float:
		get:
			return _t

	func state_name() -> String:
		return ["MOVE", "MOVE", "TELEGRAPH", "ATTACK", "STAGGER", "DEAD", "THROWN"][mode]

	func telegraph_time(_what: String) -> float:
		return CROUCH_T

	func _ground(p: Vector3) -> Vector3:                                       # the sand, or what lies on it and is not too high to climb
		var h := sand.height(p.x, p.z)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p - Vector3.UP * 3.0, Combat.LAYER_WORLD))
		return Vector3(p.x, maxf(h, hit.position.y) if hit else h, p.z)

	func _physics_process(dt: float) -> void:
		if ai_enabled or mode == C.DEAD:
			var was := global_position
			var m := mode
			if mode == C.STALK and pack.hero.player.now - pack.leapt < 1.9:
				_cool = maxf(_cool, 0.05)
			super(dt)
			if mode == C.CROUCH and m != C.CROUCH:
				pack.leapt = pack.hero.player.now
			_not_through(was)
		else:
			_settle_body(dt)
			_legs(dt)


	func _not_through(was: Vector3) -> void:                                   # a wall stops it: it goes along it, or comes down before it
		var go := Combat.flat(global_position - was)
		if go.length() < 1e-4:
			return
		var up := Vector3.UP * 0.15
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(was + up, was + up + go + go.normalized() * 0.35, Combat.LAYER_WORLD))
		if not hit or absf(hit.normal.y) > 0.6:
			return
		var n := Combat.flat(hit.normal).normalized()
		global_position -= n * minf(go.dot(n), 0.0)
		if mode == C.LEAP:
			_land()
		else:
			_vel -= n * minf(_vel.dot(n), 0.0)


func _small(at: Vector2, strong: float) -> Node3D:
	var j := Spider.new()
	_n += 1
	j.sand = hero.ground
	j.pack = self
	j.hp *= strong
	j.max_hp = j.hp
	j.damage *= 0.6
	j._cool = 0.4 + 0.7 * (_n % 3)                                            # (they do not all leap at once)
	var g := Vector3(at.x, 0, -at.y) / K
	g.y = j.sand.height(g.x, g.z)
	j.position = g + Vector3(0, InkCrawler.BODY_H, 0)
	var to: Vector3 = hero.player.global_position - j.position
	j.rotation.y = atan2(-to.x, -to.z)
	play.add_child(j)
	for i in 30:                                                              # (it stands on this slope from the first picture on)
		j._settle_body(1.0 / 60.0)
	j.place(j.global_position)
	return j


## one draws itself up out of the sand here (film metres); size 1 is as tall as he is, 1.35 half as tall again; less than 0.5: the small one with eight legs
func rise(at: Vector2, size: float, strong := 1.0) -> Node3D:
	if size < 0.5:
		var s := _small(at, strong)
		all.append([s, _inked(s, INK_SMALL, at, 0.55)])
		return s
	var j := Jinn.new()
	j.visual_scale = 0.75 * size
	j.max_hp = 55.0 * strong
	j.radius = 0.4 * size
	j.chase_speed = 3.7 / sqrt(size)                                              # (as much slower as he is: Player.JOURNEY_SPEED, ATTACK_SLOW)
	j.tempo = 1.05 / size
	j.climbable = false
	j.attacks = Jinn.ATTACKS.duplicate(true)
	for a: String in ["vanish", "ambush", "burst"]:                                # (they fight straight and throw fire; the ring the film has no picture of is left out)
		j.attacks.erase(a)
	for a: String in j.attacks:
		j.attacks[a]["damage"] = float(j.attacks[a]["damage"]) * 0.6
		j.attacks[a]["range"] = float(j.attacks[a]["range"]) * lerpf(1.0, size, 0.7)
		j.attacks[a]["recovery"] = float(j.attacks[a]["recovery"]) * 1.2
	_put(j, at)
	all.append([j, _inked(j, INK, at, size)])
	return j


## The enormous one (WatcherJinn as it is, without the ring the film has no picture of): it stands on the dunes far off, and once it has seen him it comes after him, slowly.
## Steel goes through it; he leaves it behind, or gets into a well's light.
func stand(at: Vector2) -> void:
	var j := WatcherJinn.new()
	j.climbable = false
	for a: String in ["vanish", "ambush", "burst"]:
		j.attacks.erase(a)
	for a: String in j.attacks:
		j.attacks[a]["damage"] = float(j.attacks[a]["damage"]) * 0.6
	_put(j, at)
	j.aggro_radius = 46.0
	giant = [j, _inked(j, INK, at, j.visual_scale / 0.75)]
	giant[1].rises = 4.5
	Juice.play("tel_burst", j.global_position, 0.5, -4.0)


func _put(j: Jinn, at: Vector2) -> void:
	_n += 1
	j.ai_enabled = false
	var g: FilmGround = hero.ground
	var x := at.x / K
	var z := -at.y / K
	j.position = Vector3(x, g.height(x, z), z)
	var to: Vector3 = hero.player.global_position - j.position
	j.rotation.y = atan2(-to.x, -to.z)
	play.add_child(j)
	j.home = j.global_position
	j.aggro_radius = 60.0
	j._rng.seed = int(play.A.get("luck", "40")) + _n
	j.reset_physics_interpolation()


func _inked(j: Node3D, how: String, at: Vector2, size: float) -> Node3D:
	var ink: Node3D = _inks[how].new(j, play.scene, Vector3(0, 0, -FilmGround.UP * K))
	play.scene.add_child(ink)
	play.scene.jinn.append(ink)
	if play.spray:
		play.spray.ring(at, 0.30 * size, 1.5, 150, 0.22)
	return ink


func living(too := false) -> Array:                                              ## (too: with the enormous one)
	return (_every() if too else all).map(func(q: Array) -> Variant: return q[0]).filter(func(j: Variant) -> bool: return is_instance_valid(j) and not j.is_dead())


## the ink of one of the game's jinn
func ink_of(j: Variant) -> Node3D:
	for q: Array in _every():
		if q[0] == j:
			return q[1]
	return null


func _every() -> Array:
	return all if giant.is_empty() else all + [giant]


## it never goes up or down by itself: this keeps it on the sand
func _physics_process(dt: float) -> void:
	for q: Array in _every():
		if is_instance_valid(q[0]) and not (q[0] as Node3D).is_queued_for_deletion():
			var j: Node3D = q[0]
			if north:                                                              # (none goes where a lantern burns)
				var p := Vector2(j.global_position.x, -j.global_position.z) * K
				var out: Vector2 = north.out_of_it(p)
				if out != Vector2.ZERO:
					j.global_position += Vector3(out.x, 0, -out.y) * (5.0 * dt)
				j.aggro_radius = 0.0 if north.in_light > 0.0 else 46.0 if j is WatcherJinn else 60.0
				if north.in_light > 5.0 and not j.is_dead() and j.ai_enabled:
					j._die()
			if j is WatcherJinn and j.state == Jinn.S.CHASE and j.state_time > 0.5 and j._range_cd <= 0.0:      # (from up there it throws farther than they do)
				var d := Combat.flat(hero.player.global_position - j.global_position).length()
				if d > 13.0 and d < 34.0 and j._take_token():
					j._range_cd = 3.5
					j._begin_telegraph("fireball")
			if j is Spider:                                                         # (it goes on its own feet)
				continue
			j.global_position.y = lerpf(j.global_position.y, hero.ground.height(j.global_position.x, j.global_position.z), 1.0 - exp(-16.0 * dt))


var _held := Transform3D()            ## the sword one picture ago


## what goes through their smoke: the blade, all along its way since the last picture, and he himself
func _stirs(dt: float) -> void:
	var v := PackedFloat32Array()
	var h: Transform3D = play.scene.boy.hold if play.scene.boy else Transform3D()
	if hero.mirror.held and _held != Transform3D() and dt > 1e-4:
		var a := _held.basis.get_rotation_quaternion()
		var b := h.basis.get_rotation_quaternion()
		var fast := (h * Vector3(0, 0, 0.9)).distance_to(_held * Vector3(0, 0, 0.9)) / dt
		if fast > 4.0 and fast < 90.0:
			var much := smoothstep(4.0, 11.0, fast)
			var last := []
			var n := clampi(ceili(fast * dt / 0.09), 1, 14)
			for i in n + 1:
				var q := Basis(a.slerp(b, i / float(n)))
				var o := _held.origin.lerp(h.origin, i / float(n))
				var p := [o + q.z * 0.14, o + q.z * 0.93]
				if i > 0:
					var g: Vector3 = ((p[0] as Vector3) - (last[0] as Vector3)) * (n / dt)
					var t: Vector3 = ((p[1] as Vector3) - (last[1] as Vector3)) * (n / dt)
					var m: Vector3 = (p[0] as Vector3).lerp(last[0], 0.5)
					var e: Vector3 = (p[1] as Vector3).lerp(last[1], 0.5)
					v.append_array([m.x, m.y, m.z, 0.055, e.x, e.y, e.z, 0.050, g.x, g.y, g.z, much, t.x, t.y, t.z, 2.0])
				last = p
	_held = h if hero.mirror.held else Transform3D()
	var him := Vector3(play.him.x, play.him.y, play.him_up)
	var go := Vector3(play.him_go.x, play.him_go.y, 0.0)
	v.append_array([him.x, him.y, him.z - 0.70, 0.17, him.x, him.y, him.z + 0.25, 0.17, go.x, go.y, 0.0, 1.0, go.x, go.y, 0.0, 3.0])
	play.scene.stirs = v


func step(dt: float) -> void:
	var here := _every()
	if here.is_empty():
		return
	if play.scene.look and play.scene.look.smoke:
		_stirs(dt)
	var were := []
	for q: Array in here:
		var ink: Node3D = q[1]
		ink.wind = FilmWind.WAY * (play.wind * FilmWind.sway(play.night))
		ink.watched = Vector3(play.him.x, play.him.y, play.him_up + 0.25)
		ink.thin = lerpf(ink.thin, _in_the_way(ink), 1.0 - exp(-dt / 0.10))
		were.append(ink._dead)
		ink.begin(dt)
	if here.size() > 1:                                                            # (their strokes are the most work: each jinn's on a processor of its own)
		var t := WorkerThreadPool.add_group_task(func(i: int) -> void: here[i][1].strokes(dt), here.size(), -1, true, "jinn")
		WorkerThreadPool.wait_for_group_task_completion(t)
	else:
		here[0][1].strokes(dt)
	for i in here.size():
		var ink: Node3D = here[i][1]
		var j: Variant = here[i][0] if is_instance_valid(here[i][0]) else null
		var dead: bool = were[i]
		ink.show_()
		if play.A.has("feet") and j and not j is Spider:                          # (a test: how high over the sand is what it stands on?)
			var tip := 9.0
			for b: String in ["toes.l", "toes.r"]:
				var q: Vector3 = ink.at(b) + (ink.at(b) - ink.at(b.replace("toes", "foot"))) * 0.5
				tip = minf(tip, q.z - play.scene.land.height(Vector2(q.x, q.y)))
			print("FEET %.2f %d %s %s %.3f" % [play.night, i, j.state_name(), j._gait, tip])
			var was: Dictionary = ink.get_meta("was", {})                              # (... and does any of its joints jump? the farthest one goes against its hips from one picture to the next, size taken out)
			var is_ := {}
			var most := 0.0
			var who := ""
			for b: String in ink._j:
				is_[b] = (ink.at(b) - ink.at("hips")) / float(ink.size)
				if was.has(b) and ((is_[b] as Vector3) - (was[b] as Vector3)).length() > most:
					most = ((is_[b] as Vector3) - (was[b] as Vector3)).length()
					who = b
			ink.set_meta("was", is_)
			print("JUMP %.2f %d %s %s %s %.3f" % [play.night, i, j.state_name(), j._anim.current_animation, who, most])
			var c: Vector3 = play.cam.global_transform.affine_inverse() * FilmBoy.from_film(ink.at("head") + Vector3(0, 0, 0.21 * ink.size))      # (... and is its head in the picture? up: 1 is the edge)
			var t: float = 0.5 * play.cam.size / play.cam.near / 2.384
			if c.z < -0.3:
				print("HEAD %.2f %d %.2f %.2f %.2f" % [play.night, i, (j.global_position - hero.player.global_position).length(), c.x / -c.z / t / 2.384, c.y / -c.z / t])
		if play.spray and play.fire:
			for n: Array in ink.news:
				_lands(ink, n)
			if j and "clash" in j and not j.clash.is_empty() and int(j.clash[3]) != int(ink.get_meta("clash", -1)):
				ink.set_meta("clash", j.clash[3])
				_clashes(j.clash)
			_slides(ink, j, dt)
		if j and not j.ai_enabled and ink.formed >= 0.97 and not j.is_dead():
			j.ai_enabled = true
		if ink.formed < 0.85 and play.spray:                                       # sand runs off it while it comes up
			var a: float = play.dice.randf() * TAU
			play.spray.kick(Vector2(ink._feet.x + cos(a) * 0.22 * ink.size, ink._feet.y + sin(a) * 0.22 * ink.size), Vector3(cos(a) * 0.5, sin(a) * 0.5, 1.4 * ink.formed + 0.6), 14, 0.08, 0.06)
		if j is Spider and play.spray:                                              # it throws itself at him, and comes down hard
			var up: bool = j.mode == InkCrawler.C.LEAP or j.mode == InkCrawler.C.THROWN
			if up != ink.aloft:
				play.spray.ring(Vector2(ink._feet.x, ink._feet.y), 0.16, 0.9 if up else 1.3, 40 if up else 90, 0.10)
			ink.aloft = up
		if ink._dead and not dead:
			felled += int(not j is WatcherJinn)
			if play.spray and ink._falls <= 0.0:
				play.spray.ring(Vector2(ink._feet.x, ink._feet.y), 0.28 * ink.size, 1.6, 90, 0.14)
		if ink.done:
			ink.leave()
			play.scene.jinn.erase(ink)
	all = all.filter(func(q: Array) -> bool: return not q[1].done)
	if giant and giant[1].done:
		giant = []


## His blade goes into one of them, or comes out of it on the other side: a few sparks spring back where it goes in, it lights up what is near for a moment, and the
## sand gives way under the feet; where it comes out a fan of sparks flies after it with the torn smoke (film_jinn.gd, _tears).
func _lands(ink: Node3D, n: Array) -> void:
	var p: Vector3 = n[1]
	var way: Vector3 = n[2]
	var hard: float = n[3]
	var deep: Vector3 = n[4]
	var up := way.cross(deep).normalized()
	var fire: RefCounted = play.fire
	var d: RandomNumberGenerator = fire.dice
	var s: float = ink.size
	if n[0] == "down":                                                              # it comes down on its back: a crown of sand, and what it was made of leaps up
		play.spray.ring(Vector2(p.x, p.y), 0.42 * s, 1.9, 190, 0.26)
		for i in 60:
			fire.ember(p + Vector3(d.randfn(0, 0.22), d.randfn(0, 0.22), 0.05) * s, Vector3(d.randfn(0, 0.8), d.randfn(0, 0.8), d.randf_range(0.6, 3.2)), d.randf_range(0.7, 2.2), d.randf_range(0.2, 0.8), d.randf_range(0.5, 1.3))
		return
	if n[0] == "in":
		for i in int(24.0 * hard):
			var v := -way * d.randf_range(0.2, 2.4) - deep * d.randf_range(0.0, 1.8) + up * d.randfn(0.0, 0.9) + Vector3(0, 0, 0.4)
			fire.ember(p + way * d.randf_range(-0.04, 0.10) * s, v, d.randf_range(0.8, 2.4), d.randf_range(0.2, 0.7), d.randf_range(0.18, 0.5))
		fire.bursts.append([p - deep * 0.30 * s, 0.0, 4.2 * hard, 0.20 + 0.10 * hard, 0.10])                    # (for him and the sand; its own smoke would burn like a bonfire so near to it)
		var push := (Vector3(way.x, way.y, 0.0) * 0.8 + Vector3(ink._mid.x - play.him.x, ink._mid.y - play.him.y, 0.0).normalized() * 0.5).normalized()
		for sd: String in ["toes.l", "toes.r"] if not ink.low else []:
			var q: Vector3 = ink.at(sd)
			if q.z - play.scene.land.height(Vector2(q.x, q.y)) < 0.10 * s:
				play.spray.kick(Vector2(q.x, q.y), push * (0.8 + 0.5 * hard) + Vector3(0, 0, 0.7), int(26.0 * hard), 0.09 * s, 0.10 * hard)
		return
	for i in int(70.0 * hard):
		var v := (way + up * d.randfn(0.0, 0.26) + deep * d.randfn(0.0, 0.36)).normalized() * d.randf_range(1.0, 7.0) * (0.55 + 0.45 * hard)
		fire.ember(p + (up * d.randf_range(-0.12, 0.12) + deep * d.randf_range(-0.12, 0.12)) * s, v, d.randf_range(0.8, 3.2), d.randf_range(0.15, 0.9), d.randf_range(0.22, 0.85), d.randf() * 0.03)
	if hard > 1.2:
		play.spray.ring(Vector2(ink._feet.x, ink._feet.y), 0.24 * s, 1.1 + 0.3 * hard, int(60.0 * hard), 0.10)


## A blow of one of them is caught on his blade: sparks spring off the steel, it lights the two of them up for a moment, and the sand gives way under his heels.
## Thrown back it is the same and more of it.
func _clashes(c: Array) -> void:
	var fire: RefCounted = play.fire
	var d: RandomNumberGenerator = fire.dice
	var h: Transform3D = play.scene.boy.hold
	var p := Geometry3D.get_closest_point_to_segment(fire.film(c[0]), h * Vector3(0, 0, 0.10), h * Vector3(0, 0, 0.93))
	var steel := h.basis.z.normalized()
	var way := FilmBoy.to_film(c[1]).normalized()                                     # (the way the blow went)
	var side := way.cross(steel).normalized()
	var hard := 1.0 if c[2] == "blocked" else 1.7
	for i in int(46.0 * hard):
		var v := (way * d.randf_range(-0.9, 0.3) + side * d.randfn(0.0, 0.8) + steel * d.randfn(0.1, 0.7) + Vector3(0, 0, 0.3)).normalized() * d.randf_range(0.6, 5.0) * (0.7 + 0.3 * hard)
		fire.ember(p + steel * d.randf_range(-0.05, 0.05), v, d.randf_range(1.0, 3.4), d.randf_range(0.15, 0.8), d.randf_range(0.14, 0.6), d.randf() * 0.02)
	fire.bursts.append([p - way * 0.10, 0.0, 3.4 * hard, 0.16 + 0.06 * hard, 0.25])
	var back := Vector3(way.x, way.y, 0.0).normalized()
	for s: float in [-0.11, 0.11]:
		play.spray.kick(play.him + Vector2(-back.y, back.x) * s, back * (0.7 + 0.4 * hard) + Vector3(0, 0, 0.6), int(22.0 * hard), 0.07, 0.08)


## Thrown back, it does not float: its feet go through the sand and leave their furrows.
func _slides(ink: Node3D, j: Variant, dt: float) -> void:
	var thrown: bool = j != null and not j is Spider and (j.state == Jinn.S.STAGGER or j.state == Jinn.S.DEAD) and dt > 1e-4
	for sd: String in ["l", "r"]:
		var q: Vector3 = ink.at("toes." + sd).lerp(ink.at("foot." + sd), 0.35) if thrown else Vector3.ZERO
		var p := Vector2(q.x, q.y)
		var was: Vector2 = ink.get_meta("sole_" + sd, Vector2.INF)
		ink.set_meta("sole_" + sd, p if thrown else Vector2.INF)
		var from: Vector2 = ink.get_meta("furrow_" + sd, Vector2.INF)
		if not thrown or was == Vector2.INF or q.z - play.scene.land.height(p) > 0.075 * float(ink.size):
			ink.set_meta("furrow_" + sd, Vector2.INF)
			continue
		var v := (p - was) / dt
		if v.length() < 0.7 or v.length() > 9.0:
			continue
		play.spray.plough(was, p, v.normalized() * maxf(v.length(), 1.05), 0.75 * float(ink.size), dt)
		if from == Vector2.INF:
			ink.set_meta("furrow_" + sd, was)
		elif from.distance_to(p) > 0.10:
			play.scene.land.trough(from, p, 0.11 * float(ink.size), 0.026, 0.012)
			ink.set_meta("furrow_" + sd, p)


## does it stand between the lens and him? Then its ink grows thin
func _in_the_way(ink: Node3D) -> float:
	var c := FilmBoy.to_film(play.cam.global_position)
	var to := Vector3(play.him.x, play.him.y, play.him_up) - c
	var p: Vector3 = ink._mid - c
	var s := p.dot(to) / to.length_squared()
	var off := (p - to * s).length() / float(ink.size)
	var near := 1.0 - smoothstep(1.3, 2.3, p.length())                          # (so close that it would fill the picture)
	var front := (1.0 - smoothstep(0.80, 0.95, s)) * smoothstep(-0.1, 0.1, s) * (1.0 - smoothstep(0.45, 0.85, off))
	return 1.0 - maxf(front * 0.85, near)


# ---------------------------------------------------------------- when somebody plays
const WAVES := [[[1.0, 1.0]], [[1.0, 1.0], [1.0, 1.0]], [[1.35, 1.6], [1.0, 1.0], [1.0, 1.0]]]      ## who comes: how tall, how strong
var wave := 0
var quiet := 9.0                      ## so long nobody comes, seconds


## They come up where he has got to: first one, then two, then a tall one with two others. Only where the sand is nearly level, before him, and never at once.
func come(dt: float) -> void:
	var him: Vector2 = play.him
	if not all.is_empty():
		quiet = 11.0
		var l := living()
		var near := 1e9
		for j: Node3D in l:
			near = minf(near, (Vector2(j.global_position.x, -j.global_position.z) * K).distance_to(him))
		if near > 45.0 and not l.is_empty():
			clear()                                                                # he has left them behind
			wave = maxi(wave - 1, 0)
			quiet = 5.0
		return
	if north and north.in_light > 0.0:
		quiet = maxf(quiet, 7.0)
		return
	quiet -= dt
	if quiet > 0.0 or hero.player.is_dead():
		return
	var go: Vector2 = play.him_go
	var way: float = atan2(go.x, -go.y) if go.length() > 1.0 else play._view_heading()
	var far := 8.5 + 1.7 * maxf(go.length() - 2.0, 0.0)
	var who: Array = WAVES[mini(wave, WAVES.size() - 1)]
	var places := []
	for i in who.size():
		var a := way + (i - (who.size() - 1) * 0.5) * 0.44
		var p := him + Vector2(sin(a), -cos(a)) * (far + (1.8 if i % 2 == 1 else 0.0))
		if not _level(p) or north and north.safe(p) > 0.0:
			quiet = 0.35
			return
		places.append(p)
	for i in who.size():
		rise(places[i], who[i][0], who[i][1])
	wave += 1


func _level(p: Vector2, most := 5.0) -> bool:
	var land: FilmLand = play.scene.land
	var s := Vector2(land.height(p + Vector2(0.8, 0)) - land.height(p - Vector2(0.8, 0)), land.height(p + Vector2(0, 0.8)) - land.height(p - Vector2(0, 0.8))) / 1.6
	if s.length() >= 0.22 or absf(land.height(p) - land.height(play.him)) >= most:
		return false
	if land.place == null:
		return true
	if land.place.pond.w > 0.0 and p.distance_to(Vector2(land.place.pond.x, land.place.pond.y)) < land.place.pond.w:
		return false
	for o: Vector2 in [Vector2.ZERO, Vector2(0.7, 0), Vector2(-0.7, 0), Vector2(0, 0.7), Vector2(0, -0.7)]:      # (nor in a house, or in a wall)
		var g := Vector3(p.x + o.x, land.height(p + o), -(p.y + o.y)) / K + Vector3(0, FilmGround.UP, 0)
		var hit: Dictionary = hero.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3(0, 30, 0), g + Vector3(0, 0.5, 0)))
		if not hit.is_empty():
			return false
	return true


func clear() -> void:
	for q: Array in _every():
		if is_instance_valid(q[0]):
			(q[0] as Node).queue_free()
		q[1].leave()
	all.clear()
	giant = []
	play.scene.jinn.clear()
