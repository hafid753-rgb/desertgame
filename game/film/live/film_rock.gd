extends RefCounted
## Sandstone for the film's light, in place of the journey's boxes: broken blocks, and tables of rock with a cliff all round: beds of harder and softer stone that
## stand out and fall back, joints the water has widened, rubble at the foot. Everything goes into the journey's own heaps (JourneyWorld._heap) and is solid.
## (No class_name: this is only loaded where the game is.)

## What is worked out for a rock goes here first, on any core; put() lays it into the journey's heaps
class Piece:
	var key: String
	var at: Vector3                  ## which heap
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var above := PackedFloat32Array()
	var idx := PackedInt32Array()
	var color: Color

	func _init(key_: String, at_: Vector3, color_: Color) -> void:
		key = key_
		at = at_
		color = color_

	func put(v: Vector3, n: Vector3, h: float) -> void:
		verts.append(v)
		norms.append(n)
		above.append(h)


static func ready_() -> void:        ## (before several threads ask for them)
	for n in [4, 6, 11, 16]:
		_sides(n)


## the heap's own numbers, out of all the pieces that lie in it (any core)
static func pile(verts: PackedVector3Array, norms: PackedVector3Array, tints: PackedColorArray, above: PackedVector2Array, idx: PackedInt32Array, of: Array) -> Array:
	for p: Piece in of:
		var o := verts.size()
		var n := p.verts.size()
		verts.append_array(p.verts)
		norms.append_array(p.norms)
		tints.resize(o + n)
		above.resize(o + n)
		for i in n:
			tints[o + i] = p.color
			above[o + i] = Vector2(0.0, p.above[i])
		var k := idx.size()
		var q := p.idx
		idx.resize(k + q.size())
		for i in q.size():
			idx[k + i] = q[i] + o
	return [verts, norms, tints, above, idx]


static var _net := {}                ## the net a block is made of, by how fine it is: [directions, triangles, for each corner the first one that lies there]


## the six sides of a cube, each n x n, as directions
static func _sides(n: int) -> Array:
	if _net.has(n):
		return _net[n]
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for f: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.UP, Vector3.BACK, Vector3.RIGHT],
			[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT], [Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
		var o := v.size()
		for j in n + 1:
			for i in n + 1:
				var a := tan((float(i) / n * 2.0 - 1.0) * PI / 4.0)
				var b := tan((float(j) / n * 2.0 - 1.0) * PI / 4.0)
				v.append(((f[0] as Vector3) + (f[1] as Vector3) * a + (f[2] as Vector3) * b).normalized())
		for j in n:
			for i in n:
				var q := o + j * (n + 1) + i
				var turned: bool = (v[q + 1] - v[q]).cross(v[q + n + 2] - v[q]).dot(f[0]) > 0.0      # (clockwise, seen from outside)
				ix.append_array([q, q + n + 2, q + 1, q, q + n + 1, q + n + 2] if turned else [q, q + 1, q + n + 2, q, q + n + 2, q + n + 1])
	var first := {}
	var twin := PackedInt32Array()
	for i in v.size():
		var c := Vector3i((v[i] * 4096.0).round())
		if not first.has(c):
			first[c] = i
		twin.append(first[c])
	_net[n] = [v, ix, twin]
	return _net[n]


## a block as it broke out of the cliff: the box it fills, some corners gone, the edges worn
static func block(key: String, at: Transform3D, size: Vector3, color: Color, ground: float) -> Array:      # [pieces, the points of its body]
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector3i(at.origin * 100.0))
	var half := size * 0.5
	var planes: Array[Vector3] = []                                            # (way / how far from the middle)
	for a: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var n := (a + Vector3(r.randf_range(-0.11, 0.11), r.randf_range(-0.09, 0.09), r.randf_range(-0.11, 0.11))).normalized()
		planes.append(n / (absf(a.dot(half)) * r.randf_range(0.90, 1.06)))
	for k in r.randi_range(4, 7):
		var n := Vector3(r.randf_range(-1, 1), r.randf_range(-0.7, 1), r.randf_range(-1, 1)).normalized()
		planes.append(n / ((absf(n.x) * half.x + absf(n.y) * half.y + absf(n.z) * half.z) * r.randf_range(0.70, 0.94)))
	var big := maxf(size.x, maxf(size.y, size.z))
	var net := _sides(16 if big > 2.6 else 11 if big > 1.4 else 6 if big > 0.6 else 4)
	var worn := r.randf_range(9.0, 15.0) * clampf(big * 0.7, 1.0, 2.0)          # (how sharp its edges still are)
	var bed := big * r.randf_range(0.14, 0.24) if big > 1.4 else 0.0            # it lay in the cliff as a stack of beds
	var from := r.randf() * 40.0
	var rough := FastNoiseLite.new()
	rough.seed = r.randi() & 0xffff
	rough.frequency = 1.6 / big
	var heap := Piece.new(key, at.origin, color)
	var pts := PackedVector3Array()
	for d: Vector3 in net[0]:
		var s := 0.0
		for n in planes:
			var c := d.dot(n)
			if c > 0.0:
				s += pow(c, worn)
		var p := d * pow(s, -1.0 / worn)
		p += p * 0.05 * rough.get_noise_3dv(p) + p * 0.03 * rough.get_noise_3dv(p * 3.7)
		if bed > 0.0:
			var q := p.y / bed + from + 0.35 * rough.get_noise_3dv(p * 0.8)
			var b := floorf(q)
			var out := 1.0 + (fposmod(sin(b * 91.7 + from) * 437.585, 1.0) - 0.5) * 0.13 - 0.045 * (1.0 - smoothstep(0.0, 0.2, minf(q - b, b + 1.0 - q)))
			p.x *= out
			p.z *= out
		pts.append(p)
	var norm := PackedVector3Array()
	norm.resize(pts.size())
	var ix: PackedInt32Array = net[1]
	var twin: PackedInt32Array = net[2]
	for t in range(0, ix.size(), 3):
		var f := (pts[ix[t + 2]] - pts[ix[t]]).cross(pts[ix[t + 1]] - pts[ix[t]])
		for k in 3:
			norm[twin[ix[t + k]]] += f
	for i in pts.size():
		var v := at * pts[i]
		heap.put(v, at.basis * norm[twin[i]].normalized(), v.y - ground)
	heap.idx = ix
	return [[heap], pts]


