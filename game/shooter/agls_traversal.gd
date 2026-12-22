class_name AglsTraversal
extends RefCounted
## AGLS traversal actions (UCpp_TraversalActionComponent, Jakub W), ported:
## CheckTraversalActionFast measures the obstacle ahead (front ledge, back
## ledge, floor behind, height, depth) and ChooseTraversalActionState picks
## the action from AGLS's own TraversalStatesGrounded / InAir data assets
## (read out of the .uasset files, copied below in metres). The clip for each
## action and height is AGLS's (the ALS vault and mantle sets, GASP's 2.5 m
## climb); the move itself is AglsClimbing's root-motion warp.

const HURDLE := 1          # over a low, thin obstacle onto the floor behind
const VAULT := 2           # over a low, thin obstacle with no floor in reach behind
const MANTLE := 3          # up onto a top with room (no back edge in reach)
const HIGH_VAULT := 4      # over a thin wall 1.6 to 2.75 m high

# key, has front, has back, has floor, height range, depth range, back-ledge height range,
# ignore [front, back, floor]   (TraversalStatesGrounded, in the asset's own order)
const STATES_GROUNDED := [
	[2, true, true, false, Vector2(0.50, 1.25), Vector2(-9.99, 0.59), Vector2(-9.99, 9.99), [false, false, false]],
	[1, true, true, true, Vector2(0.50, 1.25), Vector2(-9.99, 0.59), Vector2(0.25, 9.99), [false, false, false]],
	[4, true, true, true, Vector2(1.60, 2.75), Vector2(0.12, 0.30), Vector2(0.80, 2.50), [false, false, false]],
	[3, true, false, false, Vector2(0.50, 2.75), Vector2(0.02, 9.99), Vector2(-9.99, 9.99), [false, true, true]],
]
const STATES_IN_AIR := [
	[2, true, true, false, Vector2(0.50, 1.25), Vector2(-9.99, 0.59), Vector2(-9.99, 9.99), [false, false, false]],
	[1, true, true, true, Vector2(0.50, 1.25), Vector2(-9.99, 0.59), Vector2(0.25, 9.99), [false, false, false]],
	[3, true, false, false, Vector2(0.50, 2.75), Vector2(0.02, 9.99), Vector2(-9.99, 9.99), [false, true, true]],
]
# FTraversalTraceSettings as BP_TraversalActionsComponent sets them
# (GroudedTraceSettings / InAirTraceSettings; what it leaves is the C++ default)
const SETTINGS := {
	true: {"max": 2.50, "min": 0.50, "reach": 1.60, "down_r": 0.30, "norm": 0.50, "iterations": 4},
	false: {"max": 1.90, "min": 0.75, "reach": 1.00, "down_r": 0.30, "norm": 0.25, "iterations": 3},
}
const SETTINGS_OLD := {"max": 2.75, "min": 0.50, "reach": 1.50, "down_r": 0.20, "norm": 0.0, "iterations": 2}
static var _OLD_SETTINGS := OS.get_cmdline_user_args().has("travsettings=old")   # audit
const FORWARD_RADIUS := 0.30
const VERTICAL_ROOM_SCALE := 0.76
const BACK_SEARCH := 1.40

var tr: AglsTrace
var body: CharacterBody3D
var radius := 0.3
var half := 0.85


static var _SLING := OS.get_cmdline_user_args().has("mantlesling=on")  # audit

func _init(p_body: CharacterBody3D, p_radius: float, p_half: float) -> void:
	body = p_body
	radius = p_radius
	half = p_half
	tr = AglsTrace.new(p_body)
	tr.sand = true


static func _walkable(h: Dictionary) -> bool:
	return h["hit"] and (h["normal"] as Vector3).y > 0.7


## NormalizeLedgeToObjectCenter: the ledge point moved to the middle of the
## object's top edge within `reach` of it either side (a narrow obstacle, or
## near a corner).
func _to_center(top: Vector3, into: Vector3, col, reach: float) -> Vector3:
	if reach <= 0.0 or col == null:
		return top
	var side := AglsTrace.right_of(into)
	var c := top + into * 0.03 - Vector3.UP * 0.03
	var ends := []
	for k in [-1.0, 1.0]:
		var from: Vector3 = c + side * reach * k
		var h := tr.line(from, c - side * 0.02 * k)
		ends.append(h["impact"] if h["hit"] and h.get("collider") == col else from)
	var o: Vector3 = ((ends[0] as Vector3) + (ends[1] as Vector3)) * 0.5
	return Vector3(o.x, top.y, o.z) - into * 0.03


