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

## The set the clips' lengths, loops and root motion come from.
var data: AglsMMData:
	get:
		if data == null:
			data = AglsMMData.get_data()
		return data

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


static func family_of(clip: String, d: AglsMMData = null) -> String:
	return String((d if d else AglsMMData.get_data()).runtime["family"].get(clip, ""))


static func preload_family(fam: String) -> void:
	if _families.has(fam) or fam == "":
		return
	_families[fam] = true
	var pressed := AglsLibrary.PRESSED + "mmdb_%s.res" % fam
	if ResourceLoader.exists(pressed):
		var lib := load(pressed) as AnimationLibrary
		for n in lib.get_animation_list():
			_anims[String(n)] = lib.get_animation(n)
		return
	var path := MMDB % fam
	if not ResourceLoader.exists(path):
		return
	var src := (load(path) as PackedScene).instantiate()
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for n in ap.get_animation_list():
		_anims[String(n)] = ap.get_animation(n)
	src.free()


static func anim_of(clip: String, d: AglsMMData = null) -> Animation:
	if not _anims.has(clip):
		preload_family(family_of(clip, d))
	# Godot's importer strips a trailing "_Loop" from clip names
	return _anims.get(clip, _anims.get(clip.trim_suffix("_Loop")))


static func hermite(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func push(clip: String, time: float, blend_time: float) -> void:
	var a := anim_of(clip, data)
	if a == null:
		push_warning("AglsBlendStack: no clip " + clip)
		return
	var c := data.clip(clip)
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


## The newest player plays at `rate` (the matcher's WantedPlayRate).
func advance(dt: float, rate := 1.0) -> void:
	_pending_dt += dt
	if players.is_empty():
		return
	players[0]["rate"] = rate
	var d := data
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
	var d := data
	var v := 0.0
	for p in players:
		v += float(p["w"]) * d.curve(String(p["clip"]), cname, float(p["time"]))
	return v


## Whether any playing clip has the curve (UE GetCurveValueWithDefault's
## found flag: a curve no input carries is absent, not 0).
func curve_found(cname: String) -> bool:
	var d := data
	for p in players:
		if float(p["w"]) > 0.0 and d.has_curve(String(p["clip"]), cname):
			return true
	return false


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


static var _OLD_SCALE := OS.get_cmdline_user_args().has("hipscale=old")
var _hip_id := -1
func _hips(sk: Skeleton3D) -> int:
	if _hip_id < 0:
		_hip_id = sk.find_bone("Hips")
	return _hip_id


var _rest_pos: Array[Vector3] = []
var _rest_rot: Array[Quaternion] = []


func _process_modification() -> void:
	apply_to(get_skeleton())


## Writes the blended pose (also callable outside the modifier pass).
func apply_to(sk: Skeleton3D) -> void:
	if sk == null or players.is_empty():
		return
	var n := sk.get_bone_count()
	if _rest_rot.size() != n:
		_rest_pos.resize(n)
		_rest_rot.resize(n)
		for b in n:
			_rest_pos[b] = sk.get_bone_rest(b).origin
			_rest_rot[b] = sk.get_bone_rest(b).basis.get_rotation_quaternion()
	var pos := _rest_pos.duplicate()
	var rot: Array[Quaternion] = []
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
			var br := a.rotation_track_interpolate(rt, t) if rt >= 0 else _rest_rot[b]
			var tot := acc[b] + w
			if acc[b] <= 0.0:
				rot[b] = br
				if pt >= 0:
					pos[b] = a.position_track_interpolate(pt, t)
			else:
				var k := w / tot
				if pt >= 0:
					pos[b] = pos[b].lerp(a.position_track_interpolate(pt, t), k)
				elif pos[b] != _rest_pos[b]:
					pos[b] = pos[b].lerp(_rest_pos[b], k)
				var r0 := rot[b]
				if r0.dot(br) < 0.0:
					br = -br
				rot[b] = r0.slerp(br, k)
			acc[b] = tot
	# the importer divides the translations by the source's hip height; the clip
	# player and AglsClipMix multiply his back in (Skeleton3D.motion_scale).
	# Without it he stood 3 cm taller than AGLS's pose while matching.
	# Audit: hipscale=old.
	var scale := 1.0 if _OLD_SCALE else sk.motion_scale
	for b in n:
		if acc[b] > 0.0:
			sk.set_bone_pose_position(b, pos[b] * scale if b == _hips(sk) else pos[b])
			sk.set_bone_pose_rotation(b, rot[b])
	if history:
		history.update(_pending_dt, sk, to_body)
		_pending_dt = 0.0
