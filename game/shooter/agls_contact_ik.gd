class_name AglsContactIK
extends SkeletonModifier3D
## The global IK correction layer: the last modifier on the man's skeleton,
## over every animation he plays (AGLS locomotion, cover, crouch, climbing,
## traversal, rolls, landings and the blends between them). It does not pose
## him: it reads the finished pose and makes small corrections where a hand
## or foot is in the wrong place against the world, and leaves every other
## frame exactly as the animation made it.
##
##   feet   on the ground: a sole under the sand is lifted onto it, a sole
##          hovering just above it (< 3 cm) while the foot is still is set
##          down; a foot that holds still on the ground is pinned there while
##          the clip keeps it planted (no sliding) and let go smoothly when
##          the clip lifts it. A stance change the clip makes by sliding a
##          foot along the ground (an aim stance, a turn on the spot) becomes
##          a small step: the pinned foot lifts and steps to where the clip
##          has it. With the ground layer (BoyFootPlant) on, it already sets
##          the soles on the sand; this layer still pins and steps.
##   hands  on a ledge (hanging): each palm is carried to where AGLS's hang
##          holds the mannequin's (AglsClimbing.PALM_REF: over the edge, the
##          wrist under it, the fingers on the top), depth fully, height only
##          near contact, so a hand the clip lifts to shimmy keeps its lift;
##          a hand the clip has clearly taken off the ledge is left alone.
##          The fingers rest on the top, not in it: the hand lifts until its
##          lowest fingertip clears it.
##   feet   against the wall (braced hang): a foot near the wall is set on
##          it.
##   all    a hand or foot inside a wall or block is pushed out to its
##          surface; a hand's palm too, and a hand at once (not smoothed),
##          so a clip's hand passing under a ledge never shows in the stone.
##
## Each limb is solved with analytic two-bone IK (BoyLimbIK._solve) in the
## plane of its own bend, so elbows and knees keep the animation's bend
## direction; the reach is capped short of straight (no stretching or
## locking), the hand/foot keeps its animated orientation (a planted foot
## tilts partly to the ground), and every correction is spring-smoothed and
## faded in and out, capped in size (MAX_*), so nothing snaps or jitters.

const ANKLE := 0.085           # ankle above the sole (bind pose)
const TIP_CLEAR := 0.007       # a fingertip's bone line over a ledge top (the pad)
const PALM_R := 0.012          # half the hand's thickness at the knuckles
const AIR_CLEAR := 0.02        # a foot a roll's clip has in the air: its sole at least this far up
const CONTACT_ON := 0.03       # sole within this of the ground: in contact
const CONTACT_OFF := 0.06
const PIN_SPEED := 0.6         # m/s: a foot slower than this holds still
const UNPIN_DIST := 0.12       # a pinned foot the clip carries this far steps
const STEP_TIME := 0.24        # s: a pinned foot steps to where the clip has it
const STEP_LIFT := 0.06        # m: how high that step lifts
const MAX_FOOT := 0.14
const MAX_HAND := 0.38
const REACH := 0.985           # of the limb's full length
const HALF := 0.07             # smoothing half-life (s)
const FADE := 0.2              # weight fade time (s)

## Set by the owner every frame.
var feet_on := true            # false while the ground layer has the feet
var ledge := {}                # hanging: {"point", "into", "along"} in world
var braced := false
## AGLS's crawl IK layer's alpha: this layer stands down under it.
var crawl_weight := 0.0
## AGLS's climbing feet (AglsClimbFeetIK) weight: the feet stand down to it.
var climb_feet_weight := 0.0
## A roll: each foot's contact in AGLS's clip, from its FootSpeed curve as
## AGLS's FootPlacement reads it (AglsMan._roll_feet): [left, right], 1
## planted, 0 in the air, -1 not known (this layer's own rule then).
var clip_feet := [-1.0, -1.0]
var forward := Vector3.FORWARD # the body's facing (world): a straight limb's bend side
var exclude: Array[RID] = []

var debug := {}
var _body_prev := Vector3.INF
var _body_speed := 0.0
var _limbs: Array[Dictionary] = []
var _ready_ids := false


func _limb(name: String, root: String, mid: String, end: String, foot: bool) -> Dictionary:
	return {"name": name, "bones": [root, mid, end], "ids": [], "foot": foot, "w": 0.0,
		"off": Vector3.ZERO, "off_v": Vector3.ZERO, "pin": Vector3.INF, "prev": Vector3.INF, "tilt": Quaternion.IDENTITY,
		"step_t": -1.0, "step_from": Vector3.ZERO}


