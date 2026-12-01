extends Node
## Jinn tactics maths (JinnUtility) and the LimboAI brain build.
##   godot --headless --path . res://tests/jinn_ai_test.tscn
var passed := 0
var failed := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _ready() -> void:
	_check("distance suitability peaks at the ideal distance", is_equal_approx(JinnUtility.distance_term(2.2, 2.2, 0.7), 1.0) and JinnUtility.distance_term(4.0, 2.2, 0.7) < 0.1, "")
	var near := {"dist": 1.8}
	var far := {"dist": 7.5}
	_check("close in, a melee attack scores above the fireball", JinnUtility.score("swipe", near) > JinnUtility.score("fireball", near), "")
	_check("far away, the fireball scores above the swipe", JinnUtility.score("fireball", far) > JinnUtility.score("swipe", far), "")
	var rep := {"dist": 2.2, "recent": ["swipe", "swipe"]}
	_check("repetition is penalised", JinnUtility.score("swipe", rep) < JinnUtility.score("swipe", {"dist": 2.2}), "")
	var rolls := {"dist": 4.0, "roll_repeat": 1.0}
	_check("a boy who always rolls the same way invites delayed attacks", JinnUtility.score("lunge", rolls) > JinnUtility.score("lunge", {"dist": 4.0}), "")
	var cd := {"dist": 7.0, "cooldown": {"fireball": 1.0}}
	_check("an attack on cooldown is penalised", JinnUtility.score("fireball", cd) < JinnUtility.score("fireball", {"dist": 7.0}), "")
	# softmax: mostly the best, but not always (controlled randomness)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var counts := {}
	for i in 400:
		var p := JinnUtility.pick(["swipe", "burst", "lunge", "fireball"], {"dist": 7.5}, rng)
		counts[p] = int(counts.get(p, 0)) + 1
	_check("softmax: the suitable attack dominates at range", int(counts.get("fireball", 0)) > 200, str(counts))
	_check("but the choice is never fully predictable", counts.size() >= 2, str(counts))
	# ring slots spread evenly
	var a0 := JinnUtility.slot_angle(0, 3, 0.0)
	var a1 := JinnUtility.slot_angle(1, 3, 0.0)
	var a2 := JinnUtility.slot_angle(2, 3, 0.0)
	_check("three waiting jinn take slots 120 deg apart", absf(angle_difference(a0, a1)) > 2.0 and absf(angle_difference(a1, a2)) > 2.0, "")
	# LimboAI: the brain builds a working behaviour tree
	var host := Node3D.new()
	add_child(host)
	var bp := JinnBrain.build_player(host)
	await get_tree().process_frame
	_check("the LimboAI behaviour tree instantiates", bp.get_bt_instance() != null, "")
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
