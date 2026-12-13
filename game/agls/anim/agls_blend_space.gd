class_name AglsBlendSpace
extends RefCounted
## UE UBlendSpace sample weights with bInterpolateUsingGrid (BlendSpace.cpp
## GetSamplesFromBlendInput / GetGridSamplesFromBlendInput): the input,
## clamped to each axis's range, falls in one cell of the editor grid; the
## four corner grid points' (sample, weight) triples are mixed bilinearly.
## Data: game/art/third_party/agls/blendspaces.json (tools/agls/blendspaces.py),
## grid order per asset ("order": legacy assets X-major, x * (GridNumY + 1) + y;
## UE5-format assets Y-major, y * (GridNumX + 1) + x), checked by the
## exporter against every sample's own position.

const PATH := "res://game/art/third_party/agls/blendspaces.json"
static var _data := {}

var name := ""
var axes: Array = []
var samples: Array = []
var grid: Array = []
var y_major := false


static func load_space(bs_name: String) -> AglsBlendSpace:
	if _data.is_empty():
		assert(FileAccess.file_exists(PATH), "run tools/agls/blendspaces.py")
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not _data.has(bs_name):
		return null
	var d: Dictionary = _data[bs_name]
	var b := AglsBlendSpace.new()
	b.name = bs_name
	b.axes = d["axes"]
	b.samples = d["samples"]
	b.grid = d["grid"]
	b.y_major = d.get("order", "x") == "y"
	return b


## [[sample index, weight], ...] for an input (x, y), weights summing to 1.
func weights(x: float, y: float = 0.0) -> Array:
	var nx := int(axes[0]["grid"])
	var ny := int(axes[1]["grid"]) if axes.size() > 1 else 0
	var fx := _cell(x, axes[0], nx)
	var fy := _cell(y, axes[1], ny) if axes.size() > 1 else 0.0
	var x0 := mini(int(floor(fx)), maxi(nx - 1, 0))
	var y0 := mini(int(floor(fy)), maxi(ny - 1, 0)) if ny > 0 else 0
	var tx := fx - x0
	var ty := fy - y0 if ny > 0 else 0.0
	var acc := {}
	var corners := [[x0, y0, (1.0 - tx) * (1.0 - ty)], [x0 + 1, y0, tx * (1.0 - ty)]]
	if ny > 0:
		corners += [[x0, y0 + 1, (1.0 - tx) * ty], [x0 + 1, y0 + 1, tx * ty]]
	for c in corners:
		var w: float = c[2]
		if w <= 1e-6:
			continue
		var gi := int(c[1]) * (nx + 1) + int(c[0]) if y_major else int(c[0]) * (ny + 1) + int(c[1])
		var el: Dictionary = grid[gi]
		for k in 3:
			var i := int(el["i"][k])
			var ew := float(el["w"][k])
			if i >= 0 and ew > 1e-6:
				acc[i] = float(acc.get(i, 0.0)) + w * ew
	var out := []
	var tot := 0.0
	for i in acc:
		tot += acc[i]
	for i in acc:
		out.append([i, acc[i] / tot])
	return out


static func _cell(v: float, axis: Dictionary, n: int) -> float:
	var lo := float(axis["min"])
	var hi := float(axis["max"])
	if n <= 0 or hi <= lo:
		return 0.0
	return clampf((v - lo) / (hi - lo), 0.0, 1.0) * n
