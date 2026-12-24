class_name AglsLooting
extends SkeletonModifier3D
## Taking things and opening what holds them, as AGLS does it:
## ALS_Ability_PickupLootItem with its layer ALS_InteractionLootPicking, and
## the montages of OpenWardrobe, OpenTreasureChest and OpenDoorSingle.
##   With a gun in his right hand he takes with the left (SelectBestMontageSet:
##   AGLS_LootPicking_HandL_Set01): three clips, for a thing at 12, 102 and
##   162 cm, mixed by its height (VC_PickupLootHeigthBlend02).
##   PL_AttachToHand at 0.55 s puts the thing in his hand, PL_SaveItem at
##   1.168 s takes it away, from PL_EarlyFinishTimer (1.26 s) he may walk on.
##   The reach is corrected on the way: CCDIK from the spine at half weight,
##   then the arm, both by the clip's own curve DLC_L_Hand_Alpha.
## Where he stands for it (AGLS walks him there: MovePawnByInputWithRotation)
## is where the clip's own hand would be on the thing.
const PICK := ["agls_loot/AGLS_LootPicking_HandL_012cm", "agls_loot/AGLS_LootPicking_HandL_102cm", "agls_loot/AGLS_LootPicking_HandL_162cm"]
const ATTACH := 0.55
const SAVE := 1.168
const EARLY := 1.26
const STAND := 0.47                     # the hand's reach before him in all three clips, metres
const ASIDE := 0.06
## what is opened: [clip, seconds, from him to its middle, when it begins to turn, how long it turns]
const OPEN := {
	"wardrobe": ["agls_loot/AGLS_OpenProp_Wardrobe", 2.5, 1.02, 0.88, 0.75],
	"trunk": ["agls_work/ALS_TreasureChest_OpenSlow", 2.13, 0.68, 0.74, 0.50],
	"street": ["agls_loot/AGLS_OpenDoors_Single_Push_HandL_01", 2.17, 0.46, 0.56, 0.68],
	"room": ["agls_loot/AGLS_OpenDoors_Single_Push_HandL_01", 2.17, 0.46, 0.56, 0.68],
}
const SOUND := {"wardrobe": "wardrobe", "trunk": "chest", "street": "leaf", "room": "leaf"}
const WALK_TO := 1.7                    # he gives up walking there after this many seconds
var hero: ShooterHero
var store: CityLoot                     # what there is to take, and the doors
var target := {}                        # what E would take or open now
var phase := ""                         # "", "walk", "do"
var _t := 0.0
var _what := {}
var _spot := Vector3.ZERO
var _yaw := 0.0
var _clip := ""
var _mix := 0.0
var _held: Node3D
var _alpha := 0.0
var _ids := {}
var _wait := 0.0


static func available() -> bool:
	return AglsLibrary.has_set("agls_loot")


func _ready() -> void:
	var sk := get_skeleton()
	for b in ["Spine", "Chest", "UpperChest", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]:
		_ids[b] = sk.find_bone(b)


func busy() -> bool:
	return phase != ""


## The line under the crosshair: what he would do here.
func prompt(delta: float) -> String:
	_wait -= delta
	if store == null or busy() or hero.dead or hero.state != "MOVE" or hero.crawling or not hero.is_on_floor() or hero._clip != "":
		target = {} if not busy() else target
		return ""
	if _wait <= 0.0:                     # (a few times a second is enough)
		_wait = 0.08
		target = store.near(hero)
	return String(target.get("say", ""))


func try_use() -> bool:
	if target.is_empty() or busy() or not hero.is_on_floor() or hero.layer.equipping() or hero._reload_t >= 0.0:
		return false
	if hero.crouched and not hero._try_uncrouch():
		return false
	_what = target
	target = {}
	var at: Vector3 = _what["at"]
	var out: Vector3 = _what.get("out", Vector3.ZERO)
	if _what["kind"] == "item":
		var p := place(_what)
		if p.is_empty():
			_what = {}
			return false
		_spot = p["spot"]
		out = p["out"]
	else:
		if _what["what"] in ["street", "room"]:
			out = out if out.dot(hero.global_position - at) > 0.0 else -out
		_spot = at + out * float(OPEN[_what["what"]][2]) + out.cross(Vector3.DOWN) * float(_what.get("aside", 0.0))
	_yaw = atan2(out.x, out.z)
	_spot.y = hero.global_position.y
	phase = "walk"
	_t = 0.0
	return true


