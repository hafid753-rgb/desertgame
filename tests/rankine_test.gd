extends SceneTree
var _tick := 0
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
	_nasnas_flow()


func _nasnas_flow() -> void:
	var n := NasnasProto.new()
	root.add_child(n)
	await process_frame
	n.global_position = Vector3(0, 0, 0)
	var goal := Vector3(7, 0, 2)
	n.hop_to(goal)
	var landed := [Vector3.INF]        # lambdas capture locals by value
	n.slammed.connect(func(at: Vector3) -> void: landed[0] = at)
	var t := 0.0
	var crouch_seen := false
	var recover_seen := false
	while t < 4.0:
		await physics_frame
		t += 1.0 / 60.0
		crouch_seen = crouch_seen or n.state == NasnasProto.S.CROUCH
		recover_seen = recover_seen or n.vulnerable()
	_check("the Nasnas crouches (anticipation) before it hops", crouch_seen, "")
	_check("it slams exactly where its shadow was", landed[0] != Vector3.INF and (landed[0] as Vector3).distance_to(goal) < 0.02, str(landed[0]))
	_check("it is open to punishment while it rebalances", recover_seen, "")
	await _ghul_flow()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _ghul_flow() -> void:
	var g := GhulProto.new()
	root.add_child(g)
	await process_frame
	var h0 := g.height()
	g.unfold()
	var max_step := 0.0
	var prev := h0
	var knee_ok := true
	for i in 90:
		await physics_frame
		var h := g.height()
		max_step = maxf(max_step, absf(h - prev))
		prev = h
		# the legs reach exactly from pelvis to the ground (feet planted)
		var b := lerpf(GhulProto.KNEE_BEND[0], GhulProto.KNEE_BEND[1], g.u)
		var reach := lerpf(GhulProto.THIGH[0], GhulProto.THIGH[1], g.u) * cos(b) + lerpf(GhulProto.SHIN[0], GhulProto.SHIN[1], g.u) * cos(b)
		knee_ok = knee_ok and absf(reach - g.pelvis_height()) < 1e-4
	_check("the Ghul unfolds from traveller (~1.8 m) to something too tall (~3 m)", h0 < 2.0 and prev > 2.6, "%.2f -> %.2f m" % [h0, prev])
	_check("the unfold eases in and out (no snap: smoothstep)", max_step < 0.05, "max %.3f m per frame" % max_step)
	_check("its feet stay on the sand through the unfold", knee_ok, "")
