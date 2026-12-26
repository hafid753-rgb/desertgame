extends RefCounted
## The game's journey as a place in the film's light: its own dunes (the journey's baked heights), and what stands on them: houses, towers, rocks. They are
## seen in the film's world and solid in the game's. The point of the journey that is asked for lies where the film has its crest; its north is the film's.
## (No class_name: this is only loaded where the game is.)

const K := FilmMirror.K
const POINTS := 4096                               ## of the picture that says how high everything solid stands
var at := Vector3.ZERO                             ## journey metres
var side := 1126.0                                 ## how wide the ground is whose solid things throw shadows (film metres: all of the journey), and its corner
var corner := Vector2.ZERO
var terrain: JourneyTerrain
var world: JourneyWorld
var into_film: Transform3D
var into_game: Transform3D
var top := 30.0                                    ## nothing stands higher (film metres)
var heights: ImageTexture
var bare: ImageTexture                             ## the same without the crest he sits on
var seat := false                                  ## the film's own crest lies where he sits (land/film_land.gd)
var pond := Vector4.ZERO                           ## standing water (film metres): its middle, how high it stands, how far from there it may reach (0: none)
var _above: FilmPieces                             ## who takes that picture, and
var _solid: FilmPieces.Whole
const CLOSE := 2048                                ## points of a finer one round him, and how wide it is (land/where.glslinc knows the first: POINTS_)
const CLOSE_WIDE := 40.96
var _close: FilmPieces.Whole
var _close_mats: Array[ShaderMaterial] = []
var _close_mid := Vector3.ZERO                     ## what it shows (its middle, film metres), and the height it counts from
var _close_next := Vector3.ZERO                    ## ... and as soon as the next one is whole
var _from_moon: FilmPieces                         ## leaves and twigs as the moon sees them
var _moon: FilmPieces.Whole
const DEEP := 700.0
const MOON_WIDE := Vector2(400, 175)               ## how much of the land that picture shows, across and up
var moon_mid := Vector3.ZERO                       ## what it looks at (engine axes)
var _moon_next := Vector3.ZERO                     ## ... and as soon as the next one is whole


func _init(x: float, z: float, seat_ := false) -> void:
	seat = seat_
	terrain = JourneyTerrain.new()
	var water := _dig()
	at = Vector3(x, terrain.height(x, z), z)
	if water.w > 0.0:
		pond = Vector4((at.x - water.x) * K, (water.z - at.z) * K, (water.y - at.y) * K, water.w * K)
	corner = Vector2((at.x + terrain.half) * K - side + 12.0, (terrain.half - at.z) * K - side + 12.0)              # (what lies north of the bake too: the village he looks for)
	var turn := Basis(Vector3.UP, PI)
	into_game = Transform3D(turn, Vector3(at.x, FilmGround.UP - at.y, at.z))
	into_film = Transform3D(turn.scaled(Vector3.ONE * K), Vector3(at.x, -at.y, at.z) * K)
	var h := terrain.heights.duplicate()
	bare = _picture(h)
	if seat:                                                                       # (one height a metre is too few for the crest he sits on; this is only what light is thrown back from)
		for j in range(-17, 18):
			for i in range(-17, 18):
				var q := Vector2(-(roundf(at.x) + i - at.x), roundf(at.z) + j - at.z) * K
				var n := (int(roundf(at.z)) + j + int(terrain.half)) * terrain.n + int(roundf(at.x)) + i + int(terrain.half)
				h[n] = lerpf(FilmLand._crest(q.x, q.y) / K + at.y, h[n], smoothstep(6.0, 16.0, q.length()))
	heights = _picture(h)


func _picture(h: PackedFloat32Array) -> ImageTexture:
	var im := Image.create_from_data(terrain.n, terrain.n, false, Image.FORMAT_RF, h.to_byte_array())
	im.convert(Image.FORMAT_RH)
	return ImageTexture.create_from_image(im)


## The bake has a plain bowl there. Instead: a shore that runs in and out, a bank to walk down, a bed a boy can stand on. -> middle, how high the water stands, how far
func _dig() -> Vector4:
	var o: Array = terrain.layout.get("oasis", [])
	if o.is_empty():
		return Vector4.ZERO
	var c := Vector2(o[0], o[2])
	var level := float(o[1]) - 0.06
	var h := terrain.heights
	for j in range(int(c.y + terrain.half) - 17, int(c.y + terrain.half) + 18):
		for i in range(int(c.x + terrain.half) - 17, int(c.x + terrain.half) + 18):
			var p := Vector2(i - terrain.half, j - terrain.half) - c
			var r := p.length()
			var d := r - Shore.at(atan2(p.y, p.x))
			var to := level - 0.62 * (1.0 - exp(d / 2.4))
			if d > 0.0:
				to = level + 0.17 * (1.0 - exp(-d / 0.75)) + 0.05 * sin(p.x * 0.9 + 1.0) * sin(p.y * 0.75) * smoothstep(0.6, 4.0, d)
			h[j * terrain.n + i] = lerpf(h[j * terrain.n + i], to, smoothstep(16.5, 12.5, r))
	terrain.heights = h
	return Vector4(c.x, level, c.y, 11.0)


## film places -> how high the bare sand lies (film metres)
func height(p: Vector2) -> float:
	return (terrain.height(at.x - p.x / K, at.z + p.y / K) - at.y) * K


## for the shaders that draw the ground up: which point of it is meant, and its heights
func table() -> PackedByteArray:
	return PackedFloat32Array([at.x, at.z, at.y, 2.0 if seat else 1.0, K, terrain.n, terrain.half, float(terrain.layout.get("tilt", 0.024)), pond.x, pond.y, pond.z, pond.w]).to_byte_array()


func high() -> PackedByteArray:
	return terrain.heights.to_byte_array()


func solids() -> FilmPieces.Whole:
	return _solid


func solid_window() -> PackedByteArray:
	return PackedFloat32Array([corner.x, corner.y, 1.0 / side, 1.0, top, side / POINTS, 0, 0]).to_byte_array()


## everything that stands there is built by the journey itself, and solid for the game's player
func build(game: Node, bare := false) -> void:
	game.get_viewport().disable_3d = true                                       # (the journey's own picture is not drawn)
	world = Bare.new() if bare else Most.new()
	game.add_child(world)
	world.plan(terrain)
	world.build(terrain)
	if world is Most:
		world.oasis_palms(_oasis())
		for mi: MeshInstance3D in world.clay:
			mi.set_meta("wears", "clay")
	for b: StaticBody3D in world.find_children("*", "StaticBody3D", true, false):
		b.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE               # (the world stands still, but its walls and rocks go on being solid)
	world.process_mode = Node.PROCESS_MODE_DISABLED                              # (only now: a body that is told so while its world stands still already is worked out a second time, all its shapes)
	for w: Node3D in world.wells:
		w.rope.set_meta("moves", true)
		w.bucket.set_meta("moves", true)
		for mi in w.get_children():
			if mi is MeshInstance3D and mi.material_override == world._mats["wood"]:
				mi.set_meta("tint", Vector4(0.095, 0.060, 0.038, 1.0))
			elif mi is MeshInstance3D and mi.material_override is ShaderMaterial:              # (its ring: stones of the walls)
				mi.set_meta("wears", "masonry")
				mi.set_meta("tint", Vector4(1, 1, 1, 1.5))
				mi.set_meta("round", 1.1)
		for mi in w.bucket.get_children():
			mi.set_meta("moves", true)


