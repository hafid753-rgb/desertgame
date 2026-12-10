class_name AglsLedges
extends RefCounted
## AGLS's dynamic ledge detection (Jakub W), ported from
## UCpp_DynamicClimbingComponent (Default ledge solver) and the
## UHelpfulFunctionsBPLibrary helpers it calls. Centimetres become metres.
##
##   FindLedgePointStructure          -> find_point()
##   TryFindLedgeLine                 -> find_line()
##   ClimbingLedgeValidP1             -> valid_p1()
##   LedgeValidationPart2C            -> valid_p2()
##   TryCreateLedgeUsingDefaultSolver -> try_create()
##   ConvertLedgeToCapPositionC       -> ledge_to_capsule()
##   UpdateLedgePerFrameC             -> update_per_frame()
##   CheckCanStartCornerC             -> check_corner()
##   CheckCanJumpBackC                -> check_jump_back()
##   CheckCanDropToLedgeC             -> check_drop_to_ledge()
##   CheckFootIkValidC (free hang)    -> braced()
##   DetermineWallPositionAndFindLedgeDuringTheFall -> find_during_fall()
##
## A point is {valid, location, normal, collider}; as in AGLS, `normal` is the
## flat direction INTO the wall (NormalToVector of the hit normal). A ledge is
## {valid, left, right, origin}. Points stay in world space: the arena's walls
## do not move (AGLS keeps them component-relative for moving platforms).
## Ledges are searched on the walls and rocks, not on the dunes.

const CAP_RADIUS := 0.30          # DefCapsuleSizeC.X
const CAP_HALF := 0.90            # DefCapsuleSizeC.Y
const CAP_UP_OFFSET := 0.65       # CapsuleUpOffsetC: the ledge above the capsule centre
const FORWARD_TRACE := 0.45       # FAGLS_LedgeFinderConfig_DefaultSolver.ForwardTraceLength
const RIGHT_OFFSET_SCALE := 1.0

var tr: AglsTrace
var body: CharacterBody3D
var center_height := 0.85         # the body's origin is at its feet


func _init(p_body: CharacterBody3D, p_center_height: float) -> void:
	body = p_body
	center_height = p_center_height
	tr = AglsTrace.new(p_body)


static func no_point(loc: Vector3, dir: Vector3) -> Dictionary:
	return {"valid": false, "location": loc, "normal": dir, "collider": null}


static func no_ledge() -> Dictionary:
	return {"valid": false, "left": no_point(Vector3.ZERO, Vector3.FORWARD), "right": no_point(Vector3.ZERO, Vector3.FORWARD),
		"origin": no_point(Vector3.ZERO, Vector3.FORWARD)}


func center() -> Vector3:
	return body.global_position + Vector3.UP * center_height


func forward() -> Vector3:
	return -body.global_basis.z


# --- the ledge line --------------------------------------------------------------

