class_name FilmMirror
extends RefCounted
## The game's own boy (BoyModel) moves as he always has: his clips, his feet on the sand, his blows. This lays each of his poses on the film's boy.
## The film's boy has legs nine tenths as long as his, so the film's world is nine tenths of the game's: film metres = game metres x K.
## It only reads the finished skeleton; nothing of the game is changed.

const K := 0.90
const TRUNK := {"pelvis_R": "Hips", "chest_R": "UpperChest", "head_R": "Head"}
const SIDE := {"L": "Left", "R": "Right"}
const BLADE := 0.41                    ## the middle of the film's blade, from the middle of its grip
const LIES := K * (BoyModel.FOOT_Y - BoyModel.BOARD_AT.y - BoyFootPlant.ANKLE_H) - 0.0026          ## the game's blade is thick; this one is 5 mm: so much higher it lies right under his soles

var rig: FilmRig
var skel: Skeleton3D
var model: Node3D                      ## BoyModel: sword, in_hand, loose, off_weight
var shift := Vector3.ZERO              ## where the game's zero lies in the film, film axes, metres
var hold := Transform3D()              ## the film's sword: z to the tip, zero in the middle of the grip
var edge_axis := Vector3.RIGHT         ## the game's sword: across the blade, along it, and where the hand is
var blade_axis := Vector3.UP
var fists := {}
var opens := {}
var _id := {}
var _back := {}                        # rest turned back, for every bone that is read
var _pole := {}
var _own := {}                         # his bones as they are after everything the game does to them, seen from the skeleton
var _was := {}                         # ... and one step of the game's clock before that
var _tick := -1
var _now := {}                         # ... and in the world, in this picture (between those two steps)
var _middle := Vector3.ZERO            # of the game's blade, from the sword's own zero
var _sw := Transform3D()
var when := 0.0                        ## which moment of the game's clock this picture shows, in steps
var held := false                      ## he has the sword in his hand
var ticks := []                        ## the last steps: which, where the game's sword was, whether that is the cut itself (the way of a quick cut lies between two pictures)


func _init(r: FilmRig, m: Node3D) -> void:
	rig = r
	model = m
	skel = m.get("skel")
	var need := ["Hips", "UpperChest", "Head"]
	for s: String in SIDE.values():
		for b: String in ["Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes", "IndexProximal", "IndexIntermediate", "MiddleProximal", "MiddleIntermediate", "MiddleDistal", "RingProximal", "LittleProximal", "LittleIntermediate"]:
			need.append(s + b)
	for b: String in need:
		_id[b] = skel.find_bone(b)
		if _id[b] < 0:
			push_error("mirror: no bone " + b)
			continue
		_back[b] = skel.get_bone_global_rest(_id[b]).basis.orthonormalized().transposed()
	for sd: String in SIDE:
		fists[sd] = _curl(rig.man.fist)
		opens[sd] = _curl(rig.man.open)
	_sword_axes()
	for b: String in _id:
		_own[b] = skel.get_bone_global_pose(_id[b])
	_was = _own.duplicate()
	by_steps(skel, m.get("anim"))
	skel.skeleton_updated.connect(_catch)                                    # (only now are the feet on the sand, the hands on the grip; afterwards the engine puts the clip's pose back)


## His body is worked out in the game's own steps, as his way over the sand is, not once a picture: so whatever a picture shows, body, sword and way belong to the same moment
## between two steps, and he moves alike at 24, 45 or 120 pictures a second.
static func by_steps(s: Skeleton3D, clips: AnimationMixer) -> void:
	s.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	if clips:
		clips.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS


func _catch() -> void:
	if Engine.get_physics_frames() != _tick:
		_tick = Engine.get_physics_frames()
		_was = _own.duplicate()
	for b: String in _id:
		_own[b] = skel.get_bone_global_pose(_id[b])
	var s_: Node3D = model.get("sword")
	if s_ != null and model.get("in_hand") and not model.get("loose"):
		if ticks.size() > 0 and ticks[-1][0] == float(_tick):
			ticks.pop_back()
		ticks.append([float(_tick), skel.global_transform * (_own["RightHand"] as Transform3D) * s_.transform, 1.0 if model.get("_trail_on") else 0.0])
		if ticks.size() > 24:
			ticks.pop_front()
	else:
		ticks.clear()


## he stands somewhere else all of a sudden: nothing lies between this step and the last
func jump_to_now() -> void:
	_was = _own.duplicate()
	_pole.clear()
	ticks.clear()


static func _curl(d: Dictionary) -> PackedFloat32Array:
	var c := PackedFloat32Array()
	for i in range(1, 6):
		for k in 3:
			c.append(d[str(i)][k])
	c.append(d.oppose)
	return c


