extends RefCounted
## What grows round the water in the film's light, built from numbers: date palms with every leaflet, rushes, grass, low thorn bushes. All in the game's metres and axes,
## standing at the origin. COLOR: how light a leaf is, how dry, how far out in the crown it sits, 1: wood. UV2: which leaf (0..1), how far along it: the wind bends the ends.
## (No class_name: only loaded where a place is.)

const GOLD := 2.39996323

class Net:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var i := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, col: Color, uu: Vector2) -> int:
		v.append(p)
		n.append(nn)
		c.append(col)
		u.append(uu)
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		i.append(a)
		i.append(b)
		i.append(d)

	func mesh() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV2] = u
		a[Mesh.ARRAY_INDEX] = i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m


## a leaf that stands from p along `to`, `across` is its width at the widest (a third of the way), `down`: how far its tip hangs
static func _blade(q: Net, p: Vector3, to: Vector3, side: Vector3, across: float, face: Vector3, col: Color, u: Vector2, down := 0.0) -> void:
	var m := p + to * 0.36
	var tip := p + to - Vector3(0, down, 0)
	var a := q.add(p, face, col, u)
	var b := q.add(m - side * across * 0.5, (face - side * 0.35).normalized(), col, u)
	var d := q.add(m + side * across * 0.5, (face + side * 0.35).normalized(), col, u)
	var e := q.add(tip, face, col, u)
	q.tri(a, b, d)
	q.tri(b, e, d)


