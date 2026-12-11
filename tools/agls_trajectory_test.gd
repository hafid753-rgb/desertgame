extends SceneTree
## Phase-3 acceptance for AglsTrajectory (rewrite spec 4.4-4.5): drives the
## real AglsMovement at 60 Hz with scripted input and checks the trajectory
## and the predicates against the AGLS formulas.
##   godot --headless --path . --script res://tools/agls_trajectory_test.gd

const DT := 1.0 / 60.0
var fails := 0


class Char:
	var m: AglsMovement = AglsMovement.new()
	var tr: AglsTrajectory = AglsTrajectory.new()
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var yaw := 0.0
	var t := 0.0
	var pred := {}
	var log := []

	func _init() -> void:
		m.desired_gait = AglsMovement.Gait.RUN
		for i in 60:
			m.tick(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0)

	func state(input: Vector3) -> Dictionary:
		return {"pos": p, "vel": v, "accel": input.limit_length(1.0) * m.max_accel,
			"capsule_yaw": yaw, "mesh_yaw": yaw, "control_yaw": 0.0,
			"orient_to_movement": m.rotation_mode == AglsMovement.Mode.VELOCITY,
			"params": m.params(), "analog": minf(input.length(), 1.0), "grounded": true,
			"stance": 0, "gait": m.gait, "rotation_mode": m.rotation_mode,
			"is_moving_c": input.length() > 0.0001 and v.length() > 0.002,
			"db_tags": []}

	func step(input: Vector3) -> void:
		var dt := 1.0 / 60.0
		m.tick(dt, v, input, yaw, 0.0)
		v = m.calc_velocity(v, input, dt)
		p += v * dt
		yaw = m.update_rotation(dt, yaw, v, input, 0.0, v.length() > 0.01)
		t += dt
		var s := state(input)
		tr.update(dt, s)
		pred = tr.predicates(s)
		log.append({"t": t, "p": p, "v": v, "pred": pred.duplicate()})

	func run(input: Vector3, secs: float) -> void:
		var n := int(round(secs * 60.0))
		for i in n:
			step(input)


func check(name: String, got: float, want: float, tol: float) -> void:
	var ok := absf(got - want) <= tol
	if not ok:
		fails += 1
	print("%s %-52s got %8.3f  want %8.3f  (tol %.3f)" % ["PASS" if ok else "FAIL", name, got, want, tol])


func truth(name: String, got: bool, want := true) -> void:
	if got != want:
		fails += 1
	print("%s %-52s %s" % ["PASS" if got == want else "FAIL", name, str(got)])


## seconds a predicate stayed true from the segment start (first run)
func window(c: Char, from: int, key: String) -> Array:
	var first := -1
	var last := -1
	for i in range(from, c.log.size()):
		if c.log[i]["pred"][key]:
			if first < 0:
				first = i
			last = i
		elif first >= 0:
			break
	if first < 0:
		return [-1.0, 0.0]
	return [float(first - from) * DT, float(last - first + 1) * DT]


