class_name FilmNight
extends RefCounted
## The film's night: the moon, and every meteor's path, colour and strength by
## time (seconds of the film). Film axes: x west, y south, z up.

const GAIN := 0.23
const MOONC := Vector3(0.42, 0.64, 1.0)
const MOONE := 0.72
const HAZE := Vector3(0.0016, 0.0027, 0.0050)
const GOLD := Vector3(1.0, 0.58, 0.19)
const ROSE := Vector3(1.0, 0.23, 0.40)
const VIOLET := Vector3(0.62, 0.28, 1.0)
const ICE := Vector3(0.40, 0.72, 1.0)

static var EV: Array = [
	{"t": 13.05, "d": 1.15, "a": Vector2(-5, 24), "b": Vector2(17, 7), "c": GOLD, "p": 3.4, "soft": 0.06},
	{"t": 14.95, "d": 1.10, "a": Vector2(-21, 25), "b": Vector2(-47, 8), "c": ROSE, "p": 3.4, "soft": 0.06},
	{"t": 16.75, "d": 1.05, "a": Vector2(-2, 26), "b": Vector2(18, 9), "c": ICE, "p": 3.0, "soft": 0.06},
	{"t": 18.35, "d": 0.80, "a": Vector2(-41, 21), "b": Vector2(-22, 9), "c": VIOLET, "p": 2.6, "soft": 0.06},
	{"t": 19.62, "d": 1.35, "a": Vector2(-8, 25.5), "b": Vector2(25, 4.5), "c": Vector3(1.0, 0.42, 0.10), "p": 5.0, "soft": 0.05},
	{"t": 21.25, "d": 0.75, "a": Vector2(-43, 19), "b": Vector2(-25, 9), "c": ICE, "p": 2.4, "soft": 0.06},
	{"t": 22.30, "d": 2.75, "a": Vector2(-41, 6), "b": Vector2(33, 12), "via": Vector2(-5, 21.5), "c": Vector3(0.40, 0.74, 1.0),
		"cs": [[0.0, Vector3(0.40, 0.74, 1.0)], [0.30, Vector3(0.42, 0.70, 1.0)], [0.47, Vector3(0.62, 0.40, 1.0)], [0.59, Vector3(1.0, 0.42, 0.58)], [0.72, Vector3(1.0, 0.60, 0.22)], [1.0, Vector3(1.0, 0.38, 0.10)]],
		"p": 4.6, "soft": 0.035, "great": true}]

## the last of the lights that played on his face: it still shines for a third of a second after the cut to his back (only when the film itself is followed)
const AFTER := {"t": 10.62, "d": 2.25, "a": Vector2(34, 36), "b": Vector2(-6, 24), "c": Vector3(0.95, 0.97, 1.0), "p": 3.864, "share": 0.45, "soft": 0.2, "face": true}


static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func dirn(az: float, alt: float) -> Vector3:
	var a := deg_to_rad(az)
	var e := deg_to_rad(alt)
	return Vector3(-sin(a) * cos(e), -cos(a) * cos(e), sin(e))


static func path(e: Dictionary, u: float) -> Vector3:
	var a: Vector2 = e.a
	var b: Vector2 = e.b
	var q := a.lerp(b, u)
	if e.has("via"):
		var m: Vector2 = 2.0 * e.via - (a + b) / 2.0
		q = (1.0 - u) * (1.0 - u) * a + 2.0 * u * (1.0 - u) * m + u * u * b
	return dirn(q.x, q.y)


static func prog(e: Dictionary, t: float) -> float:
	var x := clampf((t - e.t) / e.d, 0.0, 1.0)
	return x if e.has("great") else 1.0 - pow(1.0 - x, 1.35)


static func _g(x: float, c: float, w: float) -> float:
	return exp(-((x - c) / w) * ((x - c) / w))


static func power(e: Dictionary, t: float) -> float:
	var x: float = t - e.t
	var d: float = e.d
	if e.has("face"):
		if x <= -0.03:
			return 0.0
		return ss(-0.03, 0.30, x) * (1.0 - ss(d - 0.135, d + 0.165, x)) * (1.0 + 0.045 * sin(x * 23.0 + 92.0) + 0.03 * sin(x * 41.0 + 184.0)) * (1.0 - 0.62 * ss(0.38 * d, 0.97 * d, x))
	if e.has("great"):
		if x <= 0.0:
			return 0.0
		var r := 0.34 * ss(0, 0.30, x) * ss(d + 0.30, d - 0.35, x) + 0.55 * _g(x, 0.62, 0.10) + _g(x, 1.42, 0.085) + 0.22 * _g(x, 2.05, 0.06) + 0.16 * _g(x, 2.3, 0.05)
		if x > 0.62:
			r += 0.30 * exp(-(x - 0.62) / 0.30)
		if x > 1.42:
			r += 0.62 * exp(-(x - 1.42) / 0.42)
		return r * (1.0 + 0.07 * sin(x * 61.0) + 0.05 * sin(x * 97.0 + 1.0))
	if x <= -0.02:
		return 0.0
	var s := float(int(round(float(e.get("own", e.t)) * 100.0)) % 97)               # (own: when it burns in the film)
	var q := ss(-0.02, 0.055, x) * exp(-maxf(x - 0.07, 0.0) / (d * 0.42)) * ss(d + 0.16, d * 0.72, x)
	q *= 1.0 + 0.16 * sin(x * 47.0 + s) * exp(-x / 0.3)
	if d > 0.6:
		q += 0.34 * _g(x, d * 0.40, 0.045)
	return q


