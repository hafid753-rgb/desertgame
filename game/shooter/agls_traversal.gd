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
# FTraversalTraceSettings (the height range the states use)
const MAX_LEDGE := 2.75
const MIN_LEDGE := 0.50
const REACH := 1.50
const FORWARD_RADIUS := 0.30
const DOWN_RADIUS := 0.20
const MAX_FORWARD_ITERATIONS := 2
const VERTICAL_ROOM_SCALE := 0.76
const BACK_SEARCH := 1.40

var tr: AglsTrace
var body: CharacterBody3D
var radius := 0.3
var half := 0.85


func _init(p_body: CharacterBody3D, p_radius: float, p_half: float) -> void:
	body = p_body
	radius = p_radius
	half = p_half
	tr = AglsTrace.new(p_body)
	tr.sand = true


static func _walkable(h: Dictionary) -> bool:
	return h["hit"] and (h["normal"] as Vector3).y > 0.7


## CheckTraversalActionFast along `dir` (the move input).
func check(dir: Vector3) -> Dictionary:
	var out := {"valid": false}
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.1:
		return out
	d = d.normalized()
	var base := body.global_position
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	var reach := REACH + AglsTrace.map_clamped(speed, 0.0, 5.0, 0.0, 0.75)
	var off := (MAX_LEDGE + MIN_LEDGE) * 0.5
	var hh := (MAX_LEDGE - MIN_LEDGE) * 0.5
	var s := base - d * 0.30 + Vector3.UP * off
	var vh := tr.capsule(s, s + d * reach, FORWARD_RADIUS, hh)
	if not vh["hit"] or vh["start_pen"] or _walkable(vh):
		return out
	var imp: Vector3 = vh["impact"]
	var n: Vector3 = vh["normal"]
	var into := AglsTrace.normal_to_vector(n)
	# the top: a sphere down just in front of the face, then a little further in
	var lh := {}
	for i in MAX_FORWARD_ITERATIONS:
		var fo := -0.15 + i * 0.08
		var te := Vector3(imp.x, base.y + DOWN_RADIUS, imp.z) + into * fo
		var ts := te + Vector3.UP * (MAX_LEDGE + DOWN_RADIUS)
		lh = tr.sphere(ts, te, DOWN_RADIUS)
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
	if not tr.capsule_has_room(top + Vector3.UP * (half + 0.02) - Vector3.UP * 0.05 + into * 0.05, radius * 0.94, half * VERTICAL_ROOM_SCALE) \
			or Vector2(top.x - base.x, top.z - base.z).length() > 4.0:
		return out
	out = {"valid": true, "front": top, "into": into, "height": absf(top.y - base.y),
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


## The clip for an action and the body's landing transform.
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
			var clip := "agls_traversal/AGLS_N_Mantle_1m_" + ("LH" if randf() < 0.5 else "RH")
			if h > 2.05:
				clip = "agls_traversal/MM_Neutral_Traversal_Climb_Start_2_5_stand_F_Lfoot"
			elif h > 1.3:
				clip = "agls_traversal/ALS_N_Mantle_2m"
			return {"clip": clip, "to": Transform3D(face, on_top)}
	return {}
