class_name AglsBlendStack
extends SkeletonModifier3D
## UE FAnimNode_BlendStack_Standalone as the AGLS motion matching node uses
## it (rewrite spec §4.7): every pose jump pushes a new player that blends in
## over BlendTime with the node's BlendOption (AGLS: HermiteCubic); older
## players keep playing underneath. Weights: the newest player gets
## alpha(its blend-in), each older one the remainder times its own alpha, the
## oldest everything left. Players at zero weight are dropped.
##  - MaxBlendInTimeToOverrideAnimation (AGLS 0.03): a jump while the newest
##    player has blended in for less than this replaces it instead of stacking.
##  - PlayerDepthBlendInTimeMultiplier (AGLS 1.1): players pushed deeper have
##    their blend-in time multiplied by it.
##  - MaxActiveBlends (engine default 4): the oldest is dropped beyond it.
## The pose is root-locked (the clips' Root track carries the root motion and
## the man's skeleton has no Root bone); poses are blended in local space.
## Clips come from game/art/third_party/agls/agls_mmdb_<family>.glb.

const MMDB := "res://game/art/third_party/agls/agls_mmdb_%s.glb"
const MAX_ACTIVE_BLENDS := 4

static var _anims := {}        # clip -> Animation
static var _families := {}     # loaded family -> true

var blend_option := Tween.TRANS_CUBIC   # HermiteCubic (smoothstep)
var max_blend_in_time_to_override := 0.03
var player_depth_blend_in_time_multiplier := 1.1
## [{clip, time, rate, total, t, anim, loop, length, w}], newest first
var players: Array = []
var _tracks := {}              # Animation -> PackedInt32Array [pos, rot] per bone
## Pose history fed with the blended pose (UE PoseHistory) and the
## skeleton-to-body transform it measures in.
var history: AglsPoseHistory
var to_body := Transform3D.IDENTITY
var _pending_dt := 0.0
## This frame's blended root motion: yaw (rad) and root velocity (m/s, body).
var root_dyaw := 0.0
var root_velocity := Vector3.ZERO
## Weight the depth cap cut out of the pose since the owner last read it:
## MaxActiveBlends drops the oldest player whatever its weight, which would
## snap the pose; the owner inertializes the cut instead (AglsMan).
var dropped_weight := 0.0
## UE's Slot node over the stack while a montage blends out (Montage_Stop:
## FAlphaBlend with the montage's BlendOut option, AGLS's rolls Linear): the
## montage plays on while its weight falls 1 -> 0 over the blend-out time and
## the slot lerps pose and curves toward it by that weight (a curve one side
## lacks counts as 0, FBlendedCurve's union). No root motion comes from it:
## the stopped montage is no longer the root-motion instance.
## {anim: Animation, curves (lowercase name -> per-frame values at 30 fps),
## time, t, total, w}
var slot := {}


static func family_of(clip: String) -> String:
	return String(AglsMMData.get_data().runtime["family"].get(clip, ""))


static func preload_family(fam: String) -> void:
	if _families.has(fam) or fam == "":
		return
	_families[fam] = true
	var path := MMDB % fam
	if not ResourceLoader.exists(path):
		return
	var src := (load(path) as PackedScene).instantiate()
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for n in ap.get_animation_list():
		_anims[String(n)] = ap.get_animation(n)
	src.free()


static func anim_of(clip: String) -> Animation:
	if not _anims.has(clip):
		preload_family(family_of(clip))
	# Godot's importer strips a trailing "_Loop" from clip names
	return _anims.get(clip, _anims.get(clip.trim_suffix("_Loop")))