## the longest side of the game's sword is the blade, the next the way it cuts
func _sword_axes() -> void:
	var s: Node3D = model.get("sword")
	if s == null:
		return
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = s.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var o := [0, 1, 2]
	o.sort_custom(func(a: int, b: int) -> bool: return box.size[a] > box.size[b])
	var tip := box.end if absf(box.end[o[0]]) > absf(box.position[o[0]]) else box.position
	blade_axis = Vector3.ZERO
	blade_axis[o[0]] = signf(tip[o[0]])
	edge_axis = Vector3.ZERO
	edge_axis[o[1]] = 1.0
	_middle = blade_axis * (absf(tip[o[0]]) * 0.5 + 0.06)


static func film_turn(m: Basis) -> Basis:
	# the same turn seen in film axes
	return Basis(FilmBoy.to_film(m * Vector3(1, 0, 0)), -FilmBoy.to_film(m * Vector3(0, 0, 1)), FilmBoy.to_film(m * Vector3(0, 1, 0)))


func at(b: String) -> Vector3:
	return FilmBoy.to_film((_now[b] as Transform3D).origin) * K + shift


func turned(b: String) -> Basis:
	return film_turn((_now[b] as Transform3D).basis.orthonormalized() * (_back[b] as Basis))


## his pose now, for FilmRig; the rig holds it when this returns
func pose() -> Dictionary:
	var smooth := skel.is_physics_interpolated_and_enabled()
	var g := skel.get_global_transform_interpolated() if smooth else skel.global_transform
	var w := Engine.get_physics_interpolation_fraction() if smooth else 1.0
	for b: String in _id:
		_now[b] = g * (_was[b] as Transform3D).interpolate_with(_own[b], w)
	var since := when
	when = float(_tick) - 1.0 + w
	_round = ROUND * clampf((when - since) / Engine.physics_ticks_per_second, 0.0, 0.1)
	held = model.get("in_hand") and not model.get("loose")
	var s_: Node3D = model.get("sword")
	if s_ != null:                                                             # (it is in his hand, on his back or under his feet)
		_sw = s_.get_global_transform_interpolated() if model.get("loose") else (_now["RightHand" if model.get("in_hand") else "UpperChest"] as Transform3D) * s_.transform
	var q := {}
	for k: String in TRUNK:
		q[k] = turned(TRUNK[k])
	var low: float = K * skel.get_bone_global_rest(_id.LeftFoot).origin.y - rig.j("foot.L").z         # (how much higher the game's ankles are than his)
	q.pelvis = (at("LeftUpperLeg") + at("RightUpperLeg")) * 0.5 - Vector3(0, 0, low)
	for sd: String in SIDE:
		var s: String = SIDE[sd]
		var sg := 1.0 if sd == "L" else -1.0
		var c := (q.chest_R as Basis).transposed() * turned(s + "Shoulder") * Vector3(sg, 0, 0)
		q["clav" + sd] = Vector2(asin(clampf(c.z, -0.9, 0.9)), atan2(-c.y, absf(c.x))) * 0.8
	rig.trunk(q)
	for sd: String in SIDE:
		var s: String = SIDE[sd]
		# leg
		var F := turned(s + "Foot")
		q["foot%s_R" % sd] = F
		q["foot" + sd] = at(s + "Foot") - F * Vector3(0, 0, low)
		var a := at(s + "UpperLeg")
		var kn := at(s + "LowerLeg")
		var f := at(s + "Foot")
		q["knee" + sd] = _bent(s + "Leg", a, kn, f, F * Vector3(0, -1, 0))
		var toe := F.transposed() * turned(s + "Toes") * Vector3(0, -1, 0)
		q["toe" + sd] = clampf(atan2(toe.z, -toe.y), -0.4, 1.0)
		# arm: the same way out from his own shoulder, as long as his own arm is
		var A := rig.X[rig.ix["upperarm01." + sd]]
		var l: Array = rig.limb["arm" + sd]
		var sh := at(s + "UpperArm")
		var el := at(s + "LowerArm")
		var wr := at(s + "Hand")
		var E: Vector3 = A + (el - sh).normalized() * float(l[0])
		var W: Vector3 = E + (wr - el).normalized() * float(l[1])
		q["hand" + sd] = W
		q["elbow" + sd] = _bent(s + "Arm", A, E, W, (q.chest_R as Basis) * Vector3(0.3 * (1.0 if sd == "L" else -1.0), 1.0, -0.4))
		var fing := (at(s + "MiddleProximal") - wr).normalized()
		var palm := turned(s + "Hand") * Vector3(0, 0, -1)
		q["hand%s_R" % sd] = FilmRig.hand_turn(rig.hand[sd], sd, fing, palm)
		q["curl" + sd] = _fingers(sd, s)
	if model.get("sword") != null:
		_sword(q)
	rig.limbs(q)
	return q


