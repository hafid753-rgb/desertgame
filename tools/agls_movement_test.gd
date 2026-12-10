extends SceneTree
## Phase-2 acceptance for AglsMovement (spec 4.1-4.3): the port against
## closed-form solutions of UE's CMC equations and AGLS's preset values.
##   godot --headless --path . --script res://tools/agls_movement_test.gd

const DT := 1.0 / 60.0
var fails := 0


func check(name: String, got: float, want: float, tol: float) -> void:
	var ok := absf(got - want) <= tol
	if not ok:
		fails += 1
	print("%s %-44s got %8.3f  want %8.3f  (tol %.3f)" % ["PASS" if ok else "FAIL", name, got, want, tol])


func sim(m: AglsMovement, vel: Vector3, yaw: float, input: Vector3, control_yaw: float, secs: float, stop_fn := Callable()) -> Dictionary:
	var t := 0.0
	var dist := 0.0
	var yaw_trace := []
	while t < secs:
		m.tick(DT, vel, input, yaw, control_yaw)
		var nv := m.calc_velocity(vel, input, DT)
		dist += (vel + nv).length() * 0.5 * DT
		vel = nv
		yaw = m.update_rotation(DT, yaw, vel, input, control_yaw, vel.length() > 0.01)
		t += DT
		yaw_trace.append(yaw)
		if stop_fn.is_valid() and stop_fn.call(vel, yaw):
			break
	return {"t": t, "vel": vel, "yaw": yaw, "dist": dist, "trace": yaw_trace}


func fresh(mode := AglsMovement.Mode.VELOCITY, gait := AglsMovement.Gait.RUN) -> AglsMovement:
	var m := AglsMovement.new()
	m.rotation_mode = mode
	m.desired_gait = gait
	# settle the smoothed gait map at idle, as the component does every frame
	for i in 60:
		m.tick(DT, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0)
	return m


