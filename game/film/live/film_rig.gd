class_name FilmRig
extends RefCounted
## His bones, moved the way the film moves them (tz/src/rig.py): where pelvis, chest, head, hands and feet are is given, the rest follows.
## Film axes: x to his left when he faces north (-y), z up; metres. A pose is a Dictionary, see `at_frame`.

const DIR := "res://game/film/data/live/"
const ROT := ["pelvis_R", "chest_R", "head_R", "footL_R", "footR_R", "handL_R", "handR_R"]
const VEC := ["pelvis", "footL", "footR", "kneeL", "kneeR", "handL", "handR", "elbowL", "elbowR"]

var names: Array
var ix := {}
var par: PackedInt32Array
var head: PackedVector3Array            ## bones at rest
var tail: PackedVector3Array
var man: Dictionary
var limb := {}
var hand := {}
var D: Array[Basis] = []                ## the pose: how every bone is turned from rest, and where it starts
var X: PackedVector3Array
var strings: PackedFloat32Array
var swords: PackedFloat32Array
var first := 0
var last := 0
var width := 0


static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _init() -> void:
	man = JSON.parse_string(FilmData.text(DIR + "live.json"))
	names = man.bones
	for i in names.size():
		ix[names[i]] = i
	par = PackedInt32Array(man.par)
	var b := FilmData.bytes(DIR + "bone_rest.buf").to_float32_array()
	for i in names.size():
		head.append(Vector3(b[i * 6], b[i * 6 + 1], b[i * 6 + 2]))
		tail.append(Vector3(b[i * 6 + 3], b[i * 6 + 4], b[i * 6 + 5]))
		D.append(Basis())
	X = head.duplicate()
	limb = man.limb
	for sd: String in ["L", "R"]:
		var h: Dictionary = man.hand[sd]
		var m: Array = h.B
		hand[sd] = {"w": v3(h.w), "f": v3(h.f), "k": v3(h.k), "n": v3(h.n), "mcp": v3(h.mcp), "B": Basis(Vector3(m[0][0], m[1][0], m[2][0]), Vector3(m[0][1], m[1][1], m[2][1]), Vector3(m[0][2], m[1][2], m[2][2]))}
	strings = FilmData.bytes(DIR + "strings.buf").to_float32_array()
	swords = FilmData.bytes(DIR + "sword.buf").to_float32_array()
	first = int(man.strings.first)
	last = int(man.strings.last)
	width = int(man.strings.width)


func j(n: String) -> Vector3:
	return head[ix[n]]


static func aa(axis: Vector3, a: float) -> Basis:
	return Basis(axis.normalized(), a) if axis.length_squared() > 1e-18 else Basis()


## a turn as axis x angle
static func log_(m: Basis) -> Vector3:
	var q := m.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var s := v.length()
	return v * 2.0 if s < 1e-6 else v * (2.0 * atan2(s, q.w) / s)


static func exp_(v: Vector3) -> Basis:
	var a := v.length()
	return Basis() if a < 1e-9 else Basis(v / a, a)


static func mix_(a: Basis, b: Basis, t: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), t))


static func frame(d: Vector3, n: Vector3) -> Basis:
	d = d.normalized()
	n = (n - d * n.dot(d)).normalized()
	return Basis(d, n, d.cross(n))