## Where he can stand to take it: the nearest place from which his arm gets
## there and to which he can walk straight; {} if there is none. (AGLS stands
## him at the clip's own distance; between a bed and a wall that is not always
## to be had, so the arm may have up to 40 cm more to go, by the same IK.)
func place(e: Dictionary) -> Dictionary:
	var h := hero.global_position
	if e.has("place") and (e["from"] as Vector3).distance_to(h) < 0.10:
		return e["place"]
	e["from"] = h
	e["place"] = {}
	var at: Vector3 = e["at"]
	var out: Vector3 = e["out"]
	var list := []
	var own := Vector3(h.x - at.x, 0, h.z - at.z)
	var front: bool = e["where"] in ["wardrobe", "trunk"]              # (what stands in the open from any side)
	if own.length() > 0.40 and own.length() < 0.90 and (not front or own.normalized().dot(out) > 0.5):
		list.append([maxf(own.length() - STAND, 0.0) * 1.3, h, own.normalized()])
	for i in (9 if front else 24):
		var ang := deg_to_rad(15.0 * (i - 4 if front else i))
		var d := out.rotated(Vector3.UP, ang)
		var off := 0.0 if e["where"] == "floor" else absf(wrapf(ang, -PI, PI)) * 0.2
		for r: float in [STAND, 0.54, 0.61, 0.68, 0.76, 0.86]:
			var s := at + d * r + d.cross(Vector3.UP) * ASIDE
			s.y = h.y
			list.append([Vector2(s.x - h.x, s.z - h.z).length() * 0.8 + (r - STAND) * 1.3 + off, s, d])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# the way there with a slimmer body than his (he may be leaning on the bed), room for all of him at its end
	var space := hero.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.height = 1.45
	q.shape = body
	q.collision_mask = 1 | 4
	q.exclude = [hero.get_rid()]
	var up := Vector3.UP * (0.24 + 0.725)
	for c: Array in list.slice(0, 80):
		var to: Vector3 = c[1]
		if to != h:
			body.radius = 0.275
			q.transform = Transform3D(Basis(), to + up)
			q.motion = Vector3.ZERO
			if not space.intersect_shape(q, 1).is_empty():
				continue
			body.radius = 0.24
			q.transform = Transform3D(Basis(), h + up)
			q.motion = to - h
			if space.cast_motion(q)[0] < 0.999:
				continue
		e["place"] = {"spot": to, "out": c[2]}
		break
	return e["place"]


func stop() -> void:
	if _held and is_instance_valid(_held):
		_held.queue_free()
	_held = null
	phase = ""
	_alpha = 0.0