## which way a limb bends: from the straight line to its middle joint; when it is nearly straight, the way it bent last. An elbow or a knee swings round to the other side at ROUND (rad/s), it does not flip
const ROUND := 24.0
var _round := 0.0


func _bent(n: String, a: Vector3, m: Vector3, e: Vector3, else_: Vector3) -> Vector3:
	var u := (e - a).normalized()
	var o := (m - a) - u * (m - a).dot(u)
	var old: Vector3 = _pole.get(n, else_)
	var r := o.normalized().lerp((old - u * old.dot(u)).normalized(), clampf(1.0 - o.length() / 0.03, 0.0, 1.0)) if o.length() > 1e-5 else old
	if _pole.has(n):
		var b := old - u * old.dot(u)
		if b.length() > 1e-3 and r.length() > 1e-3:
			var by := b.signed_angle_to(r, u)
			if absf(by) > _round:
				r = b.normalized().rotated(u, signf(by) * _round) * r.length()
	_pole[n] = r
	return r


## how far his fingers are closed
func _fingers(sd: String, s: String) -> PackedFloat32Array:
	var h := turned(s + "Hand")
	var closed := 0.0
	for f: String in ["Index", "Middle", "Little"]:
		var d := (h.transposed() * turned(s + f + "Intermediate")).get_rotation_quaternion()
		closed += 2.0 * acos(clampf(absf(d.w), 0.0, 1.0)) / 2.3
	closed = clampf(closed / 3.0, 0.0, 1.0)
	var c := PackedFloat32Array()
	for i in 16:
		c.append(lerpf(opens[sd][i], fists[sd][i], closed))
	return c


## the game's sword in the film: which way it points, and about where it is
func film_sword(sw: Transform3D) -> Transform3D:
	var d := FilmBoy.to_film(sw.basis * blade_axis).normalized()
	var e := FilmBoy.to_film(sw.basis * edge_axis)
	e = (e - d * e.dot(d)).normalized()
	return Transform3D(Basis(e, d.cross(e), d), FilmBoy.to_film(sw * _middle) * K + shift - d * BLADE)


func now_sword() -> Transform3D:
	return film_sword(_sw)


## the sword is where the game's is: in his fist, blade and edge the same way, the left hand behind the right one when he takes it with both
func _sword(q: Dictionary) -> void:
	var g := _sw.basis
	var d := FilmBoy.to_film(g * blade_axis).normalized()
	var e := FilmBoy.to_film(g * edge_axis)
	e = (e - d * e.dot(d)).normalized()
	var turn := Basis(e, d.cross(e), d)
	if model.get("loose") or not model.get("in_hand"):
		hold = Transform3D(turn, FilmBoy.to_film(_sw * _middle) * K + shift - d * BLADE)
		var on: float = smoothstep(0.0, 1.0, float(model.get("_on_blade"))) if model.get("loose") else 0.0
		if on > 0.0:
			hold.origin += turn.y * (signf(turn.y.z) * LIES * on)
		# (this blade is the shorter one: under his feet it lies as its middle does, in his hand by its grip. On its way from the one to the other it goes over by and by: it skipped by 22 cm when he threw it and by 30 when he caught it)
		var near: float = model.handed() if model.has_method("handed") else 0.0
		if near > 0.0:
			var there := (_now["RightHand"] as Transform3D) * (model.get("HAND_SWORD") as Transform3D)
			var td := FilmBoy.to_film(there.basis * blade_axis).normalized()
			var te := FilmBoy.to_film(there.basis * edge_axis)
			te = (te - td * te.dot(td)).normalized()
			var grip: Array = rig.grip("R", Transform3D(Basis(te, td.cross(te), td), Vector3.ZERO), (at("RightMiddleProximal") - at("RightHand")).normalized())
			var his := (q.handR as Vector3) - (grip[0] as Vector3)
			hold.origin = hold.origin.lerp(FilmBoy.to_film(_sw.origin) * K + shift + his - (FilmBoy.to_film(there.origin) * K + shift), near)
		return
	var W: Vector3 = q.handR
	var fing := (at("RightMiddleProximal") - at("RightHand")).normalized()
	var r := rig.grip("R", Transform3D(turn, Vector3.ZERO), fing)
	q.handR_R = r[1]
	q.curlR = fists.R
	hold = Transform3D(turn, W - (r[0] as Vector3))
	var on: float = model.palm_on_blade() if model.has_method("palm_on_blade") else 0.0
	if on > 0.0:
		_press(q, on)
	var w: float = float(model.get("off_weight"))
	if w <= 0.001:
		_left = Basis()
		_way = Quaternion()
	else:
		var A := rig.X[rig.ix["upperarm01.L"]]
		var l: Array = rig.limb.armL
		var behind := Transform3D(turn, hold.origin - d * 0.082)
		var al := (q.handL - A as Vector3).normalized()
		var t := []
		for i in 3:
			t = rig.grip("L", behind, al)
			var b := FilmRig.bend(A, t[0], l[0], l[1], q.elbowL)
			al = ((b[1] as Vector3) - (b[0] as Vector3)).normalized()
		_slip(behind, t)
		# out of the left arm's reach: both hands come nearer, the right one leads
		var far: float = (t[0] as Vector3).distance_to(A) - (float(l[0]) + float(l[1])) * 0.985
		if far > 0.0:
			var by := (A - (t[0] as Vector3)).normalized() * far * w
			hold.origin += by
			q.handR = W + by
			t[0] = (t[0] as Vector3) + by
		# (the game's left hand comes to its own grip on its own way, and this one the same way to this grip. Once there it is there: his arms are shorter than the game's, and it hung 3 to 12 cm beside it)
		var hand: Transform3D = _now["RightHand"]
		var still := at("LeftHand") - (FilmBoy.to_film(hand.origin - (hand.basis * (model.get("sword") as Node3D).basis.y).normalized() * BoyOffHand.GRIP_GAP) * K + shift)
		q.handL = (q.handL as Vector3).lerp((t[0] as Vector3) + still * clampf((1.0 - w) / 0.15, 0.0, 1.0), w)
		q.handL_R = _roll(q.handL_R, t[1], w)
		var c := PackedFloat32Array()
		for i in 16:
			c.append(lerpf(q.curlL[i], fists.L[i], w))
		q.curlL = c