## Date palm. few: 1 near by, 2 and 4 farther off (every second, every fourth leaflet, so much wider). -> crown, trunk, and where the crown's middle is
static func palm(high: float, lean: Vector2, seed_: int, few := 1) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var trunk := Net.new()
	var rows := int(high / (0.045 * few))
	var sides := 16 if few == 1 else 8
	var middle := func(y: float) -> Vector3:
		var t := y / high
		return Vector3(lean.x * t * t, y, lean.y * t * t)
	for j in rows + 1:
		var y := high * j / rows
		for k in sides:
			var a := TAU * k / sides
			# the feet of all the leaves it has shed, in spirals: each stands out at its upper end
			var turn := a / TAU * 8.0
			var up := y / 0.135 + fmod(turn, 1.0) * 0.0 + (0.5 if int(floor(turn)) % 2 == 1 else 0.0)
			var in_ := absf(fmod(turn, 1.0) - 0.5) * 2.0
			var f := up - floorf(up)
			var out := (0.052 * f * f * (1.0 - in_ * in_ * 0.7)) * (0.75 + 0.5 * absf(sin(floorf(up) * 12.9 + floorf(turn) * 7.7)))
			var rad := 0.155 + 0.05 * exp(-y / 0.35) + 0.035 * smoothstep(high * 0.80, high, y) + out
			var d := Vector3(cos(a), 0, sin(a))
			trunk.add(middle.call(y) + d * rad, (d + Vector3(0, 0.25 - f * 0.5, 0)).normalized(), Color(0.25 + 0.55 * f, 0.6, smoothstep(high, high * 0.7, y), 1), Vector2(0, 0))
	for j in rows:
		for k in sides:
			var a := j * sides + k
			var b := j * sides + (k + 1) % sides
			trunk.tri(a, a + sides, b)
			trunk.tri(b, a + sides, b + sides)
	var q := Net.new()
	var top: Vector3 = middle.call(high)
	var leaves := 74
	for k in leaves:
		var age := (k + 0.5) / leaves                                       # 0: the youngest, upright in the middle
		var az := k * GOLD + r.randf_range(-0.12, 0.12)
		var way := Vector3(cos(az), 0, sin(az))
		var el := lerpf(1.42, -0.55, pow(age, 0.85)) + r.randf_range(-0.10, 0.10)
		var bend := lerpf(0.55, 1.25, age) + r.randf_range(-0.12, 0.18)
		var long := lerpf(1.9, 3.15, smoothstep(0.0, 0.3, age)) * r.randf_range(0.88, 1.08)
		var dry := smoothstep(0.86, 0.99, age) * r.randf_range(0.6, 1.0)
		var twist := r.randf_range(-0.5, 0.5)
		var steps := 20 if few == 1 else 10 if few == 2 else 6
		var p := top + way * (0.10 + 0.08 * age) + Vector3(0, 0.12 - 0.30 * age, 0)
		var id := fmod(k * 0.618034, 1.0)
		var pts := PackedVector3Array([p])
		var dirs := PackedVector3Array()
		for s in steps:
			var t := (s + 0.5) / steps
			var e := el - bend * pow(t, 1.35)
			var d := way * cos(e) + Vector3(0, sin(e), 0)
			dirs.append(d)
			p += d * long / steps
			pts.append(p)
		dirs.append(dirs[-1])
		var first := -1
		for s in steps + 1:                                                    # its stalk: broad and flat at the foot, a thread at the end
			var t := float(s) / steps
			var d := dirs[s]
			var side := d.cross(Vector3.UP).normalized()
			var up := side.cross(d).normalized()
			var wide := lerpf(0.045, 0.006, pow(t, 0.6))
			var col := Color(0.55, 0.35 + 0.65 * dry, clampf(0.2 + t, 0, 1), 0.6)
			for z: Vector3 in [side * wide, up * wide * 0.55, -side * wide]:
				var i := q.add(pts[s] + z, z.normalized(), col, Vector2(id, t))
				if first < 0:
					first = i
			if s > 0:
				var o := first + s * 3
				for m in 3:
					var a := o - 3 + m
					var b := o - 3 + (m + 1) % 3
					q.tri(a, a + 3, b)
					q.tri(b, a + 3, b + 3)
		var many := 56 / few
		for s in many:
			var t := lerpf(0.13, 0.995, pow((s + r.randf() * 0.6) / many, 0.92))
			var x := t * steps
			var j := mini(int(x), steps - 1)
			var at := pts[j].lerp(pts[j + 1], x - j)
			var d := dirs[j]
			var side := d.cross(Vector3.UP).normalized()
			var up := side.cross(d).normalized()
			var size := 0.46 * (sin(PI * pow(t, 0.62) * 0.93 + 0.12) * 0.85 + 0.12) * r.randf_range(0.85, 1.1)
			for h: float in [-1.0, 1.0]:
				if r.randf() < 0.05 + 0.25 * dry:
					continue
				var fan := r.randf_range(-0.20, 0.55) + 0.25 * sin(s * 2.1)               # they stand off the stalk at many angles, not flat like a feather
				var o := (side * h * cos(fan) + up * sin(fan)).normalized()
				var to := (o * lerpf(0.92, 0.35, t) + d * lerpf(0.55, 1.0, t)).normalized() * size
				var across := to.cross(up).normalized()
				var face := to.cross(across).normalized()
				if face.dot(up) < 0.0:
					face = -face
				_blade(q, at, to, (across + face * twist * 0.6).normalized(), 0.021 * few * (1.0 if few < 4 else 0.85), face,
					Color(clampf(r.randf_range(0.25, 0.8) - 0.25 * age, 0, 1), dry + 0.10 * r.randf() + 0.25 * smoothstep(0.93, 1.0, t), clampf(0.25 + 0.75 * t, 0, 1), 0), Vector2(id, t), size * (0.10 + 0.5 * dry))
	if few < 4:                                                                # dates, in heavy bunches under the crown
		for k in 5:
			var az := k * TAU / 5.0 + r.randf_range(-0.3, 0.3)
			var way := Vector3(cos(az), 0, sin(az))
			var a := top + way * 0.16 - Vector3(0, 0.05, 0)
			for s in 26 / few:
				var d := (way * r.randf_range(0.5, 1.0) + Vector3(r.randf_range(-0.35, 0.35), r.randf_range(-0.9, 0.15), r.randf_range(-0.35, 0.35))).normalized()
				_blade(q, a + way * 0.12, d * r.randf_range(0.45, 0.8), d.cross(Vector3.UP).normalized(), 0.030 * few, way, Color(0.15, 0.95, 0.35, 0.35), Vector2(0.5, 0.2), 0.22)
	return {"crown": q.mesh(), "trunk": trunk.mesh(), "middle": top + Vector3(0, 0.25, 0), "wide": 3.1}


