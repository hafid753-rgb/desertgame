class_name AglsMotionMatching
extends RefCounted
## AGLS's standing locomotion motion matching, ported to GDScript.
##
## The databases are AGLS's own (the PoseSearchDatabases the AGLS player
## collects: PSDC_Player_Standing_NormalWalk / _NormalRun and NoMovement/),
## grouped as AGLS's chooser picks them, and the features are AGLS's schemas
## (ALS_PSS_Default / _Stop / _Idle): root trajectory at -0.05, 0, 0.35, 0.7,
## 1.0 s (position and facing), foot_l relative to foot_r, both feet's
## velocity, pelvis heading, each channel normalized over all databases.
## tools/agls/mm_build.py writes them to agls_mm_index.json.
##
## Which database: AGLS_Player_AnimInstanceCore's predicates, same
## thresholds (cm -> m): GetIsStarting (speed < 1 m/s and the future velocity
## at least 1 m/s faster), GetIsStoping, GetIsPivoting (trajectory turn angle
## >= 30 deg in velocity-direction mode, 60 when aiming), GetShouldTurnInPlace
## (future facing delta >= 50 deg while nearly still).
##
## The trajectory is predicted the way UE's CharacterTrajectory component
## does for a capsule: a critically damped spring from the current velocity
## and facing to the desired ones (Holden's spring_character_predict).
##
## Root rotation follows the clip (turns, pivots, reface starts) and is
## pulled back toward the capsule's facing, as AGLS's Offset Root Bone node
## does (rotation interpolated, capped).

const INDEX := "res://game/art/third_party/agls/agls_mm_index.json"
const LIB := "agls_mm/"
const SEARCH_EVERY := 0.1      # s (pose search throttle)
const CONTINUE_BIAS := 0.85    # the current clip wins unless clearly worse
const MIN_LEFT := 0.25         # s left in a one-shot clip to start in it
const PRED_HALFLIFE := 0.27    # trajectory prediction (velocity)
const FACE_HALFLIFE := 0.2     # trajectory prediction (facing)
const ROOT_HALFLIFE := 0.1     # Offset Root Bone: rotation back to the capsule (AGLS RotationHalfLife)
const ROOT_MAX := deg_to_rad(135.0)
## Offset Root Bone translation half-life: AGLS GetOffsetRootTranslationHalfLife
## (0.3 s moving, 0.1 s stopped)
const POS_HALFLIFE := 0.3
const POS_HALFLIFE_STOPPED := 0.1
const POS_MAX := 0.45          # m: furthest the body may lead or trail the capsule
const RUN_AT := 2.6            # m/s: run databases above this desired speed
const RUN_HYST := 0.3

static var _db := {}

var group := ""                 # database group playing
var clip := ""                  # clip playing (library-less name)
var time := 0.0                 # its time
var yaw_offset := 0.0           # visual root yaw relative to the capsule (rad)
var pos_offset := Vector3.ZERO  # visual root position relative to the capsule (world, m)
var rate := 1.0                 # the player's speed scale (set by the model)
var pos_max := POS_MAX
## The owner's acceleration toward the desired velocity (m/s^2). Set: the
## trajectory is predicted by simulating it, as UE's CharacterTrajectory
## simulates the movement component; 0: Holden's spring instead.
var accel := 0.0
## When set (AglsMovement.params() + the input vector), the prediction runs
## the movement model itself in 1/30 s steps, as AGLS's
## UpdatePrediction_SimulateCharacterMovement does; `accel` is then unused.
var sim_params := {}
var sim_input := Vector3.ZERO
## The movement component's actual gait (AglsMovement.Gait) when known: AGLS's
## gait is a state (Run stays Run at idle), not read off the speed. -1: by speed.
var gait_state := -1
var running := false
var debug_cost := 0.0
var debug_us := 0             # last search's time (microseconds)
var debug_explain := false    # print the best candidates on a database change
var _since := INF
var _hist: Array = []           # [{t, pos(world), yaw}] of the visual root
var _clock := 0.0
var _cap_yaw := NAN            # capsule yaw last frame
var _cap_pos := Vector3.INF     # capsule position last frame
var _gait_t := INF             # s since the gait changed


