class_name AglsMMData
extends RefCounted
## Loads the motion matching data exported by tools/agls/mm_data.py and
## tools/agls/mm_runtime.py (gitignored, game/art/third_party/agls/mm/), once.
## The zombie has a set of its own (mm_data.py --set=zombie), read the same way.

const DIR := "res://game/art/third_party/agls/mm/"
const ZOMBIE := "res://game/art/third_party/agls/mm_zombie/"

static var _sets := {}
var dir := DIR

var index := {}          # fps, dbs, clips, deviations
var schemas := {}
var databases := {}      # schema, tags, base_bias, continuing_bias, looping_bias, norm_set, entries
var chooser := {}
var runtime := {}        # pca, family, ue_rest
var features := PackedFloat32Array()
var pca_rows := PackedFloat32Array()
var _curves := {}
var _curves_loaded := false
# per db, cached typed arrays
var db_scale := {}       # db -> PackedFloat32Array
var db_pca_mean := {}    # db -> PackedFloat32Array
var db_pca_basis := {}   # db -> PackedFloat32Array (comps * dims)
var db_row0 := {}        # db -> first float index into features
var db_pca0 := {}        # db -> first float index into pca_rows
var row_clip := {}       # db -> PackedInt32Array: entry index of each row
var _trees := {}         # db -> Branches


static func available(from := DIR) -> bool:
	return FileAccess.file_exists(from + "index.json") and FileAccess.file_exists(from + "runtime.json") \
		and FileAccess.file_exists(from + "chooser.json")


static func get_data(from := DIR) -> AglsMMData:
	if not _sets.has(from):
		var d := AglsMMData.new()
		d.dir = from
		_sets[from] = d
		d._load()
	return _sets[from]


func _json(n: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(dir + n))


func _load() -> void:
	index = _json("index.json")
	schemas = _json("schemas.json")
	databases = _json("databases.json")
	chooser = _json("chooser.json")
	runtime = _json("runtime.json")
	features = FileAccess.get_file_as_bytes(dir + "features.bin").to_float32_array()
	pca_rows = FileAccess.get_file_as_bytes(dir + "pca.bin").to_float32_array()
	for dn in index["dbs"]:
		var d: Dictionary = index["dbs"][dn]
		db_scale[dn] = PackedFloat32Array(d["scale"])
		db_row0[dn] = int(d["byte"]) / 4
		var rc := PackedInt32Array()
		rc.resize(int(d["rows"]))
		var ents: Array = d["entries"]
		for ei in ents.size():
			var r0 := int(ents[ei]["row"]) - int(d["row"])
			for k in int(ents[ei]["frames"]):
				rc[r0 + k] = ei
		row_clip[dn] = rc
		var p: Dictionary = runtime["pca"].get(dn, {})
		if not p.is_empty():
			db_pca_mean[dn] = PackedFloat32Array(p["mean"])
			var b := PackedFloat32Array()
			for row in p["basis"]:
				b.append_array(PackedFloat32Array(row))
			db_pca_basis[dn] = b
			db_pca0[dn] = int(p["byte"]) / 4
	for dn in index["dbs"]:
		tree(dn)                         # (now, not in the middle of a step)


## A database's rows in the order of a k-d tree over their four principal
## components, as Unreal keeps them (PoseSearchMode PCAKDTree, leaves of at
## most 16 rows: KDTreeMaxLeafSize), with each leaf's box and the boxes of
## every sixteen leaves, which in this order are a branch of the tree. The
## rows' features stand beside it four at a time, for Vector4's arithmetic.
const LEAF := 16
class Branches:
	var rows: PackedInt32Array           # the rows, leaf by leaf
	var at: PackedVector4Array           # their four components, in that order
	var first: PackedInt32Array          # where each leaf begins, and the end
	var mid: PackedVector4Array          # the leaves' boxes
	var half: PackedVector4Array
	var branch_mid: PackedVector4Array   # sixteen leaves together
	var branch_half: PackedVector4Array
	var wide := 0                        # Vector4s to a row
	var full: PackedVector4Array         # the features, by row
	var scale: PackedVector4Array
	var mean: PackedVector4Array         # the components' own mean and axes
	var axes: PackedVector4Array
	var loops: PackedByteArray           # by entry