## FindLedgePointStructure: a capsule toward the wall at the probe height, a
## short vertical probe for the top just inside the face, then a level line
## back onto the face for the edge's exact spot and direction.
func find_point(start: Vector3, fwd: Vector3, forward_scale: float, up_offset: float,
		pre_valid: bool, pre_loc: Vector3, pre_normal: Vector3, is_first: bool) -> Dictionary:
	var first := start + Vector3.UP * up_offset
	var cap_h := 0.20 if (pre_valid and not is_first) else 0.30
	var ch := tr.capsule(first, first + fwd * forward_scale, 0.10, cap_h)
	if not ch["hit"] or ch["start_pen"]:
		return no_point(start, fwd)
	var e := 0.0005
	if (ch["location"] as Vector3).distance_to(ch["trace_start"]) <= e or (ch["location"] as Vector3).distance_to(ch["trace_end"]) <= e \
			or (ch["impact"] as Vector3).distance_to(ch["trace_end"]) <= e or fwd.dot(ch["normal"]) >= 0.5:
		return no_point(start, fwd)
	var into := AglsTrace.normal_to_vector(ch["normal"])
	# (the sphere probe only fixes the height the vertical probe starts from:
	# the capsule's own height on the wall)
	var top_z: float = (ch["location"] as Vector3).y + 0.03
	var lt := Vector3((ch["impact"] as Vector3).x, top_z, (ch["impact"] as Vector3).z) + into * 0.03
	var lh := tr.line(lt + Vector3.UP * 0.16, lt + Vector3.DOWN * 0.15)
	if not lh["hit"] or lh["start_pen"]:
		return no_point(start, fwd)
	if (lh["impact"] as Vector3).distance_to(lh["trace_start"]) <= 0.0003 or (lh["impact"] as Vector3).distance_to(lh["trace_end"]) <= 0.0003:
		return no_point(start, fwd)
	# the top must face up (NotEqual(UpVector(MakeRotFromX(N)), Up, 0.8))
	if (lh["normal"] as Vector3).y < 0.978:
		return no_point(start, fwd)
	var top: Vector3 = lh["impact"]
	var dh := tr.line(top + Vector3.DOWN * 0.02 - into * 0.08, top + Vector3.DOWN * 0.02 + into * 0.04)
	if not dh["hit"] or dh["start_pen"]:
		return no_point(start, fwd)
	var rv := Vector3((dh["impact"] as Vector3).x, top.y, (dh["impact"] as Vector3).z)
	var rn := AglsTrace.normal_to_vector(dh["normal"])
	var last := true
	if not is_first and pre_valid:
		last = rn.dot(pre_normal) > 0.9999 and absf(pre_loc.y - rv.y) < 0.20
	if rn.dot(fwd) > 0.45 and last:
		return {"valid": true, "location": rv, "normal": rn, "collider": dh["collider"]}
	return no_point(start, fwd)


## TryFindLedgeLine (inverse tracing): from 16 cm to the side inwards in 4 cm
## steps, the first valid edge point.
func find_line(start: Vector3, dir: Vector3, z_offset: float, forward_len: float, left: bool, inverse := true) -> Dictionary:
	var pts: Array = []
	var any := false
	var right_off := 0.0
	var pre := no_point(start, dir)
	for i in 4:
		if inverse and any:
			break
		if pts.size() == 1:
			pre = pts[0]
		elif pts.size() > 1:
			pre = pts[clampi(i - 1, 0, pts.size() - 1)]
		right_off += 4.0
		var off := (AglsTrace.map_clamped(right_off, 4.0, 16.0, 16.0, 4.0) if inverse else right_off) * 0.01
		var loc := start + AglsTrace.right_of(dir) * (RIGHT_OFFSET_SCALE * off * (-1.0 if left else 1.0))
		var nrm := dir
		if pts.size() > 0 and (pts[-1] as Dictionary)["valid"]:
			nrm = dir.lerp((pts[-1] as Dictionary)["normal"], 0.5)
		var r := find_point(loc, nrm, forward_len, z_offset, pre["valid"], pre["location"], pre["normal"], i == 0)
		if r["valid"]:
			pts.append(r)
			any = true
	if any:
		return pts[-1] if not inverse else pts[0]
	return no_point(start, dir)


## ClimbingLedgeValidP1: both ends level within tolerance, nothing between.
func valid_p1(l: Dictionary, r: Dictionary, up_tolerance := 0.25) -> bool:
	if not (l["valid"] and r["valid"]):
		return false
	if absf((l["location"] as Vector3).y - (r["location"] as Vector3).y) > up_tolerance:
		return false
	return not tr.line((l["location"] as Vector3) + Vector3.UP * 0.03, (r["location"] as Vector3) + Vector3.UP * 0.03)["hit"]


## LedgeValidationPart2C: ends apart and turned alike, and room for the
## hanging body below the ledge.
func valid_p2(l: Dictionary, r: Dictionary, min_dist := 0.14, rot_tol := 0.4, cap_up := -0.5,
		cap_check := Vector2(CAP_RADIUS, CAP_HALF)) -> bool:
	var a: Vector3 = l["location"]
	var b: Vector3 = r["location"]
	if a == b or a == Vector3.ZERO or b == Vector3.ZERO or a.distance_to(b) <= min_dist:
		return false
	var na := AglsTrace.normal_to_vector(l["normal"])
	var nb := AglsTrace.normal_to_vector(r["normal"])
	if na.dot(nb) <= rot_tol:
		return false
	var mid_n := AglsTrace.normal_to_vector((l["normal"] as Vector3).lerp(r["normal"], 0.5))
	var at := a.lerp(b, 0.5) + mid_n * cap_check.x + Vector3.UP * cap_up
	return not tr.capsule(at, at, cap_check.x * 0.6, cap_check.y * 0.7)["hit"]


