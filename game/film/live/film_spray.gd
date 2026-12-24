class_name FilmSpray
extends RefCounted
## Sand that flies up from the sword he rides, from his feet, from a roll, a landing, a jinn: single grains (look/sparks.glsl draws them as it draws the sand
## that ran off the blade in the film) and the soft dust between them (look/air.glsl). Film axes, metres, metres a second.

const GRAINS := 18000                 ## the oldest make room for new ones
const PUFFS := 96
var look: FilmLook
var land: FilmLand
var wind := Vector3.ZERO
var night := 0.0
var dice := RandomNumberGenerator.new()
var _new := PackedFloat32Array()
var _at := 0
var _most := 0
var _dust := []


func _init(l: FilmLook, d: FilmLand) -> void:
	look = l
	land = d
	dice.seed = 5


## one grain: from where, how fast; `drag` seconds until the air has it (small: dust, large: a heavy grain); how bright, how big, how long it is seen; how long ago it left
func grain(p: Vector3, v: Vector3, drag: float, bright: float, big: float, life: float, ago := 0.0) -> void:
	if _new.size() < 12 * 6000:
		_new.append_array([p.x, p.y, p.z, night - ago, v.x, v.y, v.z, drag, bright, dice.randf() * TAU, big, life])


## a cloud of dust: middle, speed, half as wide, how thick (1: hardly anything is seen through it), how long it is seen; `drawn`: which way and how far it is drawn out
func puff(p: Vector3, v: Vector3, wide: float, thick: float, life: float, drawn := Vector3.ZERO) -> void:
	if _dust.size() >= PUFFS:
		_dust.pop_front()
	_dust.append([p, v, wide, thick, 0.0, life, dice.randf() * 200.0, wide, drawn])


func on_sand(x: float, y: float, over := 0.004) -> Vector3:
	return Vector3(x, y, land.height(Vector2(x, y)) + over)


## a foot, a hand, a body that comes down or pushes off: `v` is where it throws the sand
func kick(p: Vector2, v: Vector3, n: int, wide := 0.06, dust := 0.35) -> void:
	var s := v.length()
	for i in n:
		var a := dice.randf() * TAU
		var r := sqrt(dice.randf()) * wide
		var q := v * dice.randf_range(0.25, 1.15) + Vector3(cos(a), sin(a), 0.0) * s * dice.randf_range(0.0, 0.40) + Vector3(0, 0, s * dice.randf_range(0.0, 0.35))
		var fine := dice.randf()
		grain(on_sand(p.x + cos(a) * r, p.y + sin(a) * r), q, lerpf(0.05, 0.40, fine * fine), dice.randf_range(1.0, 3.2), dice.randf_range(0.2, 1.0), dice.randf_range(0.35, 0.95))
	if dust > 0.0:
		puff(on_sand(p.x, p.y, 0.04), v * 0.35 + Vector3(0, 0, 0.15), wide * 1.2 + 0.02, dust * 0.75, 0.9, Vector3(v.x, v.y, 0.0) * 0.07)


## all round: he lands, a jinn comes up or falls
func ring(p: Vector2, wide: float, speed: float, n: int, dust := 0.5) -> void:
	for i in n:
		var a := dice.randf() * TAU
		var r := wide * dice.randf_range(0.6, 1.1)
		var o := Vector3(cos(a), sin(a), 0.0)
		grain(on_sand(p.x + o.x * r, p.y + o.y * r), o * speed * dice.randf_range(0.2, 1.0) + Vector3(0, 0, speed * dice.randf_range(0.15, 0.9)), dice.randf_range(0.06, 0.35), dice.randf_range(1.0, 3.0), dice.randf_range(0.2, 1.0), dice.randf_range(0.4, 1.1))
	if dust > 0.0:
		var grain_ := dice.randf() * 200.0
		for i in 9:                                                               # (flat, thrown outwards, all of one grain: a low crown, not a ball)
			var a := i * TAU / 9.0 + dice.randf_range(-0.3, 0.3)
			var o := Vector3(cos(a), sin(a), 0.0)
			puff(on_sand(p.x + o.x * wide * 0.85, p.y + o.y * wide * 0.85, 0.03), o * speed * dice.randf_range(0.35, 0.75) + Vector3(0, 0, dice.randf_range(0.10, 0.35)), wide * 0.27 + 0.035, dust * 0.62, dice.randf_range(0.9, 1.5), o * (wide * 0.35 + 0.05))
			_dust[-1][6] = grain_


## what the sword throws up behind him: its tail went from `a` to `b` on the sand; `v` how fast; `lean` -1..1 to which side he leans (1: his left), `dig` how hard it cuts
func wake(a: Vector2, b: Vector2, v: Vector2, lean: float, dig: float, dt: float) -> void:
	var s := v.length()
	if s < 1.0 or dt <= 0.0:
		return
	var f := Vector3(v.x, v.y, 0.0) / s
	var l := Vector3(-f.y, f.x, 0.0)                                              # (to his left: north is -y, west +x)
	var turn := absf(lean)
	for i in mini(int(dt * s * dig * 520.0), 900):
		var w := dice.randf()
		var sd := 1.0 if dice.randf() < 0.5 - 0.42 * lean else -1.0               # most of it flies to the outside
		var p := a.lerp(b, w) + Vector2(l.x, l.y) * sd * dice.randf_range(0.01, 0.10)
		var fan := pow(dice.randf(), 1.5)
		var q := f * s * dice.randf_range(0.02, 0.45) + l * sd * s * (0.03 + 0.26 * fan) * (0.7 + 0.9 * turn) + Vector3(0, 0, s * (0.05 + 0.22 * fan) * dice.randf_range(0.5, 1.2) * (0.75 + 0.7 * turn))
		var fine := dice.randf()
		grain(on_sand(p.x, p.y), q, lerpf(0.05, 0.42, fine * fine), dice.randf_range(0.8, 3.4), dice.randf_range(0.15, 1.0), dice.randf_range(0.5, 1.25), dt * (1.0 - w))
	_owed += dt * clampf(s / 0.21, 8.0, 44.0)                                      # (close enough together to be one plume, all of one grain)
	var many := int(_owed)
	_owed -= many
	for i in many:
		var p := a.lerp(b, (i + 0.5) / many)
		var sd := (1.0 if dice.randf() < 0.5 - 0.42 * lean else -1.0) * dice.randf_range(0.2, 1.0)
		puff(on_sand(p.x, p.y, 0.05), f * s * 0.22 + l * sd * s * 0.12 * (0.7 + turn) + Vector3(0, 0, s * dice.randf_range(0.04, 0.10) * (0.7 + turn)), dice.randf_range(0.065, 0.10), clampf(0.10 + 0.26 * dig, 0.1, 0.5) * dice.randf_range(0.45, 0.60), dice.randf_range(1.0, 1.7), f * clampf(s * 0.045, 0.1, 0.45))
		_dust[-1][6] = 17.3