static func db() -> Dictionary:
	if _db.is_empty():
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		var std: Dictionary = j["std"]
		var nf: int = j["nf"]
		var scale := PackedFloat32Array()
		scale.resize(nf)
		var chans: Dictionary = j["channels"]
		for c in chans:
			for d in chans[c]:
				scale[int(d)] = 1.0 / float(std[c])
		var clips := {}
		for n in j["clips"]:
			var c: Dictionary = j["clips"][n]
			var f := PackedFloat32Array(c["feat"])
			for i in f.size():
				f[i] *= scale[i % nf]
			clips[n] = {"frames": int(c["frames"]), "length": float(c["length"]), "loop": bool(c["loop"]),
				"feat": f, "root": PackedFloat32Array(c["root"])}
		var weights := {}
		for s in j["schemas"]:
			var sc: Dictionary = j["schemas"][s]
			weights[s] = _weights(sc, chans, nf)
		_db = {"nf": nf, "fps": float(j["fps"]), "scale": scale, "clips": clips, "groups": j["groups"],
			"group_schema": j["group_schema"], "weights": weights}
	return _db


## Per-dimension weights of one AGLS schema (the index stores the 5-sample
## default trajectory; shorter schemas weight the missing samples 0).
static func _weights(s: Dictionary, chans: Dictionary, nf: int) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(nf)
	var tw: Array = s["tw"]
	var traj: float = s["traj"]
	for k in 5:
		var sw: float = (float(tw[k]) if k < tw.size() else 0.0) * traj
		for d in 4:
			w[k * 4 + d] = sw
	var pose_k: float = s.get("pose_k", 1.0)
	for d in chans["foot_pos"]:
		w[int(d)] = 1.0 * pose_k
	for d in chans["foot_vel"]:
		w[int(d)] = 0.3 * pose_k
	for d in chans["heading"]:
		w[int(d)] = float(s["heading"])
	return w


## A clip's average root speed (m/s), for the loops' play rate.
static func clip_speed(n: String) -> float:
	var c: Dictionary = db()["clips"].get(n, {})
	if c.is_empty():
		return 0.0
	if not c.has("speed"):
		var r: PackedFloat32Array = c["root"]
		var s := 0.0
		for i in range(0, r.size(), 3):
			s += Vector2(r[i], r[i + 1]).length()
		c["speed"] = s / maxf(float(c["length"]), 0.01)
	return c["speed"]


## How far the playing clip's root turns over the next `ahead` seconds
## (rad, + left): the capsule turns the same way on a reversal.
func upcoming_yaw(ahead: float) -> float:
	if clip == "":
		return 0.0
	var c: Dictionary = db()["clips"][clip]
	return _root_motion(c, time, minf(time + ahead, float(c["length"]))).z


## The playing clip's root velocity around its current time (body-local
## x, z; m/s).
func local_velocity() -> Vector2:
	if clip == "":
		return Vector2.ZERO
	var c: Dictionary = db()["clips"][clip]
	var t0 := maxf(time - 0.1, 0.0)
	var t1 := minf(time + 0.1, float(c["length"]))
	var m := _root_motion(c, t0, t1)
	return Vector2(m.x, m.y) / maxf(t1 - t0, 0.01)


## The playing clip's root speed around its current time (m/s).
func local_speed() -> float:
	if clip == "":
		return 0.0
	var c: Dictionary = db()["clips"][clip]
	var m := _root_motion(c, maxf(time - 0.1, 0.0), minf(time + 0.1, float(c["length"])))
	var span := minf(time + 0.1, float(c["length"])) - maxf(time - 0.1, 0.0)
	return Vector2(m.x, m.y).length() / maxf(span, 0.01)


static func available() -> bool:
	return FileAccess.file_exists(INDEX)


## The clip's name in the AnimationPlayer: Godot's importer strips a
## trailing "_Loop" (its loop-suffix convention).
static func anim_key(n: String) -> String:
	return LIB + (n.trim_suffix("_Loop") if n.ends_with("_Loop") else n)


func anim_name() -> String:
	return anim_key(clip)


