extends "res://game/film/live/film_jinn.gd"
## The small one with eight legs that lives in the empty village. How it walks, crouches and leaps is the game's (InkCrawler) and stays as it is; this lays the film's
## ink on it: a swollen back from which strands trail, each leg one long pull of the brush, and under a small hood the same pale mask.
## (No class_name: this is only loaded where the game is.)

const LEGS := [ARM_L, ARM_R, LEG_L, LEG_R, 7, 8, 9, 10]                         # (5 and 6 stay its hood and the brim of it)
const ALL := 11
const LEG_ := [0.034, 0.030, 0.025, 0.021, 0.027, 0.020, 0.014, 0.010, 0.003]   # from the hip over the knee to the tip: how thick
const BACK := [[0.52, -0.01, 0.030, 0.030], [0.44, 0.03, 0.125, 0.105], [0.33, 0.055, 0.200, 0.170], [0.20, 0.055, 0.232, 0.195], [0.08, 0.035, 0.195, 0.165],     # how far behind its
		[-0.03, 0.015, 0.130, 0.115], [-0.12, 0.030, 0.150, 0.125], [-0.20, 0.045, 0.120, 0.105], [-0.27, 0.060, 0.065, 0.065]]                                      # middle, how high, half as wide, half as deep (the game's metres)
static var _spider: ArrayMesh
var _joint := PackedVector4Array()
var _b := Transform3D()
var aloft := false                    ## it is in the air


func _meet() -> void:
	size = 0.72
	tubes = ALL
	low = true


func _there() -> bool:
	return is_instance_valid(who) and not who.is_queued_for_deletion()


func _inked() -> ArrayMesh:
	if _spider == null:
		var long := []
		var thick := []
		for i in ALL:
			long.append(1.22 if i in LEGS else LONG[i])
			thick.append(0.024 if i in LEGS else THICK[i])
		long[TORSO] = 0.99
		thick[TORSO] = 0.19
		var b := Brush.new(long, thick, 9)
		var r := b.r
		for k in ALL:
			b.under(k)
		for i in 30:                                                          # its back: from the shoulders over it and down behind
			var g := i / 30.0 * TAU + r.randf_range(-0.1, 0.1)
			b.stroke(TORSO, r.randf_range(0.70, 1.0) if i % 3 else r.randf_range(0.40, 0.62), r.randf_range(-0.04, 0.16), g, g + r.randf_range(-1.1, 1.1), r.randf_range(0.030, 0.052), r.randf_range(0.004, 0.024), r.randf())
		for i in 9:                                                           # and across, where it is fullest
			var g := r.randf_range(0.0, PI)
			b.stroke(TORSO, r.randf_range(0.20, 0.55), r.randf_range(0.15, 0.50), g - 1.2, g + 1.2, r.randf_range(0.024, 0.040), 0.020, r.randf())
		for k: int in LEGS:
			for i in 7:                                                       # two or three run through to the tip, the others end at the knee or begin there
				var g := r.randf() * TAU
				var t0 := r.randf_range(-0.02, 0.06) if i < 4 else r.randf_range(0.40, 0.52)
				b.stroke(k, t0, r.randf_range(0.52, 0.66) if i == 3 else r.randf_range(0.93, 1.02), g, g + r.randf_range(1.5, 4.5) * (1.0 if r.randf() < 0.7 else -1.0), r.randf_range(0.011, 0.020), r.randf_range(0.001, 0.010), r.randf())
		for i in 14:                                                          # the hood
			var sd := 1.0 if i % 2 == 0 else -1.0
			var f := (i / 2 + r.randf_range(0.2, 0.8)) / 7.0
			var t0 := lerpf(0.30, 1.0, f)
			b.stroke(HEAD, t0, maxf(t0 - r.randf_range(0.25, 0.60), -0.05), -PI / 2.0 + sd * 0.82, -PI / 2.0 + sd * r.randf_range(2.6, 3.5), r.randf_range(0.028, 0.044), r.randf_range(0.004, 0.012), r.randf())
		for i in 11:
			var up := i % 2 == 0
			b.stroke(BRIM, r.randf_range(0.34, 0.66), r.randf_range(-0.03, 0.10) if up else r.randf_range(0.90, 1.03), r.randf() * TAU, r.randf() * TAU, r.randf_range(0.016, 0.026), r.randf_range(0.001, 0.007), r.randf())
		for i in 14:
			b.loose(i)
		for i in 3 + FLY:
			b.loose(HANG + i if i < 3 else HANG + SWEEP + i - 3)
		_spider = b.mesh()
	return _spider


func _strands(r: RandomNumberGenerator) -> void:
	for i in 14:                                                              # they trail from its back
		var f := (i + 0.5) / 14.0
		_hangs.append({"n": i, "t": r.randf_range(0.04, 0.46), "a": lerpf(-0.35, PI + 0.35, f), "long": r.randf_range(0.34, 0.66), "w": r.randf_range(0.022, 0.042), "id": r.randf(), "p": PackedVector3Array(), "q": PackedVector3Array()})
	for i in 3:
		_sweeps.append({"tube": TORSO, "t": [0.35, 0.60, 0.15][i], "a": [PI * 0.3, PI * 0.7, PI * 0.5][i], "way": 1.0 if i % 2 == 0 else -1.0, "r": [0.95, 0.70, 0.82][i], "z": [0.62, 0.30, 0.86][i],
			"go": [1.7, 1.4, 1.9][i], "w": [0.052, 0.040, 0.046][i], "id": r.randf(), "acc": 0.0, "p": PackedVector3Array(), "v": PackedVector3Array()})


