extends Node
## Run headless with tests/shooter_blend_test.tscn. No private assets needed.

func _ready() -> void:
	var data := AglsMMData.new()
	AglsMMData._d = data
	data.index = {"clips": {}}
	data._curves_loaded = true
	var stack := AglsBlendStack.new()
	for clip in ["idle", "run", "turn"]:
		AglsBlendStack._anims[clip] = Animation.new()
	data._curves["run"] = {"enable_orientationwarping": [1.0]}
	stack.push("idle", 0.0, 0.5)
	stack.push("run", 0.0, 0.5)
	stack.players[0]["t"] = 0.25
	stack._weights()
	var before := stack.curve("enable_orientationwarping")
	stack.push("turn", 0.0, 0.5)
	stack._weights()
	var after := stack.curve("enable_orientationwarping")
	print("Run weight before/after turn: ", before, " / ", after)
	var ok := is_equal_approx(before, 0.5) and is_equal_approx(before, after)
	for p in stack.players:
		p["t"] += 1.0 / 60.0
	stack._weights()
	ok = ok and stack.curve("enable_orientationwarping") > before
	stack.free()
	get_tree().quit(0 if ok else 1)