## Four numbers at a time, the last filled up with nothing.
static func fours(a: PackedFloat32Array) -> PackedVector4Array:
	var b := a.duplicate()
	b.resize((a.size() + 3) / 4 * 4)
	return b.to_byte_array().to_vector4_array()


func tree(dn: String) -> Branches:
	if not _trees.has(dn):
		_trees[dn] = _grow(dn) if db_pca_mean.has(dn) and int(index["dbs"][dn]["rows"]) > 0 else null
	return _trees[dn]


func _grow(dn: String) -> Branches:
	var d: Dictionary = index["dbs"][dn]
	var n := int(d["rows"])
	var dims := int(d["dims"])
	var t := Branches.new()
	t.wide = (dims + 3) / 4
	var pad := PackedFloat32Array()
	pad.resize(t.wide * 4 - dims)
	var flat := PackedFloat32Array()
	var o: int = db_row0[dn]
	for r in n:
		flat.append_array(features.slice(o + r * dims, o + (r + 1) * dims))
		flat.append_array(pad)
	t.full = flat.to_byte_array().to_vector4_array()
	t.scale = fours(db_scale[dn])
	t.mean = fours(db_pca_mean[dn])
	var basis: PackedFloat32Array = db_pca_basis[dn]
	for c in 4:
		t.axes.append_array(fours(basis.slice(c * dims, (c + 1) * dims)))
	for e in d["entries"]:
		t.loops.append(1 if bool(clip(String(e["anim"])).get("loop", false)) else 0)
	var p0: int = db_pca0[dn]
	var pts := pca_rows.slice(p0, p0 + n * 4).to_byte_array().to_vector4_array()
	var order := PackedInt32Array()
	order.resize(n)
	for r in n:
		order[r] = r
	# halved again and again across the widest of the four
	var parts := 1
	var keys := PackedInt64Array()
	while n > parts * LEAF:
		for i in parts:
			var a := n * i / parts
			var b := n * (i + 1) / parts
			var lo := pts[order[a]]
			var hi := lo
			for k in range(a, b):
				var v := pts[order[k]]
				lo = lo.min(v)
				hi = hi.max(v)
			var axis := (hi - lo).max_axis_index()
			var l := lo[axis]
			var s := 1.0e9 / maxf(hi[axis] - l, 1.0e-9)
			keys.resize(b - a)
			for k in range(a, b):
				var r := order[k]
				keys[k - a] = (int((pts[r][axis] - l) * s) << 24) | r
			keys.sort()
			for k in range(a, b):
				order[k] = keys[k - a] & 0xffffff
		parts *= 2
	t.rows = order
	t.at.resize(n)
	for k in n:
		t.at[k] = pts[order[k]]
	for i in parts:
		var a := n * i / parts
		var b := n * (i + 1) / parts
		t.first.append(a)
		var lo := t.at[a]
		var hi := lo
		for k in range(a, b):
			lo = lo.min(t.at[k])
			hi = hi.max(t.at[k])
		t.mid.append((lo + hi) * 0.5)
		t.half.append((hi - lo) * 0.5)
	t.first.append(n)
	for g in range(0, parts, 16):
		var lo := t.mid[g] - t.half[g]
		var hi := t.mid[g] + t.half[g]
		for l in range(g, mini(g + 16, parts)):
			lo = lo.min(t.mid[l] - t.half[l])
			hi = hi.max(t.mid[l] + t.half[l])
		t.branch_mid.append((lo + hi) * 0.5)
		t.branch_half.append((hi - lo) * 0.5)
	return t