## One frame. body: the capsule's world transform; vel / want_vel: its
## velocity and the desired one (m/s, world); want_yaw: desired facing (rad,
## Godot rotation.y). Returns {"clip": full name, "time": t, "jump": bool}
## where jump means the clip or its time changed (inertialize).
func update(dt: float, body: Transform3D, vel: Vector3, want_vel: Vector3, want_yaw: float,
		aiming: bool) -> Dictionary:
	var d := db()
	_clock += dt
	_since += dt
	var cap_yaw := body.basis.get_euler().y
	# Offset Root Bone: the visual root keeps its own yaw while the capsule
	# turns (the clip's root rotation turns it instead)
	if clip != "" and not is_nan(_cap_yaw):
		yaw_offset -= angle_difference(_cap_yaw, cap_yaw)
		var moved := body.origin - _cap_pos
		moved.y = 0.0
		if moved.length() < 1.0:     # not a teleport
			pos_offset -= moved
	_cap_yaw = cap_yaw
	_cap_pos = body.origin
	var vis_yaw := cap_yaw + yaw_offset
	var vis := Transform3D(Basis(Vector3.UP, vis_yaw), body.origin + pos_offset)
	_hist.append({"t": _clock, "pos": vis.origin, "yaw": vis_yaw})
	while _hist.size() > 2 and _clock - float(_hist[1]["t"]) > 0.2:
		_hist.pop_front()
	# advance the clip and carry its root rotation
	var jump := false
	if clip != "":
		var c: Dictionary = d["clips"][clip]
		var t1 := time + dt * rate
		var ended := false
		if not c["loop"] and t1 >= float(c["length"]):
			t1 = float(c["length"])
			ended = true
		var rm := _root_motion(c, time, t1)
		# the clip's root translation, in the visual root's frame, moves the body
		pos_offset += Basis(Vector3.UP, cap_yaw + yaw_offset) * Vector3(rm.x, 0.0, rm.y)
		yaw_offset += rm.z
		if c["loop"]:
			t1 = fposmod(t1, float(c["length"]))
		time = t1
		if ended:
			_since = INF
	# Offset Root Bone: back toward the capsule, capped
	yaw_offset = clampf(wrapf(yaw_offset, -PI, PI), -ROOT_MAX, ROOT_MAX)
	yaw_offset *= exp(-0.69314718 / ROOT_HALFLIFE * dt)
	pos_offset.y = 0.0
	var ph := POS_HALFLIFE if Vector2(want_vel.x, want_vel.z).length() >= 0.1 else POS_HALFLIFE_STOPPED
	pos_offset = pos_offset.limit_length(pos_max) * exp(-0.69314718 / ph * dt)
	# which databases (AGLS's predicates)
	var speed := Vector2(vel.x, vel.z).length()
	var want := Vector2(want_vel.x, want_vel.z).length()
	# gait: by the desired speed, or by the current one when stopping
	var gs := want if want >= 0.1 else speed
	var was_running := running
	if want < 0.1 and group.ends_with("_stop"):
		running = group.begins_with("run")      # a stop keeps its gait
	elif gait_state >= 0:
		running = gait_state != AglsMovement.Gait.WALK
	else:
		running = gs > RUN_AT + (-RUN_HYST if running else RUN_HYST)
	_gait_t = 0.0 if running != was_running else _gait_t + dt
	var gait := "run" if running else "walk"
	var groups: Array = []
	var face_delta := absf(angle_difference(vis_yaw, want_yaw))
	if want < 0.1:
		if speed > 0.1:
			groups = [gait + "_stop"]
		elif face_delta >= deg_to_rad(50.0) and not aiming:
			groups = ["turn", "idle"]
		else:
			groups = ["idle", gait + "_stop"] if group.ends_with("_stop") else ["idle"]
	else:
		var turn := 0.0
		if speed > 0.1:
			turn = absf(Vector2(vel.x, vel.z).angle_to(Vector2(want_vel.x, want_vel.z)))
		var tol := deg_to_rad(60.0 if aiming else 30.0)
		if speed < 1.0 and want >= speed + 1.0 and not group.ends_with("_pivot"):
			groups = [gait + "_start"]
		elif turn >= tol:
			groups = [gait + "_pivot"]
		else:
			groups = [gait + "_loop", gait + "_gait"] if _gait_t < 0.5 else [gait + "_loop"]
	# a start, pivot or gait transition playing keeps its chance to continue
	# once the predicate that chose it lets go (UE's continuing pose), as
	# long as he keeps moving; starting or stopping always re-chooses
	var moving_now := want >= 0.1
	var was_moving := not (group in ["idle", "turn"] or group.ends_with("_stop"))
	var changed := not groups.has(group) and not (moving_now and was_moving)
	# a stop or a turn in place plays out while nothing is asked of him
	var settling := (group.ends_with("_stop") or group == "turn") and want < 0.1 and clip != "" \
		and time < float(d["clips"][clip]["length"]) - 0.15
	if clip == "" or (not settling and (changed or _since >= SEARCH_EVERY)):
		_since = 0.0
		var t0 := Time.get_ticks_usec()
		var q := _query(d, vis, vel, want_vel, want_yaw)
		var best := _search(d, groups, q, changed, aiming)
		debug_us = Time.get_ticks_usec() - t0
		if best["clip"] != "" and (best["clip"] != clip or absf(float(best["time"]) - time) > 0.2):
			clip = best["clip"]
			time = best["time"]
			group = best["group"]
			jump = true
		elif best["clip"] != "":
			group = best["group"]
	return {"clip": anim_key(clip), "time": time, "jump": jump}


