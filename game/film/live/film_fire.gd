extends RefCounted
## Fire in the film's light. The jinn throw it and he has a sign for it; here it burns as the falling stars do: a small white-hot heart, sparks that stay behind and
## cool, and its light on the sand and on them. What it does (where it flies, whom it hits) is the game's own (Fireball, Player's fire sign).
## (No class_name: this is only loaded where the game is.)

const K := FilmMirror.K
const OPEN := 0.5 / 24.0             ## so long the film's shutter is open, seconds
var play: Control                    ## film_play.gd
var hero: RefCounted                 ## film_hero.gd
var balls := {}                      ## the game's fireball -> [its heart, where it was, how old, how much larger than one of the small ones']
var hands := {}                      ## a jinn that is about to throw -> [the heart in its hand, where that is]
var gone: Array = []                 ## the last picture's hands that let go: where
var bursts: Array = []               ## [where, how old, how strong, how long, how much of it the smoke of the jinn takes (1)]
var _heart: Mesh
var _signed := false
var dice := RandomNumberGenerator.new()


func _init(p: Control, h: RefCounted) -> void:
	play = p
	hero = h
	dice.seed = 11
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 48
	m.rings = 24
	_heart = m


static func film(p: Vector3) -> Vector3:         ## the game's place -> the film's (film axes)
	return FilmBoy.to_film(p) * K - Vector3(0, 0, FilmGround.UP * K)


func _flame() -> MeshInstance3D:
	var g := MeshInstance3D.new()
	g.mesh = _heart
	g.material_override = play.scene.solid(7)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	play.scene.add_child(g)
	return g


## Carried or thrown (at `v`) it is a streak on film. The look's own smear goes square by square, and on something this bright the squares show: so it
## is drawn as long as its way while the shutter is open, dimmer by as much, and the look is told that it stands still.
func _put(g: MeshInstance3D, p: Vector3, way: Vector3, r: float, long: float, bright: float, great: bool, v: Vector3) -> void:
	var z := (FilmBoy.from_film(way).normalized() if way.length() > 1e-4 else Vector3.UP) * r * long
	var d := FilmBoy.from_film(v) * (OPEN * 0.5)
	z += d if d.dot(z) >= 0.0 else -d
	var l := z.length()
	z /= l
	var x := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	g.transform = Transform3D(Basis(x * r, z.cross(x) * r, z * l), FilmBoy.from_film(p))
	g.set_instance_shader_parameter("u_flame", Vector4(bright * r * long / l, float(great), 0, 0))
	RenderingServer.instance_teleport(g.get_instance())


## one spark: how it flies, how long it glows
func ember(p: Vector3, v: Vector3, hot: float, big: float, life: float, ago := 0.0) -> void:
	play.spray.grain(p, v, dice.randf_range(0.10, 0.45), -hot, big, life, ago)


func clear() -> void:
	for b: Array in balls.values():
		b[0].queue_free()
	for h: Array in hands.values():
		h[0].queue_free()
	gone.clear()
	balls.clear()
	hands.clear()
	bursts.clear()