## a table of rock. out: its outline from above (journey metres: x, z), top: how high its lip stands, foot: how far the rubble reaches, step: a corner every so many metres,
## bays: how far the cliff runs in and out, fine: 1 for a great cliff, less for a small rock (its beds and joints are smaller)
static func table(terrain: JourneyTerrain, key: String, out: PackedVector2Array, top: float, foot: float, step: float, own: int, bays := 3.0, color := Color.WHITE, fine := 1.0) -> Array:      # [pieces, the triangles of its body]
	var noise := FastNoiseLite.new()
	noise.seed = own
	noise.frequency = 1.0
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var r := RandomNumberGenerator.new()
	r.seed = own
	# the outline: evenly spaced, its corners worn round
	var p := PackedVector2Array()
	for i in out.size():
		var a := out[i]
		var b := out[(i + 1) % out.size()]
		var k := maxi(1, roundi(a.distance_to(b) / step))
		for j in k:
			p.append(a.lerp(b, float(j) / k))
	var n := p.size()
	for t in (14 if fine >= 1.0 else 3):
		var q := p.duplicate()
		for i in n:
			p[i] = (q[posmod(i - 1, n)] + q[i] * 2.0 + q[(i + 1) % n]) * 0.25
	var area := 0.0
	for i in n:
		area += p[i].cross(p[(i + 1) % n])
	var way := PackedVector2Array()
	for i in n:
		var t := (p[(i + 3) % n] - p[posmod(i - 3, n)]).normalized()
		way.append(Vector2(t.y, -t.x) * signf(area))
	var ground := PackedFloat32Array()
	var least := INF
	for i in n:
		p[i] += way[i] * (noise.get_noise_2dv(p[i] * 0.022 / fine) * bays + noise.get_noise_2dv(p[i] * 0.075 / fine + Vector2(90, 0)) * bays * 0.4)
		ground.append(terrain.height(p[i].x, p[i].y))
		least = minf(least, ground[i])
	# its beds, from below: where each begins, how hard it is
	var beds := []
	var y := least - 3.0 * fine
	while y < top - 0.6 * fine:
		beds.append([y, r.randf()])
		y += r.randf_range(1.0, 3.1) * fine
	var rows: Array = []                                                       # [how high, which bed]
	for b in beds.size():
		var y0: float = beds[b][0]
		var y1: float = beds[b + 1][0] if b + 1 < beds.size() else top
		rows.append([y0 + 0.07 * fine, b])
		rows.append([lerpf(y0, y1, 0.33), b])
		rows.append([lerpf(y0, y1, 0.72), b])
		rows.append([y1 - 0.09 * fine, b])
	var nr := rows.size()
	var v := PackedVector3Array()
	var rubble := foot * 0.66                                                   # (it lies as steep as it can: 34 degrees)
	for k in nr:
		var h: float = rows[k][0]
		var b: int = rows[k][1]
		var hard: float = beds[b][1]
		for i in n:
			var along := i * step / fine
			var over := h - ground[i]
			var hh := h / fine
			var f := (hard - 0.5) * 1.15 + noise.get_noise_2d(along * 0.055, b * 17.0) * 0.75 + noise.get_noise_2d(along * 0.33, hh * 0.55) * 0.34 + noise.get_noise_2d(along * 0.9 + 40.0, hh * 1.7) * 0.13
			f -= pow(1.0 - absf(noise.get_noise_2d(along * 0.075, hh * 0.012 + 300.0)), 9.0) * 1.9      # joints
			f *= fine
			f -= over * 0.075
			var last := clampf((h - top) / (1.3 * fine) + 1.0, 0.0, 1.0)
			f -= 0.75 * fine * last * last
			if over < rubble:
				var t := 1.0 - over / rubble
				f += foot * pow(t, 1.15) + (noise.get_noise_2d(along * 0.42 + 700.0, hh * 0.7) * 0.42 + noise.get_noise_2d(along * 1.3, hh * 1.9 + 70.0) * 0.16) * fine * minf(t * 3.0, 1.0)
			var at := p[i] + way[i] * f
			v.append(Vector3(at.x, h + (noise.get_noise_2dv(p[i] * 0.05 / fine + Vector2(0, 500)) * 0.9 - 0.4) * fine * last, at.y))
	# over the lip and inwards
	for q: Array in [[1.1, 0.22], [3.4, 0.35], [7.0, 0.30]]:
		for i in n:
			var e := v[(nr - 1) * n + i]
			var at := Vector2(e.x, e.z) - way[i] * float(q[0]) * fine
			v.append(Vector3(at.x, e.y + (float(q[1]) + noise.get_noise_2dv(at * 0.35 / fine) * 0.18) * fine, at.y))
	nr += 3
	var norm := PackedVector3Array()
	norm.resize(v.size())
	for k in nr:
		for i in n:
			var up := v[mini(k + 1, nr - 1) * n + i] - v[maxi(k - 1, 0) * n + i]
			var on := v[k * n + (i + 1) % n] - v[k * n + posmod(i - 1, n)]
			norm[k * n + i] = on.cross(up).normalized() * -signf(area)          # (outwards, under a ledge downwards)
	var faces := PackedVector3Array()
	var pieces := []
	for i0 in range(0, n, 24):                                                 # (in pieces, so that only what is in view is drawn)
		var i1 := mini(i0 + 24, n)
		var heap := Piece.new(key, v[(nr / 2) * n + i0], color)
		pieces.append(heap)
		var m := i1 - i0 + 1
		for k in nr:
			for i in range(i0, i1 + 1):
				var j := k * n + i % n
				heap.put(v[j], norm[j], v[j].y - ground[i % n])
		for k in nr - 1:
			for i in m - 1:
				var a := k * m + i
				var tri := [a, a + m + 1, a + 1, a, a + m, a + m + 1]
				if area > 0.0:                                                      # (clockwise, seen from outside)
					tri = [a, a + 1, a + m + 1, a, a + m + 1, a + m]
				for t: int in tri:
					heap.idx.append(t)
					faces.append(heap.verts[t])
	# the flat of it
	var lid := PackedVector2Array()
	for i in n:
		lid.append(Vector2(v[(nr - 1) * n + i].x, v[(nr - 1) * n + i].z))
	var flat := Geometry2D.triangulate_polygon(lid)
	if flat.is_empty():                                                          # (so far in, the outline of a great table crosses itself: laid out anew, and tucked in under the edge)
		for q: PackedVector2Array in Geometry2D.offset_polygon(lid, 0.5 * fine):
			if Geometry2D.is_polygon_clockwise(q) == Geometry2D.is_polygon_clockwise(lid) or q.size() < 3:
				var tri := Geometry2D.triangulate_polygon(q)
				var heap := Piece.new(key, Vector3(q[0].x, top, q[0].y), color)
				pieces.append(heap)
				for c in q:
					var i0 := 0
					for i in n:
						if lid[i].distance_squared_to(c) < lid[i0].distance_squared_to(c):
							i0 = i
					heap.put(Vector3(c.x, v[(nr - 1) * n + i0].y - 0.06 * fine, c.y), Vector3.UP, v[(nr - 1) * n + i0].y - ground[i0])
				for t in range(0, tri.size(), 3):
					var a := tri[t]
					var b := tri[t + 1]
					var c := tri[t + 2]
					if (q[b] - q[a]).cross(q[c] - q[a]) < 0.0:
						var x := b
						b = c
						c = x
					for k: int in [a, b, c]:
						heap.idx.append(k)
						faces.append(heap.verts[k])
	if not flat.is_empty():
		var heap := Piece.new(key, Vector3(lid[0].x, top, lid[0].y), color)
		pieces.append(heap)
		for i in n:
			heap.put(v[(nr - 1) * n + i], Vector3.UP, v[(nr - 1) * n + i].y - ground[i])
		for t in range(0, flat.size(), 3):
			var a := flat[t]
			var b := flat[t + 1]
			var c := flat[t + 2]
			if (lid[b] - lid[a]).cross(lid[c] - lid[a]) < 0.0:                         # (from above: x to the right, z down)
				var x := b
				b = c
				c = x
			for q: int in [a, b, c]:
				heap.idx.append(q)
				faces.append(heap.verts[q])
	return [pieces, faces]


## an uneven round outline
static func round_(at: Vector2, rx: float, rz: float, own: int) -> PackedVector2Array:
	var r := RandomNumberGenerator.new()
	r.seed = own
	var a0 := r.randf() * TAU
	var a1 := r.randf() * TAU
	var p := PackedVector2Array()
	for i in 40:
		var a := i / 40.0 * TAU
		var f := 1.0 + 0.10 * sin(2.0 * a + a0) + 0.08 * sin(3.0 * a + a1)
		p.append(at + Vector2(cos(a) * rx, sin(a) * rz) * f)
	return p
