extends RefCounted
## What light a swung blade leaves on its way (look/cut.glsl): where the sword was, moment by moment, and a round way through those places, so that it is an arc also
## when a picture only comes 24 times a second and the blade has gone a third of a circle since the last one.

const STEP := 1.0 / 60.0
const KEPT := 13.0                     ## so many steps of the game's clock it is seen (look/cut.glsl knows the same as seconds)
const FROM := 0.17                     ## the blade begins, and ends, so far from the middle of the grip (film metres)
const TO := 0.905
const FINE := 0.075                    ## the arc's pieces turn no more than this, radians
var play: Control
var mirror: FilmMirror
var speed := 0.0                       ## of the tip from one picture to the next, metres a second
var _at: Array = []                    # one after the other: [when (steps), middle of the grip, how the sword is turned, how much of its light shows, metres a second]
var _last: Array = []                  # the picture before: when, tip, along
var _sent := 0


func _init(p: Control, m: FilmMirror) -> void:
	play = p
	mirror = m


func clear() -> void:
	_at.clear()
	_last.clear()
	speed = 0.0
	_send(PackedFloat32Array(), 0)


func _send(v: PackedFloat32Array, n: int) -> void:
	if n > 0 or _sent > 0:
		_sent = n
		play.scene.look.cut(v.to_byte_array(), n)


## the sword as it is in this picture
func step(hold: Transform3D) -> void:
	var when: float = mirror.when
	if not mirror.held or _last.size() > 0 and (when < _last[0] - 0.001 or when > _last[0] + 20.0):
		clear()
	if not mirror.held:
		return
	var tip := hold.origin + hold.basis.z * TO
	if _last.size() > 0:
		if when < _last[0] + 0.001:
			return
		speed = maxf(tip.distance_to(_last[1]), hold.basis.z.angle_to(_last[2]) * TO) / ((when - _last[0]) * STEP)
		while _at.size() > 0 and _at[-1][0] > _last[0]:                     # (it lay ahead of the last picture: how the film's hand holds the sword was not known yet)
			_at.pop_back()
	_last = [when, tip, hold.basis.z]
	var off := hold.origin - mirror.now_sword().origin                         # (the film's hand is not quite where the game's is)
	for q: Array in mirror.ticks:
		if _at.is_empty() or q[0] > _at[-1][0]:
			if _at.size() > 0 and q[0] > _at[-1][0] + 6.5:
				_at.clear()
			var h: Transform3D = mirror.film_sword(q[1])
			_at.append([q[0], h.origin + off, h.basis.get_rotation_quaternion(), q[2], 0.0])
	while _at.size() > 0 and _at[0][0] < when - KEPT - 8.0:
		_at.pop_front()
	var m := _at.size()
	if m < 3:
		_send(PackedFloat32Array(), 0)
		return
	for i in m:
		var a: Array = _at[maxi(i - 1, 0)]
		var b: Array = _at[mini(i + 1, m - 1)]
		var c: Array = _at[i]
		_at[i][4] = (_arc(a, c) + _arc(c, b)) / ((b[0] - a[0]) * STEP)
	var v := PackedFloat32Array()
	var n := 0
	var far := 0.0
	var before := Vector3.INF
	var most: int = play.scene.look.CUTS - 1
	for i in m - 1:
		var a: Array = _at[i]
		var b: Array = _at[i + 1]
		if b[0] < when - KEPT or a[0] >= when:
			continue
		var z: Array = _at[maxi(i - 1, 0)]
		var c: Array = _at[mini(i + 2, m - 1)]
		var till := minf((when - a[0]) / (b[0] - a[0]), 1.0)
		var qa: Quaternion = a[2]
		var qb: Quaternion = b[2]
		var parts := clampi(ceili(qa.angle_to(qb) * till / FINE), 1, 32)
		for k in range(0 if n == 0 else 1, parts + 1):
			var f := till * k / parts
			var tz: float = z[0] - a[0] if i > 0 else a[0] - b[0]
			var tc: float = c[0] - a[0] if i < m - 2 else 2.0 * (b[0] - a[0])
			var o := (a[1] as Vector3).cubic_interpolate_in_time(b[1], z[1], c[1], f, b[0] - a[0], tz, tc)
			var turn := Basis(qa.spherical_cubic_interpolate_in_time(qb, z[2], c[2], f, b[0] - a[0], tz, tc).normalized())
			var t := o + turn.z * TO
			if before != Vector3.INF:
				far += before.distance_to(t)
			before = t
			var g := o + turn.z * FROM
			v.append_array([g.x, g.y, g.z, (when - lerpf(a[0], b[0], f)) * STEP, t.x, t.y, t.z, smoothstep(9.0, 24.0, lerpf(a[4], b[4], f)) * lerpf(0.10, 1.0, lerpf(a[3], b[3], f)), turn.y.x, turn.y.y, turn.y.z, far])
			n += 1
	if n > most:
		v = v.slice((n - most) * 12)
		n = most
	_send(v, n if n > 1 else 0)
	if play.A.has("cuts"):
		var top := 0.0
		for i in n:
			top = maxf(top, v[i * 12 + 7])
		print("CUT %.3f: %d places, %.2f strong, tip %.1f m/s, cut %s, now %.2f, %s" % [play.night - 12.67, n, top, speed, _at[-1][3], when, _at.map(func(q: Array) -> String: return "%d:%.0f:%d" % [q[0], q[4], q[3]])])


## how far the tip goes from one place to the next
func _arc(a: Array, b: Array) -> float:
	var da := Basis(a[2] as Quaternion).z
	var db := Basis(b[2] as Quaternion).z
	return maxf(((a[1] as Vector3) + da * TO).distance_to((b[1] as Vector3) + db * TO), da.angle_to(db) * TO)