func _init() -> void:
	_limbs = [_limb("lf", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", true),
		_limb("rf", "RightUpperLeg", "RightLowerLeg", "RightFoot", true),
		_limb("lh", "LeftUpperArm", "LeftLowerArm", "LeftHand", false),
		_limb("rh", "RightUpperArm", "RightLowerArm", "RightHand", false)]
	# a hand's palm: between its middle and ring knuckles; its fingertips
	# from the last two bones of each finger
	for i in [2, 3]:
		var s := "Left" if i == 2 else "Right"
		_limbs[i]["knuckles"] = [s + "MiddleProximal", s + "RingProximal"]
		_limbs[i]["fingers"] = []
		for f in ["Index", "Middle", "Ring", "Little"]:
			(_limbs[i]["fingers"] as Array).append_array([s + f + "Intermediate", s + f + "Distal"])


var _cache := AglsPassCache.new()


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if dt <= 0.0:   # a re-evaluation inside the frame: the frame's result again
		_cache.replay(sk)
		return
	_cache.clear()
	_pass(sk, dt)
	var touched := []
	for l in _limbs:
		touched += l["ids"] as Array
	_cache.record(sk, touched)


func _pass(sk: Skeleton3D, dt: float) -> void:
	if not _ready_ids:
		for l in _limbs:
			l["ids"] = (l["bones"] as Array).map(func(b): return sk.find_bone(b))
			if l.has("knuckles"):
				l["kids"] = (l["knuckles"] as Array).map(func(b): return sk.find_bone(b))
				l["fids"] = (l["fingers"] as Array).map(func(b): return sk.find_bone(b))
		_ready_ids = true
	var space := sk.get_world_3d().direct_space_state
	var o := sk.global_position
	if _body_prev != Vector3.INF:
		_body_speed = lerpf(_body_speed, Vector2(o.x - _body_prev.x, o.z - _body_prev.z).length() / dt, 0.3)
	_body_prev = o
	var to_sk := sk.global_transform.affine_inverse()
	for l in _limbs:
		var ids: Array = l["ids"]
		if ids.has(-1):
			continue
		var end_g := sk.global_transform * sk.get_bone_global_pose(ids[2])
		var p: Vector3 = end_g.origin
		var want := Vector3.ZERO     # world offset wanted for the end
		var on := false
		var ground_n := Vector3.UP
		var palm := Vector3.INF
		var quick := false
		if l["foot"]:
			var r := _foot(l, p, space, dt)
			want = r[0]
			on = r[1]
			ground_n = r[2]
			quick = r[3]
		elif not (l["kids"] as Array).has(-1):
			palm = Vector3.ZERO
			for k in l["kids"]:
				palm += (sk.global_transform * sk.get_bone_global_pose(k)).origin * 0.5
			var tips := []
			var fids: Array = l["fids"]
			if not fids.has(-1):
				for j in range(0, fids.size(), 2):
					var a := (sk.global_transform * sk.get_bone_global_pose(fids[j])).origin
					var b := (sk.global_transform * sk.get_bone_global_pose(fids[j + 1])).origin
					tips.append(b + (b - a) * 0.8)   # the tip: about the middle bone's length on
			var r := _hand(palm, tips)
			want = r[0]
			on = r[1]
		# out of any wall, whatever else applies
		var push := _push_out(p + want, 0.035 if l["foot"] else 0.03, space)
		if push != Vector3.ZERO:
			want += push
			on = true
		if palm != Vector3.INF:
			# the palm too: a hand the clip lowers past the edge stays out of
			# the face
			var pp := _push_out(palm + want, PALM_R, space)
			if pp != Vector3.ZERO:
				want += pp
				on = true
		want = want.limit_length(MAX_FOOT if l["foot"] else MAX_HAND)
		# spring-smoothed offset, faded weight
		# out of a solid at once (a limb in a wall reads at a glance); the
		# rest smoothed and faded
		quick = quick or push != Vector3.ZERO
		var k := 1.0 - exp(-0.6931 * dt / (HALF * 0.35 if quick else HALF))
		l["off"] = (l["off"] as Vector3).lerp(want if on else l["off"], k)
		l["w"] = move_toward(float(l["w"]), 1.0 if on else 0.0, dt / (FADE * 0.35 if quick else FADE))
		var w := smoothstep(0.0, 1.0, float(l["w"])) * (1.0 - clampf(crawl_weight, 0.0, 1.0))
		if l["foot"]:
			w *= 1.0 - clampf(climb_feet_weight, 0.0, 1.0)
		debug[l["name"]] = [w, (l["off"] as Vector3).length()]
		var target: Vector3 = p + (l["off"] as Vector3) * w
		# a hand: what the smoothing and the fade leave in a wall comes out at
		# once (a shimmy's hand passing under the edge showed in the stone for
		# a few frames)
		var hard := Vector3.ZERO
		if palm != Vector3.INF and crawl_weight < 1.0:
			hard = _push_out(target, 0.03, space)
			hard += _push_out(palm + target + hard - p, PALM_R, space)
			hard *= 1.0 - clampf(crawl_weight, 0.0, 1.0)
		if w <= 0.001 and hard == Vector3.ZERO:
			if not on:
				l["off"] = Vector3.ZERO
			continue
		target += hard
		var basis_keep := end_g.basis
		if l["foot"] and ground_n != Vector3.UP:
			# a planted foot tilts half way to the slope it stands on
			var q := Quaternion(Vector3.UP, ground_n.normalized()).slerp(Quaternion.IDENTITY, 0.5)
			basis_keep = Basis(q.slerp(Quaternion.IDENTITY, 1.0 - w)) * basis_keep
		_reach(sk, ids, to_sk * target, (to_sk.basis * forward) * (1.0 if l["foot"] else -1.0))
		_keep_orientation(sk, ids[2], to_sk.basis * basis_keep)


## Feet: [world offset, correcting?, ground normal, quick (unsmoothed)?].
func _foot(l: Dictionary, p: Vector3, space: PhysicsDirectSpaceState3D, dt: float) -> Array:
	var prev: Vector3 = l["prev"]
	var speed := 0.0 if prev == Vector3.INF else Vector2(p.x - prev.x, p.z - prev.z).length() / dt
	l["prev"] = p
	var off := Vector3.ZERO
	var on := false
	var n := Vector3.UP
	if ledge.is_empty():
		var hit := _ray(space, p + Vector3.UP * 0.25, p + Vector3.DOWN * 0.2)
		if not hit.is_empty():
			var gy: float = (hit["position"] as Vector3).y
			var sole := p.y - ANKLE - gy
			n = hit["normal"]
			var cf: float = clip_feet[0 if l["name"] == "lf" else 1]
			if cf >= 0.0:
				# a roll: the foot's contact is the clip's own (AGLS's FootSpeed
				# plant rule). The blend into the roll brings the push-off foot
				# down early, before the clip plants it, and it skated there.
				l["clipped"] = true
				l["step_t"] = -1.0
				if cf < 0.5:
					# in the air in AGLS's clip: off the ground, not held
					l["pin"] = Vector3.INF
					if sole < AIR_CLEAR:
						off.y = AIR_CLEAR - sole
						on = true
				else:
					# planted in AGLS's clip: held where it came down (any heel
					# lift is the clip's), never under the ground
					if l["pin"] == Vector3.INF:
						l["pin"] = Vector3(p.x, 0.0, p.z)
					var pin: Vector3 = l["pin"]
					off.x = pin.x - p.x
					off.z = pin.z - p.z
					off.y = maxf(-sole, 0.0)
					on = true
				return [off, on, n, true]
			if l.get("clipped", false):
				# out of a roll: its holds end with it
				l["clipped"] = false
				l["pin"] = Vector3.INF
			var pinned: bool = l["pin"] != Vector3.INF
			var contact := sole < (CONTACT_OFF if pinned else CONTACT_ON)
			if feet_on:
				if sole < 0.0:
					off.y = -sole                     # out of the ground
					on = true
				elif contact and speed < PIN_SPEED:
					off.y = -sole                     # set down
					on = true
			var step_t: float = l["step_t"]
			if step_t >= 0.0:
				# stepping from the old pin to where the clip has the foot now
				step_t += dt
				var u := clampf(step_t / STEP_TIME, 0.0, 1.0)
				var from: Vector3 = l["step_from"]
				var at := from.lerp(Vector3(p.x, 0.0, p.z), smoothstep(0.0, 1.0, u))
				off.x = at.x - p.x
				off.z = at.z - p.z
				off.y = maxf(off.y, 0.0) + sin(u * PI) * STEP_LIFT
				on = true
				l["step_t"] = step_t if u < 1.0 else -1.0
				l["pin"] = Vector3(p.x, 0.0, p.z) if u >= 1.0 and contact else Vector3.INF
			elif contact and (pinned or speed < PIN_SPEED):
				# pin a still foot in contact (no sliding)
				if not pinned:
					l["pin"] = Vector3(p.x, 0.0, p.z)
				var pin: Vector3 = l["pin"]
				var drift := Vector2(pin.x - p.x, pin.z - p.z)
				if drift.length() > UNPIN_DIST:
					l["step_t"] = 0.0
					l["step_from"] = pin
					l["pin"] = Vector3.INF
				off.x = drift.x
				off.z = drift.y
				on = true
			else:
				l["pin"] = Vector3.INF
		else:
			l["pin"] = Vector3.INF
			l["step_t"] = -1.0
	else:
		l["pin"] = Vector3.INF
		l["step_t"] = -1.0
	if braced and not ledge.is_empty():
		# a foot near the wall goes onto it
		var into: Vector3 = ledge["into"]
		var hit := _ray(space, p - into * 0.25, p + into * 0.12)
		if not hit.is_empty():
			var gap: float = ((hit["position"] as Vector3) - p).dot(into) - 0.06
			# eased by distance (no on/off edge as the clip swings the foot)
			var wf := smoothstep(0.16, 0.06, absf(gap))
			if wf > 0.0:
				off += into * gap * wf
				on = true
	return [off, on, n, false]


## Hands on the ledge while hanging, from the hand's palm point and its
## fingertips: [world offset, correcting?]. The hand moves as a whole (its
## orientation is kept).
func _hand(p: Vector3, tips: Array) -> Array:
	if ledge.is_empty():
		return [Vector3.ZERO, false]
	var into: Vector3 = ledge["into"]
	var along: Vector3 = ledge["along"]
	var e: Vector3 = ledge["point"]
	var edge := e + along * along.dot(p - e)
	var ref: Vector2 = AglsClimbing.PALM_REF[not braced]
	var grip := edge + into * ref.y + Vector3.UP * ref.x
	var d := grip - p
	# the fingers on the top, not in it (AGLS's own hang leaves the
	# mannequin's fingertips about 2 cm in): lift to the lowest one over it
	var lift := 0.0
	for t in tips:
		var q: Vector3 = (t as Vector3) + d
		if (q - e).dot(into) > 0.0:
			lift = maxf(lift, e.y + TIP_CLEAR - q.y)
	d.y += clampf(lift, 0.0, 0.03)
	var dy := absf(d.y)
	# a hand the clip takes well off the ledge is left alone (eased, so the
	# reach out and back has no edge)
	var keep := smoothstep(0.26, 0.16, dy) * smoothstep(MAX_HAND + 0.08, MAX_HAND - 0.05, d.length())
	if keep <= 0.0:
		return [Vector3.ZERO, false]
	# depth always (the hand belongs at the edge), height only near contact
	var off := (into * d.dot(into) + Vector3.UP * d.y * smoothstep(0.12, 0.04, dy)) * keep
	return [off, true]


func _reach(sk: Skeleton3D, ids: Array, t: Vector3, bend_side: Vector3) -> void:
	var r := sk.get_bone_global_pose(ids[0]).origin
	var m := sk.get_bone_global_pose(ids[1]).origin
	var e := sk.get_bone_global_pose(ids[2]).origin
	var full := r.distance_to(m) + m.distance_to(e)
	var to := t - r
	if to.length() > full * REACH:
		t = r + to.normalized() * full * REACH
	# the pole: the joint's own bend (keeps the animation's knee/elbow line);
	# a straight limb bends the natural way (knees forward, elbows back)
	var bend := m - (r + e) * 0.5
	if bend.length() < 0.01:
		bend = bend_side
	BoyLimbIK._solve(sk, ids[0], ids[1], ids[2], t, m + bend.normalized() * 0.3)


func _keep_orientation(sk: Skeleton3D, i: int, want: Basis) -> void:
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i, (pg.inverse() * want.get_rotation_quaternion()).normalized())


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = exclude
	return space.intersect_ray(q)


## The way out of any solid the point is in (to its surface plus a margin).
func _push_out(p: Vector3, r: float, space: PhysicsDirectSpaceState3D) -> Vector3:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.exclude = exclude
	var info := space.get_rest_info(q)
	if info.is_empty():
		return Vector3.ZERO
	var n: Vector3 = info["normal"]
	var depth := r - n.dot(p - (info["point"] as Vector3))
	return n * maxf(depth, 0.0) if depth > 0.004 else Vector3.ZERO