## CheckTraversalActionFast along `dir` (the move input).
func check(dir: Vector3, floor_near := false) -> Dictionary:
	var out := {"valid": false}
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.1:
		return out
	d = d.normalized()
	var base := body.global_position
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	var set: Dictionary = SETTINGS_OLD if _OLD_SETTINGS else SETTINGS[floor_near or body.is_on_floor()]
	var max_h: float = set["max"]
	var min_h: float = set["min"]
	var down_r: float = set["down_r"]
	var reach := float(set["reach"]) + AglsTrace.map_clamped(speed, 0.0, 5.0, 0.0, 0.75)
	var off := (max_h + min_h) * 0.5
	var hh := (max_h - min_h) * 0.5
	var s := base - d * 0.30 + Vector3.UP * off
	var vh := tr.capsule(s, s + d * reach, FORWARD_RADIUS, hh)
	if not vh["hit"] or vh["start_pen"] or _walkable(vh):
		return out
	var imp: Vector3 = vh["impact"]
	var n: Vector3 = vh["normal"]
	var into := AglsTrace.normal_to_vector(n)
	# the top: a sphere down just in front of the face, then a little further in
	var lh := {}
	for i in int(set["iterations"]):
		var fo := -0.15 + i * 0.08
		var te := Vector3(imp.x, base.y + down_r, imp.z) + into * fo
		var ts := te + Vector3.UP * (max_h + down_r)
		lh = tr.sphere(ts, te, down_r)
		if lh["hit"] and not lh["start_pen"] and rad_to_deg((lh["normal"] as Vector3).angle_to(Vector3.UP)) < 65.0:
			break
		lh = {}
	if lh.is_empty():
		return out
	var top: Vector3 = lh["impact"]
	if rad_to_deg((lh["normal"] as Vector3).angle_to(Vector3.UP)) > 5.0:
		var c := tr.line(top + into * 0.05 + Vector3.UP * 0.2, top + into * 0.05 + Vector3.DOWN * 0.2)
		if c["hit"] and absf((c["impact"] as Vector3).y - top.y) < 0.20:
			top.y = (c["impact"] as Vector3).y
	top = _to_center(top, into, lh.get("collider"), float(set["norm"]))
	if not tr.capsule_has_room(top + Vector3.UP * (half + 0.02) - Vector3.UP * 0.05 + into * 0.05, radius * 0.94, half * VERTICAL_ROOM_SCALE) \
			or Vector2(top.x - base.x, top.z - base.z).length() > 4.0:
		return out
	out = {"valid": true, "front": top, "into": into, "height": absf(top.y - base.y), "collider": lh.get("collider"),
		"has_back": false, "back": Vector3.ZERO, "has_floor": false, "floor": Vector3.ZERO, "back_height": 0.0, "depth": 0.0}
	# the back edge: a small sphere from 1.4 m beyond, back toward the face
	var bs := top - Vector3.UP * 0.03
	var bh := tr.sphere(bs + into * BACK_SEARCH, bs + into * 0.05, 0.04)
	var back_imp := Vector3.ZERO
	var back_n := Vector3.ZERO
	if bh["hit"] and not bh["start_pen"] and not _walkable(bh):
		var outward := AglsTrace.normal_to_vector(bh["normal"])
		if tr.capsule_has_room((bh["impact"] as Vector3) - outward * 0.20 + Vector3.DOWN * 0.15, radius * 0.25, half * 0.5):
			back_imp = bh["impact"]
			back_n = bh["normal"]
	if back_imp != Vector3.ZERO:
		var bnv := AglsTrace.normal_to_vector(back_n)
		var wl := tr.sphere(back_imp + bnv * 0.08 + Vector3.UP * 0.25, back_imp + bnv * 0.08 + Vector3.DOWN * 0.25, 0.08)
		if _walkable(wl) and not wl["start_pen"]:
			out["has_back"] = true
			out["back"] = Vector3(back_imp.x, (wl["impact"] as Vector3).y, back_imp.z)
	var front: Vector3 = out["front"]
	if out["has_back"]:
		var dd: Vector3 = front - (out["back"] as Vector3)
		out["depth"] = Vector2(dd.x, dd.z).length()
		# the floor behind
		var fs: Vector3 = (out["back"] as Vector3) + into * (radius + 0.05)
		var fh := tr.sphere(fs, fs - Vector3.UP * (float(out["height"]) + 0.15), radius)
		if _walkable(fh):
			out["has_floor"] = true
			out["floor"] = fh["impact"]
			out["back_height"] = absf((out["back"] as Vector3).y - (fh["impact"] as Vector3).y)
	else:
		var far := bs + into * BACK_SEARCH
		out["depth"] = Vector2(front.x - far.x, front.z - far.z).length()
	out["action"] = choose(out, body.is_on_floor())
	return out