static func hermite(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func push(clip: String, time: float, blend_time: float) -> void:
	var a := anim_of(clip)
	if a == null:
		push_warning("AglsBlendStack: no clip " + clip)
		return
	var c := AglsMMData.get_data().clip(clip)
	var p := {"clip": clip, "time": time, "rate": 1.0, "total": maxf(blend_time, 1e-4), "t": 0.0,
		"anim": a, "loop": bool(c.get("loop", false)),
		"length": float(int(c.get("frames", 1)) - 1) / 30.0 if bool(c.get("loop", false)) else float(c.get("length", a.length)),
		"w": 0.0}
	if players.is_empty():
		p["t"] = p["total"]       # first player: fully in
		players.append(p)
		return
	var top: Dictionary = players[0]
	if float(top["t"]) < max_blend_in_time_to_override and players.size() > 1:
		p["t"] = top["t"]
		p["total"] = top["total"]
		players[0] = p
		return
	# deeper players blend in slower; elapsed time scales with the total so a
	# blend in progress keeps its weight (scaling only the total rewound it)
	for q in players:
		if float(q["t"]) < float(q["total"]):
			q["total"] = float(q["total"]) * player_depth_blend_in_time_multiplier
			q["t"] = float(q["t"]) * player_depth_blend_in_time_multiplier
	players.push_front(p)
	if players.size() > MAX_ACTIVE_BLENDS:
		for i in range(MAX_ACTIVE_BLENDS, players.size()):
			dropped_weight += float(players[i]["w"])
		players.resize(MAX_ACTIVE_BLENDS)


func clear() -> void:
	players.clear()


## Starts a montage's blend-out on the slot: `a` (the montage's clip, with its
## curves {name: per-frame values at 30 fps}) from `time`, fading out linearly
## over `blend` seconds.
func blend_out_slot(a: Animation, curves: Dictionary, time: float, blend: float) -> void:
	var low := {}
	for k in curves:
		low[str(k).to_lower()] = curves[k]
	slot = {"anim": a, "curves": low, "time": time, "t": 0.0, "total": maxf(blend, 1e-4), "w": 1.0}


## The newest player plays at `rate` (the matcher's WantedPlayRate).
func advance(dt: float, rate := 1.0) -> void:
	_pending_dt += dt
	if not slot.is_empty():
		slot["t"] = float(slot["t"]) + dt
		slot["time"] = minf(float(slot["time"]) + dt, (slot["anim"] as Animation).length)
		slot["w"] = 1.0 - clampf(float(slot["t"]) / float(slot["total"]), 0.0, 1.0)
		if float(slot["w"]) <= 0.0:
			slot = {}
	if players.is_empty():
		return
	players[0]["rate"] = rate
	var d := AglsMMData.get_data()
	var dyaws := PackedFloat32Array()
	var vels: Array[Vector3] = []
	for p in players:
		var t0 := float(p["time"])
		var adv := dt * float(p["rate"])
		var t1 := t0 + adv if p["loop"] else minf(t0 + adv, float(p["length"]))
		dyaws.append(d.root_yaw_at(String(p["clip"]), t1) - d.root_yaw_at(String(p["clip"]), t0))
		vels.append(d.root_velocity(String(p["clip"]), t1) * float(p["rate"]))
		var nt := float(p["time"]) + dt * float(p["rate"])
		if p["loop"] and float(p["length"]) > 0.0:
			nt = fposmod(nt, float(p["length"]))
		else:
			nt = minf(nt, float(p["length"]))
		p["time"] = nt
		p["t"] = float(p["t"]) + dt
	_weights()
	root_dyaw = 0.0
	root_velocity = Vector3.ZERO
	for i in players.size():
		root_dyaw += float(players[i]["w"]) * dyaws[i]
		root_velocity += float(players[i]["w"]) * vels[i]


func _weights() -> void:
	var remaining := 1.0
	var keep := 0
	for i in players.size():
		var p: Dictionary = players[i]
		var a := 1.0 if i == players.size() - 1 else hermite(float(p["t"]) / float(p["total"]))
		var w := remaining * a
		p["w"] = w
		remaining -= w
		keep = i + 1
		if remaining <= 1e-5:
			break
	if keep < players.size():
		players.resize(keep)


func top_clip() -> String:
	return String(players[0]["clip"]) if not players.is_empty() else ""


func top_time() -> float:
	return float(players[0]["time"]) if not players.is_empty() else 0.0


## Blended anim curve (lowercase name).
func curve(cname: String) -> float:
	var d := AglsMMData.get_data()
	var v := 0.0
	for p in players:
		v += float(p["w"]) * d.curve(String(p["clip"]), cname, float(p["time"]))
	if not slot.is_empty():
		var arr: Array = (slot["curves"] as Dictionary).get(cname, [])
		var sv := 0.0
		if not arr.is_empty():
			var f := clampf(float(slot["time"]) * 30.0, 0.0, arr.size() - 1.0)
			var i := int(floor(f))
			sv = lerpf(float(arr[i]), float(arr[mini(i + 1, arr.size() - 1)]), f - i)
		v = lerpf(v, sv, float(slot["w"]))
	return v


## Whether any playing clip has the curve (UE GetCurveValueWithDefault's
## found flag: a curve no input carries is absent, not 0).
func curve_found(cname: String) -> bool:
	var d := AglsMMData.get_data()
	for p in players:
		if float(p["w"]) > 0.0 and d.has_curve(String(p["clip"]), cname):
			return true
	return not slot.is_empty() and (slot["curves"] as Dictionary).has(cname)


func _track_map(a: Animation, sk: Skeleton3D) -> PackedInt32Array:
	if _tracks.has(a):
		return _tracks[a]
	var m := PackedInt32Array()
	m.resize(sk.get_bone_count() * 2)
	m.fill(-1)
	for i in a.get_track_count():
		var path := a.track_get_path(i)
		var bi := sk.find_bone(String(path.get_concatenated_subnames()))
		if bi < 0:
			continue
		match a.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				m[bi * 2] = i
			Animation.TYPE_ROTATION_3D:
				m[bi * 2 + 1] = i
	_tracks[a] = m
	return m


func _process_modification() -> void:
	apply_to(get_skeleton())


## Writes the blended pose (also callable outside the modifier pass).
func apply_to(sk: Skeleton3D) -> void:
	if sk == null or players.is_empty():
		return
	var n := sk.get_bone_count()
	var pos: Array[Vector3] = []
	var rot: Array[Quaternion] = []
	pos.resize(n)
	rot.resize(n)
	var acc := PackedFloat32Array()
	acc.resize(n)
	for p in players:
		var w := float(p["w"])
		if w <= 1e-6:
			continue
		var a: Animation = p["anim"]
		var m := _track_map(a, sk)
		var t := clampf(float(p["time"]), 0.0, a.length)
		for b in n:
			var pt := m[b * 2]
			var rt := m[b * 2 + 1]
			var bp := a.position_track_interpolate(pt, t) if pt >= 0 else sk.get_bone_rest(b).origin
			var br := a.rotation_track_interpolate(rt, t) if rt >= 0 else sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var tot := acc[b] + w
			if acc[b] <= 0.0:
				pos[b] = bp
				rot[b] = br
			else:
				var k := w / tot
				pos[b] = pos[b].lerp(bp, k)
				var r0 := rot[b]
				if r0.dot(br) < 0.0:
					br = -br
				rot[b] = r0.slerp(br, k)
			acc[b] = tot
	# the slot's montage over the stack (a bone its clip has no track for is at
	# the reference pose in the montage's pose)
	if not slot.is_empty() and float(slot["w"]) > 1e-6:
		var sa: Animation = slot["anim"]
		var sm := _track_map(sa, sk)
		var st := clampf(float(slot["time"]), 0.0, sa.length)
		var sw := float(slot["w"])
		for b in n:
			if acc[b] <= 0.0:
				continue
			var pt := sm[b * 2]
			var rt := sm[b * 2 + 1]
			var bp := sa.position_track_interpolate(pt, st) if pt >= 0 else sk.get_bone_rest(b).origin
			var br := sa.rotation_track_interpolate(rt, st) if rt >= 0 else sk.get_bone_rest(b).basis.get_rotation_quaternion()
			pos[b] = pos[b].lerp(bp, sw)
			if rot[b].dot(br) < 0.0:
				br = -br
			rot[b] = rot[b].slerp(br, sw)
	for b in n:
		if acc[b] > 0.0:
			sk.set_bone_pose_position(b, pos[b])
			sk.set_bone_pose_rotation(b, rot[b])
	if history:
		history.update(_pending_dt, sk, to_body)
		_pending_dt = 0.0