## a foot that slides over the sand from `a` to `b`, at the speed `v`: it pushes a wave up before it, which falls away to both sides, and leaves dust behind
func plough(a: Vector2, b: Vector2, v: Vector2, dig: float, dt: float) -> void:
	var s := v.length()
	if s < 1.0 or dt <= 0.0:
		return
	var f := Vector3(v.x, v.y, 0.0) / s
	var l := Vector3(-f.y, f.x, 0.0)
	for i in mini(int(dt * s * dig * 300.0), 300):
		var w := dice.randf()
		var sd := 1.0 if dice.randf() < 0.5 else -1.0
		var fan := pow(dice.randf(), 1.4)
		var p := a.lerp(b, w) + Vector2(l.x, l.y) * sd * dice.randf_range(0.0, 0.07) + Vector2(f.x, f.y) * 0.08
		var q := f * s * dice.randf_range(0.25, 0.95) + l * sd * s * (0.02 + 0.24 * fan) + Vector3(0, 0, s * (0.03 + 0.17 * fan) * dice.randf_range(0.4, 1.2))
		var fine := dice.randf()
		grain(on_sand(p.x, p.y), q, lerpf(0.05, 0.40, fine * fine), dice.randf_range(0.8, 3.2), dice.randf_range(0.15, 1.0), dice.randf_range(0.4, 1.0), dt * (1.0 - w))
	_due += dt * clampf(s / 0.30, 6.0, 30.0)
	while _due >= 1.0:
		_due -= 1.0
		var p := a.lerp(b, dice.randf())
		puff(on_sand(p.x, p.y, 0.05), f * s * 0.30 + l * dice.randf_range(-0.12, 0.12) * s + Vector3(0, 0, s * dice.randf_range(0.03, 0.08)), dice.randf_range(0.06, 0.10), clampf(0.30 * dig, 0.1, 0.4) * dice.randf_range(0.7, 1.2), dice.randf_range(0.8, 1.3), f * s * 0.05)
		_dust[-1][6] = 17.3


var _due := 0.0
var _owed := 0.0
var _lens := Vector3.INF


## once a picture, after everything has asked; `lens`: where it stands now
func step(dt: float, n: float, w: Vector3, lens := Vector3.INF) -> void:
	wind = w
	night = n
	var goes := (lens - _lens) / dt if dt > 0.0 and lens != Vector3.INF and _lens != Vector3.INF and lens.distance_to(_lens) < 2.0 else Vector3.ZERO
	_lens = lens
	var open_ := minf(dt, 1.0 / 24.0) * 0.5 * 0.29                                  # (what moves evenly for that long is as wide as this bell)
	for d: Array in _dust:
		d[4] += dt
		var v: Vector3 = d[1]
		v = v.lerp(wind * 0.33 + Vector3(0, 0, 0.05), 1.0 - exp(-dt / 0.28))
		d[1] = v
		d[0] += v * dt
		var g: float = land.height(Vector2(d[0].x, d[0].y)) + d[2] * 0.45
		d[0].z = maxf(d[0].z, g)
		d[2] = d[7] * (1.0 + 4.2 * (1.0 - exp(-d[4] / 0.9))) + 0.05 * d[4]
	_dust = _dust.filter(func(d: Array) -> bool: return d[4] < d[5])
	if look == null:
		return
	var b := PackedFloat32Array([_dust.size(), 0, 0, 0])
	for d: Array in _dust:
		var k: float = d[7] / d[2]
		var t: float = d[4] / d[5]
		var c: Vector3 = d[8]
		var past: Vector3 = (d[1] - goes) * open_
		c += past if c.dot(past) >= 0.0 else -past
		b.append_array([d[0].x, d[0].y, d[0].z, d[2], d[3] * k * sqrt(k) * smoothstep(-0.03, 0.15, d[4]) * (1.0 - t * t) / d[2], d[6], d[4], 0.0, c.x, c.y, c.z, 0.0])
	var parts := []
	var left := _new.size() / 12
	var from := 0
	while left > 0:
		var m := mini(left, GRAINS - _at)
		parts.append([_at * 48, _new.slice(from * 12, (from + m) * 12).to_byte_array()])
		_at = (_at + m) % GRAINS
		_most = mini(_most + m, GRAINS)
		from += m
		left -= m
	_new = PackedFloat32Array()
	look.flies(parts, _most, b.to_byte_array())


func clear() -> void:
	_new = PackedFloat32Array()
	_dust.clear()
	_at = 0
	_most = 0
	if look:
		look.flies([], 0, PackedFloat32Array([0, 0, 0, 0]).to_byte_array())
