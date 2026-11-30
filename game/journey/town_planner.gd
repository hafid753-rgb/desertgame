class_name TownPlanner
extends RefCounted
## Settlement planner: a port of OpenCastle's castle-forge planner
## (MIT, (c) 2026 OpenCastle contributors, github.com/wrong-nebula/opencastle,
## castle-forge/src/town/geom.js, castle.js, town.js), re-dressed as a
## Saharan ksar and its town. The plan is plain data; journey_world.gd builds
## it in the game's own mud architecture (_mud_block, _arch, _house).
##
## What is OpenCastle's, kept as it lays a town out:
##   * the LAND RASTER: a 1 m grid of what each cell already is (street,
##     castle, court, square, plot, building); every placement asks it first,
##     so nothing is laid over anything else (geom.js Raster);
##   * the ENCLOSURE: a quad or rough polygon round the centre; its edges'
##     outward normals; the GATE on the edge looking most toward the town;
##     TOWERS at the corners and every `tower_every` metres along the sides;
##     CURTAINS between consecutive nodes ending inside the towers (r*0.55);
##     each carried down to the lowest ground outside it (`foot`) (castle.js);
##   * the KEEP at the corner farthest from the gate, slid toward the centre
##     until it stands clear (placeKeep); buildings with their BACKS AGAINST
##     THE CURTAINS, longest curtains first, the gate's side last
##     (placeBailey); the CHAPEL turned east, spiralling out from the centre
##     until it fits (chapel); the WELL in the open (well);
##   * WALK: a street grows step by step toward a heading, bending a little,
##     turning along the slope where the ground rises more than 1 in 10, and
##     turning aside from anything built (town.js walk);
##   * the MAIN STREET out of the gate, the MARKET on it, ROADS out of the
##     market, LANES off every street that end where they meet another;
##   * PLOTS cut square to every street front, convex, their sides near
##     square to the front, sharing sides round bends, a building on each
##     at its street front (plotsAlong, building).
## What is the Sahara's (instead of a French castle town):
##   * the enclosure is a ksar's: battered mud curtains, square tapering
##     corner towers; the keep is the AGADIR (the fortified granary);
##   * the chapel is the MOSQUE, its qibla wall to the east (+x) (Mecca lies
##     a little north of due east of the western Sahara: ~85-95 deg);
##   * the houses are courtyard houses: a block at the street front, the rest
##     of the plot walled as its courtyard (wust ad-dar), now and then a room
##     at the back; plots are shallower (12-22 m) than a burgage;
##   * no ditch, no terrain edits: the baked dunes stay as they are, every
##     building stands on the highest ground under it with its foundation
##     taken down to the lowest (OpenCastle's `site.base`), and a plot on
##     ground falling more than 2.45 m under the house is left empty.

enum L { FREE, STREET, CASTLE, COURT, SQUARE, PLOT, BUILDING, YARD }
const WIDTH := {"main": 6.0, "road": 5.0, "street": 4.4, "lane": 3.0, "ring": 4.4}

var terrain                     # height(x, z), normal_at(x, z)
var r := RandomNumberGenerator.new()
var size := 320.0
var origin := Vector2.ZERO
var w := 320
var cells := PackedByteArray()

var items: Array = []           # {kind, ...} (see the build in journey_world.gd)
var streets: Array = []         # {pts: PackedVector2Array, kind, width}
var plots: Array = []
var ksar := {}
var market := Vector2.ZERO
var square := PackedVector2Array()
var zone_c := Vector2.ZERO
var zone_r := 80.0
var _fps: Array = []             # footprints built so far (exact, under the raster)


func _init(t, centre: Vector2, seed_value: int, map_size: float = 320.0) -> void:
	terrain = t
	origin = centre
	size = map_size
	w = int(ceil(size))
	cells.resize(w * w)
	r.seed = seed_value


func hgt(p: Vector2) -> float:
	return terrain.height(p.x, p.y)


func between(a: float, b: float) -> float:
	return a + (b - a) * r.randf()


func pick(arr: Array):
	return arr[r.randi() % arr.size()]


# --- plane geometry (geom.js) ------------------------------------------------------
# points are Vector2(x, z); +x east, +z south (as OpenCastle's)

static func perp(a: Vector2) -> Vector2:
	return Vector2(-a.y, a.x)


static func dir(a: float) -> Vector2:
	return Vector2(cos(a), sin(a))


## The yaw that turns a building's +Z (its front) to face v (Godot's
## Basis(UP, yaw) maps +Z to (sin yaw, cos yaw): the same convention).
static func yaw_facing(v: Vector2) -> float:
	return atan2(v.x, v.y)


static func local_pt(o: Vector2, yaw: float, x: float, z: float) -> Vector2:
	return Vector2(o.x + cos(yaw) * x + sin(yaw) * z, o.y - sin(yaw) * x + cos(yaw) * z)