## tests: only what is built of stone and earth
class Bare extends JourneyWorld:
	func _acacias() -> void:
		pass

	func _steppe() -> void:
		pass

	func _props() -> void:
		pass

	func _escarpment() -> void:
		pass


## everything; but what came with pictures of its own (palms, grass, bushes) is only noted down here and grown anew (live/film_green.gd)
class Most extends JourneyWorld:
	var grows: Array = []                                                      ## what, where, how large, how turned
	var doors: Array = []                                                      ## where somebody lives and a lamp burns: the middle of the sill, which way it looks, how wide, how high, how high over the floor, its own number
	var clay: Array[MeshInstance3D] = []

	## Nobody sees what these things were painted with; it only tells what they are made of (_wears). The engine makes a shader for every kind of standard material as
	## soon as one is there, and whoever lets go of it waits until that is done: that was two thirds of the time this world took to build. So the models stay as
	## they were read, and there are no standard materials of our own.
	var _kept := []

	func _materials() -> void:
		super()
		_kept.append_array([_mats["wood"], _mats["plain"]])
		for k: String in ["wood", "plain"]:
			_mats[k] = ShaderMaterial.new()

	# the rocks are most of the work here, and none of them asks for another: all cores break them (film_crew.gd), and _commit() lays them down
	var _crew: RefCounted
	var _rocks := []                                                           ## for each that was given out: the group of its body, where that is (null: a table's lies where it is)

	func _break(what: Callable, group: String, on: Variant) -> void:
		if _crew == null:
			Rock.ready_()
			_crew = Crew.new()
		_crew.give(what)
		_rocks.append([group, on])

	func _block(key: String, at: Transform3D, size: Vector3, color: Color, ground: float, group: String) -> void:
		_break(Rock.block.bind(key, at, size, color, ground), group, at)

	func _table(key: String, out: PackedVector2Array, top: float, foot: float, step: float, own: int, group: String, bays := 3.0, color := Color.WHITE, fine := 1.0) -> void:
		_break(Rock.table.bind(terrain, key, out, top, foot, step, own, bays, color, fine), group, null)

	func _commit() -> void:
		if _crew:
			var got: Array = _crew.gather()
			var piles := {}
			for i in got.size():
				for p: RefCounted in got[i][0]:
					var h := _heap(p.key, p.at)
					if not piles.has(h):
						piles[h] = []
					piles[h].append(p)
				if _rocks[i][0] == "":
					continue
				var col := CollisionShape3D.new()
				if _rocks[i][1] == null:
					var shape := ConcavePolygonShape3D.new()
					shape.set_faces(got[i][1])
					shape.backface_collision = true
					col.shape = shape
				else:
					var shape := ConvexPolygonShape3D.new()
					shape.points = got[i][1]
					col.shape = shape
					col.transform = _rocks[i][1]
				_body(_rocks[i][0]).add_child(col)
			_crew = Crew.new()
			for h: Heap in piles:
				_crew.give(Rock.pile.bind(h.verts, h.norms, h.tints, h.above, h.idx, piles[h]))
			var laid: Array = _crew.gather()
			for i in laid.size():
				var h: Heap = piles.keys()[i]
				h.verts = laid[i][0]
				h.norms = laid[i][1]
				h.tints = laid[i][2]
				h.above = laid[i][3]
				h.idx = laid[i][4]
			_crew = null
			_rocks.clear()
		super()

	func _mesh_parts(path: String) -> Array:
		_kept.append(load(path))
		return super(path)

	## people live where the well has water, in the walled town, and in the village he looks for
	func _lives(p: Vector3) -> bool:
		if p.z < -640.0 or in_town(p.x, p.z):
			return true
		for k: Dictionary in terrain.layout["ksars"]:
			if String(k["well"]) == "working" and Vector2(p.x - float(k["center"][0]), p.z - float(k["center"][1])).length() < 34.0:
				return true
		return false

	func _arch(key: String, base: Vector3, n: Vector3, w: float, h: float, color: Color) -> void:
		if key == "wood" and w < 1.2 and _lives(base):
			var own := fposmod(sin(base.x * 12.9898 + base.z * 78.233 + base.y * 3.17) * 43758.5453, 1.0)
			if own < (0.62 if w < 0.6 else 0.36):
				doors.append([base, n, w, h, 1.35 if w < 0.6 else 0.0, own])
				return
		super(key, base, n, w, h, color)

	## what the journey piles up out of boxes is broken and weathered stone here (live/film_rock.gd). Its own functions still run, so that chance puts everything else where it was
	var _mute := false

	func _box(key: String, center: Vector3, size: Vector3, yaw: float = 0.0, color: Color = Color.WHITE, group: String = "", ground_y: float = NAN, tilt: Vector3 = Vector3.ZERO) -> void:
		if _mute:
			return
		if key == "rock":
			_block(key, Transform3D(Basis.from_euler(Vector3(tilt.x, yaw, tilt.z)), center), size, color, center.y - size.y * 0.5 if is_nan(ground_y) else ground_y, group)
			return
		super(key, center, size, yaw, color, group, ground_y, tilt)

	func _escarpment() -> void:
		_mute = true
		super()
		_mute = false
		var lip := 17.0
		_table("rock", PackedVector2Array([Vector2(-292, -19), Vector2(-120, -23), Vector2(-20, -18), Vector2(61, -21), Vector2(60, -58), Vector2(63, -98), Vector2(-60, -103), Vector2(-292, -97)]), lip, 5.0, 1.15, 901, "rock", 5.0)
		_table("rock", PackedVector2Array([Vector2(91, -20), Vector2(170, -17), Vector2(292, -21), Vector2(292, -98), Vector2(180, -102), Vector2(89, -97), Vector2(92, -60)]), lip - 1.0, 5.0, 1.15, 902, "rock", 4.0)
		var r := RandomNumberGenerator.new()
		r.seed = 1201
		for k in 96:                                                               # what fell: along the foot, some in the gorge
			var x := r.randf_range(-270.0, 270.0)
			var z := -14.0 + absf(r.randfn(0.0, 4.5))
			if k % 6 == 0 or x > 58.0 and x < 94.0:
				x = r.randf_range(65.0, 87.0)
				z = r.randf_range(-92.0, -20.0)
			var s := r.randf_range(0.5, 1.2) if k % 3 > 0 else r.randf_range(1.2, 3.4)
			var way := x - (72.0 + (10.0 - z) * 0.043)                                 # (the caravans' way through stays free)
			if absf(way) < 4.0 + s * 0.8:
				x += (4.0 + s * 0.8) * (1.0 if way > 0.0 else -1.0) - way
			var g := terrain.height(x, z)
			_box("rock", Vector3(x, g + s * 0.22, z), Vector3(s * r.randf_range(1.0, 1.6), s * r.randf_range(0.6, 1.0), s * r.randf_range(0.9, 1.3)), r.randf() * PI, Color.WHITE, "rock", g, Vector3(r.randf_range(-0.35, 0.35), 0, r.randf_range(-0.35, 0.35)))

	func _buttes() -> void:
		_mute = true
		super()
		_mute = false
		var r := RandomNumberGenerator.new()
		r.seed = 1202
		var k := 0
		for b: Vector2 in [Vector2(-120, 330), Vector2(140, 250), Vector2(-60, -250), Vector2(110, -310)]:
			k += 1
			_table("rock", Rock.round_(b, r.randf_range(6.0, 9.5), r.randf_range(5.0, 7.5), 40 + k), terrain.height(b.x, b.y) + r.randf_range(9.0, 14.0), r.randf_range(3.5, 5.0), 0.6, 910 + k, "rock", 1.2, Color.WHITE, 0.5)
			for q in 7:
				var a := r.randf() * TAU
				var p := b + Vector2(cos(a), sin(a)) * r.randf_range(11.0, 16.0)
				var s := r.randf_range(0.5, 1.9)
				var g := terrain.height(p.x, p.y)
				_box("rock", Vector3(p.x, g + s * 0.2, p.y), Vector3(s * 1.3, s * 0.8, s * 1.1), r.randf() * PI, Color.WHITE, "rock", g, Vector3(r.randf_range(-0.3, 0.3), 0, r.randf_range(-0.3, 0.3)))

	var lanterns: Array[Vector3] = []                                          ## those that hang in the market and at the gate

	## a stall as it stands in the market at night: a mud bench, cloth over four poles that sags between them, a lantern under it
	func _town_stall(it: Dictionary) -> void:
		var at: Vector2 = it["at"]
		var o := Vector3(at.x, float(it["y"]), at.y)
		var yaw: float = it["yaw"]
		var b := Basis(Vector3.UP, yaw)
		var sw: float = it["w"]
		var sd: float = it["d"]
		var pick := _rng.randi() % 3
		var r := RandomNumberGenerator.new()
		r.seed = hash(Vector2i(at * 10.0))
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var h := 2.32 if cz > 0.0 else 2.02
				_box("wood", o + b * Vector3(cx * sw * 0.5, h * 0.5 - 0.1, cz * sd * 0.5), Vector3(0.065, h + 0.2, 0.065), yaw + r.randf(), WOOD_DARK, "", o.y, Vector3(r.randf_range(-0.03, 0.03), 0, r.randf_range(-0.03, 0.03)))
		_awning(o, b, sw, sd, [Color(0.30, 0.060, 0.035), Color(0.46, 0.33, 0.17), Color(0.045, 0.075, 0.17)][pick], r)
		_mud_block(o + b * Vector3(0, 0, -0.08), Vector3(sw * 0.82, 0.58, sd * 0.40), yaw, o.y, Color(1.0, 0.93, 0.86), 0.04, "rock", 0.4)
		var stuff := [Color(0.030, 0.050, 0.16), Color(0.33, 0.055, 0.030), Color(0.50, 0.33, 0.12), Color(0.42, 0.36, 0.27), Color(0.10, 0.035, 0.05)]
		var x := -sw * 0.34
		while x < sw * 0.34:                                                        # folded cloth, in piles
			var wide := r.randf_range(0.24, 0.36)
			if r.randf() < 0.72:
				var y := 0.58
				for k in r.randi_range(1, 5):
					var thick := r.randf_range(0.035, 0.065)
					_box("wood", o + b * Vector3(x + wide * 0.5, y + thick * 0.5, -0.08 + r.randf_range(-0.04, 0.04)), Vector3(wide * r.randf_range(0.86, 1.0), thick, sd * 0.40 * r.randf_range(0.62, 0.8)), yaw + r.randf_range(-0.06, 0.06), stuff[r.randi() % stuff.size()], "", o.y)
					y += thick
			x += wide + 0.05
		for k in r.randi_range(1, 3):
			var p := o + b * Vector3(sw * r.randf_range(-0.5, 0.5), 0, sd * r.randf_range(0.30, 0.5))
			_prop(PM + ("Jar01_Art.glb" if r.randf() < 0.5 else "Jar02_Art.glb"), Vector3(p.x, terrain.height(p.x, p.z), p.z), r.randf_range(0.20, 0.34), r.randf() * TAU)
		if r.randf() < 0.66:
			lanterns.append(o + b * Vector3(sw * r.randf_range(-0.25, 0.25), 1.72, sd * 0.24))

	func _town_palm(at: Vector3, tall: float, lean: Vector3) -> void:
		grows.append(["palm", at, tall / 5.6, atan2(lean.x, lean.z)])

	func _awning(o: Vector3, b: Basis, sw: float, sd: float, color: Color, r: RandomNumberGenerator) -> void:
		var nx := 14
		var nz := 8
		var w2 := sw * 0.5 + 0.26
		var d2 := sd * 0.5 + 0.28
		var own := r.randf() * TAU
		var rows := nz + 3                                                         # (the last two hang down in front, in scallops)
		var pts := PackedVector3Array()
		for j in rows:
			for i in nx + 1:
				var u := float(i) / nx * 2.0 - 1.0
				var v := minf(float(j) / nz, 1.0) * 2.0 - 1.0
				var h := lerpf(2.0, 2.28, (v + 1.0) * 0.5) - 0.15 * (1.0 - u * u) * (0.5 + 0.5 * (1.0 - v * v)) - 0.05 * smoothstep(0.82, 1.0, absf(u)) + 0.013 * sin(u * 8.0 + v * 4.0 + own)
				var hang := maxi(j - nz, 0) * (0.075 + 0.030 * cos(u * PI * 6.0))
				pts.append(o + b * Vector3(u * w2, h - hang, v * d2 + 0.02 * maxi(j - nz, 0)))
		for side in [1.0, -1.0]:
			var heap = _heap("wood", o)
			var first: int = heap.verts.size()
			for j in rows:
				for i in nx + 1:
					var a := pts[j * (nx + 1) + mini(i + 1, nx)] - pts[j * (nx + 1) + maxi(i - 1, 0)]
					var c := pts[mini(j + 1, rows - 1) * (nx + 1) + i] - pts[maxi(j - 1, 0) * (nx + 1) + i]
					var n: Vector3 = c.cross(a).normalized() * float(side)
					heap.put(pts[j * (nx + 1) + i] + n * 0.004, n, color.lightened(0.05) if side < 0.0 else color, 2.0)
			for j in rows - 1:
				for i in nx:
					var q := first + j * (nx + 1) + i
					var t := [q, q + 1, q + nx + 2, q, q + nx + 2, q + nx + 1] if side > 0.0 else [q, q + nx + 2, q + 1, q, q + nx + 1, q + nx + 2]
					for k: int in t:
						heap.idx.append(k)

	func _town_gate(it: Dictionary, tint: Color) -> void:
		super(it, tint)
		var b := Basis(Vector3.UP, float(it["yaw"]))
		var o := Vector3((it["at"] as Vector2).x, float(it["y"]), (it["at"] as Vector2).y)
		for sd in [-1.0, 1.0]:
			var p := o + b * Vector3(float(sd) * (float(it["half"]) - 1.6), 2.75, (float(it["thick"]) + 2.4) * 0.5 + 0.34)
			_box("wood", p + b * Vector3(0, 0.25, -0.2), Vector3(0.07, 0.07, 0.75), float(it["yaw"]), WOOD_DARK, "", o.y)
			lanterns.append(p)

	## the village he looks for: far off on its rock, its windows lit
	func _home_village() -> void:
		_mute = true
		super()
		_mute = false
		var c := Vector3(-30, 7.0, -760)
		var own := _rng
		_rng = RandomNumberGenerator.new()
		_rng.seed = 1203
		_table("rock", Rock.round_(Vector2(c.x, c.z), 92.0, 44.0, 51), c.y, 16.0, 2.2, 920, "", 9.0)
		_minaret(c + Vector3(6, 0.2, -4), 24.0)
		for k in 44:
			var a := k * 2.399963
			var far := sqrt((k + 0.7) / 44.0)
			var p := c + Vector3(cos(a) * far * 62.0, 0.1, sin(a) * far * 25.0)
			if Vector2(p.x - c.x - 6.0, p.z - c.z + 4.0).length() < 7.0:
				continue
			var s := Vector3(_rng.randf_range(5.5, 9.5), _rng.randf_range(3.6, 7.4) * (1.15 - 0.4 * far), _rng.randf_range(5.0, 8.5))
			_house(p, s, _rng.randf_range(-0.25, 0.25), 0.0, -1.0, 0.0, c.y, false)
			if _rng.randf() < 0.55:                                                   # (seen from so far only a broad window is more than a spark)
				doors.append([p + Vector3(_rng.randf_range(-0.3, 0.3) * s.x, s.y * 0.55, s.z * 0.5 + 0.1), Vector3(0, 0, 1), 0.8, 1.3, 1.1, _rng.randf()])
		_rng = own

	func _steppe() -> void:                                                    # (scrub lies low: it throws its shadow like a stone; a tree does not)
		var n := get_child_count()
		super()
		for i in range(n, get_child_count()):
			get_child(i).set_meta("low", true)

	func _prop(path: String, where: Vector3, scale_: float, yaw: float, collide: bool = false, sink: float = 0.0) -> Node3D:
		var f := path.get_file()
		var kind := ""
		if f.begins_with("palm_tree"):
			kind = "palm"
		elif f.begins_with("grass_") or f.begins_with("SmallGrass"):
			kind = "grass"
		elif f.begins_with("plant_") or f in ["Bush02.glb", "Bush08.glb"]:
			kind = "sedge"
		elif f.begins_with("Bush") or f.begins_with("bush_"):
			kind = "bush"
		if f.begins_with("Mountain"):                                              # (the rocks that stand alone in the sand: a ridge, a tower, a long wall)
			var half := (Vector2(3.4, 1.2) if f.contains("01") else Vector2(1.5, 1.4) if f.contains("03") else Vector2(11.0, 2.2)) * scale_
			var high := (2.7 if f.contains("01") else 6.4 if f.contains("03") else 4.7) * scale_
			var own := int(absf(where.x * 13.0 + where.z * 7.0)) % 9973
			var out := PackedVector2Array()
			for q in Rock.round_(Vector2.ZERO, half.x, half.y, own):
				out.append(Vector2(where.x, where.z) + q.rotated(-yaw))
			var k := clampf(half.y / 10.0, 0.14, 0.6)
			_table("rock", out, where.y + high * 0.95, minf(high * 0.45, half.y * 1.3), 1.15 * k + 0.08, own, "rock" if collide else "", half.y * 0.25, Color.WHITE, k)
			var n := Node3D.new()
			n.position = where
			add_child(n)
			return n
		if f.begins_with("Stone") or f.begins_with("stone_"):
			var s := (Vector3(2.2, 0.8, 2.1) if f.contains("01") else (Vector3(1.3, 1.9, 1.0) if scale_ > 1.2 else Vector3(1.5, 0.9, 1.2)) if f.contains("03") else Vector3(1.5, 1.25, 1.4)) * scale_
			var tilt := fposmod(where.x * 3.7, 1.0) - 0.5
			_block("rock", Transform3D(Basis.from_euler(Vector3(tilt * 0.5, yaw, tilt * 0.35)), where + Vector3(0, s.y * 0.30, 0)), s, Color.WHITE, where.y, "rock" if collide else "")
			var n := Node3D.new()
			n.position = where
			add_child(n)
			return n
		if kind == "":
			if f.begins_with("Jar"):                                                  # (what is solid of it was worked out beforehand, tests/jar_hulls.gd: it takes longer than the whole town)
				if not _prop_cache.has(path):
					_prop_cache[path] = load(path)
					var of := (_prop_cache[path] as PackedScene).instantiate()
					var hull := "res://game/film/live/%s_hull.res" % f.get_basename().to_lower()
					if ResourceLoader.exists(hull):
						_hulls[(of.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh] = load(hull)
					of.free()
			var n := super(path, where, scale_, yaw, collide, sink + (0.20 if f.begins_with("Jar") else 0.0))              # (a jar stands in the sand, or it would fall)
			if f.begins_with("Jar"):
				for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
					mi.mesh = Pot.jar(1 if f.contains("02") else 0, int(absf(where.x * 7.0 + where.z * 13.0)))
					clay.append(mi)
			return n
		where = _dry(where, 1.3 if kind == "palm" else 0.35)
		grows.append([kind, where, scale_, yaw])
		var n := Node3D.new()
		n.position = where
		if collide:
			var body := StaticBody3D.new()
			body.add_to_group("rock")
			var cs := CollisionShape3D.new()
			var c := CylinderShape3D.new()
			c.radius = 0.21 * scale_
			c.height = 5.0 * scale_
			cs.shape = c
			cs.position.y = 2.5 * scale_
			body.add_child(cs)
			n.add_child(body)
		add_child(n)
		return n

	## out of the water, so far from its edge
	func _dry(p: Vector3, far: float) -> Vector3:
		var q := Vector2(p.x - oasis_center.x, p.z - oasis_center.z)
		var r := q.length()
		if r > 13.0 or r < 0.01:
			return p
		var least := Shore.at(atan2(q.y, q.x)) + far
		if r >= least:
			return p
		q *= least / r
		return _ground(Vector3(oasis_center.x + q.x, 0, oasis_center.z + q.y))


## how far the water of the oasis reaches on each side (journey metres)
class Shore:
	static func at(a: float) -> float:
		return 6.4 * (1.0 + 0.16 * sin(a * 2.0 + 0.7) + 0.09 * sin(a * 5.0 + 2.1) + 0.05 * sin(a * 9.0))


## which of the film's materials a thing of the journey wears; "" when it has none yet
func _wears(g: GeometryInstance3D) -> String:
	if g.has_meta("wears"):
		return g.get_meta("wears")
	for k: String in ["mud", "masonry", "rock", "rock_warm", "rock_small", "rock_prop", "wood", "plain"]:
		if g.material_override == world._mats[k]:
			return k
	if g.material_override is StandardMaterial3D and (g.material_override as StandardMaterial3D).albedo_texture == null:
		return "" if (g.material_override as StandardMaterial3D).emission_enabled else "plain"
	if g.material_override is ShaderMaterial:
		var from := (g.material_override as ShaderMaterial).shader.resource_path.get_file()
		return {"paint_tuft.gdshader": "twig", "paint_bark.gdshader": "bark"}.get(from, "")
	return ""


## seen from straight above: how high it all stands. Once for the whole land, and from then on finer round him
func measure(game: Node) -> void:
	_above = FilmPieces.new(game, Vector2i.ONE * 1024, 600.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://game/film/film_height.gdshader")
	m.set_shader_parameter("u_place_h", bare)
	m.set_shader_parameter("u_place", Vector4(at.x, at.z, at.y, K))
	m.set_shader_parameter("u_place_as", Vector4(terrain.n, terrain.half, float(terrain.layout.get("tilt", 0.024)), 1.0 if seat else 0.0))
	var n := 0
	for g in _all():
		if not _wears(g) in ["", "twig", "bark", "wood", "plain"] or g.has_meta("low") and _wears(g) != "":      # (a tree is no pillar)
			var c := _copy(g)
			c.material_override = m
			c.visibility_range_begin = 0.0
			c.visibility_range_end = 0.0
			_above.add(c)
			n += 1
	var none := MeshInstance3D.new()                                             # (where nothing stands)
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * side * 1.1
	none.mesh = flat
	var m_none := m.duplicate() as ShaderMaterial
	m_none.set_shader_parameter("u_none", true)
	none.material_override = m_none
	none.position = Vector3(corner.x + side / 2.0, -150.0, -(corner.y + side / 2.0))
	_above.add(none)
	FilmClock.stage("  copies made")
	_solid = FilmPieces.Whole.new(Vector2i.ONE * POINTS, Vector2.ONE * side, false)
	_close = FilmPieces.Whole.new(Vector2i.ONE * CLOSE, Vector2.ONE * CLOSE_WIDE, true)
	_close_mats = [m, m_none]
	_above.take(_solid, Transform3D(DOWN, Vector3(corner.x + side / 2.0, 300.0, -(corner.y + side / 2.0))))
	await _whole(_above)
	FilmClock.stage("  all of it measured")
	_above.vp.size = Vector2i.ONE * 512
	_close_over(Vector2.ZERO)
	await _whole(_above)
	_close_mid = _close_next
	print("place: %d things stand there" % n)


## (while everything is made ready)
func _whole(p: FilmPieces) -> void:
	while not p.step():
		await RenderingServer.frame_post_draw


## the finer one shall show the land round this place (film metres)
func _close_over(p: Vector2) -> void:
	p = (p / (CLOSE_WIDE / CLOSE)).round() * (CLOSE_WIDE / CLOSE)                    # (its points keep their places in the world)
	_close_next = Vector3(p.x, p.y, height(p))
	for m in _close_mats:
		m.set_shader_parameter("u_base", _close_next.z)
	_above.take(_close, Transform3D(DOWN, Vector3(p.x, 300.0, -p.y)))


const DOWN := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)


func close() -> FilmPieces.Whole:
	return _close


func close_window() -> PackedByteArray:
	return PackedFloat32Array([_close_mid.x - CLOSE_WIDE / 2.0, _close_mid.y - CLOSE_WIDE / 2.0, 1.0 / CLOSE_WIDE, _close_mid.z]).to_byte_array()


## film_boy.gd asks: the picture, and its axes: right, up, towards the moon, each with where the middle lies on it; how wide, how deep
func lace() -> RID:
	return _moon.use if _moon else RID()


func lace_window() -> PackedFloat32Array:
	var l := FilmBoy.from_film(FilmNight.dirn(60, 23))
	var x := Vector3.UP.cross(l).normalized()
	var y := l.cross(x)
	var r := PackedFloat32Array()
	for v: Vector3 in [x, y, l]:
		var f := FilmBoy.to_film(v)
		r.append_array([f.x, f.y, f.z, -v.dot(moon_mid)])
	r.append_array([2.0 / MOON_WIDE.x, 2.0 / MOON_WIDE.y, MOON_WIDE.x / 2048.0, 1.0])
	return r


## the moon never moves: what it sees of leaves and twigs is one picture, taken again when he has gone some way. things: copies of them
func _moonlit(game: Node, things: Array) -> void:
	_from_moon = FilmPieces.new(game, Vector2i(512, 448), DEEP, Viewport.MSAA_4X)
	_moon = FilmPieces.Whole.new(Vector2i(2048, 896), MOON_WIDE, true)
	var ms := []
	for card in [false, true]:
		var m := ShaderMaterial.new()
		m.shader = load("res://game/film/film_lace.gdshader")
		m.set_shader_parameter("u_card", card)
		ms.append(m)
	for q: Array in things:
		var c: GeometryInstance3D = q[0]
		c.material_override = ms[1 if q[1] else 0]
		c.visibility_range_begin = 0.0
		c.visibility_range_end = 0.0
		_from_moon.add(c)
	FilmClock.stage("  moon ready")
	_moon_over(Vector2.ZERO)
	await _whole(_from_moon)
	moon_mid = _moon_next


## what the picture shall show (film metres)
func _moon_over(p: Vector2) -> void:
	var l := FilmBoy.from_film(FilmNight.dirn(60, 23))
	var x := Vector3.UP.cross(l).normalized()
	_moon_next = Vector3(p.x, height(p), -p.y)
	_from_moon.take(_moon, Transform3D(Basis(x, l.cross(x), l), _moon_next + l * DEEP / 2.0))


func _all() -> Array[GeometryInstance3D]:
	var r: Array[GeometryInstance3D] = []
	for g in world.find_children("*", "GeometryInstance3D", true, false):
		if g is MeshInstance3D and (g as MeshInstance3D).mesh or g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			r.append(g)
	return r


func _copy(g: GeometryInstance3D) -> GeometryInstance3D:
	var c: GeometryInstance3D
	if g is MultiMeshInstance3D:
		c = MultiMeshInstance3D.new()
		(c as MultiMeshInstance3D).multimesh = (g as MultiMeshInstance3D).multimesh
	else:
		c = MeshInstance3D.new()
		(c as MeshInstance3D).mesh = (g as MeshInstance3D).mesh
	c.transform = into_film * world.global_transform.affine_inverse() * g.global_transform
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.visibility_range_begin = g.visibility_range_begin * K
	c.visibility_range_end = g.visibility_range_end * K
	return c


var _scene: FilmScene


## the same things in the film's world, in the film's light. After this the journey's own are moved to where the game's player meets them
func show_in(scene: FilmScene) -> void:
	_scene = scene
	var kinds := {"mud": 0, "masonry": 1, "rock": 2, "rock_warm": 2, "rock_small": 2, "rock_prop": 2, "wood": 3, "plain": 3, "bark": 4, "clay": 5, "twig": 9}
	for g in _all():
		var w := _wears(g)
		if w == "":
			continue
		var c := _copy(g)
		c.material_override = scene.solid(kinds[w])
		scene.add_child(c)
		if w == "plain" and g.material_override is StandardMaterial3D:
			var col: Color = (g.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
			c.set_instance_shader_parameter("u_tint", Vector4(col.r, col.g, col.b, 1.0))
		if g.has_meta("tint"):
			c.set_instance_shader_parameter("u_tint", g.get_meta("tint"))
		if g.has_meta("round"):                                                    # (a round wall: its stones run round it)
			var o := FilmBoy.to_film(c.transform.origin)
			c.set_instance_shader_parameter("u_round", Vector4(o.x, o.y, float(g.get_meta("round")) * K, 0.0))
		if w in ["twig", "bark", "wood", "plain"]:
			_lacy.append([_copy(g), w == "twig"])
		if g.has_meta("moves"):
			moves.append([c, g])
	FilmClock.stage("  shown")
	if world is Most:
		_grow(scene)
		FilmClock.stage("  grown")
		_light_up(scene)
	for m in [scene.mat("sand")] + scene.solids_():
		tell(m)
	FilmClock.stage("  lamps, told")
	await _moonlit(world.get_parent(), _lacy)
	_lacy.clear()
	world.transform = into_game                                                 # (and it stays there to be seen, though nobody draws it: else he would not find the wells)


# ---------------------------------------------------------------- lamps: the lantern of a well that has water, open doors and windows where somebody lives
var lamps: Array = []                              ## film metres: where the flame is; which way the door looks (ZERO: a lantern); its sill; half as wide, how high; how strong a metre away; half as wide as the flame
var moves: Array = []                              ## [a thing of the film's world, the journey's own]: rope and bucket
var _which := -1                                   ## the one that throws shadows now
var _share := 0.0                                  ## how far it is lit up as such
const FLAME := Vector3(1.0, 0.47, 0.16)


func _light_up(scene: FilmScene) -> void:
	var to := func(p: Vector3) -> Vector3: return FilmBoy.to_film(into_film * p)
	var hang := []
	for w: Node3D in world.wells:
		if w.working:
			hang.append([w.position + Vector3(1.12, 2.02, 0.05), 3.0])
	for p: Vector3 in world.lanterns:
		hang.append([p, 2.4])
	for l: Array in hang:
		var hangs: Vector3 = l[0]
		lamps.append([to.call(hangs), Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, l[1], 0.045])
		var body := MeshInstance3D.new()
		body.mesh = _lantern()
		body.transform = into_film * Transform3D(Basis(), hangs)
		body.material_override = scene.solid(3)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.visibility_range_end = 120.0
		scene.add_child(body)
		var flame := MeshInstance3D.new()
		var drop := SphereMesh.new()
		drop.radius = 0.026
		drop.height = 0.085
		flame.mesh = drop
		flame.transform = into_film * Transform3D(Basis(), hangs)
		flame.material_override = scene.solid(7)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(flame)
		flame.set_instance_shader_parameter("u_flame", Vector4(9.0, 0, 0, 0))
	var doors: Array = world.doors
	if doors.is_empty():
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	for d: Array in doors:
		var hw: float = d[2] * 0.5
		var h: float = d[3]
		var right := Vector3.UP.cross(d[1]).normalized()
		var pts := [Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, h - hw)]
		for k in 9:
			pts.append(Vector2(cos(k / 8.0 * PI) * hw, h - hw + sin(k / 8.0 * PI) * hw))
		pts.append(Vector2(-hw, h - hw))
		var o := v.size()
		pts.insert(0, Vector2(0, h * 0.5))
		for i in pts.size():
			var p: Vector2 = pts[i]
			v.append((d[0] as Vector3) + right * p.x + Vector3.UP * p.y)
			n.append(d[1])
			uv.append(p)
			uv2.append(Vector2(d[5], d[4]))
			col.append(Color(d[2] / 4.0, h / 4.0, 0))
			if i > 0:
				ix.append_array([o, o + 1 + i % (pts.size() - 1), o + i])
		var out: Vector3 = d[1]
		var a := fposmod(float(d[5]) * 7.31, 1.0)
		var flame := (d[0] as Vector3) - out * (0.34 + lerpf(1.1, 2.0, fposmod(float(d[5]) * 29.3, 1.0))) + right * lerpf(-0.9, 0.9, a) * (0.35 if d[2] > 0.6 else 1.0) + Vector3.UP * (lerpf(0.75, 1.25, fposmod(float(d[5]) * 13.7, 1.0)) - float(d[4]))
		lamps.append([to.call(flame), FilmBoy.to_film((into_film.basis * out).normalized()), to.call(d[0]), hw * K, h * K, 3.2 * 0.81, 0.05])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var g := MeshInstance3D.new()
	g.mesh = mesh
	g.transform = into_film
	g.material_override = scene.solid(7)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(g)


## an iron lantern as they hang in the market: a plate, four bars, a hood with a ring
static func _lantern() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := func(at_: Vector3, size: Vector3) -> void:
		var b := BoxMesh.new()
		b.size = size
		var arr := b.get_mesh_arrays()
		for i: int in arr[Mesh.ARRAY_INDEX]:
			st.set_color(Color(0.030, 0.026, 0.024))
			st.set_normal(arr[Mesh.ARRAY_NORMAL][i])
			st.add_vertex(arr[Mesh.ARRAY_VERTEX][i] + at_)
	box.call(Vector3(0, -0.085, 0), Vector3(0.135, 0.016, 0.135))
	box.call(Vector3(0, -0.066, 0), Vector3(0.050, 0.030, 0.050))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			box.call(Vector3(x * 0.055, 0.0, z * 0.055), Vector3(0.010, 0.170, 0.010))
	for i in 4:
		box.call(Vector3(0, 0.088 + i * 0.013, 0), Vector3(0.150 - i * 0.034, 0.013, 0.150 - i * 0.034))
	box.call(Vector3(0, 0.180, 0), Vector3(0.007, 0.100, 0.007))
	return st.commit()


## how strong a lamp is at a place, a flat surface that faces it
func _reach(l: Array, p: Vector3) -> float:
	var v: Vector3 = l[0] - p
	var q := maxf(v.length_squared(), 0.02)
	if l[3] <= 0.0:
		return float(l[5]) / q
	var far := (p - (l[2] as Vector3)).dot(l[1])
	if far <= 0.0:
		return 0.0
	var c := p + v * (far / maxf(-v.dot(l[1]), 1e-3)) - (l[2] as Vector3)
	var x := absf(c.x * (l[1] as Vector3).y - c.y * (l[1] as Vector3).x)
	return float(l[5]) / q * (1.0 - smoothstep(float(l[3]) - 0.1, float(l[3]) + 0.25 + 0.1 * far, x))


## which lamp throws shadows round him now, and what the others give. free: nothing else needs its place
func lit(p: Vector3, dt: float, free: bool) -> Dictionary:
	var hot := []                                                                 # (what flies and burns: live/film_fire.gd)
	var top_ := -1
	for i in burning.size():
		var b: Array = burning[i]
		hot.append([b[0], Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, b[1], b[2], b[3] if b.size() > 3 else 1.0])
		if top_ < 0 or _reach(hot[i], p) > _reach(hot[top_], p):
			top_ = i
	if lamps.is_empty() and hot.is_empty():
		return {}
	if top_ >= 0 and _reach(hot[top_], p) > (_reach(lamps[_which], p) * _share if _which >= 0 else 0.012):
		_which = -1                                                                 # it throws the shadows for as long as it burns
		_share = 0.0
		var o := PackedVector4Array()
		var w := PackedVector4Array()
		for i in hot.size():
			if i != top_ and o.size() < 3:
				o.append(Vector4(hot[i][0].x, hot[i][0].y, hot[i][0].z, float(hot[i][5])))
				w.append(Vector4(0, 0, 0, 0.02))
		var close := range(lamps.size()).filter(func(i: int) -> bool: return (lamps[i][0] as Vector3).distance_squared_to(p) < (22500.0 if lamps[i][3] <= 0.0 else 3600.0))
		close.sort_custom(func(a: int, b: int) -> bool: return (lamps[a][0] as Vector3).distance_squared_to(p) < (lamps[b][0] as Vector3).distance_squared_to(p))
		for i: int in close:
			if o.size() == 6:
				break
			var q := _far_light(lamps[i], 1.0)
			o.append(q[0])
			w.append(q[1])
		var l: Array = hot[top_]
		var v: Vector3 = l[0] - p
		return {"at": o, "way": w, "near": l, "strong": l[5], "here": _reach(l, p), "to": v.normalized(), "wide": atan(float(l[6]) / maxf(v.length(), 0.2))}
	var best := -1
	var most := 0.0015
	var others := []
	for i in lamps.size():
		var q := (lamps[i][0] as Vector3).distance_squared_to(p)
		if q > (22500.0 if lamps[i][3] <= 0.0 else 3600.0):
			continue
		var s := _reach(lamps[i], p) * (1.4 if i == _which else 1.0)
		if s > most:
			most = s
			best = i
		others.append([q, i])
	if _which < 0 and best >= 0 and free:
		_which = best
	var up := best == _which or best < 0
	if _which >= 0 and (lamps[_which][0] as Vector3).distance_squared_to(p) > 1500.0:
		up = false
	_share = move_toward(_share, 1.0 if up and _which >= 0 else 0.0, dt / 0.6) if dt > 0.0 and dt < 1.0 else 1.0 if _which >= 0 else 0.0
	if _share <= 0.0:
		_which = -1
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var at_ := PackedVector4Array()
	var way := PackedVector4Array()
	for q: Array in others:
		var l: Array = lamps[q[1]]
		var part := 1.0 - _share if q[1] == _which else 1.0
		if part <= 0.0:
			continue
		var f := _far_light(l, part)
		at_.append(f[0])
		way.append(f[1])
		if at_.size() == 6:
			break
	var r := {"at": at_, "way": way}
	if _which >= 0 and _share > 0.0:
		var l: Array = lamps[_which]
		var v: Vector3 = l[0] - p
		var breathes := 1.0 + 0.045 * sin(_t * 5.7) + 0.03 * sin(_t * 11.9 + 1.0)
		_t += dt
		r.near = l
		r.strong = float(l[5]) * _share * breathes
		r.here = _reach(l, p) * _share * breathes
		r.to = v.normalized()
		r.wide = atan(float(l[6]) / maxf(v.length(), 0.2))
	return r


var _t := 0.0
var burning: Array = []                            ## what burns and moves: [where, strength a metre away, how wide]; film_play.gd keeps it


## a lamp as one that throws no shadows: where and how strong; which way it looks and how large it is
func _far_light(l: Array, part: float) -> Array:
	if l[3] <= 0.0:
		return [Vector4(l[0].x, l[0].y, l[0].z, part * float(l[5])), Vector4(0, 0, 0, 0.02)]
	var o: Vector3 = l[2] + Vector3(0, 0, float(l[4]) * 0.5) + (l[1] as Vector3) * 0.05
	var area: float = 2.0 * float(l[3]) * float(l[4])
	return [Vector4(o.x, o.y, o.z, part * float(l[5]) * area * 0.22), Vector4(l[1].x, l[1].y, l[1].z, area)]


## what moves there: rope and bucket; and the pictures from above and from the moon go with him
func step(him := Vector2.ZERO, go := Vector2.ZERO) -> void:
	if _above.step():
		_close_mid = _close_next
		_scene.land.close_moved()
		for m in [_scene.mat("sand")] + _scene.solids_():
			_tell_close(m)
	elif not _above.busy() and (him + go.limit_length(20.0) * 0.5).distance_to(Vector2(_close_mid.x, _close_mid.y)) > 6.0 + go.length() * 0.25:
		_close_over(him + go.limit_length(20.0) * 0.5)
	if _from_moon.step():
		moon_mid = _moon_next
	elif not _from_moon.busy() and him.distance_to(Vector2(moon_mid.x, -moon_mid.z)) > 60.0:
		_moon_over(him + go.limit_length(30.0) * 1.2)
	for q: Array in moves:
		(q[0] as Node3D).transform = into_film * (world.global_transform.affine_inverse() * (q[1] as Node3D).global_transform)


func _oasis() -> Node3D:
	var n := Node3D.new()
	world.add_child(n)
	n.position = world.oasis_center
	return n


const Green := preload("res://game/film/live/film_green.gd")
const Rock := preload("res://game/film/live/film_rock.gd")
const Crew := preload("res://game/film/live/film_crew.gd")
const Pot := preload("res://game/film/live/film_pot.gd")
var _lacy := []                                    ## what throws a shadow full of holes: [a copy, is it a card of twigs]


## one thing that grows, in the film's world. on: where it stands in the journey (metres), at most so far off it is seen from .. to
func _plant(scene: FilmScene, m: Mesh, on: Transform3D, give: float, crown := Vector4.ZERO, from := 0.0, to := 0.0, wood := false) -> GeometryInstance3D:
	var g := MeshInstance3D.new()
	g.mesh = m
	g.transform = into_film * on
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.material_override = scene.solid(4 if wood else 8)
	g.visibility_range_begin = from
	g.visibility_range_end = to
	g.extra_cull_margin = 0.6
	scene.add_child(g)
	if from == 0.0:
		_lacy.append([g.duplicate(), false])
	if not wood:
		g.set_instance_shader_parameter("u_bend", Vector4(0, 0, give, 0))
		g.set_instance_shader_parameter("u_crown", crown)
	return g


func _grow(scene: FilmScene) -> void:
	var palms := []
	for i in 3:
		var of := []
		for few in [1, 2, 4]:
			of.append(Green.palm([4.6, 5.6, 6.6][i], [Vector2(0.5, 0.2), Vector2(-0.3, 0.9), Vector2(1.3, -0.4)][i], 11 + i, few))
		palms.append(of)
	var small := {"grass": [], "sedge": [], "bush": []}
	for i in 4:
		small.grass.append(Green.clump(90, 0.42, 0.32, 0.25 + 0.1 * i, 0.0042, 100 + i, 4))
		small.sedge.append(Green.clump(96, 0.75, 0.55, 0.35 + 0.1 * i, 0.0075, 120 + i))
		small.bush.append(Green.bush(0.8, 0.45 + 0.12 * i, 160 + i))
	var n := 0
	for g: Array in world.grows:
		n += 1
		var on := Transform3D(Basis(Vector3.UP, g[3]).scaled(Vector3.ONE * float(g[2])), g[1])
		if g[0] == "palm":
			var of: Array = palms[n % 3]
			on.origin.y -= 0.08
			for l in 3:
				var c: Vector3 = into_film * (on * (of[l].middle as Vector3))
				var crown := Vector4(c.x, c.y, c.z, float(of[l].wide) * float(g[2]) * K)
				var from: float = [0.0, 45.0, 140.0][l]
				var to: float = [45.0, 140.0, 0.0][l]
				_plant(scene, of[l].crown, on, 0.16 * float(g[2]), crown, from, to)
				_plant(scene, of[l].trunk, on, 0.0, crown, from, to, true)
		else:
			_plant(scene, small[g[0]][n % 4], on, 0.10, Vector4.ZERO, 0.0, 160.0)
	_shore_green(scene)


## the green edge of the water: rushes that stand in it, turf that grows thin with every step away. Near by every blade is there; from farther off fewer, broader ones
func _shore_green(scene: FilmScene) -> void:
	var kinds := {"turf": [], "grass": [], "rush": []}                         # each: four of its kind, near | far
	for i in 4:
		kinds.turf.append([Green.clump(64, 0.19, 0.20, 0.12 + 0.13 * i, 0.0034, 200 + i, 3, 0.85), Green.clump(17, 0.19, 0.20, 0.12 + 0.13 * i, 0.0105, 210 + i, 2, 0.85)])
		kinds.grass.append([Green.clump(84, 0.40, 0.34, 0.20 + 0.12 * i, 0.0040, 220 + i, 4, 0.42), Green.clump(20, 0.40, 0.34, 0.20 + 0.12 * i, 0.0120, 230 + i, 3, 0.42)])
		kinds.rush.append([Green.clump(58, 1.05, 0.34, 0.15 + 0.10 * i, 0.0062, 240 + i, 5, 0.45), Green.clump(20, 1.05, 0.34, 0.15 + 0.10 * i, 0.0130, 250 + i, 3, 0.45)])
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var o: Vector3 = world.oasis_center
	var many := {}
	var patch := FastNoiseLite.new()
	patch.seed = 5
	patch.frequency = 0.16
	for k in 15000:
		var a := r.randf() * TAU
		var d := r.randf_range(-0.6, 1.0) if k % 3 > 0 else r.randf_range(0.0, 7.5)
		var way := Vector2(cos(a), sin(a)) * (Shore.at(a) + d)
		var thick := patch.get_noise_2d(way.x * 2.0, way.y * 2.0) * 0.5 + 0.5       # (where it takes hold)
		var tall := patch.get_noise_2d(way.x * 3.1 + 50.0, way.y * 3.1) * 0.5 + 0.5
		var kind := "turf"
		var want := 0.0
		if d < 0.05:
			kind = "rush"
			want = smoothstep(0.54, 0.68, tall) * 0.30
		elif d > 0.25 and r.randf() < 0.10:
			kind = "grass"
			want = exp(-d / 2.6) * smoothstep(0.42, 0.66, thick) * 0.8 + 0.012
		else:
			want = exp(-maxf(d - 0.15, 0.0) / 0.85) * smoothstep(0.30, 0.52, thick) * 0.85
		if r.randf() > want:
			continue
		var p := Vector3(o.x + way.x, 0, o.z + way.y)
		p.y = terrain.height(p.x, p.z) - 0.012
		var cell := Vector2i(floori(way.x / 5.0), floori(way.y / 5.0))
		var key := [kind, cell]
		if not many.has(key):
			many[key] = []
		many[key].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.6, 1.2) * (0.7 + 0.6 * tall)), p))
	for key: Array in many:
		var mid := Vector3(o.x + (key[1].x + 0.5) * 5.0, o.y, o.z + (key[1].y + 0.5) * 5.0)
		var of: Array = kinds[key[0]][posmod(key[1].x * 3 + key[1].y * 5, 4)]
		for l in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = of[l]
			mm.instance_count = many[key].size()
			for i in mm.instance_count:
				var on: Transform3D = many[key][i]
				on.origin -= mid
				mm.set_instance_transform(i, on)
			var g := MultiMeshInstance3D.new()
			g.multimesh = mm
			g.transform = into_film * Transform3D(Basis(), mid)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.material_override = scene.solid(8)
			g.visibility_range_begin = [0.0, 13.0][l]
			g.visibility_range_end = [13.0, 190.0][l]
			scene.add_child(g)
			g.set_instance_shader_parameter("u_bend", Vector4(0, 0, {"rush": 0.11, "grass": 0.06, "turf": 0.022}[key[0]], 0))


func _tell_close(m: ShaderMaterial) -> void:
	m.set_shader_parameter("u_fine_win", Vector4(_close_mid.x - CLOSE_WIDE / 2.0, _close_mid.y - CLOSE_WIDE / 2.0, 1.0 / CLOSE_WIDE, _close_mid.z))


func tell(m: ShaderMaterial) -> void:
	m.set_shader_parameter("u_fine", _close.tex)
	_tell_close(m)
	m.set_shader_parameter("u_pond", pond)
	m.set_shader_parameter("u_place_h", heights)
	m.set_shader_parameter("u_solids", _solid.tex)
	m.set_shader_parameter("u_place", Vector4(at.x, at.z, at.y, K))
	m.set_shader_parameter("u_place_as", Vector3(terrain.n, terrain.half, 1.0))
	m.set_shader_parameter("u_solid_win", Vector4(corner.x, corner.y, 1.0 / side, 1.0))