## TryCreateLedgeUsingDefaultSolver: a wall ahead, the left and right edge
## points, both checks; the origin halfway.
func try_create(origin: Vector3, dir: Vector3, z_offset := 0.0, use_wall := true, forward_len := FORWARD_TRACE) -> Dictionary:
	if use_wall and not tr.sphere(origin, origin + dir * forward_len, 0.18)["hit"]:
		return no_ledge()
	var r := find_line(origin, dir, z_offset, forward_len, false)
	if not r["valid"]:
		return no_ledge()
	var l := find_line(origin, dir, z_offset, forward_len, true)
	if not l["valid"]:
		return no_ledge()
	if not valid_p1(l, r, 0.25) or not valid_p2(l, r):
		return no_ledge()
	r["collider"] = l["collider"]
	var o := l.duplicate()
	o["location"] = (l["location"] as Vector3).lerp(r["location"], 0.5)
	o["normal"] = (l["normal"] as Vector3).lerp(r["normal"], 0.5).normalized()
	return {"valid": true, "left": l, "right": r, "origin": o}


# --- capsule placement -----------------------------------------------------------

## ConvertLedgeToCapPositionC: the capsule centre hanging from a ledge point
## (its radius out from the face, CapsuleUpOffset below), facing the wall.
static func ledge_to_capsule(p: Dictionary) -> Transform3D:
	var into: Vector3 = p["normal"]
	return Transform3D(AglsTrace.face(into), (p["location"] as Vector3) - into * CAP_RADIUS - Vector3.UP * CAP_UP_OFFSET)


## ChooseLedgeFindingTransformC(false): the capsule centre at hand height,
## along the way the body faces.
func finding_origin() -> Array:
	return [center() + Vector3.UP * CAP_UP_OFFSET, forward()]


## UpdateLedgePerFrameC: the ledge again from where the hands are now, the
## probe nudged along the input and up/down the slope of the old ledge.
func update_per_frame(old: Dictionary, axis: Vector2, input_lock := false, slope_scale := Vector2(1.0, 0.4), const_move := 0.02) -> Dictionary:
	var slope := ((old["left"]["location"] as Vector3).y - (old["right"]["location"] as Vector3).y) * axis.y * -1.0
	slope *= slope_scale.y if slope < 0.0 else slope_scale.x
	var f := finding_origin()
	var o: Vector3 = f[0] + Vector3.UP * slope + AglsTrace.right_of(f[1]) * axis.y * const_move * (0.0 if input_lock else 1.0)
	return try_create(o, f[1], 0.0, true)


## CheckFootIkValidC for both feet: a wall in front of the feet (braced hang);
## none means a free hang (overhang, a cliff edge's lip).
func braced(cap: Transform3D) -> bool:
	var into := -cap.basis.z
	# feet on the wall if two of three traces (left, middle, right) find it:
	# round an outer corner the hang sits ~10 cm past the edge, so one side
	# misses, and requiring both made him free-hang there (dangling legs and
	# the leg-swinging free-hang climb-up on a plain wall)
	var hits := 0
	for side: float in [-0.12, 0.0, 0.12]:
		var p := cap.origin + Vector3.DOWN * 0.55 + AglsTrace.right_of(into) * side
		if tr.line(p, p + into * (CAP_RADIUS + 0.35))["hit"]:
			hits += 1
	return hits >= 2


# --- moves along the wall ----------------------------------------------------------