## The clip's root motion from t0 to t1 (per-frame deltas summed, frame
## fractions interpolated; a loop wraps): x, z (body-local m), yaw (rad).
func _root_motion(c: Dictionary, t0: float, t1: float) -> Vector3:
	var fps: float = db()["fps"]
	var n: int = c["frames"]
	if bool(c["loop"]) and t1 > float(c["length"]):
		var L: float = c["length"]
		return _root_motion(c, t0, L) + _root_motion(c, 0.0, t1 - L)
	var r: PackedFloat32Array = c["root"]
	var a := clampf(t0 * fps, 0.0, n - 1.0)
	var b := clampf(t1 * fps, 0.0, n - 1.0)
	var out := Vector3.ZERO
	var fi := a
	var i := int(floor(a)) + 1
	while i <= int(floor(b)):
		out += Vector3(r[i * 3], r[i * 3 + 1], r[i * 3 + 2]) * (i - fi)
		fi = i
		i += 1
	if int(floor(b)) + 1 < n and b > fi:
		var j := int(floor(b)) + 1
		out += Vector3(r[j * 3], r[j * 3 + 1], r[j * 3 + 2]) * (b - fi)
	return out


## The query: trajectory predicted from the capsule, pose from the frame
## playing now (as UE's continuing pose), in the visual root's frame.
func _query(d: Dictionary, vis: Transform3D, vel: Vector3, want_vel: Vector3, want_yaw: float) -> PackedFloat32Array:
	var nf: int = d["nf"]
	var scale: PackedFloat32Array = d["scale"]
	var q := PackedFloat32Array()
	q.resize(nf)
	var inv := vis.affine_inverse()
	var vis_yaw := vis.basis.get_euler().y
	var times := [-0.05, 0.0, 0.35, 0.7, 1.0]
	for k in 5:
		var t: float = times[k]
		var p: Vector3
		var yaw: float
		if t < 0.0:
			var h := _past(t)
			p = h["pos"]
			yaw = h["yaw"]
		else:
			p = vis.origin + _predict(Vector3(vel.x, 0, vel.z), Vector3(want_vel.x, 0, want_vel.z), t)
			yaw = vis_yaw + angle_difference(vis_yaw, want_yaw) * (1.0 - exp(-0.69314718 / FACE_HALFLIFE * t * 2.0))
		var lp := inv * p
		var fy := yaw - vis_yaw
		q[k * 4 + 0] = lp.x * scale[k * 4 + 0]
		q[k * 4 + 1] = lp.z * scale[k * 4 + 1]
		q[k * 4 + 2] = -sin(fy) * scale[k * 4 + 2]
		q[k * 4 + 3] = -cos(fy) * scale[k * 4 + 3]
	if clip != "":
		var c: Dictionary = d["clips"][clip]
		var f: PackedFloat32Array = c["feat"]
		var fr := clampi(int(round(time * float(d["fps"]))), 0, int(c["frames"]) - 1)
		for i in range(20, nf):
			q[i] = f[fr * nf + i]
	return q


## Position offset after t: the owner's own movement (velocity moved toward
## the goal at `accel`) when known, else Holden's spring.
func _predict(v: Vector3, v_goal: Vector3, t: float) -> Vector3:
	if not sim_params.is_empty():
		var p := Vector3.ZERO
		var vv := Vector3(v.x, 0.0, v.z)
		var left := t
		while left > 1e-5:
			var h := minf(1.0 / 30.0, left)
			var nv := AglsMovement.step(vv, sim_input, h, sim_params)
			p += (vv + nv) * 0.5 * h
			vv = nv
			left -= h
		return p
	if accel <= 0.0:
		return _predict_spring(v, v_goal, t)
	var dv := v_goal - v
	var reach := dv.length() / accel          # time to reach the goal velocity
	if reach < 1e-4:
		return v_goal * t
	var a := dv / reach                        # acceleration vector
	var t1 := minf(t, reach)
	return v * t1 + a * (0.5 * t1 * t1) + v_goal * maxf(t - reach, 0.0)


## Holden's spring_character_predict: position offset after t for a
## velocity springing critically damped from v to v_goal (zero initial
## acceleration): v(t) = v_goal + (j0 + j0 y t) e^-yt, j0 = v - v_goal.
func _predict_spring(v: Vector3, v_goal: Vector3, t: float) -> Vector3:
	var y := 2.0 * 0.69314718 / PRED_HALFLIFE
	var j0 := v - v_goal
	var eyt := exp(-y * t)
	return v_goal * t + j0 * (1.0 - eyt) / y + j0 * (1.0 - eyt - y * t * eyt) / y


