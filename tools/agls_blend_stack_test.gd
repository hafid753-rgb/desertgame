extends SceneTree
## AglsBlendStack regression checks (UE FAnimNode_BlendStack semantics):
## weights stay continuous through interruptions, sum to 1, do not depend on
## the update rate, and the deeper-player blend multiplier keeps progress.
##   godot --headless --path . --script res://tools/agls_blend_stack_test.gd

var fails := 0
var clips: Array[String] = []


func _check(name: String, ok: bool, detail := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("  " + detail if detail != "" else ""))
	if not ok:
		fails += 1


func _stack() -> AglsBlendStack:
	var s := AglsBlendStack.new()
	return s


func _sum(s: AglsBlendStack) -> float:
	var w := 0.0
	for p in s.players:
		w += float(p["w"])
	return w


func _initialize() -> void:
	var fam: Dictionary = AglsMMData.get_data().runtime["family"]
	for c in fam:
		if String(fam[c]) == "relaxedwalk" or String(fam[c]) == "normaljog":
			if AglsBlendStack.anim_of(String(c)) != null:
				clips.append(String(c))
		if clips.size() >= 4:
			break
	_check("found test clips", clips.size() >= 4, str(clips))
	if clips.size() < 4:
		quit(1)
		return

	# 1. an interruption must not change existing weights at the instant of the push
	var s := _stack()
	s.push(clips[0], 0.0, 0.2)
	s.advance(1.0 / 30.0)
	s.push(clips[1], 0.0, 0.4)
	for i in 6:
		s.advance(1.0 / 30.0)
	var before := float(s.players[0]["w"])
	var t_before := float(s.players[0]["t"]) / float(s.players[0]["total"])
	s.push(clips[2], 0.0, 0.4)
	s._weights()
	# the interrupted player is now second; its own blend alpha must be unchanged
	var p1: Dictionary = s.players[1]
	var t_after := float(p1["t"]) / float(p1["total"])
	_check("interrupted blend keeps its progress", absf(t_after - t_before) < 1e-6,
		"%.4f -> %.4f" % [t_before, t_after])
	var w_combined := float(s.players[0]["w"]) + float(s.players[1]["w"]) * 1.0
	_check("pushed player starts at weight 0", float(s.players[0]["w"]) < 1e-6, "%.4f" % float(s.players[0]["w"]))
	_check("interrupted player's weight unchanged at the push", absf(float(s.players[1]["w"]) - before) < 1e-4,
		"%.4f -> %.4f" % [before, float(s.players[1]["w"])])

	# 2. weights always sum to 1 and never jump more than one frame's blend
	var prev := []
	var worst_jump := 0.0
	var worst_sum := 0.0
	s = _stack()
	for f in 240:
		if f % 7 == 0:
			s.push(clips[f / 7 % clips.size()], 0.0, 0.25)
		s.advance(1.0 / 60.0)
		worst_sum = maxf(worst_sum, absf(_sum(s) - 1.0))
		var ws := {}
		for p in s.players:
			ws[p] = float(p["w"])
		for p in ws:
			for q in prev:
				if q[0] == p:
					worst_jump = maxf(worst_jump, absf(ws[p] - q[1]))
		prev = []
		for p in ws:
			prev.append([p, ws[p]])
	_check("weights sum to 1 under repeated interruption", worst_sum < 1e-4, "max error %.6f" % worst_sum)
	# a 0.25 s hermite peaks at 1.5/0.25 per s: 0.1 per 1/60 s frame; allow drops from the depth cap
	_check("no weight jumps under repeated interruption", worst_jump < 0.16, "max per-frame change %.4f" % worst_jump)

	# 3. rate independence: 1/30 steps vs 1/120 steps give the same weights
	var a := _stack()
	var b := _stack()
	for st in [a, b]:
		st.push(clips[0], 0.0, 0.2)
	a.advance(0.2)
	b.advance(0.2)
	a.push(clips[1], 0.0, 0.3)
	b.push(clips[1], 0.0, 0.3)
	for i in 6:
		a.advance(1.0 / 30.0)
	for i in 24:
		b.advance(1.0 / 120.0)
	_check("weights independent of update rate", absf(float(a.players[0]["w"]) - float(b.players[0]["w"])) < 1e-4,
		"%.4f vs %.4f" % [float(a.players[0]["w"]), float(b.players[0]["w"])])

	# 4. zero-length blend: the new player is fully in after one advance
	s = _stack()
	s.push(clips[0], 0.0, 0.3)
	s.advance(0.5)
	s.push(clips[1], 0.0, 0.0)
	s.advance(1.0 / 60.0)
	_check("zero blend time is a cut", absf(float(s.players[0]["w"]) - 1.0) < 1e-4, "%.4f" % float(s.players[0]["w"]))

	print("RESULT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