## he blocks: the left palm lies flat behind the blade, PALM_AT from the right fist. (His arms are shorter than the game's: it hung in the air beside it)
const PALM_AT := 0.45 * K


func _press(q: Dictionary, on: float) -> void:
	var H: Dictionary = rig.hand.L
	var n := turned("LeftHand") * Vector3(0, 0, -1)
	n = hold.basis.y * (1.0 if n.dot(hold.basis.y) > 0.0 else -1.0)
	var fing := (at("LeftMiddleProximal") - at("LeftHand")).normalized()
	var R := FilmRig.hand_turn(H, "L", fing, n)
	var palm: Vector3 = (H.mcp - H.w) - H.f * 0.028 + H.n * 0.013              # (its middle, from the wrist)
	var there := hold.origin + hold.basis.z * PALM_AT - n * 0.0025 - R * palm
	var A := rig.X[rig.ix["upperarm01.L"]]
	var l: Array = rig.limb.armL
	var far := there.distance_to(A) - (float(l[0]) + float(l[1])) * 0.985
	if far > 0.0:                                                              # (out of reach: both hands come nearer, the right one leads)
		var by := (A - there).normalized() * far * on
		hold.origin += by
		q.handR = (q.handR as Vector3) + by
		there += by
	q.handL = (q.handL as Vector3).lerp(there, on)
	q.handL_R = Basis((q.handL_R as Basis).get_rotation_quaternion().slerp(R.get_rotation_quaternion(), on))


## a hand that holds a grip hardly turns on it. (Where his forearm came to lie along the blade it flew round to the other side: 83 degrees in one step)
const SLIP := 5.0                      ## rad/s
var _left := Basis()                   ## his left hand as the sword sees it; as it is made: not on the grip
var _way := Quaternion()               ## and which way round it turns to the grip and back


## from the turn a towards b. On its way to the grip his hand turns nearly half round: where that passes the half the short way is suddenly the other one, so it keeps to the one it has begun (it flew round by 42 degrees in one step)
func _roll(a: Basis, b: Basis, w: float) -> Basis:
	var by := (a.transposed() * b).get_rotation_quaternion()
	if by.dot(_way) < 0.0 if _way != Quaternion() and w < 0.999 else by.w < 0.0:
		by = -by
	_way = by
	var v := Vector3(by.x, by.y, by.z)
	if v.length() < 1e-5:
		return b if w > 0.5 else a
	return a * Basis(v.normalized(), 2.0 * atan2(v.length(), by.w) * w)


func _slip(sword: Transform3D, t: Array) -> void:
	var now := sword.basis.transposed() * (t[1] as Basis)
	if _left != Basis():
		var a := _left.get_rotation_quaternion()
		var b := now.get_rotation_quaternion()
		var by := a.angle_to(b)
		var most := SLIP * _round / ROUND
		if by > most:
			now = Basis(a.slerp(b, most / by))
			var off := (t[1] as Basis).transposed() * (sword.origin - (t[0] as Vector3))
			t[1] = sword.basis * now
			t[0] = sword.origin - (t[1] as Basis) * off
	_left = now