## CALS_MantleType
const HIGH_MANTLE := 0
const LOW_MANTLE := 1
const FALLING_CATCH := 2

## UCpp_TraversalActionComponent::CheckMantle. `s`: FTraversalTraceSettings
## in metres {max, min, reach, fwd_r, down_r, iters}; the capsule scales and
## VelocityOffsetScale are the caller's (ALS_Base_CharacterBP
## PBPI_RunMantleCheck passes 0.85, 0.9, 0.5). `dir`: the checking direction
## (UseAxisAsForward: the actor's forward, else the movement input).
##   1. an upright capsule (the ledge height range) swept forward from 30 cm
##      behind the feet over ReachDistance + the speed offset: a face that is
##      not walkable
##   2. from 15 cm inside that face (then 6 cm steps outward), a sphere down
##      from above the highest ledge (FindGapBySphereTrace): a walkable top
##   3. MantleHeight: the capsule standing there against the capsule now
##      (top minus feet); room for the capsule there (CapsuleHaveRoomWithIgnore)
##   4. MantleType: FallingCatch when falling, else HighMantle over 1.25 m
## Returns the capsule transform on the top (MantleCapsuleWS: facing into
## the face), the top point, the height, the type and the top's collider.
## (The ledge point for the warp that CheckMantle also finds, MantleLedgeWS,
## is not part of it: PBPI_RunMantleCheck hands on the capsule transform.)
func check_mantle(s: Dictionary, dir: Vector3, falling: bool, cap_h_scale := 0.85, cap_r_scale := 0.9,
		vel_offset_scale := 0.5) -> Dictionary:
	var out := {"valid": false}
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.1:
		return out
	d = d.normalized()
	var feet := body.global_position
	# GetReachOffset: MapRangeClamped(|velocity xy|, 0, 500 cm/s, 0, 75 cm)
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	var reach: float = float(s["reach"]) + AglsTrace.map_clamped(speed, 0.0, 5.0, 0.0, 0.75) * vel_offset_scale
	var off: float = (float(s["max"]) + float(s["min"])) * 0.5
	var hh: float = (float(s["max"]) - float(s["min"])) * 0.5
	var ts := feet + d * -0.30 + Vector3.UP * off
	var vh := tr.capsule(ts, ts + d * reach, float(s["fwd_r"]), hh)
	if not vh["hit"] or vh["start_pen"] or _walkable(vh):
		return out
	# a physics object moving faster than 10 cm/s is not a ledge
	if vh["collider"] is RigidBody3D and (vh["collider"] as RigidBody3D).linear_velocity.length() > 0.1:
		return out
	var imp: Vector3 = vh["impact"]
	var n: Vector3 = vh["normal"]
	var dh := {}
	for i in int(s["iters"]):
		var start := Vector3(imp.x, feet.y, imp.z) + n * (-0.15 + i * 0.06)
		var end := start + Vector3.UP * (float(s["max"]) + float(s["down_r"]))
		dh = tr.find_gap_sphere(end, start, float(s["down_r"]))
		if dh["hit"] and _walkable(dh):
			break
	if dh.is_empty() or not dh["hit"] or not _walkable(dh):
		return out
	var top: Vector3 = dh["impact"]
	var cap := top + Vector3.UP * half
	# CapsuleHaveRoomWithIgnore: a sphere of radius x CapRadiusScale swept
	# over the capsule's half height without the caps x CapHeightScale
	if not tr.capsule_has_room(cap, radius * cap_r_scale, (half - radius) * cap_h_scale + radius * cap_r_scale):
		return out
	var into := Vector3(-n.x, 0.0, -n.z)
	var height := top.y - feet.y
	out = {"valid": true, "height": height, "top": top, "into": into.normalized(),
		"capsule": Transform3D(AglsTrace.face(into), cap), "collider": dh["collider"],
		"type": FALLING_CATCH if falling else (HIGH_MANTLE if height > 1.25 else LOW_MANTLE)}
	return out