func _past(t: float) -> Dictionary:
	var want := _clock + t
	var best: Dictionary = _hist[0]
	for h in _hist:
		if float(h["t"]) <= want:
			best = h
	return best


## aiming: AGLS's Aiming rotation mode keeps the body on the aim, so the
## clips that turn the whole body (reface starts, turns) are left out.
func _search(d: Dictionary, groups: Array, q: PackedFloat32Array, changed: bool, aiming := false) -> Dictionary:
	var nf: int = d["nf"]
	var fps: float = d["fps"]
	var best := {"clip": "", "time": 0.0, "group": "", "cost": INF}
	# the frame playing now, if it is still in a wanted database
	var cur_cost := INF
	if clip != "" and not changed:
		var c: Dictionary = d["clips"][clip]
		var wc: PackedFloat32Array = d["weights"][d["group_schema"].get(group, "default")]
		var fr := clampi(int(round(time * fps)), 0, int(c["frames"]) - 1)
		cur_cost = _cost(c["feat"], fr * nf, q, wc, nf) * CONTINUE_BIAS
		var left := float(c["length"]) - time
		if c["loop"] or left > MIN_LEFT or group.ends_with("_stop") or group == "turn":
			best = {"clip": clip, "time": time, "group": group, "cost": cur_cost}
	for g: String in groups:
		var w: PackedFloat32Array = d["weights"][d["group_schema"].get(g, "default")]
		var one_shot_ok := g.ends_with("_stop") or g == "turn" or g == "idle"
		for n: String in d["groups"].get(g, []):
			if aiming and (n.contains("Reface") or n.contains("_Turn_")) and g != "turn":
				continue
			var c: Dictionary = d["clips"][n]
			var f: PackedFloat32Array = c["feat"]
			var frames: int = c["frames"]
			var last := frames - 1
			if not c["loop"] and not one_shot_ok:
				last = frames - 1 - int(MIN_LEFT * fps)
			# every other frame, then the neighbours of the best (15 Hz search,
			# 30 Hz result); costs stop summing once past the best so far
			var fr := 0
			var found := -1
			while fr <= last:
				var cost := _cost(f, fr * nf, q, w, nf, best["cost"])
				if cost < best["cost"]:
					best = {"clip": n, "time": fr / fps, "group": g, "cost": cost}
					found = fr
				fr += 2
			if found >= 0:
				for fr2 in [found - 1, found + 1]:
					if fr2 >= 0 and fr2 <= last:
						var cost2 := _cost(f, fr2 * nf, q, w, nf, best["cost"])
						if cost2 < best["cost"]:
							best = {"clip": n, "time": fr2 / fps, "group": g, "cost": cost2}
	debug_cost = best["cost"]
	if debug_explain and changed:
		_explain(d, groups, q, aiming)
	return best


static func _cost(f: PackedFloat32Array, o: int, q: PackedFloat32Array, w: PackedFloat32Array, nf: int,
		bound := INF) -> float:
	# the trajectory first (20 dims, most of the weight), then the pose
	var s := 0.0
	for i in 20:
		var e := f[o + i] - q[i]
		s += w[i] * e * e
	if s >= bound:
		return s
	for i in range(20, nf):
		var e := f[o + i] - q[i]
		s += w[i] * e * e
	return s


## Debug: the best frame of each clip in the groups, trajectory and pose
## costs apart.
func _explain(d: Dictionary, groups: Array, q: PackedFloat32Array, aiming: bool) -> void:
	var nf: int = d["nf"]
	var rows := []
	for g: String in groups:
		var w: PackedFloat32Array = d["weights"][d["group_schema"].get(g, "default")]
		for n: String in d["groups"].get(g, []):
			var c: Dictionary = d["clips"][n]
			var f: PackedFloat32Array = c["feat"]
			var bt := INF
			var row := []
			for fr in int(c["frames"]):
				var tc := 0.0
				var pc := 0.0
				for i in nf:
					var e := f[fr * nf + i] - q[i]
					if i < 20:
						tc += w[i] * e * e
					else:
						pc += w[i] * e * e
				if tc + pc < bt:
					bt = tc + pc
					row = [bt, tc, pc, n, fr / 30.0]
			rows.append(row)
	rows.sort_custom(func(a, b): return a[0] < b[0])
	print("  explain ", groups, " current ", clip, " @", snappedf(time, 0.01))
	for r in rows.slice(0, 6):
		print("    %7.2f traj %7.2f pose %7.2f  %s @%.2f" % r)
