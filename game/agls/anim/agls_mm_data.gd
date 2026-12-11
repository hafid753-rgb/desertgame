class_name AglsMMData
extends RefCounted
## Loads the motion matching data exported by tools/agls/mm_data.py and
## tools/agls/mm_runtime.py (gitignored, game/art/third_party/agls/mm/), once.

const DIR := "res://game/art/third_party/agls/mm/"

static var _d: AglsMMData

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


static func available() -> bool:
	return FileAccess.file_exists(DIR + "index.json") and FileAccess.file_exists(DIR + "runtime.json") \
		and FileAccess.file_exists(DIR + "chooser.json")


static func get_data() -> AglsMMData:
	if _d == null:
		_d = AglsMMData.new()
		_d._load()
	return _d


func _json(n: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + n))


func _load() -> void:
	index = _json("index.json")
	schemas = _json("schemas.json")
	databases = _json("databases.json")
	chooser = _json("chooser.json")
	runtime = _json("runtime.json")
	features = FileAccess.get_file_as_bytes(DIR + "features.bin").to_float32_array()
	pca_rows = FileAccess.get_file_as_bytes(DIR + "pca.bin").to_float32_array()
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


func clip(nm: String) -> Dictionary:
	return index["clips"].get(nm, {})


## Clip root delta of frame f (body space dx, dz, dyaw), from frame f-1.
func root_delta(nm: String, f: int) -> Vector3:
	var c: Dictionary = index["clips"][nm]
	var r: Array = c["root"]
	var i := clampi(f, 0, int(c["frames"]) - 1) * 3
	return Vector3(float(r[i]), float(r[i + 1]), float(r[i + 2]))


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
