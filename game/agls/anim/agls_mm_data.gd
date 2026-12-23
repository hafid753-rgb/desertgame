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