## Before the hero moves: he is walked to the place, or stands at his work.
func tick(delta: float) -> void:
	if phase == "":
		return
	if hero.dead or hero.state != "MOVE":
		stop()
		return
	_t += delta
	if phase == "walk":
		var to := _spot - hero.global_position
		to.y = 0.0
		hero.ctl["aim"] = false
		hero.ctl["fire"] = false
		if to.length() < 0.16 or _t > WALK_TO:
			if to.length() > 0.5:
				stop()
				return
			_begin()
			return
		# (AGLS adds movement input towards the place; the stick is ours for that long)
		var f := hero.cam.flat_forward()
		var d := to.normalized() * clampf(to.length() / 0.5, 0.45, 1.0)
		hero.ctl["move"] = Vector2(d.dot(f.cross(Vector3.UP)), d.dot(f))
		hero.ctl["walk"] = to.length() < 1.1
		hero.ctl["sprint"] = false
		return
	# at it: the last centimetres and the turn within the blend-in (SkewWarp to the target)
	var k := 1.0 - exp(-12.0 * delta)
	if _t < 0.5:
		var step := (_spot - hero.global_position) * k
		step.y = 0.0
		if not hero.test_move(hero.global_transform, step):
			hero.global_position += step
		var y := lerp_angle(hero.rotation.y, _yaw, k)
		hero.rotation.y = y
		hero._face_yaw = y
		hero.movement.target_yaw = y
	if _what["kind"] == "item":
		_alpha = clampf(AglsLibrary.curve_ci(PICK[1], "dlc_l_hand_alpha", _t * 30.0), 0.0, 1.0)
		if _t >= 0.35 and _t - delta < 0.35:
			ShooterFx.sound("loot", _what["at"], -12.0)
		if _held == null and _t >= ATTACH and _t - delta < ATTACH:
			_held = store.lift(_what)
		if _t >= SAVE and _t - delta < SAVE:
			store.give(_what, hero)
			ShooterFx.sound("loot_end", hero.global_position + Vector3.UP * 1.2, -12.0)
			if _held:
				_held.queue_free()
				_held = null
		if _t >= EARLY and hero._cam_basis_move().length() > 0.3:
			hero._clip_end = minf(hero._clip_end, hero._clip_t + 0.14)
	else:
		var o: Array = OPEN[_what["what"]]
		if _t >= float(o[3]) and _t - delta < float(o[3]):
			(_what["door"] as RuinDoor).swing((_what["door"] as RuinDoor).away(_spot), float(o[4]))
			ShooterFx.sound(SOUND[_what["what"]], _what["at"] + Vector3.UP * 0.8, -9.0)
		if _t >= float(o[3]) + float(o[4]) + 0.1 and hero._cam_basis_move().length() > 0.3:
			hero._clip_end = minf(hero._clip_end, hero._clip_t + 0.2)
	if hero._clip == "":
		stop()


func _begin() -> void:
	phase = "do"
	_t = 0.0
	hero.ctl["move"] = Vector2.ZERO
	hero.velocity.x = 0.0
	hero.velocity.z = 0.0
	var secs := 1.7
	if _what["kind"] == "item":
		_mix = height_blend((_what["at"] as Vector3).y - hero.global_position.y + 0.05)
		_clip = mixed(hero.model, _mix)
	else:
		_clip = OPEN[_what["what"]][0]
		secs = float(OPEN[_what["what"]][1])
	if not hero.model.anim.has_animation(_clip):
		# without AGLS's clips the thing is taken all the same
		if _what["kind"] == "item":
			store.give(_what, hero)
		else:
			(_what["door"] as RuinDoor).swing((_what["door"] as RuinDoor).away(_spot))
		phase = ""
		return
	hero._reload_t = -1.0
	hero.play(_clip, secs)
	hero.layer.play_action(_clip, 0.2)


## VC_PickupLootHeigthBlend02: 10 cm -1, 100 cm 0, 160 cm +1.
static func height_blend(h: float) -> float:
	return remap(h, 0.10, 1.00, -1.0, 0.0) if h < 1.0 else remap(h, 1.0, 1.6, 0.0, 1.0) if h < 1.6 else 1.0


## The two clips next to that height as one (AGLS plays all three in the slots
## BS_TopLeft, BS_TopMid and BS_TopRight and mixes their poses).
static var _mixes: AnimationLibrary
static func mixed(model: BoyModel, blend: float) -> String:
	blend = clampf(blend, -1.0, 1.0)
	var i := 0 if blend < 0.0 else 1
	var w := snappedf(blend + 1.0 if blend < 0.0 else blend, 0.1)
	if w <= 0.0:
		return PICK[i]
	if w >= 1.0:
		return PICK[i + 1]
	if _mixes == null:
		_mixes = AnimationLibrary.new()
		AglsLibrary._curves["agls_mix"] = {}
	if not model.anim.has_animation_library("agls_mix"):
		model.anim.add_animation_library("agls_mix", _mixes)
	var n := "pick_%d_%02d" % [i, int(w * 10.0)]
	if not _mixes.has_animation(n):
		var a := model.anim.get_animation(PICK[i])
		var b := model.anim.get_animation(PICK[i + 1])
		var c := Animation.new()
		c.length = a.length
		for t in a.get_track_count():
			var kind := a.track_get_type(t)
			var o := b.find_track(a.track_get_path(t), kind)
			var k := c.add_track(kind)
			c.track_set_path(k, a.track_get_path(t))
			for f in int(a.length * 30.0) + 1:
				var s := f / 30.0
				if kind == Animation.TYPE_ROTATION_3D:
					var q := a.rotation_track_interpolate(t, s)
					c.rotation_track_insert_key(k, s, q.slerp(b.rotation_track_interpolate(o, s), w) if o >= 0 else q)
				elif kind == Animation.TYPE_POSITION_3D:
					var p := a.position_track_interpolate(t, s)
					c.position_track_insert_key(k, s, p.lerp(b.position_track_interpolate(o, s), w) if o >= 0 else p)
		_mixes.add_animation(n, c)
		AglsLibrary._curves["agls_mix"][n] = AglsLibrary.curves(PICK[i])
	return "agls_mix/" + n


