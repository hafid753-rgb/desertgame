class_name AglsChooser
extends RefCounted
## Evaluates AGLS's database chooser (AGLS_Player_PoseSearchDatabases,
## exported to chooser.json) the way UE's Chooser does for
## EvaluateObjectChooserBaseMultiSoft: AllResults — every enabled row whose
## cells all pass contributes its database; a row that names a nested table
## contributes that table's results.
##
## `ctx` maps the column inputs (names as in the asset: MovementStateC,
## CurrentStance, GetIsMoving, SpeedC (cm/s), MovementDirection, ...) to
## values: bool, int (enum index) or float.

var data: AglsMMData
var last_missing := {}     # inputs a table asked for that ctx didn't have


func _init(d: AglsMMData) -> void:
	data = d


func evaluate(ctx: Dictionary) -> Array:
	var out: Array = []
	last_missing.clear()
	_table(String(data.chooser["root"]), ctx, out)
	return out


func _table(name: String, ctx: Dictionary, out: Array) -> void:
	var t: Dictionary = data.chooser["tables"][name]
	var rows: Array = t["rows"]
	var cols: Array = t["columns"]
	var disabled: Array = t.get("disabled", [])
	for ri in rows.size():
		if ri < disabled.size() and disabled[ri]:
			continue
		var row: Variant = rows[ri]
		if row == null:
			continue
		var ok := true
		for col in cols:
			var cells: Array = col["cells"]
			if ri >= cells.size():
				continue
			if not pass_cell(col, cells[ri], ctx):
				ok = false
				break
		if not ok:
			continue
		if (row as Dictionary).has("db"):
			if not out.has(row["db"]):
				out.append(row["db"])
		else:
			_table(String(row["table"]), ctx, out)


func pass_cell(col: Dictionary, cell: Variant, ctx: Dictionary) -> bool:
	var key := String(col["input"])
	var kind := String(col["kind"])
	match kind:
		"BoolColumn":
			if cell == null:
				return true
			return _input_of(ctx, key, false) == bool(cell)
		"EnumColumn":
			var cmp := String(cell["cmp"])
			if cmp == "any":
				return true
			var v := int(_input_of(ctx, key, 0))
			return v == int(cell["value"]) if cmp == "eq" else v != int(cell["value"])
		"MultiEnumColumn":
			var mask := int(cell)
			if mask == 0:
				return true
			return (mask >> int(_input_of(ctx, key, 0))) & 1 == 1
		"FloatRangeColumn":
			var v := float(_input_of(ctx, key, 0.0))
			var lo: Variant = cell["min"]
			var hi: Variant = cell["max"]
			return (lo == null or v >= float(lo)) and (hi == null or v <= float(hi))
	return true


func _input_of(ctx: Dictionary, key: String, dflt: Variant) -> Variant:
	if ctx.has(key):
		return ctx[key]
	last_missing[key] = true
	return dflt