## once a picture. What burns now, for the lamps of the land: [where, strength a metre away, how wide]
func step(dt: float, n: float) -> Array:
	var burning := []
	var breathes := 1.0 + 0.10 * sin(n * 31.0) + 0.07 * sin(n * 53.0 + 1.0)
	# in the hand of the one that is about to throw it grows
	gone.clear()
	for j: Variant in hands.keys():
		if not is_instance_valid(j) or not _winds_up(j):
			gone.append(hands[j][1])
			hands[j][0].queue_free()
			hands.erase(j)
	for j: Variant in hero.foes.living(true):
		if not _winds_up(j):
			continue
		if not hands.has(j):
			hands[j] = [_flame(), Vector3.ZERO]
		var part: float = clampf(float(j.state_time) / 0.85, 0.05, 1.0)
		var s: float = float(j.visual_scale) / 0.75
		var ink: Node3D = hero.foes.ink_of(j)
		var p: Vector3 = ink.in_hand("r", 0.07 * s) if ink else film(j.global_position + Vector3(0, 1.62 * s, 0) + j._forward() * 0.30 * s + j.global_basis.x * 0.32 * s)
		var went: Vector3 = (p - (hands[j][1] as Vector3)) / maxf(dt, 1e-4) if hands[j][1] != Vector3.ZERO else Vector3.ZERO
		hands[j][1] = p
		# (carried through the air its flame streams behind it)
		var lean := (Vector3.DOWN if s > 2.0 else Vector3.UP) * 1.2 + (went if s > 2.0 else -went) * 0.35
		_put(hands[j][0], p, lean, 0.055 * part * breathes * (1.5 * sqrt(s) if s > 2.0 else 1.0), 1.4, 10.0 if s > 2.0 else 22.0, s > 2.0, went)
		for i in dice.randi_range(1, 3):
			ember(p, went * 0.35 + Vector3(dice.randfn(0, 0.35), dice.randfn(0, 0.35), dice.randf_range(0.2, 1.1)), 1.6, dice.randf_range(0.2, 0.7), dice.randf_range(0.25, 0.6))
		burning.append([p, 2.4 * part * part * breathes, 0.05])
	# those that fly
	var there := {}
	for f: Node3D in play.get_tree().get_nodes_in_group("fireball"):
		if f._done:
			continue
		var p := film(f.get_global_transform_interpolated().origin)
		if balls.has(f) and p.z < play.scene.land.height(Vector2(p.x, p.y)) + 0.06:      # (this sand is no wall of the game's: without this it would fly on beneath it)
			f._explode()
			continue
		there[f] = true
		if not balls.has(f):
			var from := Vector3.ZERO                                              # (the picture's hand is not to the finger's breadth where the game's is: the ball comes from the one that is seen)
			for h: Vector3 in gone:
				if (h - p).length() < 1.4 * f.scale.x and (from == Vector3.ZERO or (h - p).length() < from.length()):
					from = h - p
			balls[f] = [_flame(), p + from, 0.0, sqrt(f.scale.x) if f.scale.x > 2.0 else 1.0, from]
			if f.scale.x > 2.0:
				Juice.play("fire", f.global_position, 0.5, 5.0)
		var b: Array = balls[f]
		var big: float = b[3]
		p += (b[4] as Vector3) * (1.0 - smoothstep(0.0, 0.16, float(b[2])))
		var v: Vector3 = (p - (b[1] as Vector3)) / maxf(dt, 1e-4) if b[2] > 0.0 else FilmBoy.to_film(f.dir) * Fireball.SPEED * K
		_put(b[0], p, v, 0.075 * breathes * (1.5 * big if big > 1.0 else 1.0), 1.9 if big <= 1.0 else 1.3, 12.0 if big > 1.0 else 40.0, big > 1.0, v)
		var many := int(dt * 520.0 * big) + 1
		for i in many:
			var back := dice.randf()
			var side := Vector3(dice.randfn(0, 1), dice.randfn(0, 1), dice.randfn(0, 1))
			ember(p.lerp(b[1], back) + side * 0.030 * big, v * dice.randf_range(0.05, 0.55) + side * 0.45 * big + Vector3(0, 0, 0.5), dice.randf_range(1.2, 3.4), dice.randf_range(0.2, 1.0) * big, dice.randf_range(0.22, 0.80) * big, dt * back)
		b[1] = p
		b[2] += dt
		burning.append([_outside(p), _not_blinding(p, 5.0 * breathes * big * big), 0.075 * big])
	for f: Variant in balls.keys():
		if there.has(f):
			continue
		_burst(balls[f][1], balls[f][3])
		balls[f][0].queue_free()
		balls.erase(f)
	# his own sign: a cone out of the open hand
	var signs: bool = hero.player.state == Player.State.SIGN and hero.player.state_time >= float(Player.SIGN["windup"])
	if signs and not _signed:
		var go: Vector3 = hero.player._forward()
		var p := film(hero.player.sign_hand())
		var ahead := FilmBoy.to_film(go)
		for i in 420:
			var a := dice.randf() * TAU
			var o := tan(deg_to_rad(25.0)) * sqrt(dice.randf())
			var l := Vector3(-ahead.y, ahead.x, 0.0)
			var d := (ahead + l * cos(a) * o + Vector3(0, 0, sin(a) * o)).normalized()
			ember(p, d * dice.randf_range(3.5, 13.0), dice.randf_range(1.4, 4.2), dice.randf_range(0.25, 1.0), dice.randf_range(0.25, 0.85), dice.randf() * dt)
		bursts.append([p + ahead * 0.75, 0.0, 9.0, 0.42])
		play.spray.kick(Vector2(p.x, p.y) + Vector2(ahead.x, ahead.y) * 0.5, ahead * 2.0 + Vector3(0, 0, 0.4), 220, 0.25, 0.20)
	_signed = signs
	for b: Array in bursts:
		b[1] += dt
	bursts = bursts.filter(func(b: Array) -> bool: return b[1] < b[3])
	for b: Array in bursts:
		var t: float = b[1] / b[3]
		burning.append([_outside(b[0]), (_not_blinding(b[0], float(b[2])) if b[2] > 9.0 else float(b[2])) * (1.0 - t) * (1.0 - t), 0.12, b[4] if b.size() > 4 else 1.0])
	return burning


## a lamp lights him from outside: never nearer to the middle of him than an arm's length
func _outside(p: Vector3) -> Vector3:
	var c := film(hero.player.get_global_transform_interpolated().origin) + Vector3(0, 0, 0.72)
	var v := p - c
	var r := v.length()
	if r >= 0.95:
		return p
	if r < 0.05:
		v = FilmBoy.to_film(hero.player._forward())
		r = 1.0
	return c + v / r * 0.95


## ... and when a great one passes close over him, no stronger than one of the small ones would be: else his blue goes white
func _not_blinding(p: Vector3, strong: float) -> float:
	var r := (p - film(hero.player.get_global_transform_interpolated().origin) - Vector3(0, 0, 0.72)).length()
	return minf(strong, 2.4 * maxf(r, 0.95) * maxf(r, 0.95))


func _winds_up(j: Variant) -> bool:
	return j.state == Jinn.S.TELEGRAPH and j.current == "fireball" and not j.is_dead()


## it ends on him, on a wall, in the sand
func _burst(p: Vector3, big := 1.0) -> void:
	for i in int(300 * big):
		var d := Vector3(dice.randfn(0, 1), dice.randfn(0, 1), absf(dice.randfn(0, 1)) * 0.9 - 0.2).normalized()
		ember(p + d * 0.06 * big, d * dice.randf_range(1.0, 7.5) * big, dice.randf_range(1.0, 4.0), dice.randf_range(0.2, 1.0) * big, dice.randf_range(0.25, 0.95) * big)
	bursts.append([p, 0.0, 8.0 * big * big, 0.55 * sqrt(big)])
	if big > 1.0:
		Juice.play("fire", FilmBoy.from_film(p + Vector3(0, 0, FilmGround.UP * K)) / K, 0.42, 6.0)
	var over: float = p.z - play.scene.land.height(Vector2(p.x, p.y))
	if over < 0.9 * big:
		play.spray.ring(Vector2(p.x, p.y), 0.22 * big, 2.4 * big, int(160 * big * big), 0.25 * big)