## GetHandInteractionEffector: the wrist comes to rest 6, 4 or 0 cm over the
## thing, for low, middle and high ones.
func _effector() -> Vector3:
	var up := remap(_mix, -1.0, 0.0, 0.06, 0.04) if _mix < 0.0 else remap(_mix, 0.0, 1.0, 0.04, 0.0)
	var back := (_spot - (_what["at"] as Vector3))
	back.y = 0.0
	# (his fingers, not his wrist, on it: a hand's length before the thing, more over it when it lies low)
	var low := clampf(-_mix, 0.0, 1.0)
	return (_what["at"] as Vector3) + Vector3.UP * (up + 0.07 * low) + back.normalized() * lerpf(0.13, 0.06, low)


func _process_modification_with_delta(_d: float) -> void:
	if phase != "do" or _what.is_empty() or _what["kind"] != "item" or _alpha <= 0.001:
		_carry()
		return
	var sk := get_skeleton()
	var goal := sk.global_transform.affine_inverse() * _effector()
	if _t > ATTACH:
		# from the grab on the clip takes the hand away again, by the same curve
		pass
	_ccd(sk, goal, _alpha * 0.5)
	var hand := sk.get_bone_global_pose(_ids["LeftHand"])
	var turn := hand.basis
	BoyLimbIK._solve(sk, _ids["LeftUpperArm"], _ids["LeftLowerArm"], _ids["LeftHand"], hand.origin.lerp(goal, _alpha), Vector3.INF)
	var pg := sk.get_bone_global_pose(sk.get_bone_parent(_ids["LeftHand"])).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_ids["LeftHand"], (pg.inverse() * turn.get_rotation_quaternion()).normalized())
	_carry()


## What he has taken rides in his palm until it is put away.
func _carry() -> void:
	if _held == null or not is_instance_valid(_held):
		return
	var sk := get_skeleton()
	var h := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).orthonormalized()
	_held.global_transform = Transform3D(h.basis, h * Vector3(0.0, 0.10, 0.035))


## UE's CCDIK (AnimationCore::SolveCCDIK, started from the tail): at most 8
## rounds, no joint more than 38 degrees in all.
func _ccd(sk: Skeleton3D, goal: Vector3, alpha: float) -> void:
	if alpha <= 0.001:
		return
	var chain := ["LeftLowerArm", "LeftUpperArm", "LeftShoulder", "UpperChest", "Chest", "Spine"]
	var before := {}
	var turned := {}
	for b in chain:
		before[b] = sk.get_bone_pose_rotation(_ids[b])
		turned[b] = 0.0
	for r in 8:
		if sk.get_bone_global_pose(_ids["LeftHand"]).origin.distance_to(goal) < 0.0098:
			break
		for b: String in chain:
			var at := sk.get_bone_global_pose(_ids[b]).origin
			var to := sk.get_bone_global_pose(_ids["LeftHand"]).origin - at
			var want := goal - at
			if to.length() < 1e-4 or want.length() < 1e-4:
				continue
			var ang := to.angle_to(want)
			ang = minf(ang, deg_to_rad(38.0) - float(turned[b]))
			if ang < 1e-4:
				continue
			var ax := to.cross(want)
			if ax.length() < 1e-6:
				continue
			turned[b] = float(turned[b]) + ang
			BoyLimbIK._aim(sk, _ids[b], to, to.rotated(ax.normalized(), ang))
	for b in chain:
		sk.set_bone_pose_rotation(_ids[b], (before[b] as Quaternion).slerp(sk.get_bone_pose_rotation(_ids[b]), alpha).normalized())