func _read(_dt: float) -> void:
	who.call("_process", 0.0)                                                 # (its legs as they are in this very picture)
	_joint = who.get("_joints")
	var smooth := who.is_physics_interpolated_and_enabled()
	var b: Node3D = who.get("_body")
	_b = b.get_global_transform_interpolated() if smooth else b.global_transform
	var axes := Basis(FilmBoy.to_film(_b.basis.x).normalized(), FilmBoy.to_film(_b.basis.y).normalized(), FilmBoy.to_film(_b.basis.z).normalized())
	for q: Array in [["hips", Vector3(0, 0.05, 0.22)], ["spine", Vector3(0, 0.03, 0.05)], ["chest", Vector3(0, 0.04, -0.12)], ["head", Vector3(0, 0.09, -0.30)]]:
		_j[q[0]] = Transform3D(axes, _film(_b * (q[1] as Vector3)))
	var p := _film(_b.origin)
	_floor = scene.land.height(Vector2(p.x, p.y)) if scene.land else p.z - 0.2
	_feet = Vector3(p.x, p.y, _floor)
	if scene.land:
		_slope = Vector2(scene.land.height(Vector2(p.x + 0.4, p.y)) - _floor, scene.land.height(Vector2(p.x, p.y + 0.4)) - _floor) / 0.4
	_mid = at("spine")


func _film(p: Vector3) -> Vector3:
	return FilmBoy.to_film(p) * K + shift


func _watch() -> void:
	var m: int = who.get("mode")
	var want := 0.035 + 0.02 * sin(clock * 2.1)
	if m == InkCrawler.C.CROUCH:
		want = 1.0
	elif m == InkCrawler.C.LEAP:
		want = 1.5
	elif m in [InkCrawler.C.RECOVER, InkCrawler.C.DEAD]:
		want = 0.0
	ember = lerpf(ember, want * smoothstep(0.85, 1.0, formed), 0.16)
	var hp := float(who.get("hp"))
	if _hp >= 0.0 and hp < _hp - 0.01:
		var away := at("chest") - watched
		away.z = 0.0
		struck(away.normalized(), clampf((_hp - hp) / 12.0, 0.6, 2.0))
	_hp = hp
	if m == InkCrawler.C.DEAD and not _dead:
		beaten()


func _limbs() -> void:
	var x: Vector3 = _j.hips.basis.x
	var up: Vector3 = _j.hips.basis.y
	var s := K / size
	for i in ROWS:
		var q: Array = BACK[i]
		var n: Array = BACK[mini(i + 1, ROWS - 1)]
		var o: Array = BACK[maxi(i - 1, 0)]
		var d := (_film(_b * Vector3(0, n[1], n[0])) - _film(_b * Vector3(0, o[1], o[0]))).normalized()
		var breath := 1.0 + 0.025 * sin(clock * 2.6) * (1.0 if i in [2, 3, 4] else 0.3)
		_ring(TORSO, i, _film(_b * Vector3(0, q[1], q[0])), x, x.cross(d), float(q[2]) * s * breath, float(q[3]) * s * breath)
	for i in LEGS.size():
		var p := []
		for k in 4:
			var v := _joint[i * 4 + k]
			p.append(_film(Vector3(v.x, v.y, v.z)))
		var side := ((p[3] as Vector3) - (p[0] as Vector3)).cross(up).normalized()
		_limb(LEGS[i], p, [0.0, 3.9, 7.0, 8.0], side, side, LEG_)


func _bodied(e: float) -> void:
	for i: int in [0, 1, 2, 3, 4, 5, 6, 7]:
		var u: Array = _c[TORSO * ROWS + i]
		var v: Array = _c[TORSO * ROWS + i + 1]
		_puff(u[0], (float(u[3]) + float(u[4])) * 0.48, v[0], (float(v[3]) + float(v[4])) * 0.48, e * _up_to(u[0]))
	for t: int in LEGS:
		for i: int in [0, 2, 4, 6]:
			var u: Array = _c[t * ROWS + i]
			var v: Array = _c[t * ROWS + i + 2]
			_puff(u[0], float(u[3]) * 1.55, v[0], float(v[3]) * 1.55, 1.25 * e * _up_to(u[0]))
	_hooded(e)


func _solid(e: float) -> void:
	for i in [0, 2, 5]:
		var u: Array = _c[TORSO * ROWS + i]
		var v: Array = _c[TORSO * ROWS + mini(i + 3, ROWS - 1)]
		_cap(u[0], v[0], (float(u[3]) + float(v[3])) * 0.5 * 0.92, e)
	for t: int in LEGS:
		for i in [0, 4]:
			var u: Array = _c[t * ROWS + i]
			var v: Array = _c[t * ROWS + i + (4 if i == 0 else 3)]
			_cap(u[0], v[0], (float(u[3]) + float(v[3])) * 0.5, e)
	_cap(_c[HEAD * ROWS + 2][0], _c[HEAD * ROWS + 6][0], 0.128 * HEADS * size, e)


func shades() -> Array:
	return [Vector4(_mid.x, _mid.y, _mid.z, 0.20 * smoothstep(0.3, 1.0, formed) * (1.0 - smoothstep(0.1, 0.8, torn)))]
