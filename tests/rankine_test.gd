extends SceneTree
## Jinn body maths: Rankine vortex (Zawba'a) and ballistic hops (Nasnas): godot --headless -s res://tests/rankine_test.gd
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
	# Nasnas hops: exact projectile motion
	var a := Vector3(0, 0, 0)
	var b := Vector3(6, 1.5, 3)
	var th := deg_to_rad(55.0)
	var v0 := Ballistic.launch(a, b, th)
	var t := Ballistic.flight_time(a, b, th)
	var land := Ballistic.at(a, v0, t)
	_check("a hop lands exactly on its target (shadow = telegraph)", land.distance_to(b) < 0.01, "miss %.4f m, t %.2f s" % [land.distance_to(b), t])
	# integrate numerically too (60 Hz semi-implicit Euler) to check the
	# closed form against a step simulation
	var sp := a
	var sv := v0
	var steps := int(round(t * 600.0))
	for i in steps:
		sv.y -= Ballistic.G / 600.0
		sp += sv / 600.0
	_check("closed form agrees with a stepped simulation", sp.distance_to(b) < 0.05, "miss %.3f m" % sp.distance_to(b))
	_check("too steep a target for the angle is refused", Ballistic.launch(a, Vector3(1, 5, 0), deg_to_rad(30.0)) == Vector3.ZERO, "")
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