func _init() -> void:
	var fwd := Vector3(0, 0, -1)
	# 1. run start: accel = curve(2) = 600 cm/s^2 -> 3.75 / 6 = 0.625 s
	var m := fresh()
	check("run: idle smoothed gait", m.smooth_gait, 2.0, 1e-3)
	check("run: max accel (m/s^2)", m.max_accel, 6.0, 1e-3)
	var r := sim(m, Vector3.ZERO, 0.0, fwd, 0.0, 3.0, func(v, y): return v.length() >= 3.75 - 1e-3)
	check("run start: time to 3.75 m/s", r.t, 0.625, DT)
	r = sim(m, r.vel, 0.0, fwd, 0.0, 1.0)
	check("run: top speed", r.vel.length(), 3.75, 1e-3)
	check("run: friction", m.friction, 3.0, 1e-3)
	check("run steady: rotation rate (deg/s)", m.calc_rotation_rate(true), 500.0, 1e-3)
	# 2. stop from 3.75: v' = -2 f v - b, f = 3, b = 5 m/s^2; snap at 0.1 m/s
	var f2 := 6.0; var b := 5.0; var v0 := 3.75
	var t_stop := log((v0 + b / f2) / (0.1 + b / f2)) / f2
	var d_stop := (v0 + b / f2) * (1.0 - exp(-f2 * t_stop)) / f2 - b / f2 * t_stop
	r = sim(m, Vector3(0, 0, -3.75), 0.0, Vector3.ZERO, 0.0, 3.0, func(v, y): return v.length() < 1e-6)
	check("run stop: time (s)", r.t, t_stop, DT * 1.5)
	check("run stop: distance (m)", r.dist, d_stop, 0.03)
	# 3. 180 reversal at run: phase 1 v' = -2 f v - a (f 3, a 6) to 0, phase 2 v' = -a
	m = fresh()
	var t1 := log((v0 + 6.0 / 6.0) / (6.0 / 6.0)) / 6.0
	var t_rev := t1 + 3.75 / 6.0
	r = sim(m, Vector3(0, 0, -3.75), 0.0, -fwd, 0.0, 3.0, func(v, y): return v.z >= 3.75 - 1e-3)
	check("run 180: time to full speed back (s)", r.t, t_rev, DT * 2.0)
	# 4. velocity-mode turning at the curve rate while accelerating
	m = fresh()
	r = sim(m, Vector3(0, 0, -3.75), 0.0, Vector3(-1, 0, 0), 0.0, 0.05)
	check("run 90 turn: rate under accel (deg/s)", m.rotation_rate, AglsMovement.map_range_clamped(m.accel_c.length() * 100.0, 200, 1000, 500, 250), 1e-3)
	# 5. sprint: 5.0 m/s forward, dynamic accel curve(3 + map(speed,700,300,0,1))
	m = fresh(AglsMovement.Mode.VELOCITY, AglsMovement.Gait.SPRINT)
	r = sim(m, Vector3(0, 0, -3.75), 0.0, fwd, 0.0, 3.0)
	check("sprint: top speed", r.vel.length(), 5.0, 1e-3)
	check("sprint: accel at 5 m/s = curve(3.5)", m.max_accel, 7.0, 1e-3)
	check("sprint: friction at 5 m/s = curve(4)", m.friction, 3.0, 1e-3)
	check("sprint: rotation rate steady", m.calc_rotation_rate(true), 600.0, 1e-3)
	# sprint with no input drops to run (CanSetSprintGaitWhenNoInputs false)
	r = sim(m, r.vel, 0.0, Vector3.ZERO, 0.0, 2.0)
	check("sprint, no input, stopped: gait = RUN", float(m.gait), float(AglsMovement.Gait.RUN), 0.0)
	# 6. walk
	m = fresh(AglsMovement.Mode.VELOCITY, AglsMovement.Gait.WALK)
	r = sim(m, Vector3.ZERO, 0.0, fwd, 0.0, 3.0)
	check("walk: top speed", r.vel.length(), 2.0, 1e-3)
	check("walk: rotation rate steady", m.calc_rotation_rate(true), 400.0, 1e-3)
	# 7. aiming strafes: side 3.6, back 3.4 m/s (run), facing kept on the camera
	m = fresh(AglsMovement.Mode.AIMING)
	r = sim(m, Vector3.ZERO, 0.0, Vector3(1, 0, 0), 0.0, 3.0)
	check("aim: strafe right speed", r.vel.length(), 3.6, 0.01)
	check("aim: yaw stays on camera (deg)", rad_to_deg(r.yaw), 0.0, 0.5)
	check("aim: direction state right = RL", float(m.direction), float(AglsMovement.Dir.RL), 0.0)
	r = sim(m, r.vel, r.yaw, Vector3(0, 0, 1), 0.0, 3.0)
	check("aim: backward speed", r.vel.length(), 3.4, 0.01)
	check("aim: direction state back = B", float(m.direction), float(AglsMovement.Dir.B), 0.0)
	r = sim(m, r.vel, r.yaw, Vector3(-1, 0, 0), 0.0, 3.0)
	check("aim: direction state left = LL", float(m.direction), float(AglsMovement.Dir.LL), 0.0)
	# 8. aiming idle: LimitRotation(-100, 100) only turns past 100 deg
	m = fresh(AglsMovement.Mode.AIMING)
	var y := AglsMovement.new().update_rotation(DT, 0.0, Vector3.ZERO, Vector3.ZERO, deg_to_rad(90.0), false)
	check("aim idle: 90 deg off, no turn", rad_to_deg(y), 0.0, 1e-3)
	y = m.update_rotation(DT, 0.0, Vector3.ZERO, Vector3.ZERO, deg_to_rad(150.0), false)
	check("aim idle: 150 off -> RInterpTo(20) toward 50", rad_to_deg(y), 50.0 * 20.0 * DT, 0.01)
	# 9. analytic CMC step: friction turn keeps |v| when input is perpendicular at top speed
	var p := {"max_speed": 3.75, "max_accel": 6.0, "braking": 5.0, "friction": 3.0}
	var v := AglsMovement.step(Vector3(0, 0, -3.75), Vector3(1, 0, 0), DT, p)
	var ex := Vector2(3.75 * 3.0 * DT + 6.0 * DT, 3.75 * (1.0 - 3.0 * DT))
	check("step: friction turn bleeds speed (analytic)", v.length(), minf(ex.length(), 3.75), 1e-4)
	check("step: turned toward input (deg)", rad_to_deg(atan2(v.x, -v.z)), rad_to_deg(atan2(3.75 * 3.0 * DT + 6.0 * DT, 3.75 * (1.0 - 3.0 * DT))), 0.05)
	print("RESULT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