func _init() -> void:
	var fwd := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)

	# --- 1. start from idle (run): IsStarting while SpeedC <= 100 (1.0 m/s at
	# 6 m/s^2 = 1/6 s = 10 frames); prediction vs the real path
	var c := Char.new()
	c.run(Vector3.ZERO, 0.6)
	var s0 := c.log.size()
	c.step(fwd)
	truth("start: IsMoving on the first input frame", c.pred["is_moving"])
	truth("start: IsStarting on the first input frame", c.pred["is_starting"])
	var p_now := c.p
	var pred05: Vector3 = c.tr.position_at(0.5 + DT) - p_now
	var pred10: Vector3 = c.tr.position_at(1.0 + DT) - p_now
	c.run(fwd, 1.2)
	var w := window(c, s0, "is_starting")
	check("start: IsStarting window (s)", w[1], 10.0 * DT, DT + 1e-4)
	var real05: Vector3 = c.log[s0 + 30]["p"] - p_now
	var real10: Vector3 = c.log[s0 + 60]["p"] - p_now
	print("     prediction 0.5 s: %.3f m vs real %.3f m; 1.0 s: %.3f vs %.3f" % [pred05.length(), real05.length(), pred10.length(), real10.length()])
	check("start: prediction error at 0.5 s (m)", (pred05 - real05).length(), 0.0, 0.12)
	check("start: prediction error at 1.0 s (m)", (pred10 - real10).length(), 0.0, 0.2)

	# --- 2. steady run: all velocities 3.75, no events
	check("run: past speed", c.tr.past_velocity.length(), 3.75, 1e-3)
	check("run: near-future speed", c.tr.near_future_velocity.length(), 3.75, 1e-3)
	check("run: future speed", c.tr.future_velocity.length(), 3.75, 1e-3)
	check("run: turn angle", c.tr.turn_angle, 0.0, 0.01)
	check("run: future facing delta", c.tr.future_facing_delta, 0.0, 0.01)
	truth("run: not starting/stopping/pivoting", c.pred["is_starting"] or c.pred["is_stopping"] or c.pred["is_pivoting"], false)
	check("run: history spacing pos(-0.15)", (c.tr.position_at(-0.15) - c.p).length(), 3.75 * (0.15 + DT), 1e-3)

	# --- 3. stop: IsStopping from the release until SpeedC <= 10 cm/s
	var s1 := c.log.size()
	c.run(Vector3.ZERO, 0.6)
	w = window(c, s1, "is_stopping")
	check("stop: IsStopping starts on release (s)", w[0], 0.0, 1e-4)
	var stop_frames := 0
	for i in range(s1, c.log.size()):
		if c.log[i]["v"].length() > 0.1:
			stop_frames += 1
	check("stop: IsStopping window = time above 10 cm/s", w[1], stop_frames * DT, DT + 1e-4)

	# --- 4. 90 deg turn at run: TurnAngle ~ 90 -> pivoting + small delta
	c = Char.new()
	c.run(fwd, 1.5)
	c.step(right)
	print("     90: turn %.1f  facing delta %.1f" % [c.tr.turn_angle, c.tr.future_facing_delta])
	check("90: |turn angle| first frame", absf(c.tr.turn_angle), 90.0, 20.0)
	truth("90: IsPivoting", c.pred["is_pivoting"])
	truth("90: IsPivotingSmallDelta", c.pred["is_pivoting_small_delta"])
	truth("90: no spin (|facing delta| <= 120)", c.pred["should_spin"], false)

	# --- 5. 180 at run: pivot + spin
	c = Char.new()
	c.run(fwd, 1.5)
	c.step(-fwd)
	print("     180: turn %.1f  facing delta %.1f" % [c.tr.turn_angle, c.tr.future_facing_delta])
	check("180: |turn angle|", absf(c.tr.turn_angle), 180.0, 1.0)
	truth("180: IsPivoting", c.pred["is_pivoting"])
	truth("180: ShouldSpin (|facing delta| > 120, speed > 20)", c.pred["should_spin"])

	# --- 6. facing lerp: from idle, input 90 deg right -> sample k = k/10 of the way
	c = Char.new()
	c.run(Vector3.ZERO, 0.5)
	c.step(right)
	var target := AglsMovement.yaw_of(right)
	var k5: float = c.tr.yaw[AglsTrajectory.HIST + 5]
	var want5 := c.yaw + angle_difference(c.yaw, target) * 0.5
	check("lerp: facing at sample +5 (deg)", rad_to_deg(k5), rad_to_deg(want5), 0.01)
	check("lerp: facing at sample +10 = accel dir (deg)", rad_to_deg(c.tr.yaw[AglsTrajectory.HIST + 10]), rad_to_deg(target), 0.01)

	# --- 7. turn in place needs physical acceleration (BP GetShouldTurnInPlace)
	c = Char.new()
	c.run(Vector3.ZERO, 0.5)
	c.step(-fwd)
	print("     TIP: facing delta %.1f speed %.2f accel_c %.2f -> %s" % [c.tr.future_facing_delta, c.v.length(), c.tr.accel_c.length(), str(c.pred["should_turn_in_place"])])
	truth("TIP: from idle, input behind -> ShouldTurnInPlace", c.pred["should_turn_in_place"])

	# --- 8. circling: input rotating 200 deg/s at run (report)
	c = Char.new()
	c.run(fwd, 1.0)
	var s2 := c.log.size()
	for i in 120:
		c.step(fwd.rotated(Vector3.UP, deg_to_rad(-200.0) * i * DT))
	w = window(c, s2, "is_circling")
	print("     circling: past %.0f deg/s, current %.0f deg/s, turn %.0f, starts %.2f s, lasts %.2f s" % [c.tr.past_angular_velocity, c.tr.current_angular_velocity, c.tr.turn_angle, w[0], w[1]])

	print("\n%s (%d failures)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails else 0)