static func signed_area(ring: PackedVector2Array) -> float:
	var s := 0.0
	var j := ring.size() - 1
	for i in ring.size():
		s += ring[j].x * ring[i].y - ring[i].x * ring[j].y
		j = i
	return s * 0.5


static func ccw(ring: PackedVector2Array) -> PackedVector2Array:
	if signed_area(ring) < 0.0:
		var out := ring.duplicate()
		out.reverse()
		return out
	return ring


static func outward(ring: PackedVector2Array, i: int) -> Vector2:
	var d := (ring[(i + 1) % ring.size()] - ring[i]).normalized()
	return Vector2(d.y, -d.x)


static func line_x(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> Variant:
	var rr := a1 - a0
	var s := b1 - b0
	var den := rr.cross(s)
	if absf(den) < 1e-9:
		return null
	return a0 + rr * ((b0 - a0).cross(s) / den)


## A ring pushed out by d: each edge moved out, neighbours met where they cross.
static func offset(ring: PackedVector2Array, d: float) -> PackedVector2Array:
	var n := ring.size()
	var out := PackedVector2Array()
	for i in n:
		var p := ring[(i + n - 1) % n]
		var q := ring[i]
		var rr := ring[(i + 1) % n]
		var n0 := outward(ring, (i + n - 1) % n)
		var n1 := outward(ring, i)
		var x = line_x(p + n0 * d, q + n0 * d, q + n1 * d, rr + n1 * d)
		out.append(x if x != null and (x as Vector2).distance_to(q) < absf(d) * 4.0 else q + (n0 + n1).normalized() * d)
	return out


static func inside(p: Vector2, ring: PackedVector2Array) -> bool:
	return Geometry2D.is_point_in_polygon(p, ring)


static func rect(a: Vector2, b: Vector2, back: Vector2, depth: float) -> PackedVector2Array:
	return PackedVector2Array([a, b, b + back * depth, a + back * depth])


static func disc(c: Vector2, rad: float, n: int = 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + dir(float(i) / n * TAU) * rad)
	return out


static func poly_len(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(1, pts.size()):
		s += pts[i - 1].distance_to(pts[i])
	return s


## The point and unit direction at distance s along a polyline.
static func along(pts: PackedVector2Array, s: float) -> Dictionary:
	for i in range(1, pts.size()):
		var l := pts[i - 1].distance_to(pts[i])
		if s <= l or i == pts.size() - 1:
			var t := clampf(s / l, 0.0, 1.0) if l > 0.0 else 0.0
			return {"p": pts[i - 1].lerp(pts[i], t), "d": (pts[i] - pts[i - 1]).normalized()}
		s -= l
	return {"p": pts[0], "d": Vector2(1, 0)}


static func to_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for i in range(pts.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
	return best


static func convex_quad(q: PackedVector2Array) -> bool:
	var sgn := 0.0
	for i in 4:
		var a := q[i]
		var b := q[(i + 1) % 4]
		var c := q[(i + 2) % 4]
		var k := (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
		if absf(k) < 1e-6:
			return false
		if sgn != 0.0 and signf(k) != sgn:
			return false
		sgn = signf(k)
	return true


static func area(ring: PackedVector2Array) -> float:
	return absf(signed_area(ring))


# --- the land raster (geom.js Raster) -----------------------------------------------

func _idx(p: Vector2) -> int:
	var cx := floori(p.x - origin.x + size * 0.5)
	var cz := floori(p.y - origin.y + size * 0.5)
	if cx < 0 or cz < 0 or cx >= w or cz >= w:
		return -1
	return cz * w + cx


func land(p: Vector2) -> int:
	var k := _idx(p)
	return 255 if k < 0 else cells[k]


func _bbox(ring: PackedVector2Array) -> Rect2i:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in ring:
		lo = lo.min(p)
		hi = hi.max(p)
	var c0 := maxi(0, floori(lo.x - origin.x + size * 0.5))
	var c1 := mini(w - 1, floori(hi.x - origin.x + size * 0.5))
	var r0 := maxi(0, floori(lo.y - origin.y + size * 0.5))
	var r1 := mini(w - 1, floori(hi.y - origin.y + size * 0.5))
	return Rect2i(c0, r0, c1 - c0, r1 - r0)


func _centre(cx: int, cz: int) -> Vector2:
	return Vector2(cx + 0.5 - size * 0.5 + origin.x, cz + 0.5 - size * 0.5 + origin.y)


func fill(ring: PackedVector2Array, code: int, only: Array = []) -> void:
	var bb := _bbox(ring)
	for cz in range(bb.position.y, bb.end.y + 1):
		for cx in range(bb.position.x, bb.end.x + 1):
			if inside(_centre(cx, cz), ring):
				var k := cz * w + cx
				if only.is_empty() or cells[k] in only:
					cells[k] = code


## Are all the cells in a ring of the codes allowed (and inside the map)?
func is_free(ring: PackedVector2Array, allowed: Array = [L.FREE]) -> bool:
	for p in ring:
		if absf(p.x - origin.x) > size * 0.5 - 1.0 or absf(p.y - origin.y) > size * 0.5 - 1.0:
			return false
	var bb := _bbox(ring)
	for cz in range(bb.position.y, bb.end.y + 1):
		for cx in range(bb.position.x, bb.end.x + 1):
			if inside(_centre(cx, cz), ring) and not (cells[cz * w + cx] in allowed):
				return false
	return true


func stroke(a: Vector2, b: Vector2, rad: float, code: int, only: Array = []) -> void:
	var d := (b - a).normalized()
	var n := perp(d)
	var e := d * rad
	fill(PackedVector2Array([a - e + n * rad, b + e + n * rad, b + e - n * rad, a - e - n * rad]), code, only)


func stroke_line(pts: PackedVector2Array, rad: float, code: int, only: Array = []) -> void:
	for i in range(pts.size() - 1):
		stroke(pts[i], pts[i + 1], rad, code, only)


## Lowest and highest ground under some points.
func ground_range(pts: Array) -> Vector2:
	var lo := INF
	var hi := -INF
	for p in pts:
		var y := hgt(p)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return Vector2(lo, hi)


# --- the ksar (castle.js layCastle) ---------------------------------------------------

## Lay the ksar round C, its gate toward u. span: its size; plan "quad" or
## "polygon"; towers every tower_every m (radius tower_r: half a square
## tower's side); curtains thick and wall_h high.
func lay_ksar(C: Vector2, u: Vector2, span: float, plan: String = "quad", tower_every: float = 18.0,
		tower_r: float = 2.1, thick: float = 1.2, wall_h: float = 6.0) -> Dictionary:
	u = u.normalized()
	var ring := ccw(_enclosure(plan, C, span, u))
	# the gate's side: the edge looking most toward the town, long enough
	var gi := 0
	var best := -INF
	for i in ring.size():
		var len := ring[i].distance_to(ring[(i + 1) % ring.size()])
		var s := outward(ring, i).dot(u) + (0.0 if len > 18.0 else -2.0)
		if s > best:
			best = s
			gi = i
	var gn := outward(ring, gi)
	var gp := ring[gi].lerp(ring[(gi + 1) % ring.size()], 0.5)
	# the court's level: the mean ground within the walls (not levelled here:
	# each building inside stands on its own footprint)
	var sum := 0.0
	var cnt := 0
	for z in range(-int(span), int(span) + 1, 4):
		for x in range(-int(span), int(span) + 1, 4):
			var q := C + Vector2(x, z)
			if inside(q, ring):
				sum += hgt(q)
				cnt += 1
	var y0 := (sum / cnt if cnt > 0 else hgt(C)) + 0.3
	var berm := 2.5
	# what each tower and curtain is carried down to: the lowest ground outside
	var outside_low := func(a: Vector2, b: Vector2) -> float:
		var lo := INF
		for k in 11:
			lo = minf(lo, hgt(a.lerp(b, k / 10.0)))
		return lo
	var low_around := func(p: Vector2, out: Vector2, r1: float) -> float:
		var lo := INF
		for a in [-1.2, -0.6, 0.0, 0.6, 1.2]:
			lo = minf(lo, hgt(p + out.rotated(a) * r1))
		return lo
	# the nodes round the ring: towers at the corners and along long sides,
	# the gate in the middle of its side
	var nodes: Array = []
	var half := 3.6                 # the gatehouse's half-width
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var len := a.distance_to(b)
		var n := outward(ring, i)
		var prev := ring[(i + ring.size() - 1) % ring.size()]
		var dp := (prev - a).normalized()
		var dn := (b - a).normalized()
		var out := -(dp + dn).normalized()
		if out.dot(outward(ring, (i + ring.size() - 1) % ring.size()) + n) < 0.0:
			out = -out
		nodes.append({"kind": "tower", "p": a, "out": out, "r": tower_r, "corner": true})
		var k := maxi(1, roundi(len / tower_every))
		var on: Array = []
		for j in range(1, k):
			var p := a.lerp(b, float(j) / k)
			if i == gi and p.distance_to(gp) < tower_r * 2.2 + 9.0:
				continue
			on.append([float(j) / k, {"kind": "tower", "p": p, "out": n, "r": tower_r * 0.85, "corner": false}])
		if i == gi:
			on.append([0.5, {"kind": "gate", "p": gp, "out": n, "r": half}])
		on.sort_custom(func(x, y): return x[0] < y[0])
		for o in on:
			nodes.append(o[1])
	for nd in nodes:
		if nd["kind"] == "gate":
			continue
		var foot := maxf(0.0, y0 - float(low_around.call(nd["p"], nd["out"], nd["r"] + 1.0)) + 0.2)
		items.append({"kind": "tower", "at": nd["p"], "y": y0, "yaw": yaw_facing(nd["out"]), "r": nd["r"],
			"h": wall_h + 2.6, "foot": minf(14.0, foot + 1.5), "corner": nd["corner"]})
		_disc_fill(nd["p"], nd["r"] + 0.5, L.CASTLE)
	# curtains between consecutive nodes, ending inside the towers
	var curtains: Array = []
	for i in nodes.size():
		var a: Dictionary = nodes[i]
		var b: Dictionary = nodes[(i + 1) % nodes.size()]
		var d: Vector2 = (b["p"] - a["p"]).normalized()
		var ta: float = half if a["kind"] == "gate" else a["r"] * 0.55
		var tb: float = half if b["kind"] == "gate" else b["r"] * 0.55
		var pa: Vector2 = a["p"] + d * ta
		var pb: Vector2 = b["p"] - d * tb
		var len := pa.distance_to(pb)
		if len < 2.5 or (pb - pa).dot(d) < 0.0:
			continue
		var n := Vector2(d.y, -d.x)
		var foot := maxf(0.0, y0 - float(outside_low.call(pa + n * (thick * 0.5 + 1.0), pb + n * (thick * 0.5 + 1.0))) + 0.2)
		items.append({"kind": "curtain", "a": pa, "b": pb, "at": pa.lerp(pb, 0.5), "len": len, "y": y0,
			"yaw": yaw_facing(n), "h": wall_h, "thick": thick, "foot": minf(14.0, foot + 0.8)})
		curtains.append({"a": pa, "b": pb, "n": n})
	var gfoot := maxf(0.0, y0 - float(low_around.call(gp, gn, thick + 1.0)) + 0.2)
	items.append({"kind": "gate", "at": gp, "y": y0, "yaw": yaw_facing(gn), "half": half, "h": wall_h + 1.4,
		"thick": thick, "foot": minf(14.0, gfoot + 0.8)})
	var front := gp + gn * (thick * 0.5 + berm + 1.5)
	# the court and the walls on the raster
	fill(ring, L.COURT)
	for cu in curtains:
		stroke(cu["a"], cu["b"], thick * 0.5 + 0.3, L.CASTLE)
	for nd in nodes:
		_disc_fill(nd["p"], nd["r"] + 0.5, L.CASTLE)
	var outer := offset(ring, thick * 0.5 + berm + 4.0)
	fill(outer, L.YARD, [L.FREE])    # the open ground round the walls
	# the way in: a street from the gate into the court, kept open
	stroke(gp, gp - gn * 14.0, 2.2, L.STREET, [L.COURT])
	ksar = {"ring": ring, "C": C, "y0": y0, "span": span, "thick": thick, "wall_h": wall_h, "gp": gp,
		"gn": gn, "front": front, "outer": outer, "curtains": curtains, "nodes": nodes, "u": u}
	_place_agadir()
	_place_mosque()
	_place_houses_on_curtains()
	_place_well()
	return ksar


## The raster samples cell centres, so two footprints can still share a
## sliver under a metre wide; the exact test against those already built.
func _overlaps(fp: PackedVector2Array) -> bool:
	for o in _fps:
		for poly in Geometry2D.intersect_polygons(fp, o):
			if area(poly) > 0.04:
				return true
	return false


func _disc_fill(c: Vector2, rad: float, code: int) -> void:
	fill(disc(c, rad), code)


## The enclosure's ring: a quad (a ksar's usual rectangle) or a rough polygon.
func _enclosure(plan: String, C: Vector2, span: float, u: Vector2) -> PackedVector2Array:
	var v := perp(u)
	if plan == "quad":
		var wd := span
		var d := span * between(0.72, 0.95)
		var q := PackedVector2Array([C + u * d * 0.5 + v * wd * 0.5, C - u * d * 0.5 + v * wd * 0.5,
			C - u * d * 0.5 - v * wd * 0.5, C + u * d * 0.5 - v * wd * 0.5])
		# (hand-set, never a ruled rectangle: each corner off by up to a metre)
		for i in 4:
			q[i] += Vector2(between(-1.0, 1.0), between(-1.0, 1.0))
		return q
	var n := 5 + r.randi() % 3
	var base := atan2(u.y, u.x) + PI / n
	var ring := PackedVector2Array()
	for i in n:
		var a := base + float(i) / n * TAU + (r.randf() - 0.5) * 0.25
		ring.append(C + dir(a) * (span * 0.5) * between(0.88, 1.12))
	return ring


## The agadir (placeKeep): the corner farthest from the gate, drawn in toward
## the centre until it stands clear of the walls; smaller if it cannot.
func _place_agadir() -> void:
	var ring: PackedVector2Array = ksar["ring"]
	var far := ring[0]
	for p in ring:
		if p.distance_to(ksar["gp"]) > far.distance_to(ksar["gp"]):
			far = p
	var side := clampf(float(ksar["span"]) * 0.2, 8.0, 11.0)
	for attempt in 5:
		var r0 := side * 0.5 * 1.42
		var reach := r0 + (2.5 if attempt < 3 else 1.5)
		for k in 21:
			var p: Vector2 = far.lerp(ksar["C"], k / 20.0)
			if is_free(disc(p, reach), [L.COURT]):
				var yaw := yaw_facing((ksar["gp"] - p).normalized())
				items.append({"kind": "agadir", "at": p, "y": _top(_square(p, yaw, side, side)), "yaw": yaw,
					"side": side, "h": between(10.0, 12.5), "base": _base(_square(p, yaw, side, side))})
				fill(disc(p, r0 + 1.0), L.BUILDING)
				_fps.append(_square(p, yaw, side, side))
				ksar["agadir"] = p
				return
		side *= 0.85


## The mosque (chapel): its qibla wall to the east, as near east as the court
## allows; spiralling out from the centre until it fits.
func _place_mosque() -> void:
	var lc := clampf(float(ksar["span"]) * 0.22, 9.0, 13.0)     # along the qibla axis
	var wc := clampf(float(ksar["span"]) * 0.2, 8.0, 12.0)
	for attempt in 2:
		for yaw in [-PI * 0.5, -PI * 0.5 + 0.35, -PI * 0.5 - 0.35, -PI * 0.5 + 0.75, -PI * 0.5 - 0.75]:
			for rad in range(0, 70, 2):
				for k in 16:
					var o: Vector2 = ksar["C"] + dir(k / 16.0 * TAU) * rad
					var foot := PackedVector2Array([local_pt(o, yaw, -wc * 0.5 - 0.6, 1.6), local_pt(o, yaw, wc * 0.5 + 0.6, 1.6),
						local_pt(o, yaw, wc * 0.5 + 0.6, -lc - 0.6), local_pt(o, yaw, -wc * 0.5 - 0.6, -lc - 0.6)])
					if is_free(foot, [L.COURT]):
						# `at` is the front (door) centre; the hall runs back -Z to the qibla wall
						var centre := local_pt(o, yaw, 0.0, -lc * 0.5)
						var fp := _square(centre, yaw, wc, lc)
						items.append({"kind": "mosque", "at": centre, "front": o, "y": _top(fp), "base": _base(fp),
							"yaw": yaw, "w": wc, "l": lc})
						fill(foot, L.BUILDING)
						_fps.append(fp)
						ksar["mosque"] = centre
						return
		lc = 8.0
		wc = 7.0


## Houses with their backs to the curtains (placeBailey, but a ksar's way:
## the whole inside of the wall lined with houses wall to wall, a passage
## left now and then), longest curtains first, the gate's side last.
func _place_houses_on_curtains() -> void:
	var sides: Array = (ksar["curtains"] as Array).duplicate()
	var gn: Vector2 = ksar["gn"]
	sides.sort_custom(func(a, b):
		var ka: float = (a["a"] as Vector2).distance_to(a["b"]) - (1000.0 if (a["n"] as Vector2).dot(gn) > 0.9 else 0.0)
		var kb: float = (b["a"] as Vector2).distance_to(b["b"]) - (1000.0 if (b["n"] as Vector2).dot(gn) > 0.9 else 0.0)
		return ka > kb)
	var thick: float = ksar["thick"]
	for s in sides:
		var inward: Vector2 = -(s["n"] as Vector2)
		var ds: Vector2 = ((s["b"] as Vector2) - s["a"]).normalized()
		var len: float = (s["a"] as Vector2).distance_to(s["b"])
		var base: Vector2 = s["a"] + inward * (thick * 0.5 + 0.35)
		var t := 0.4
		var k := 0
		while t + 3.5 <= len:
			var hl := minf(between(4.0, 6.5), len - t - 0.3)
			var hd := between(4.5, 6.5)
			var a := base + ds * t
			var b2 := a + ds * hl
			var ring := rect(a, b2, inward, hd)
			if hl >= 3.5 and is_free(ring, [L.COURT]) and not _overlaps(_shrink(ring)):
				_fps.append(_shrink(ring))
				var centre := a.lerp(b2, 0.5) + inward * (hd * 0.5)
				items.append({"kind": "house", "at": centre, "y": _top(ring), "base": _base(ring), "yaw": yaw_facing(inward),
					"w": hl, "d": hd, "h": pick([3.4, 3.8, 4.4, 5.6]), "tag": "ksar"})
				fill(ring, L.BUILDING)
				k += 1
				# a passage between the houses now and then
				t += hl + (between(2.2, 3.0) if k % 4 == 0 else 0.0)
			else:
				t += 1.0


func _place_well() -> void:
	for rad in range(4, 40, 2):
		var o: Vector2 = ksar["C"] + dir(rad * 0.7) * rad
		if is_free(disc(o, 3.0, 8), [L.COURT]):
			items.append({"kind": "well", "at": o, "y": hgt(o)})
			for k in 2:
				var pp: Vector2 = o + dir(rad * 0.7 + PI * (0.6 + 0.8 * k)) * 4.2
				if land(pp) == L.COURT:
					items.append({"kind": "palm", "at": pp, "y": hgt(pp), "h": between(5.5, 7.0)})
			fill(disc(o, 3.0, 8), L.BUILDING)
			ksar["well"] = o
			return


func _square(c: Vector2, yaw: float, sx: float, sz: float) -> PackedVector2Array:
	return PackedVector2Array([local_pt(c, yaw, -sx * 0.5, -sz * 0.5), local_pt(c, yaw, sx * 0.5, -sz * 0.5),
		local_pt(c, yaw, sx * 0.5, sz * 0.5), local_pt(c, yaw, -sx * 0.5, sz * 0.5)])


## A footprint drawn in 5 cm: houses built wall to wall share a face.
func _shrink(ring: PackedVector2Array) -> PackedVector2Array:
	return offset(ccw(ring), -0.05)


func _top(fp: PackedVector2Array) -> float:
	return ground_range(Array(fp)).y


func _base(fp: PackedVector2Array) -> float:
	var g := ground_range(Array(fp))
	return g.y - g.x


# --- the town (town.js layTown) ---------------------------------------------------------

func _add_street(pts: PackedVector2Array, kind: String) -> Dictionary:
	if pts.size() < 2 or poly_len(pts) < 8.0:
		return {}
	var s := {"pts": pts, "kind": kind, "width": float(WIDTH[kind])}
	streets.append(s)
	stroke_line(pts, s["width"] * 0.5, L.STREET, [L.FREE, L.STREET, L.YARD])
	return s


func _blocked(x: Vector2, stop_at_wall: bool = false) -> bool:
	var k := land(x)
	return k == L.CASTLE or k == L.COURT or k == L.BUILDING or k == 255 or (stop_at_wall and k == L.YARD)


## A street grown step by step (walk): toward a heading, bending a little,
## turned along the slope where the ground rises more than 1 in 10, turned
## aside from anything built; optionally ending where it meets a street.
func walk(p: Vector2, h: Vector2, o: Dictionary = {}) -> PackedVector2Array:
	var step: float = o.get("step", 10.0)
	var pts := PackedVector2Array([p])
	var d := h.normalized()
	var q := p
	var toward: Vector2 = o.get("toward", Vector2.ZERO)
	for i in int(o.get("max", 200)):
		if toward != Vector2.ZERO:
			d = (d * 0.85 + toward * 0.15).normalized()
		d = d.rotated((r.randf() - 0.5) * float(o.get("bend", 0.0)) * 0.5)
		var ahead := q + d * step
		var rise := (hgt(ahead) - hgt(q)) / step
		if absf(rise) > 0.1:
			var nn: Vector3 = terrain.normal_at(q.x, q.y)
			var down := Vector2(nn.x, nn.z).normalized()
			var side := Vector2(-down.y, down.x)
			var alongs := side if side.dot(d) >= 0.0 else -side
			d = (d * 0.6 + alongs * 0.4).normalized()
		var nxt := q + d * step
		var tries := 0
		while _blocked(nxt) and tries < 12:
			d = d.rotated((-1.0 if tries % 2 else 1.0) * 0.3 * (1 + tries / 2))
			nxt = q + d * step
			tries += 1
		if tries >= 12:
			break
		if o.get("stop_at_street", false) and i > 1:
			var hit = null
			for k in range(1, 9):
				var x := q.lerp(nxt, k / 8.0)
				if land(x) == L.STREET:
					hit = x
					break
			if hit != null:
				pts.append(hit)
				break
		if o.has("stay") and not (o["stay"] as Callable).call(nxt):
			break
		pts.append(nxt)
		q = nxt
	return pts


func in_zone(p: Vector2) -> bool:
	return p.distance_to(zone_c) < zone_r and not inside(p, ksar["outer"])


## The town outside the gate: the main street, the market on it, roads out of
## the market, the street round the walls, lanes, then plots and houses.
func lay_town(reach: float = 85.0) -> void:
	var u: Vector2 = ksar["u"]
	var gn: Vector2 = ksar["gn"]
	var main := walk(ksar["front"], gn, {"toward": u, "bend": 0.3, "step": 10.0, "max": int(reach / 10.0) + 2})
	_add_street(main, "main")
	var lm := poly_len(main)
	# the market place on it
	var ml := between(26.0, 34.0)
	var mw := between(18.0, 24.0)
	var s := clampf(between(30.0, 42.0), 20.0, maxf(lm - 16.0, 20.0))
	while s < lm - 10.0 and square.is_empty():
		var at := along(main, s)
		var d: Vector2 = at["d"]
		var n := perp(d)
		var ring := PackedVector2Array([at["p"] - d * ml * 0.5 - n * mw * 0.5, at["p"] + d * ml * 0.5 - n * mw * 0.5,
			at["p"] + d * ml * 0.5 + n * mw * 0.5, at["p"] - d * ml * 0.5 + n * mw * 0.5])
		if is_free(ring, [L.FREE, L.STREET, L.YARD]):
			square = ring
			market = at["p"]
		s += 6.0
	if square.is_empty():
		market = along(main, minf(30.0, lm))["p"]
	else:
		fill(square, L.SQUARE)
	zone_c = (Vector2(ksar["front"]) + market) * 0.5
	zone_r = reach
	# roads out of the market
	for k in 2:
		var hd := u.rotated((1.0 if k == 0 else -1.0) * between(0.9, 1.35))
		var start := market + hd * (minf(ml, mw) * 0.5 if not square.is_empty() else 4.0)
		var pts := walk(start, hd, {"toward": hd, "bend": 0.5, "step": 10.0, "max": 7, "stay": in_zone})
		pts.insert(0, market)
		_add_street(pts, "road")
	# the street round the walls, on the town's side (arcToward)
	var ring_pts := PackedVector2Array()
	var outer: PackedVector2Array = ksar["outer"]
	var C: Vector2 = ksar["C"]
	var dense := PackedVector2Array()
	for i in outer.size():
		var a := outer[i]
		var b := outer[(i + 1) % outer.size()]
		for k in 6:
			dense.append(a.lerp(b, k / 6.0))
	var start_i := 0
	for i in dense.size():
		if (dense[i] - C).normalized().dot(u) < (dense[start_i] - C).normalized().dot(u):
			start_i = i
	for k in dense.size():
		var p := dense[(start_i + k) % dense.size()]
		var pp := p + (p - C).normalized() * 3.0
		if acos(clampf((p - C).normalized().dot(u), -1.0, 1.0)) < 1.5 and in_zone(pp) and land(pp) != L.SQUARE:
			ring_pts.append(pp)
	_add_street(ring_pts, "ring")
	# lanes off the streets (lanes), ending where they meet another
	var parents := streets.duplicate()
	for st in parents:
		var pts: PackedVector2Array = st["pts"]
		var len := poly_len(pts)
		var side := 1.0 if r.randf() < 0.5 else -1.0
		var t := between(16.0, 26.0)
		while t < len - 10.0:
			var at := along(pts, t)
			t += between(18.0, 30.0)
			if not in_zone(at["p"]):
				continue
			side = -side
			var hd: Vector2 = (perp(at["d"]) * side).rotated((r.randf() - 0.5) * 0.3)
			var start: Vector2 = at["p"] + hd * (float(st["width"]) * 0.5 + 2.0)
			if land(start) != L.FREE:
				continue
			var lp := walk(start, hd, {"bend": 0.22, "step": 8.0, "max": 7, "stop_at_street": true, "stay": in_zone})
			if lp.size() > 2:
				lp.insert(0, at["p"])
				_add_street(lp, "lane")
	# plots both sides of every street, a house on each
	for st in streets:
		for sd in [1.0, -1.0]:
			_plots_along(st, sd)


## Plots cut square to a street front (plotsAlong): frontage 4.5-10.5 m
## (narrower near the market), as deep as the land allows up to the target,
## convex, sides near square to the front, sharing sides round a bend.
func _plots_along(st: Dictionary, side: float) -> void:
	var pts: PackedVector2Array = st["pts"]
	var off: float = float(st["width"]) * 0.5 + 0.3
	var len := poly_len(pts)
	var s := 1.5
	var prev := {}
	while s < len - 4.0:
		var at0 := along(pts, s)
		var central: bool = (at0["p"] as Vector2).distance_to(market) < 45.0
		var wid := between(4.5, 10.5) * (0.85 if central else 1.1)
		if st["kind"] == "main" and r.randf() < 0.35:
			wid *= 1.5
		if s + wid > len - 1.0:
			break
		var at1 := along(pts, s + wid)
		var dmid: Vector2 = ((at0["d"] as Vector2) + at1["d"]).normalized()
		var n := perp(dmid) * side
		var a: Vector2 = at0["p"] + perp(at0["d"]) * side * off
		var b: Vector2 = at1["p"] + perp(at1["d"]) * side * off
		var target := between(11.0, 17.0)
		var shared: Vector2 = prev["side"] if not prev.is_empty() and (prev["b"] as Vector2).distance_to(a) < 0.5 else n
		var placed := {}
		var depth := target
		while depth >= 9.0:
			var ring := PackedVector2Array([a, b, b + n * depth, a + shared * depth])
			if not convex_quad(ring) or absf((b - a).normalized().dot(n)) > 0.35 or area(ring) < 0.7 * a.distance_to(b) * depth:
				break
			if is_free(ring, [L.FREE]):
				placed = {"ring": ring, "depth": depth}
				break
			depth -= 2.0
		if placed.is_empty() or not in_zone(a.lerp(b, 0.5)):
			s += 1.5
			prev = {}
			continue
		prev = {"b": b, "side": n}
		fill(placed["ring"], L.PLOT, [L.FREE])
		var plot := {"ring": placed["ring"], "front": [a, b], "back": n, "depth": placed["depth"], "width": a.distance_to(b),
			"street": st["kind"]}
		plots.append(plot)
		_building(plot)
		s += wid


## The building on a plot (building): a courtyard house: its block at the
## street front, the rest of the plot walled as its court; a back room in
## some. Two storeys on the main street and round the market.
func _building(plot: Dictionary) -> void:
	var fa: Vector2 = plot["front"][0]
	var fb: Vector2 = plot["front"][1]
	var back: Vector2 = plot["back"]
	var wid := maxf(4.0, float(plot["width"]))
	# (a Saharan house fills most of its plot round a small court: the
	# block at the front takes 55-75 % of the depth, rooms round the court)
	var dep := clampf(float(plot["depth"]) * between(0.55, 0.75), 5.0, float(plot["depth"]) - 3.5)
	if dep < 4.5:
		return
	var front := fa.lerp(fb, 0.5)
	var fp := PackedVector2Array([fa, fb, fb + back * dep, fa + back * dep])
	var g := ground_range(Array(fp))
	if g.y - g.x > 2.45:
		return
	var prime: bool = plot["street"] == "main" or front.distance_to(market) < 40.0
	var hh: float = pick([5.4, 5.8, 6.2]) if prime and r.randf() < 0.7 else pick([3.2, 3.5, 3.9])
	# the block is square to the street; on a plot fanned round a bend it may
	# reach past the plot: the raster says, and it is built narrower or not
	var yaw := yaw_facing(-back)
	var hw := wid - 0.1
	var centre := front + back * (dep * 0.5)
	while hw >= 4.0 and not is_free(_square(centre, yaw, hw - 0.1, dep - 0.1), [L.PLOT]):
		hw -= 0.6
	if hw < 4.0 or _overlaps(_square(centre, yaw, hw - 0.1, dep - 0.1)):
		return
	_fps.append(_square(centre, yaw, hw - 0.1, dep - 0.1))
	fill(_square(centre, yaw, hw, dep), L.BUILDING, [L.PLOT])
	plot["house"] = items.size()
	items.append({"kind": "house", "at": centre, "y": g.y, "base": g.y - g.x,
		"yaw": yaw, "w": hw, "d": dep, "h": hh, "tag": "town"})
	# the court behind it, walled; a back room in some
	var ring: PackedVector2Array = plot["ring"]
	items.append({"kind": "court", "a": fa + back * dep, "b": fb + back * dep, "c": ring[2], "d": ring[3],
		"y": hgt(ring[2].lerp(ring[3], 0.5)), "h": between(2.8, 3.3)})
	var yard := float(plot["depth"]) - dep
	# a date palm over some courts (the yard's tree, as OpenCastle's orchards)
	if yard > 3.5 and r.randf() < 0.3:
		var pc: Vector2 = (fa + fb) * 0.5 + back * (dep + yard * 0.5)
		items.append({"kind": "palm", "at": pc, "y": hgt(pc), "h": between(4.2, 6.5)})
	if yard > 5.5 and r.randf() < 0.6:
		var bw := minf(wid - 1.0, between(3.5, 5.0))
		var bd := minf(yard - 2.5, between(2.6, 3.6))
		var left := r.randf() < 0.5
		var sd := (fb - fa).normalized()
		var bc: Vector2 = ring[3 if left else 2] + sd * (bw * 0.5 if left else -bw * 0.5) - back * (bd * 0.5 + 0.25)
		var bfp := _square(bc, yaw_facing(-back), bw, bd)
		var bg := ground_range(Array(bfp))
		var bin := _square(bc, yaw_facing(-back), bw - 0.1, bd - 0.1)
		if bg.y - bg.x < 2.0 and is_free(bin, [L.PLOT]) and not _overlaps(bin):
			_fps.append(bin)
			fill(bfp, L.BUILDING, [L.PLOT])
			items.append({"kind": "house", "at": bc, "y": bg.y, "base": bg.y - bg.x, "yaw": yaw_facing(-back),
				"w": bw, "d": bd, "h": between(2.8, 3.2), "tag": "back"})


## Market stalls in the square (marketThings): awnings on poles in rows.
func lay_market_stalls() -> void:
	if square.is_empty():
		return
	var d := (square[1] - square[0]).normalized()
	var n := (square[3] - square[0]).normalized()
	var ml := square[0].distance_to(square[1])
	var mw := square[0].distance_to(square[3])
	for row in [0.25, 0.75]:
		var t := 3.0
		while t < ml - 3.0:
			var c: Vector2 = square[0] + d * t + n * (mw * float(row))
			if r.randf() < 0.7:
				items.append({"kind": "stall", "at": c, "y": hgt(c), "yaw": yaw_facing(n * (1.0 if row < 0.5 else -1.0)),
					"w": between(2.4, 3.2), "d": between(1.8, 2.4)})
			t += between(3.4, 4.6)