## ChooseTraversalActionState: the first state whose flags and ranges match.
static func choose(r: Dictionary, grounded: bool) -> int:
	for s in (STATES_GROUNDED if grounded else STATES_IN_AIR):
		var ign: Array = s[7]
		var flags_ok: bool = (s[1] == true or ign[0]) and (s[2] == r["has_back"] or ign[1]) \
			and (s[3] == r["has_floor"] or ign[2])
		var hr: Vector2 = s[4]
		var dr: Vector2 = s[5]
		var br: Vector2 = s[6]
		var in_ranges: bool = float(r["height"]) >= hr.x and float(r["height"]) <= hr.y \
			and float(r["depth"]) >= dr.x and float(r["depth"]) <= dr.y \
			and float(r["back_height"]) >= br.x and float(r["back_height"]) <= br.y
		if flags_ok and in_ranges:
			return s[0]
	return 0


## ALS_TraversalAnims (the chooser TryActivateTraversalAction evaluates, all
## rows that pass; MotionMatch picks among them), on the ground, not in
## cover: [montage, obstacle depth or height min, max, Speed min, max] (cm,
## cm/s, inclusive). Read from the asset.
const M1 := "MAM_M_Neutral_Traversal_"
const M2 := "MAM_Neutral_Traversal_"
const ANIMS := {
	HURDLE: ["depth", [
		[M1 + "Hurdle_1_0_stand_F_V2_Lfoot", 0.0, 25.0, 0.0, 100.0],
		[M1 + "Hurdle_1_0_walk_F_Lfoot", 0.0, 25.0, 100.0, 250.0],
		[M1 + "Hurdle_1_0_walk_F_Rfoot", 0.0, 25.0, 100.0, 250.0],
		[M1 + "Hurdle_1_0_run_F_Lfoot", 0.0, 25.0, 250.0, 999.0],
		[M1 + "Hurdle_1_0_run_F_Rfoot", 0.0, 25.0, 250.0, 999.0],
		[M1 + "Hurdle_1_0_stand_F_V2_Lfoot", 25.0, 120.0, 0.0, 100.0],
		[M1 + "Hurdle_1_0_walk_F_V2_Lfoot", 25.0, 120.0, -1.0, -1.0],
		[M1 + "Hurdle_1_0_walk_F_V2_Rfoot", 25.0, 120.0, 100.0, 250.0],
		[M1 + "Hurdle_1_0_run_F_V2_Lfoot", 25.0, 120.0, 250.0, 999.0],
		[M1 + "Hurdle_1_0_run_F_V2_Rfoot", 25.0, 120.0, 250.0, 999.0]]],
	VAULT: ["depth", [
		[M1 + "Vault_1_0_stand_F_Lfoot", 0.0, 100.0, 0.0, 100.0],
		[M1 + "Vault_1_0_walk_F_Rfoot", 0.0, 100.0, 100.0, 250.0],
		[M1 + "Vault_1_0_run_F_Lfoot", 0.0, 100.0, 250.0, 999.0]]],
	MANTLE: ["height", [
		[M1 + "Mantle_1_0_stand_F_Lfoot", 0.0, 155.0, 0.0, 100.0],
		[M1 + "Mantle_1_0_stand_F_Rfoot", 0.0, 155.0, 0.0, 100.0],
		[M1 + "Mantle_1_0_walk_F_Lfoot", 0.0, 155.0, 100.0, 250.0],
		[M1 + "Mantle_1_0_walk_F_Rfoot", 0.0, 155.0, 100.0, 250.0],
		[M1 + "Mantle_1_0_run_F_Lfoot", 0.0, 155.0, 250.0, 999.0],
		[M1 + "Mantle_1_0_run_F_Rfoot", 0.0, 155.0, 250.0, 999.0],
		[M2 + "Climb_Mid_2_0_stand_F_Lfoot", 155.0, 210.0, 0.0, 100.0],
		[M2 + "Climb_Mid_2_0_walk_F_Lfoot", 155.0, 210.0, 100.0, 250.0],
		[M2 + "Climb_Mid_2_0_walk_F_Rfoot", 155.0, 210.0, 100.0, 250.0],
		[M2 + "Climb_Mid_2_0_run_F_Lfoot", 155.0, 210.0, 250.0, 999.0],
		[M2 + "Climb_Mid_2_0_run_F_Rfoot", 155.0, 210.0, 250.0, 999.0],
		[M1 + "Climb_Start_2_5_stand_F_Lfoot", 210.0, 275.0, 0.0, 100.0],
		[M1 + "Climb_Start_2_5_stand_F_Rfoot", 210.0, 275.0, 0.0, 100.0],
		[M1 + "Climb_Start_2_5_walk_F_Lfoot", 210.0, 275.0, 100.0, 250.0],
		[M1 + "Climb_Start_2_5_walk_F_Rfoot", 210.0, 275.0, 100.0, 250.0],
		[M1 + "Climb_Start_2_5_run_F_Lfoot", 210.0, 275.0, 250.0, 999.0],
		[M1 + "Climb_Start_2_5_run_F_Rfoot", 210.0, 275.0, 250.0, 999.0]]],
	HIGH_VAULT: ["", [
		[M2 + "HighVaultClimb_2_0_stand_F", 0.0, 0.0, 0.0, 100.0],
		[M2 + "HighVaultClimb_2_0_run_F", 0.0, 0.0, 400.0, 999.0],
		[M2 + "HighVaultClimb_2_0_walk_F", 0.0, 0.0, 100.0, 400.0]]],
}