static func colour(e: Dictionary, t: float) -> Vector3:
	if not e.has("cs"):
		return e.c
	var x := clampf((t - e.t) / e.d, 0.0, 1.0)
	var k: Array = e.cs
	for i in k.size() - 1:
		if x <= k[i + 1][0]:
			return (k[i][1] as Vector3).lerp(k[i + 1][1], (x - k[i][0]) / (k[i + 1][0] - k[i][0]))
	return k[-1][1]


## the glowing train behind a meteor in three parts, tail to head: [how strong, where, how long]
static func train(e: Dictionary, t: float) -> Array:
	var r := []
	var u1 := prog(e, t)
	var u0 := maxf(u1 - 0.55, 0.0)
	var c: Vector3 = (colour(e, t) * 0.8 + Vector3(0.2, 0.2, 0.2)) * (420.0 * float(e.p) / 4.0 * power(e, t))
	for part: Vector2 in [Vector2(0.0, 0.6), Vector2(0.6, 0.85), Vector2(0.85, 1.0)]:
		var sum := 0.0
		var mid := Vector3.ZERO
		var long := 0.0
		for i in 4:
			var k := lerpf(part.x, part.y, (i + 0.5) / 4.0)
			var h := (part.y - part.x) / 8.0
			var a := path(e, lerpf(u0, u1, k - h))
			var b := path(e, lerpf(u0, u1, k + h))
			var w := pow(k, 2.2) * 0.013 * (0.12 + 0.88 * pow(k, 1.5)) * a.distance_to(b)
			sum += w
			mid += (a + b) * 0.5 * w
			long += a.distance_to(b)
		r.append([c * sum, mid.normalized() if sum > 1e-9 else path(e, u1), long])
	return r


## the lights that burn at time t: [direction, colour, strength on the dunes, softness, event], strongest first
static func burning(t: float) -> Array:
	var r := []
	for e in EV:
		if e.t - 0.05 < t and t < e.t + e.d + 0.45:
			var p := power(e, t)
			if p > 1e-3:
				r.append([path(e, prog(e, t)), colour(e, t), e.p * p * GAIN, e.soft, e])
	r.sort_custom(func(a, b): return a[2] > b[2])
	return r


static func y9(d: Vector3) -> PackedFloat32Array:
	return PackedFloat32Array([0.282095, 0.488603 * d.y, 0.488603 * d.z, 0.488603 * d.x, 1.092548 * d.x * d.y, 1.092548 * d.y * d.z, 0.315392 * (3.0 * d.z * d.z - 1.0), 1.092548 * d.x * d.z, 0.546274 * (d.x * d.x - d.y * d.y)])


const BLINKS := [[13.9, 0.08, 0.02, 0.18], [16.2, 0.08, 0.02, 0.18]]        ## in the film: when, seconds to close, closed, to open

## how far his lids are closed: as in the film; after it every few seconds, never evenly
static func blink(t: float) -> float:
	var r := 0.0
	for b: Array in BLINKS:
		r = maxf(r, _lid(t - b[0], b[1], b[2], b[3]))
	var k := floorf((t - 18.0) / 3.9)
	if k >= 0.0:
		var x := t - 18.0 - k * 3.9
		r = maxf(r, _lid(x - 2.9 * fposmod(sin(k * 78.233 + 1.7) * 43758.5453, 1.0), 0.08, 0.02, 0.18))
		if fposmod(sin(k * 12.9898 + 4.1) * 43758.5453, 1.0) < 0.22:                          # now and then twice
			r = maxf(r, _lid(x - 2.9 * fposmod(sin(k * 78.233 + 1.7) * 43758.5453, 1.0) - 0.42, 0.07, 0.02, 0.16))
	return r


static func _lid(x: float, close: float, stay: float, open_: float) -> float:
	return smoothstep(0.0, close, x) * (1.0 - pow(smoothstep(close + stay, close + stay + open_, x), 0.8)) if x > 0.0 else 0.0