## CheckCanStartCornerC: at the end of the ledge, an outer corner (the wall
## turns away) or an inner one (a wall across the way).
func check_corner(ledge: Dictionary, axis: Vector2) -> Dictionary:
	var none := {"corner": false, "outer": true, "ledge": no_ledge()}
	if not (axis.x == 0.0 and axis.y != 0.0):
		return none
	var fwd := forward()
	var right := AglsTrace.right_of(fwd)
	var t0 := center() + Vector3.UP * 0.16 + fwd * 0.005
	var block := tr.capsule(t0 + right * axis.y * 0.01, t0 + right * axis.y * 0.50, 0.18, 0.38)
	var side: Dictionary = ledge["right"] if axis.y > 0.0 else ledge["left"]
	var side_loc: Vector3 = side["location"]
	var side_fwd: Vector3 = side["normal"]
	var origin_fwd: Vector3 = ledge["origin"]["normal"]
	if not block["hit"]:
		var off := 0.05
		for i in 3:
			var t := side_loc + side_fwd * off + Vector3.DOWN * 0.06
			off += 0.10
			var sr := AglsTrace.right_of(side_fwd)
			var h := tr.capsule(t + sr * 0.14 * axis.y, t + sr * -0.02 * axis.y, 0.12, 0.25)
			if h["hit"] and absf(AglsTrace.normal_to_vector(h["normal"]).dot(origin_fwd)) < 0.45 \
					and rad_to_deg(origin_fwd.angle_to(fwd)) < 20.0:
				var l := _corner_ledge(h, t)
				if l["valid"]:
					return {"corner": true, "outer": true, "ledge": l}
		return none
	var off2 := -0.30
	for i in 3:
		var t := side_loc + fwd * off2 + Vector3.DOWN * 0.06
		off2 -= 0.10
		var h := tr.capsule(t + right * 0.01 * axis.y, t + right * 0.40 * axis.y, 0.12, 0.25)
		if h["hit"] and rad_to_deg(origin_fwd.angle_to(fwd)) < 20.0:
			var l := _corner_ledge(h, t)
			if l["valid"]:
				return {"corner": true, "outer": false, "ledge": l}
	return {"corner": false, "outer": false, "ledge": no_ledge()}


func _corner_ledge(h: Dictionary, t: Vector3) -> Dictionary:
	var imp: Vector3 = h["impact"]
	var into := AglsTrace.normal_to_vector(h["normal"])
	var o := Vector3(imp.x, lerpf(imp.y, t.y + 0.06, 0.5), imp.z) - into * 0.20 + Vector3.UP * randf_range(0.06, 0.12)
	return try_create(o, into, 0.0, false)


## CheckCanJumpBackC: a ledge behind (facing this one) within reach; `w`, the
## lean toward it (JumpBackPoseAlphaC), is returned for the prepare pose.
func check_jump_back(axis: Vector2, jump: bool, max_dist := 2.2) -> Dictionary:
	if not (axis.x != 0.0 and axis.y == 0.0):
		return {"valid": false, "lean": 0.0}
	var down := 1.2 if axis.x < 0.0 else 1.0
	var f := finding_origin()
	var loc: Vector3 = f[0]
	var dir: Vector3 = f[1]
	var ft := tr.capsule(loc - dir * 0.03, loc - dir * max_dist + Vector3.UP * axis.x * 0.5, 0.25, 0.60)
	if not ft["hit"]:
		return {"valid": false, "lean": 0.0}
	var d := AglsTrace.map_clamped((ft["location"] as Vector3).distance_to(ft["trace_start"]), 0.0,
		(ft["trace_end"] as Vector3).distance_to(ft["trace_start"]), 0.0, 1.0)
	d = AglsTrace.map_clamped(clampf(d, 0.0, 0.9), 0.3, 0.9, 1.4, 0.7)
	if not jump:
		return {"valid": false, "lean": 1.0}
	var up := 0.60
	var fo := 0.8
	for i in 4:
		var sh := tr.sphere(loc - dir * 0.03, loc - dir * max_dist * fo + Vector3.UP * (1.25 * down * d * axis.x * up), 0.25)
		if sh["hit"]:
			var out := AglsTrace.normal_to_vector(sh["normal"])
			for j in 2:
				var p: Vector3 = (sh["impact"] as Vector3) + out * 0.03
				var lh := tr.line(p + Vector3.UP * (j + 1) * 0.24, p + Vector3.DOWN * 0.12)
				if lh["hit"]:
					var at: Vector3 = ((lh["trace_start"] as Vector3) + (lh["trace_end"] as Vector3)) * 0.5 if lh["start_pen"] else lh["impact"]
					var l := try_create(at - out * 0.20, out, 0.0, false)
					if l["valid"] and (l["origin"]["normal"] as Vector3).dot(forward()) < -0.55:
						return {"valid": true, "lean": 1.0, "ledge": l}
		up = clampf(up - 0.20, -0.40, 1.0)
		fo = clampf(fo + 0.1, 0.0, 1.0)
	return {"valid": false, "lean": 1.0}


