extends SceneTree
## Rankine vortex maths (the Zawba'a's body): godot --headless -s res://tests/rankine_test.gd
var passed := 0
var failed := 0

func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")

func _init() -> void:
	var g := 60.0
	var R := 1.1
	var vmax := g / (TAU * R)
	_check("peak tangential speed at the core radius = Gamma/(2 pi R)", is_equal_approx(Rankine.v_theta(R, g, R), vmax), "%.2f m/s" % vmax)
	_check("solid-body rotation inside: v ~ r", is_equal_approx(Rankine.v_theta(R * 0.5, g, R), vmax * 0.5), "")
	_check("free vortex outside: v ~ 1/r", is_equal_approx(Rankine.v_theta(R * 2.0, g, R), vmax * 0.5), "")
	var v := Rankine.velocity(Vector3(3.0, 0.1, 0.0), g, R, 3.0, 6.0, 1.2)
	_check("near the ground the flow spirals inward", v.x < 0.0 and absf(v.z) > 0.0, str(v))
	var c := Rankine.velocity(Vector3(0.2, 3.0, 0.0), g, R, 3.0, 6.0, 1.2)
	_check("the core carries sand up", c.y > 5.0, str(c))
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