func db_info(dn: String) -> Dictionary:
	return index["dbs"].get(dn, {})


func bias(dn: String, key: String) -> float:
	var v: Variant = databases.get(dn, {}).get(key)
	return float(v) if v != null else 0.0


func tags(dn: String) -> Array:
	return databases.get(dn, {}).get("tags", [])


## An AnimMontage's sequence, length and notify windows (montages.json):
## {sequence, length, windows {notify class: [start, end]}, blend_out_time,
## warp {modifier, translation, rotation}}.
var _montages := {}
func montage(nm: String) -> Dictionary:
	if _montages.is_empty():
		var m: Variant = _json("montages.json")
		_montages = m if m is Dictionary else {"_": {}}
	return _montages.get(nm, {})


func clip(nm: String) -> Dictionary:
	return index["clips"].get(nm, {})


## Clip root delta of frame f (body space dx, dz, dyaw), from frame f-1.
func root_delta(nm: String, f: int) -> Vector3:
	var c: Dictionary = index["clips"][nm]
	var r: Array = c["root"]
	var i := clampi(f, 0, int(c["frames"]) - 1) * 3
	return Vector3(float(r[i]), float(r[i + 1]), float(r[i + 2]))


var _cum_yaw := {}       # clip -> PackedFloat32Array cumulative root yaw per frame


## Root yaw of a clip at time t relative to frame 0 (rad, Godot sign);
## loops keep turning by the loop's total per period, one-shots clamp.
func root_yaw_at(nm: String, t: float) -> float:
	if not _cum_yaw.has(nm):
		var c: Dictionary = index["clips"].get(nm, {})
		var r: Array = c.get("root", [])
		var n := int(c.get("frames", 0))
		var cy := PackedFloat32Array()
		cy.resize(maxi(n, 1))
		for f in range(1, n):
			cy[f] = cy[f - 1] + float(r[f * 3 + 2])
		_cum_yaw[nm] = cy
	var cy2: PackedFloat32Array = _cum_yaw[nm]
	var n2 := cy2.size()
	if n2 < 2:
		return 0.0
	var f := t * 30.0
	var base := 0.0
	if bool(index["clips"][nm].get("loop", false)):
		var per := float(n2 - 1)
		var k := floorf(f / per)
		base = k * cy2[n2 - 1]
		f -= k * per
	f = clampf(f, 0.0, n2 - 1.0)
	var i := mini(int(f), n2 - 2)
	return base + lerpf(cy2[i], cy2[i + 1], f - i)


## Root velocity of a clip at time t (body space of its root, m/s).
func root_velocity(nm: String, t: float) -> Vector3:
	var c: Dictionary = index["clips"].get(nm, {})
	var n := int(c.get("frames", 0))
	if n < 2:
		return Vector3.ZERO
	var f := t * 30.0
	if bool(c.get("loop", false)):
		f = fposmod(f, float(n - 1))
	var i := clampi(int(round(f)), 1, n - 1)
	var d := root_delta(nm, i)
	return Vector3(d.x, 0.0, d.y) * 30.0


## Anim curve of a clip at a time (30 fps, linear), 0 if absent. Lowercase names.
func curve(nm: String, cname: String, t: float) -> float:
	if not _curves_loaded:
		_curves = _json("curves.json")
		_curves_loaded = true
	var c: Dictionary = _curves.get(nm, {})
	var arr: Array = c.get(cname, [])
	if arr.is_empty():
		return 0.0
	var f := clampf(t * 30.0, 0.0, arr.size() - 1.0)
	var i := int(f)
	var j := mini(i + 1, arr.size() - 1)
	return lerpf(float(arr[i]), float(arr[j]), f - i)


func has_curve(nm: String, cname: String) -> bool:
	if not _curves_loaded:
		curve(nm, cname, 0.0)
	return _curves.get(nm, {}).has(cname)
