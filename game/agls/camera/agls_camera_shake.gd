class_name AglsCameraShake
extends RefCounted
## AGLS's camera shakes (Blueprints/CameraSystem/CameraShakes/CamShake_*), all
## of UE's LegacyCameraShakePattern: an oscillator each for three turns
## (degrees), three moves (cm, in the camera's own frame) and the field of
## view, blended in and out. An oscillator's clock starts at 0 or somewhere
## in 0..2 pi and runs `frequency` a second; a sine or Perlin noise of it is
## the value.

## time, blend in, blend out; pitch, yaw, roll; forward, right, up; lens.
## Each [amplitude, frequency, starts at 0, Perlin].
const S := {
	"shot": [0.15, 0.01, 0.10, [1.0, 1.0, 1, 1], [], [1.0, 0.4, 1, 1], [], [], [1.0, 1.0, 1, 1], []],
	"hit": [0.30, 0.10, 0.10, [2.0, 1.0, 1, 1], [0.6571, 0.0, 1, 1], [2.6578, 0.6, 1, 1], [1.0, 0.0, 0, 0], [1.3164, 0.3143, 0, 1], [2.4175, 1.1638, 1, 1], []],
	"kill": [0.40, 0.16, 0.14, [2.0, 1.0, 1, 1], [], [2.0, 0.4, 1, 1], [1.0, 0.0, 0, 0], [1.0, 0.0, 0, 1], [2.0, 1.0, 1, 1], []],
	"mantle": [0.45, 0.014, 0.20, [3.0931, 0.8714, 1, 1], [0.8333, 2.8633, 1, 1], [1.0, 1.4, 1, 0], [0.7667, 3.2126, 0, 1], [0.5524, 0.9143, 0, 0], [-22.2207, 5.6081, 1, 1], [1.0686, 3.2702, 0, 1]],
	"fall": [0.45, 0.014, 0.20, [2.0, 0.7, 1, 1], [0.5, 1.7, 1, 1], [1.0, 1.4, 1, 0], [0.5, 2.0, 0, 1], [], [-12.0, 3.0, 1, 1], [0.9905, 2.4842, 0, 1]],
	"crash": [0.45, 0.014, 0.20, [3.0931, 0.8714, 1, 1], [0.8333, 2.8633, 1, 1], [1.0, 1.4, 1, 0], [0.7667, 3.2126, 0, 1], [0.5524, 0.9143, 0, 0], [-22.2207, 5.6081, 1, 1], [1.0686, 3.2702, 0, 1]],
	"blast": [0.50, 0.20, 0.30, [2.0, 50.0, 0, 0], [1.0, 66.0, 0, 0], [1.0, 35.0, 0, 0], [7.0, 4.0, 0, 0], [7.0, 4.0, 0, 0], [7.0, 3.0, 0, 0], []],
	"sprint": [0.20, 0.10, 0.10, [0.1, 0.1, 0, 0], [0.1, 0.1, 0, 0], [0.1, 0.1, 0, 0], [], [], [], []],
}
# (as many of Perlin's numbers as the longest shake reaches, and the random start)
const PERM := [151, 160, 137, 91, 90, 15, 131, 13, 201, 95, 96, 53, 194, 233, 7, 225, 140, 36, 103, 30, 69, 142, 8, 99, 37, 240, 21, 10, 23, 190, 6, 148]

var turn := Vector3.ZERO             # radians: pitch, yaw, roll
var move := Vector3.ZERO             # metres in the camera's frame (x right, y up, z back)
var lens := 0.0                      # degrees
var _on: Array = []


func play(what: String, much := 1.0) -> void:
	var start := []
	for q: Array in (S[what] as Array).slice(3):
		start.append(0.0 if q.is_empty() or q[2] else randf() * TAU)
	_on.append([what, 0.0, much, start])


func tick(dt: float) -> void:
	turn = Vector3.ZERO
	move = Vector3.ZERO
	lens = 0.0
	var i := 0
	while i < _on.size():
		var o: Array = _on[i]
		var s: Array = S[o[0]]
		o[1] += dt
		var t: float = o[1]
		if t >= float(s[0]):
			_on.remove_at(i)
			continue
		var w: float = o[2] * minf(clampf(t / float(s[1]), 0.0, 1.0), clampf((float(s[0]) - t) / float(s[2]), 0.0, 1.0))
		var v := []
		for k in 7:
			var q: Array = s[3 + k]
			if q.is_empty():
				v.append(0.0)
				continue
			var x: float = o[3][k] + t * float(q[1])
			v.append(float(q[0]) * (noise(x) if q[3] else sin(x)) * w)
		turn += Vector3(deg_to_rad(v[0]), -deg_to_rad(v[1]), -deg_to_rad(v[2]))
		move += Vector3(v[4], v[5], -v[3]) * 0.01
		lens += v[6]
		i += 1


## FMath::PerlinNoise1D.
static func noise(x: float) -> float:
	var f := floorf(x)
	var i := int(f) & 31
	var u := x - f
	var a: float = _grad(PERM[i]) * u
	var b: float = _grad(PERM[(i + 1) & 31]) * (u - 1.0)
	return 2.0 * lerpf(a, b, u * u * u * (u * (u * 6.0 - 15.0) + 10.0))


static func _grad(h: int) -> float:
	var k := h & 15
	return (float(k) - 8.0) / 8.0 if k < 8 else (float(k) - 7.0) / 8.0