## a clump of grass or rushes: many: blades, high, wide: how far they lean out; dry: 0..1; N: pieces of a blade; spread: how far apart they come out of the ground
static func clump(many: int, high: float, wide: float, dry: float, thick: float, seed_: int, N := 5, spread := 0.32) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var q := Net.new()
	for k in many:
		var az := r.randf() * TAU
		var way := Vector3(cos(az), 0, sin(az))
		var p := way.rotated(Vector3.UP, r.randf_range(-1.2, 1.2)) * wide * spread * sqrt(r.randf())
		var h := high * r.randf_range(0.55, 1.0)
		var out := r.randf_range(0.10, 1.0) * wide / high
		var side := way.cross(Vector3.UP).normalized().rotated(Vector3.UP, r.randf_range(-0.8, 0.8))
		var col := Color(r.randf_range(0.2, 0.9), clampf(dry + r.randf_range(-0.25, 0.25), 0, 1), 1, 0)
		var last := Vector2i(-1, -1)
		for s in N + 1:
			var t := float(s) / N
			var at := p + way * out * h * t * t + Vector3(0, h * (t - 0.32 * out * t * t * t), 0)
			var w := thick * (1.0 - pow(t, 2.2)) * 0.5 + 0.0004
			var face := (way * -1.0 * (1.0 - t * out) + Vector3(0, 0.25 + t * out, 0)).normalized()
			col.b = clampf(0.25 + t, 0, 1)
			var a := q.add(at - side * w, (face - side * 0.4).normalized(), col, Vector2(fmod(k * 0.618, 1.0), t))
			var b := q.add(at + side * w, (face + side * 0.4).normalized(), col, Vector2(fmod(k * 0.618, 1.0), t))
			if last.x >= 0:
				q.tri(last.x, a, last.y)
				q.tri(last.y, a, b)
			last = Vector2i(a, b)
	return q.mesh()


## a low bush: twigs that fork, each end with small leaves
static func bush(high: float, dry: float, seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var q := Net.new()
	var todo := []
	for k in 13:
		var az := k * GOLD + r.randf() * 0.4
		var el := r.randf_range(0.35, 1.3)
		todo.append([Vector3(cos(az), 0, sin(az)) * 0.04, Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el)), high * r.randf_range(0.42, 0.62), 0.011, 0, fmod(k * 0.618, 1.0)])
	while todo.size() > 0:
		var e: Array = todo.pop_back()
		var p: Vector3 = e[0]
		var d: Vector3 = e[1]
		var long: float = e[2]
		var end := p + d * long + Vector3(0, long * 0.06, 0)
		var side := d.cross(Vector3(0.31, 0.9, 0.2)).normalized()
		var up := side.cross(d).normalized()
		var t := clampf(p.length() / high, 0, 1)
		var col := Color(0.4, 0.8, clampf(0.3 + t, 0, 1), 1)
		var w: float = e[3]
		var i := q.add(p - side * w, up, col, Vector2(e[5], t))
		q.add(p + side * w, up, col, Vector2(e[5], t))
		q.add(end, up, col, Vector2(e[5], clampf(end.length() / high, 0, 1)))
		q.add(p + up * w, side, col, Vector2(e[5], t))
		q.add(p - up * w, side, col, Vector2(e[5], t))
		q.tri(i, i + 1, i + 2)
		q.tri(i + 3, i + 4, i + 2)
		if e[4] < 3:
			for k in 3 if e[4] < 2 else 2:
				var o := (d + Vector3(r.randf_range(-0.8, 0.8), r.randf_range(-0.35, 0.65), r.randf_range(-0.8, 0.8))).normalized()
				todo.append([p.lerp(end, r.randf_range(0.45, 0.98)), o, long * r.randf_range(0.5, 0.75), w * 0.6, e[4] + 1, e[5]])
		if e[4] >= 1:
			for k in int((1.0 - dry) * 9.0) + (1 if r.randf() < 0.5 else 0):
				var o := (d * 0.5 + Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 1), r.randf_range(-1, 1))).normalized()
				var s := o.cross(Vector3(0.2, 0.7, 0.4)).normalized()
				_blade(q, p.lerp(end, r.randf()), o * r.randf_range(0.018, 0.038), s, 0.011, s.cross(o).normalized(), Color(r.randf_range(0.2, 0.9), clampf(dry + r.randf_range(-0.2, 0.2), 0, 1), clampf(0.3 + end.length() / high, 0, 1), 0), Vector2(e[5], t))
	return q.mesh()
