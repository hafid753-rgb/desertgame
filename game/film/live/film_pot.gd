extends RefCounted
## Water jars for the film's light, in place of the journey's angular ones and as large as they are (so their bodies in the game still fit): turned on a wheel,
## a little out of true, two handles from the neck to the shoulder.
## (No class_name: this is only loaded where the game is.)

const SIDES := 40
const ROWS := 46
## how far from the middle and how high, from the foot up over the lip and down into the dark
const SHAPES := [
	[Vector2(0.0, 0.0), Vector2(0.27, 0.0), Vector2(0.36, 0.05), Vector2(0.55, 0.34), Vector2(0.63, 0.66), Vector2(0.53, 0.99), Vector2(0.33, 1.20), Vector2(0.285, 1.34), Vector2(0.35, 1.52), Vector2(0.415, 1.625), Vector2(0.40, 1.649),
		Vector2(0.355, 1.60), Vector2(0.25, 1.36), Vector2(0.28, 1.20), Vector2(0.42, 0.95), Vector2(0.0, 0.80)],
	[Vector2(0.0, 0.0), Vector2(0.20, 0.0), Vector2(0.27, 0.05), Vector2(0.45, 0.46), Vector2(0.555, 0.98), Vector2(0.47, 1.34), Vector2(0.28, 1.57), Vector2(0.235, 1.72), Vector2(0.29, 1.90), Vector2(0.345, 1.995), Vector2(0.33, 2.02),
		Vector2(0.285, 1.97), Vector2(0.20, 1.74), Vector2(0.23, 1.58), Vector2(0.36, 1.32), Vector2(0.0, 1.15)],
]
## a handle: from the neck, out, and down to the shoulder; half as thick
const HANDLES := [
	[Vector2(0.27, 1.36), Vector2(0.52, 1.44), Vector2(0.70, 1.27), Vector2(0.66, 1.05), Vector2(0.52, 0.94), 0.052],
	[Vector2(0.22, 1.74), Vector2(0.46, 1.82), Vector2(0.64, 1.64), Vector2(0.60, 1.42), Vector2(0.46, 1.32), 0.047],
]
static var _made := {}


static func _along(p: Array, t: float) -> Vector2:
	var i := clampi(int(t), 0, p.size() - 2)
	return (p[i] as Vector2).cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], t - i)


## kind 0 or 1; own: which one of a few it is
static func jar(kind: int, own: int) -> ArrayMesh:
	own %= 5
	if _made.has([kind, own]):
		return _made[[kind, own]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var shape: Array = SHAPES[kind]
	var a := own * 1.7 + kind
	for r in ROWS + 1:
		var q := _along(shape, float(r) / ROWS * (shape.size() - 1.0))
		for s in SIDES:
			var w := TAU * s / SIDES
			var wide := maxf(q.x, 0.0) * (1.0 + 0.014 * sin(2.0 * w + a) + 0.007 * sin(3.0 * w + 2.0 * a + q.y * 2.0))
			st.add_vertex(Vector3(cos(w) * wide + 0.012 * sin(q.y * 2.6 + a), maxf(q.y, 0.0), sin(w) * wide + 0.010 * sin(q.y * 2.1 + 2.0 * a)))
	for r in ROWS:
		for s in SIDES:
			var i := r * SIDES + s
			var j := r * SIDES + (s + 1) % SIDES
			for v: int in [i, j, j + SIDES, i, j + SIDES, i + SIDES]:
				st.add_index(v)
	var n := (ROWS + 1) * SIDES
	var bow: Array = HANDLES[kind].slice(0, 5)
	var thick: float = HANDLES[kind][5]
	for side: float in [-1.0, 1.0]:
		for r in 19:
			var t := r / 18.0 * 4.0
			var q := _along(bow, t)
			var way := (_along(bow, minf(t + 0.05, 4.0)) - _along(bow, maxf(t - 0.05, 0.0))).normalized()
			var out := Vector2(way.y, -way.x)
			var full := 1.0 + 0.45 * pow(absf(t / 2.0 - 1.0), 4.0)                          # (wider where the hand pressed it on)
			for s in 12:
				var w := TAU * s / 12.0
				var o := out * sin(w) * thick * 0.72 * full
				st.add_vertex(Vector3(cos(w) * thick * 1.15 * full, q.y + o.y, (q.x + o.x) * side))
		for r in 18:
			for s in 12:
				var i := n + r * 12 + s
				var j := n + r * 12 + (s + 1) % 12
				for v: int in ([i, j + 12, j, i, i + 12, j + 12] if side > 0.0 else [i, j, j + 12, i, j + 12, i + 12]):
					st.add_index(v)
		n += 19 * 12
	st.generate_normals()
	_made[[kind, own]] = st.commit()
	return _made[[kind, own]]