## CheckCanDropToLedgeC: walking off a top, the edge just ahead and below
## the feet to hang from.
func check_drop_to_ledge() -> Dictionary:
	var fwd := forward()
	var o := body.global_position + Vector3.DOWN * 0.10
	var lh := tr.line(o + fwd * 0.45, o - fwd * 0.05)
	if not lh["hit"] or lh["start_pen"]:
		return no_ledge()
	var into := AglsTrace.normal_to_vector(lh["normal"])
	var room := (lh["impact"] as Vector3) - into * CAP_RADIUS
	if not tr.capsule_has_room(room + Vector3.DOWN * CAP_UP_OFFSET, CAP_RADIUS * 0.8, CAP_HALF * 0.9):
		return no_ledge()
	for i in 2:
		var at: Vector3 = (lh["impact"] as Vector3) - into * CAP_RADIUS * 0.6 + Vector3.UP * (0.10 if i == 0 else 0.25)
		var l := try_create(at, into, 0.0, true)
		if l["valid"]:
			return l
	return no_ledge()


## DetermineWallPositionAndFindLedgeDuringTheFall (sweep mode, no swinging
## beams): a wall along the fall, ledges tried up its face in 25 cm steps,
## the best by distance and levelness.
func find_during_fall(check_pos: Vector3, check_dir: Vector3, offset_z := 0.30, max_checks := 6, max_sim := 0.5) -> Dictionary:
	var v := body.velocity
	var flat := Vector2(v.x, v.z).length()
	var redirected := check_dir.normalized() * maxf(flat, 0.01)
	var start := check_pos + Vector3.UP * AglsTrace.map_clamped(flat, 1.0, 3.0, 0.6, 0.0)
	var off := redirected * max_sim
	off = off.normalized() * clampf(off.length(), 1.5, 3.0)
	var wall := tr.sphere(start, check_pos + Vector3(off.x, v.y * 0.5, off.z), 0.20)
	if not wall["hit"] or absf((wall["normal"] as Vector3).dot(Vector3.UP)) >= 0.75:
		return no_ledge()
	var into := AglsTrace.normal_to_vector(wall["normal"])
	var far := ((wall["location"] as Vector3) - into * 0.5).distance_to(check_pos + Vector3.UP * CAP_HALF * 0.8)
	var best := no_ledge()
	var best_w := INF
	for i in max_checks:
		var sdir := into.slerp(check_dir.normalized(), 0.2)
		var o: Vector3 = (wall["location"] as Vector3) + Vector3.UP * (offset_z + i * 0.25) - sdir * 0.15
		var l := try_create(o, sdir, 0.0, true, 0.50)
		var w := INF
		if l["valid"]:
			var loc: Vector3 = l["origin"]["location"]
			var lf: Vector3 = l["origin"]["normal"]
			var dorg := check_pos + Vector3.UP * CAP_HALF * 0.8
			var dh := loc.y - check_pos.y
			var d2 := Vector2(loc.x - dorg.x, loc.z - dorg.z).length()
			if dh < 2.0 and dh > -1.0 and d2 < 4.0 * max_sim and lf.dot(check_dir) > 0.0:
				w = AglsTrace.map_clamped(loc.distance_to(dorg), 0.5, far, 0.0, 1.0) + AglsTrace.map_clamped(d2, 0.5, far, 0.0, 1.0) * 0.5
				w += remap(absf((l["left"]["location"] as Vector3).y - (l["right"]["location"] as Vector3).y), 0.02, 0.20, 0.0, 1.0)
				var cap := ledge_to_capsule(l["origin"])
				if not tr.capsule_has_room(cap.origin, CAP_RADIUS * 0.75, CAP_HALF * 0.95):
					w += 10.0
				if w < best_w:
					best_w = w
					best = l
		if best["valid"] and best_w < 0.5:
			break
	return best