## middle joint of a limb a -> t that bends towards `pole`, and where its end comes to lie
static func bend(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := t - a
	var l := d.length()
	var r := clampf(l, absf(l1 - l2) + 1e-4, (l1 + l2) * 0.9995)
	var u := d / maxf(l, 1e-9)
	var x := (l1 * l1 - l2 * l2 + r * r) / (2.0 * r)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var p := (pole - u * pole.dot(u)).normalized()
	return [a + u * x + p * h, a + u * r]


func _place(n: String) -> Vector3:
	var b: int = ix[n]
	var p := par[b]
	X[b] = X[p] + D[p] * (head[b] - head[p])
	return X[b]


func _turn(n: String, m: Basis) -> void:
	D[ix[n]] = m


const SPINE := {"root": 0.0, "pelvis.L": 0.0, "pelvis.R": 0.0, "spine05": 0.06, "spine04": 0.28, "spine03": 0.52, "spine02": 0.78, "spine01": 1.0}
const NECK := {"neck01": 0.22, "neck02": 0.48, "neck03": 0.74, "head": 1.0}


func pose(q: Dictionary) -> void:
	trunk(q)
	limbs(q)


## spine, neck and shoulders
func trunk(q: Dictionary) -> void:
	var Dp: Basis = q.pelvis_R
	var Dc: Basis = q.chest_R
	var Dh: Basis = q.head_R
	var hip := (j("upperleg01.L") + j("upperleg01.R")) / 2.0
	for i in D.size():
		D[i] = Basis()
	for n: String in SPINE:
		_turn(n, mix_(Dp, Dc, SPINE[n]))
	for n: String in NECK:
		_turn(n, mix_(Dc, Dh, NECK[n]))
	X = head.duplicate()
	X[ix.root] = q.pelvis + Dp * (j("root") - hip)
	for n: String in ["spine05", "spine04", "spine03", "spine02", "spine01", "neck01", "neck02", "neck03", "head", "pelvis.L", "pelvis.R"]:
		_place(n)
	for sd: String in ["L", "R"]:
		var sg := 1.0 if sd == "L" else -1.0
		_place("clavicle." + sd)
		var c: Vector2 = q["clav" + sd]
		var Dk := Dc * aa(Vector3(0, 1, 0), -sg * c.x) * aa(Vector3(0, 0, 1), -sg * c.y)
		_turn("clavicle." + sd, Dk)
		_place("shoulder01." + sd)
		_turn("shoulder01." + sd, Dk)
		_place("upperarm01." + sd)
		_place("upperleg01." + sd)


## arms, hands, legs and feet, once the trunk stands
func limbs(q: Dictionary) -> void:
	var Dp: Basis = q.pelvis_R
	for sd: String in ["L", "R"]:
		var sg := 1.0 if sd == "L" else -1.0
		var Dk := D[ix["shoulder01." + sd]]
		var A := X[ix["upperarm01." + sd]]
		var H: Dictionary = hand[sd]
		var Rh: Basis = q["hand%s_R" % sd]
		var l: Array = limb["arm" + sd]
		var pole: Vector3 = q["elbow" + sd]
		var e := bend(A, q["hand" + sd], l[0], l[1], pole)
		var E: Vector3 = e[0]
		var W: Vector3 = e[1]
		var r1 := j("lowerarm01." + sd) - j("upperarm01." + sd)
		var r2 := j("wrist." + sd) - j("lowerarm01." + sd)
		var rn := r1.cross(r2)
		var pn := (E - A).cross(W - E)
		if pn.length() <= 1e-7:
			pn = (E - A).cross(pole)
		var D1 := frame(E - A, pn) * frame(r1, rn).transposed()
		var D2 := frame(W - E, pn) * frame(r2, rn).transposed()
		var ax := r2.normalized()
		var tz := log_(D2.transposed() * Rh).dot(ax)                          # the wrist's turn is shared along the forearm, the shoulder's along the upper arm
		var a1 := r1.normalized()
		var tw := log_(Dk.transposed() * D1).dot(a1)
		_turn("upperarm01." + sd, D1 * aa(a1, -tw * 0.45))
		_turn("upperarm02." + sd, D1)
		_place("upperarm02." + sd)
		_turn("lowerarm01." + sd, D2)
		X[ix["lowerarm01." + sd]] = E
		_turn("lowerarm02." + sd, D2 * aa(ax, tz * 0.55))
		_place("lowerarm02." + sd)
		_turn("wrist." + sd, Rh)
		X[ix["wrist." + sd]] = W
		var curl: PackedFloat32Array = q["curl" + sd]
		for i in range(1, 6):
			var Df := Rh
			var mc := "metacarpal%d.%s" % [i - 1, sd]
			if ix.has(mc):
				_turn(mc, Rh)
				_place(mc)
			var f0: Vector3 = (tail[ix["finger%d-1.%s" % [i, sd]]] - head[ix["finger%d-1.%s" % [i, sd]]]).normalized()
			var af: Vector3 = (H.n as Vector3).cross(f0).normalized()
			for k in range(1, 4):
				var b := "finger%d-%d.%s" % [i, k, sd]
				if not ix.has(b):
					continue
				_place(b)
				var a := curl[(i - 1) * 3 + k - 1]
				if i > 1:
					Df = Df * aa(af, -a)
				else:
					var f1: Vector3 = (tail[ix[b]] - head[ix[b]]).normalized()
					Df = Df * aa((H.n as Vector3).cross(f1), -a)
					if k == 1:
						Df = Df * aa(H.f, curl[15] * sg)
				_turn(b, Df)
		# leg
		A = X[ix["upperleg01." + sd]]
		l = limb["leg" + sd]
		pole = q["knee" + sd]
		e = bend(A, q["foot" + sd], l[0], l[1], pole)
		var Kn: Vector3 = e[0]
		var An: Vector3 = e[1]
		r1 = j("lowerleg01." + sd) - j("upperleg01." + sd)
		r2 = j("foot." + sd) - j("lowerleg01." + sd)
		pn = (Kn - A).cross(An - Kn)
		if pn.length() <= 1e-6:
			pn = (Kn - A).cross(-pole)
		var rr := r1.cross(r2)
		if rr.x == 0.0:
			rr = Vector3(-1, 0, 0)
		if rr.length() < 2e-3:
			rr = Vector3(signf(rr.x), 0, 0)
		# (which way his knee bends is told by the leg itself, whichever way he faces)
		var side := (Dp.transposed() * pn).x
		if signf(rr.x) != signf(side) and absf(side) > 0.3 * pn.length():
			rr = -rr
		D1 = frame(Kn - A, pn) * frame(r1, rr).transposed()
		D2 = frame(An - Kn, pn) * frame(r2, rr).transposed()
		_turn("upperleg01." + sd, D1)
		_turn("upperleg02." + sd, D1)
		_place("upperleg02." + sd)
		_turn("lowerleg01." + sd, D2)
		X[ix["lowerleg01." + sd]] = Kn
		_turn("lowerleg02." + sd, D2)
		_place("lowerleg02." + sd)
		var Df: Basis = q["foot%s_R" % sd]
		_turn("foot." + sd, Df)
		X[ix["foot." + sd]] = An
		var toe := Df * aa(Vector3(1, 0, 0), -float(q.get("toe" + sd, 0.0)))
		for i in range(1, 6):
			for k in range(1, 4):
				var b := "toe%d-%d.%s" % [i, k, sd]
				if ix.has(b):
					_place(b)
					_turn(b, toe)


## what the graphics card hangs the skin on: three rows a bone, from rest to now
func rows() -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(names.size() * 12)
	for i in names.size():
		var m := D[i]
		var t := X[i] - m * head[i]
		for k in 3:
			r[i * 12 + k * 4] = m.x[k]
			r[i * 12 + k * 4 + 1] = m.y[k]
			r[i * 12 + k * 4 + 2] = m.z[k]
			r[i * 12 + k * 4 + 3] = t[k]
	return r


## the film's own pose, frames 290 to 612 (between two: a smooth curve through four)
var moved := Vector3.ZERO            ## he begins somewhere else than on the film's crest (film_play.gd, home=)
var turned := 0.0                    ## and turned another way (to his left), about this place:
var about := Vector2.ZERO


func at_frame(f: float) -> Dictionary:
	var x := clampf(f - first, 0.0, last - first - 0.001)
	var i := int(x)
	var w := FilmBoy.curve(x - i)
	var at_ := [maxi(i - 1, 0), i, mini(i + 1, last - first), mini(i + 2, last - first)]
	var g := func(k: int) -> float:
		var s := 0.0
		for q in 4:
			s += strings[at_[q] * width + k] * w[q]
		return s
	var r := {}
	var o := 0
	for k: String in ROT:
		r[k] = Basis(Quaternion(g.call(o), g.call(o + 1), g.call(o + 2), g.call(o + 3)).normalized())
		o += 4
	for k: String in VEC:
		r[k] = Vector3(g.call(o), g.call(o + 1), g.call(o + 2)) + (moved if not k.begins_with("knee") and not k.begins_with("elbow") else Vector3.ZERO)
		o += 3
	r.clavL = Vector2(g.call(o), g.call(o + 1))
	r.clavR = Vector2(g.call(o + 2), g.call(o + 3))
	o += 4
	for sd: String in ["L", "R"]:
		var c := PackedFloat32Array()
		for k in 16:
			c.append(g.call(o + k))
		r["curl" + sd] = c
		o += 16
	r.toeL = 0.0
	r.toeR = 0.0
	return r


## the film's sword at that moment: how it is turned (its own z runs to the tip) and where the middle of the grip is
func sword_at(f: float) -> Transform3D:
	var x := clampf(f - first, 0.0, last - first - 0.001)
	var i := int(x)
	var w := FilmBoy.curve(x - i)
	var m := PackedFloat32Array()
	m.resize(12)
	for q in 4:
		var o: int = clampi(i - 1 + q, 0, last - first) * 12
		for k in 12:
			m[k] += swords[o + k] * w[q]
	return Transform3D(Basis(Vector3(m[0], m[3], m[6]), Vector3(m[1], m[4], m[7]), Vector3(m[2], m[5], m[8])).orthonormalized(), Vector3(m[9], m[10], m[11]) + moved)


## between two poses
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	var r := {}
	for k: String in a:
		if a[k] is Basis:
			r[k] = mix_(a[k], b[k], t)
		elif a[k] is PackedFloat32Array:
			var c := PackedFloat32Array()
			for i in 16:
				c.append(lerpf(a[k][i], b[k][i], t))
			r[k] = c
		else:
			r[k] = lerp(a[k], b[k], t)
	return r


## fist round the grip, thumb to the pommel, as far along the forearm's own way as the wrist lets it: where the hand has to be, and how turned
func grip(sd: String, sword: Transform3D, along: Vector3, dev := 0.4886921906) -> Array:
	var H: Dictionary = hand[sd]
	var d := sword.basis.z
	var fs := along.normalized()
	var fp := (fs - d * fs.dot(d)).normalized()
	var a := clampf(atan2(fs.dot(d), (fs - d * fs.dot(d)).length()), -dev, dev)
	var f := fp * cos(a) + d * sin(a)
	var k := -d * cos(a) + fp * sin(a)
	var n := f.cross(k) * (1.0 if sd == "L" else -1.0)
	var Rh := Basis(f, k, n) * (H.B as Basis).transposed()
	var off: Vector3 = (H.mcp - H.w) - H.f * 0.010 + H.n * 0.021
	return [sword.origin - Rh * off, Rh]


## the hand that never leaves the grip: the wrist gives way until arm and hand agree
func hold(q: Dictionary, sword: Transform3D, shoulder: Vector3, ahead: Vector3, low := 1.0) -> void:
	var l: Array = limb.armR
	var fs := ahead
	var g := []
	for i in 4:
		g = grip("R", sword, fs)
		var e := bend(shoulder, g[0], l[0], l[1], q.elbowR)
		fs = (ahead * ((1.0 - low) * 0.6) + (e[1] - e[0]).normalized() * (0.4 + 0.6 * low)).normalized()
	q.handR = g[0]
	q.handR_R = g[1]


static func hand_turn(H: Dictionary, sd: String, f: Vector3, n: Vector3) -> Basis:
	f = f.normalized()
	n = (n - f * n.dot(f)).normalized()
	var k := f.cross(n) * (-1.0 if sd == "L" else 1.0)
	var b := Basis(f, k, n)
	if b.determinant() * (H.B as Basis).determinant() < 0.0:
		b = Basis(f, -k, n)
	return b * (H.B as Basis).transposed()