## The montages the chooser returns for a check()'s result at `speed` (m/s).
static func montages(r: Dictionary, speed: float) -> Array:
	var t: Array = ANIMS.get(int(r.get("action", 0)), [])
	if t.is_empty():
		return []
	var v := float(r.get(t[0], 0.0)) * 100.0 if t[0] != "" else 0.0
	var sp := speed * 100.0
	return (t[1] as Array).filter(func(x): return v >= x[1] and v <= x[2] and sp >= x[3] and sp <= x[4]).map(func(x): return x[0])


func plan(r: Dictionary) -> Dictionary:
	var into: Vector3 = r["into"]
	var face := AglsTrace.face(into)
	var front: Vector3 = r["front"]
	var h: float = r["height"]
	match int(r.get("action", 0)):
		HURDLE:
			var land: Vector3 = (r["floor"] as Vector3) + into * (radius + 0.25)
			return {"clip": "agls_traversal/ALSv2_N_Vault_1m_" + ("LH" if randf() < 0.5 else "RH"), "to": Transform3D(face, land)}
		VAULT:
			var past: Vector3 = (r["back"] as Vector3) + into * (radius + 0.3)
			past.y = body.global_position.y
			return {"clip": "agls_traversal/ALSv2_N_Vault_1m_LH", "to": Transform3D(face, past)}
		HIGH_VAULT:
			var land2: Vector3 = (r["floor"] as Vector3) + into * (radius + 0.25)
			return {"clip": "agls_traversal/ALSv2_Vault_N_2m_LH", "to": Transform3D(face, land2)}
		MANTLE:
			var on_top := front + into * (radius + 0.08)
			# GetMatchedMantleAsset: the montage by OverlayState; Rifle (5) ->
			# MantleAssetData.RightHand: the right hand keeps the gun, the left
			# plants. (Was a coin toss.)
			var clip := "agls_traversal/AGLS_N_Mantle_1m_" + (("LH" if randf() < 0.5 else "RH") if _SLING else "RH")
			if h > 2.05:
				clip = "agls_traversal/MM_Neutral_Traversal_Climb_Start_2_5_stand_F_Lfoot"
			elif h > 1.3:
				clip = "agls_traversal/ALS_N_Mantle_2m"
			return {"clip": clip, "to": Transform3D(face, on_top)}
	return {}
