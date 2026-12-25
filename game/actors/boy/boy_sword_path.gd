class_name BoySwordPath
extends SkeletonModifier3D
## The takouba is carried round him, never through him, and it is drawn from
## his back and put back there by his own hand.
##
## Every change of clip is inertialized joint by joint (BoyInertia). For a
## body that is right, but the blade is 1.3 m long and changes place entirely:
## trailing low behind him on the run, up in front of his chest on guard, over
## his shoulder to strike. Blended in joint space the blade takes the shortest
## turn of each joint, which is down through his own legs and the sand
## (measured: 10 cm inside the thigh, the tip .86 m under ground).
##
## So a change that turns the blade by more than FROM (or carries the hand farther
## than FAR) is made in the hand's space instead. With C the chest's frame, S0 the sword as it was last shown
## and S1(t) the sword as the new clip holds it (both seen from C), the blade
## d and the grip p go by way of a third pose (dv, pv):
##   d(u) = |(1-u)^2 d0 + 3u(1-u) dv + u^2 d1|,   p(u) = (1-u)^2 p0 + 2u(1-u) pv + u^2 p1
## with u eased over the change's time. The roll about the blade is carried
## along that path without turning (parallel transport) from both ends, and
## the difference rho between the two is taken up on the way:
##   q(u) = R(d, rho u^2(3-2u)) qa(u)
## which has no jump anywhere (slerps of slerps flipped over half way when the
## blade had to go from behind his right side to over his left shoulder:
## 112 degrees in one tick).
## The third pose is halfway between the two, or one of WAYS (out to his
## right, up before him, over his head, behind over the shoulder): whichever
## goes the least way round while it keeps clear of his trunk, his legs and
## the ground. It is chosen once, when the change begins, for the place the
## clip will have the sword at when the change is over (`_ahead`).
## The arm is solved to it (two bones). Its elbow goes round the line from
## shoulder to hand, from where it was to where the clip has it, in the same
## way as the roll: carried along with that line without turning, and the
## angle psi that is left between the two taken up on the way (a direction
## blended straight across came close to the line and the arm turned over:
## 68 degrees in one tick). The motion the sword had is kept and fades (tau
## .06 s), as in the inertializer. At u = 1 the pose is the clip's own.
##
## To a blow (`straight`) it goes to the place where it hangs before the cut
## and stays there until the recording is there too: the recordings swing it
## round once more on the way, as fast as the cut itself.
##
## Drawing: his hand goes up to the grip at his shoulder (REACH), closes on it
## and the blade comes out behind him and over the shoulder into whatever he
## is doing; putting it away is the same way back, then the hand comes down.

enum Phase { AWAY, REACH, HELD, HOME, DOWN }

const FROM := deg_to_rad(62.0)
## ... or one that carries his hand this far (m): out of a held heavy blow into
## a jump the blade turned by 60 degrees only, and went 4 cm into his head.
const FAR := 0.40
const TAU_V := 0.06
## The blade beyond the hand (m).
const LONG := 1.25
## Half way (chest's frame: +X his left, +Y up, +Z ahead): where the blade
## points, where the hand is from the right shoulder, and to which side of
## the line from shoulder to hand the elbow stands (never along that line:
## the arm would turn over).
const WAYS := [
	[Vector3(-0.93, 0.18, -0.22), Vector3(-0.27, -0.22, 0.10), Vector3(-0.35, -0.65, -0.65)],
	[Vector3(-0.10, 0.50, 0.86), Vector3(0.08, -0.15, 0.36), Vector3(-0.80, -0.60, 0.0)],
	[Vector3(-0.05, 0.97, -0.20), Vector3(0.02, 0.26, 0.16), Vector3(-0.75, -0.20, 0.60)],
	[Vector3(-0.32, 0.42, -0.85), Vector3(-0.24, 0.32, 0.06), Vector3(-0.35, -0.20, 0.90)]]
const BACK_WAY := 3
## ... or, where that spares him a good part of the turn (OVER_FOR), over his
## head with the blade hanging behind him, and the sword goes on round as the
## last cut sent it: seen from him upright, not from his chest (x left, y up,
## z ahead). From the second cut into the third it had no other way than right
## round in front of him, 300 degrees, its tip as fast as in the cut (30 m/s).
const OVER := 4
const OVER_WAY := [Vector3(0, 0.71, -0.71), Vector3(0.35, 0.62, 0.0), Vector3(-0.68, 0.46, 0.57)]
const OVER_FOR := 0.6
## His elbow with the hand at the grip on his back: up and forward.
const BACK_ELBOW := Vector3(-0.45, 0.60, 0.65)
const DOWN_TIME := 0.24
const ARM: Array[String] = ["RightUpperArm", "RightLowerArm", "RightHand"]
const CHAIN: Array[String] = ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]
const BODY: Array[String] = ["Head", "Hips", "LeftLowerLeg", "LeftFoot", "RightLowerLeg", "RightFoot"]
## His body for the clearance: from, to, how thick (m).
const LINES := [[0, 1, 0.115], [1, 2, 0.07], [2, 3, 0.05], [1, 4, 0.07], [4, 5, 0.05]]

var hand_mount := Transform3D.IDENTITY
var inertia: BoyInertia
var model: Node3D
var phase := Phase.AWAY
## Where he is on the way, 0..1; 1 = no change under way (tests, the camera).
var u := 1.0
## Which way this change goes (-1 straight; tests).
var way := -1
var _t := -1.0
var _len := 0.3
var _pend := 0.0
var _waits := 0.0                           # so long of it he first keeps the sword where it is (s)
var _force := -2
var _ids := []
var _chest := -1
var _body: PackedInt32Array = []
var _home := Transform3D.IDENTITY           # the sword on his back (chest's frame)
var _k := 0.0
var _reach_len := 0.13
var _shown := Transform3D.IDENTITY
var _elbow := Vector3.ZERO
var _has := false
var _cut := false
var _w := Vector3.ZERO
var _v := Vector3.ZERO
var _p0 := Vector3.ZERO
var _q0 := Quaternion.IDENTITY
var _e0 := Vector3.ZERO
var _w0 := Vector3.ZERO
var _v0 := Vector3.ZERO
var _held := [Quaternion.IDENTITY, 0.0]     # (see along)
var _dv := Vector3.UP                       # the third pose: blade, hand from the shoulder, elbow
var _pv := Vector3.ZERO
var _ev := Vector3.ZERO
var _en := Vector3.ZERO                     # his elbow, carried along; the line it stands off; psi
var _line := Vector3.ZERO
var _psi := 0.0
var _clip: Animation                        # what comes next, and where in it the change ends
var _clip_at := 0.0
var _straight := false
var _strikes := false
var _flat := false
var _out := false                           # (... and he has it there)
var _goal := Transform3D.IDENTITY           # ... and the sword and his elbow there (chest's frame)
var _goal_e := Vector3.ZERO


## The clip has changed; the sword may take `seconds` to come over, and then
## `clip` will be at `at` seconds. `strikes` = into a blow (it may go OVER).
## `waits`: so long he keeps it where it is first (it counts in `seconds`).
## `flat`: he rolls. The sword goes out to his right as he stands and stays there,
## flat, until the next clip: he turns over beside it. (The recording takes it
## across his chest, which goes right round in that time: the blade whirled round
## him, its point at 30 m/s, twice as fast as in a cut.)
func change(seconds: float, clip: Animation = null, at: float = 0.0, straight: bool = false, strikes: bool = false, waits: float = 0.0, flat: bool = false) -> void:
	_strikes = strikes
	_waits = waits
	_clip = clip
	_clip_at = at
	_straight = straight and clip != null
	_flat = flat and clip != null
	if phase == Phase.REACH:
		if seconds < 0.27:                     # he strikes: no time to lose
			_reach_len = minf(_reach_len, 0.07)
		_pend = maxf(seconds - _reach_len, 0.12)
	elif phase == Phase.HELD:
		_pend = seconds


## His hand goes to the grip on his back and brings the sword into the clip.
func draw(home: Transform3D) -> void:
	if phase == Phase.HOME:                    # he was putting it away: back into the fight
		phase = Phase.HELD
		_pend = 0.28
		return
	_home = home
	_k = _k if phase == Phase.DOWN else 0.0
	_reach_len = 0.13
	_pend = 0.32
	_has = false
	_t = -1.0
	phase = Phase.REACH


## The sword goes back over his shoulder.
func put_back(home: Transform3D) -> void:
	if phase == Phase.REACH:
		phase = Phase.DOWN
		return
	if phase != Phase.HELD:
		return
	_home = home
	_pend = 0.42
	phase = Phase.HOME


## The sword has been put there by someone else (thrown, caught, a reel). With
## `cut` the arm is in the next clip at once: it was just handed to him.
func forget(held: bool = true, cut: bool = false) -> void:
	_has = false
	_cut = cut
	_pend = 0.0
	_t = -1.0
	u = 1.0
	_flat = false
	_out = false
	phase = Phase.HELD if held else Phase.AWAY


## Whether the sword is in his hand (else it hangs on his back).
func has_it() -> bool:
	return phase == Phase.HELD or phase == Phase.HOME


static func toward(q: Quaternion, blade: Vector3) -> Quaternion:
	var b := (q * Vector3.UP).normalized()
	if b.dot(blade) < -0.9995:
		return q
	return (Quaternion(b, blade) * q).normalized()


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or dt <= 1e-6 or model == null:
		return
	if _ids.is_empty():
		for n in ARM:
			_ids.append(sk.find_bone(n))
		_chest = sk.find_bone("UpperChest")
		for n in BODY:
			_body.append(sk.find_bone(n))
	if model.get("loose") or phase == Phase.AWAY:
		forget(phase != Phase.AWAY)
		_empty_arm(sk, dt)
		_note_elbow(sk, sk.get_bone_global_pose(_chest).orthonormalized().affine_inverse())
		return
	_free = -1.0
	var chest := sk.get_bone_global_pose(_chest).orthonormalized()
	var inv := chest.affine_inverse()
	if phase == Phase.REACH:
		_k += dt / _reach_len
		if _k < 1.0:
			u = 0.0
			_to_grip(sk, chest, inv, smoothstep(0.0, 1.0, _k), dt)
			return
		phase = Phase.HELD
		_shown = _grip(sk, inv)
		_v = Vector3.ZERO
		_w = Vector3.ZERO
		_has = true
		_force = BACK_WAY
	elif phase == Phase.DOWN:
		# (his hand may be down before his elbow has swung round: that is let go
		# only when it is there, too, or it jumped the last 20 cm)
		_k = maxf(_k - dt / DOWN_TIME, 0.0)
		if _to_grip(sk, chest, inv, smoothstep(0.0, 1.0, _k), dt) and _k == 0.0:
			phase = Phase.AWAY
		return
	if _pend > 0.0:
		if _cut:                               # there is nowhere it comes from
			_clip_arm(sk)
			_drop_arm()
		elif _has:
			_begin(sk, chest, inv)
		_cut = false
		_pend = 0.0
	if _t >= 0.0:
		_t += dt
		var s := clampf((_t - _waits) / maxf(_len - _waits, 0.05), 0.0, 1.0)
		u = s * s * (3.0 - 2.0 * s)
		if _flat:
			_t = minf(_t, _len)                    # (there he keeps it until the next clip)
			_carry_out(sk, chest, inv)
		elif s >= 1.0:
			_t = -1.0
			if phase == Phase.HOME:
				phase = Phase.DOWN
				_k = 1.0
				u = 0.0
				_to_grip(sk, chest, inv, 1.0, dt)
				return
		else:
			_carry(sk, chest, inv)
	if _has:
		_swing_round(sk, chest, inv, dt)
	var hand := inv * sk.get_bone_global_pose(_ids[2]).orthonormalized()
	var now := hand * hand_mount
	if _has:
		_v = (now.origin - _shown.origin) / dt
		_w = BoyInertia.to_scaled_axis(now.basis.get_rotation_quaternion() * _shown.basis.get_rotation_quaternion().inverse()) / dt
	_shown = now
	_note_elbow(sk, inv)
	_has = true
	for k in 3:
		_arm[k] = sk.get_bone_pose_rotation(_ids[k])
	_free = 0.0


## His elbow swings round to its new side, it does not flip (rad/s). (Where his
## hand passes close by the shoulder it went round and back again, 24 cm in one
## tick.)
const SWIVEL := 15.0


func _swing_round(sk: Skeleton3D, chest: Transform3D, inv: Transform3D, dt: float) -> bool:      # (whether it is there)
	var a := inv * sk.get_bone_global_pose(_ids[0]).origin
	var h := inv * sk.get_bone_global_pose(_ids[2]).origin
	var d := (h - a).normalized()
	var was := _elbow - d * _elbow.dot(d)
	if was.length() < 0.05:
		return true
	was = was.normalized()
	var by := was.signed_angle_to(_bend(a, inv * sk.get_bone_global_pose(_ids[1]).origin, h), d)
	if absf(by) <= SWIVEL * dt:
		return true
	var turned := sk.get_bone_global_pose(_ids[2]).basis.get_rotation_quaternion()
	BoyLimbIK._solve(sk, _ids[0], _ids[1], _ids[2], chest * h, chest * (a + was.rotated(d, signf(by) * SWIVEL * dt) * 0.4))
	sk.set_bone_pose_rotation(_ids[2], (sk.get_bone_global_pose(_ids[1]).basis.get_rotation_quaternion().inverse() * turned).normalized())
	return false


func _note_elbow(sk: Skeleton3D, inv: Transform3D) -> void:
	_elbow = _bend(inv * sk.get_bone_global_pose(_ids[0]).origin, inv * sk.get_bone_global_pose(_ids[1]).origin, inv * sk.get_bone_global_pose(_ids[2]).origin)


## He has let go of it: his arm goes over to where the clip has it in FREE s
## (it was there in one tick, 25 cm from where his hand threw the sword).
const FREE := 0.16
var _free := -1.0                           # since he let go (s); -1 there is nothing to take over
var _arm: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY]


func _empty_arm(sk: Skeleton3D, dt: float) -> void:
	if _free < 0.0:
		return
	for k in 3:
		var clip := sk.get_bone_pose_rotation(_ids[k])
		if _free == 0.0:
			_arm[k] = (_arm[k] * clip.inverse()).normalized()
		sk.set_bone_pose_rotation(_ids[k], (Quaternion.IDENTITY.slerp(_arm[k], 1.0 - smoothstep(0.0, FREE, _free + dt)) * clip).normalized())
	_free += dt
	if _free >= FREE:
		_free = -1.0


## Which way the elbow stands off the line from shoulder to hand.
static func _bend(a: Vector3, e: Vector3, h: Vector3) -> Vector3:
	var d := (h - a).normalized()
	var o := (e - a) - d * (e - a).dot(d)
	return o.normalized() if o.length() > 0.004 else Vector3(-0.5, -0.8, -0.3).normalized()


## The arm as the clip alone has it.
func _clip_arm(sk: Skeleton3D) -> void:
	if inertia == null:
		return
	for k in 3:
		sk.set_bone_pose_rotation(_ids[k], inertia.clip_pose(_ids[k]))


func _drop_arm() -> void:
	if inertia:
		inertia.drop(_ids)


## The sword on his back as his hand can hold it: the takouba is the same
## turned half round, so of the two the one that bends the wrist less.
func _grip(sk: Skeleton3D, inv: Transform3D) -> Transform3D:
	var a := inv * sk.get_bone_global_pose(_ids[0]).origin
	var best := _home
	var least := INF
	for k in 2:
		var s := _home * Transform3D(Basis(Vector3.UP, PI * k), Vector3.ZERO)
		var h := s * hand_mount.affine_inverse()
		var fore := (h.origin - (a + BACK_ELBOW.normalized() * 0.2)).normalized()
		var bent := fore.angle_to(h.basis.y.normalized())
		if bent < least:
			least = bent
			best = s
	return best


## The hand `k` of the way from where the clip has it to the grip on his back.
## (Returns whether his elbow keeps up with it.)
func _to_grip(sk: Skeleton3D, chest: Transform3D, inv: Transform3D, k: float, dt: float) -> bool:
	var a := inv * sk.get_bone_global_pose(_ids[0]).origin
	var hc := inv * sk.get_bone_global_pose(_ids[2]).orthonormalized()
	var e1 := _bend(a, inv * sk.get_bone_global_pose(_ids[1]).origin, hc.origin)
	var g := _grip(sk, inv) * hand_mount.affine_inverse()
	var p := hc.origin.lerp(g.origin, k) + Vector3(-0.17, 0.02, 0.06) * sin(PI * k)
	var q := hc.basis.get_rotation_quaternion().slerp(g.basis.get_rotation_quaternion(), k)
	_solve(sk, chest, a, Transform3D(Basis(q), p), e1.lerp(BACK_ELBOW, k))
	var there := _swing_round(sk, chest, inv, dt)
	_note_elbow(sk, inv)
	return there


## `gives`: how far his hand may leave its place for that. At the two ends of a
## way it stands where the clips have it: in the block that is .19 m from his
## shoulder, and every time he let the blade down his hand first sprang aside
## by 8 cm.
func _solve(sk: Skeleton3D, chest: Transform3D, a: Vector3, hand: Transform3D, elbow: Vector3, gives := 1.0) -> void:
	# (close by the shoulder joint the arm would turn over at once: his hand
	# goes round it)
	var off := hand.origin - a
	var near := (1.0 - smoothstep(0.10, 0.24, off.length())) * gives
	hand.origin += (Vector3(-0.8, 0.1, 0.5) * 0.20 - off * 0.3) * near
	var e := elbow if elbow.length() > 0.05 else Vector3(-0.6, -0.7, -0.3)
	BoyLimbIK._solve(sk, _ids[0], _ids[1], _ids[2], chest * hand.origin, chest * (a.lerp(hand.origin, 0.5) + e.normalized()))
	var pg := sk.get_bone_global_pose(_ids[1]).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_ids[2], (pg.inverse() * (chest.basis * hand.basis).get_rotation_quaternion()).normalized())


## The sword as `clip` holds it at time `t`, in the chest's frame.
func _ahead(sk: Skeleton3D, clip: Animation, t: float) -> Transform3D:
	var x := Transform3D.IDENTITY
	var joints: Array[Vector3] = []
	for n in CHAIN:
		var rest := sk.get_bone_rest(sk.find_bone(n))
		var k := clip.find_track(NodePath("%GeneralSkeleton:" + n), Animation.TYPE_ROTATION_3D)
		x = x * Transform3D(Basis(clip.rotation_track_interpolate(k, t)) if k >= 0 else rest.basis, rest.origin)
		joints.append(x.origin)
	_goal_e = _bend(joints[1], joints[2], joints[3])
	return x.orthonormalized() * hand_mount


## Out at his right for a roll, seen from him upright (+X his left, +Y up, +Z
## ahead): the hand from the shoulder, never nearer to the ground than OUT_LOW,
## the blade flat and a little back, his elbow down and behind. The hand turns
## about the blade as his forearm comes to it.
const OUT_HAND := Vector3(-0.24, -0.27, 0.04)
const OUT_LOW := 0.12
const OUT_BLADE := Vector3(-0.90, -0.12, -0.42)
const OUT_ELBOW := Vector3(-0.25, -0.55, -0.80)


func _out_at(sk: Skeleton3D) -> Transform3D:
	var a := sk.get_bone_global_pose(_ids[0]).origin
	var ground := (sk.global_transform.affine_inverse() * model.global_position).y
	var h := a + OUT_HAND
	h.y = maxf(h.y, ground + OUT_LOW)
	var d := OUT_BLADE.normalized()
	d.y = maxf(d.y, -(h.y - ground - 0.05) / LONG)
	d = d.normalized()
	var q := toward(Quaternion.IDENTITY, d)
	var fore := (h - (a.lerp(h, 0.5) + OUT_ELBOW.normalized() * 0.16)).normalized()
	var along_hand := Basis(q) * hand_mount.basis.inverse().y
	var u1 := along_hand - d * along_hand.dot(d)
	var u2 := fore - d * fore.dot(d)
	if u1.length() > 0.02 and u2.length() > 0.02:
		q = (Quaternion(d, u1.normalized().signed_angle_to(u2.normalized(), d)) * q).normalized()
	var s := Transform3D(Basis(q), h)
	# (h is where his hand is: the sword sits in it by its mount)
	return Transform3D(s.basis, h + (s.basis * hand_mount.basis.inverse()) * hand_mount.origin)


## The same for others.
func in_clip(sk: Skeleton3D, clip: Animation, t: float) -> Transform3D:
	var e := _goal_e
	var x := _ahead(sk, clip, t)
	_goal_e = e
	return x


func _begin(sk: Skeleton3D, chest: Transform3D, inv: Transform3D) -> void:
	var keep := [sk.get_bone_pose_rotation(_ids[0]), sk.get_bone_pose_rotation(_ids[1]), sk.get_bone_pose_rotation(_ids[2])]
	_clip_arm(sk)
	var a := inv * sk.get_bone_global_pose(_ids[0]).origin
	var to := _grip(sk, inv) if phase == Phase.HOME else inv * sk.get_bone_global_pose(_ids[2]).orthonormalized() * hand_mount
	var turn := (_shown.basis.y.normalized()).angle_to(to.basis.y.normalized())
	if phase == Phase.HOME:
		_straight = false
	elif _straight:
		_goal = _ahead(sk, _clip, clampf(_clip_at, 0.0, _clip.length))
	if turn < FROM and _shown.origin.distance_to(to.origin) < FAR and phase != Phase.HOME and _force < 0 and _t < 0.0 and not _straight and not _flat and not _out:
		for k in 3:                            # the inertializer does the small ones
			sk.set_bone_pose_rotation(_ids[k], keep[k])
		return
	_len = maxf(_pend, 0.08 if _straight else 0.12)
	_drop_arm()
	_p0 = _shown.origin
	_q0 = _shown.basis.get_rotation_quaternion()
	_e0 = _elbow
	_w0 = _w.limit_length(14.0)
	_v0 = _v.limit_length(4.0)
	_held = [_q0, 0.0]
	_line = Vector3.ZERO
	_t = 0.0
	if _force >= 0 or phase == Phase.HOME:
		_flat = false
	_out = _flat
	if _force >= 0 or phase == Phase.HOME:
		_force = -2
		_take_way(BACK_WAY)
		return
	if _clip:
		var t := fposmod(_clip_at, _clip.length) if _clip.loop_mode != Animation.LOOP_NONE else clampf(_clip_at, 0.0, _clip.length)
		to = _ahead(sk, _clip, t)
		if _flat:
			to = inv * _out_at(sk)
	# which way is free, and the shortest of those
	var at: Array[Vector3] = []
	for b in _body:
		at.append(inv * sk.get_bone_global_pose(b).origin)
	var up := (sk.global_basis.orthonormalized() * chest.basis).inverse() * Vector3.UP
	var floor_ := (inv * (sk.global_transform.affine_inverse() * model.global_position)).dot(up)
	var d0 := _shown.basis.y.normalized()
	var d1 := to.basis.y.normalized()
	var best := -1
	var least := INF
	if d0.angle_to(d1) < deg_to_rad(150.0):
		_dv = (d0 + d1).normalized()
		_pv = (_p0 + to.origin) * 0.5 - a
		_ev = (_e0 + _bend(a, inv * sk.get_bone_global_pose(_ids[1]).origin, inv * sk.get_bone_global_pose(_ids[2]).origin)).normalized()
		least = _cost(_p0, d0, a + _pv, _dv, to.origin, d1, at, up, floor_)
	for k in WAYS.size():
		var c := _cost(_p0, d0, a + (WAYS[k][1] as Vector3), (WAYS[k][0] as Vector3).normalized(), to.origin, d1, at, up, floor_)
		if c < least:
			least = c
			best = k
	var upright := (sk.global_basis.orthonormalized() * chest.basis).inverse() * sk.global_basis.orthonormalized()
	if _strikes and _cost(_p0, d0, a + upright * (OVER_WAY[1] as Vector3), upright * (OVER_WAY[0] as Vector3), to.origin, d1, at, up, floor_) < least - OVER_FOR:
		way = OVER
		_dv = upright * (OVER_WAY[0] as Vector3)
		_pv = upright * (OVER_WAY[1] as Vector3)
		_ev = upright * (OVER_WAY[2] as Vector3)
		return
	_take_way(best)
	if _flat:
		_dv = chest.basis * _dv
		_w0 = chest.basis * _w0
		_q0 = (chest.basis.get_rotation_quaternion() * _q0).normalized()
		_held = [_q0, 0.0]
		_p0 = chest.basis * (_p0 - a)          # (from his shoulder)
		_v0 = chest.basis * _v0
		_pv = chest.basis * _pv


func _take_way(k: int) -> void:
	way = k
	if k >= 0:
		_dv = (WAYS[k][0] as Vector3).normalized()
		_pv = WAYS[k][1]
		_ev = (WAYS[k][2] as Vector3).normalized()


static func _dir(d0: Vector3, dv: Vector3, d1: Vector3, x: float) -> Vector3:
	var y := 1.0 - x
	var d := d0 * (y * y) + dv * (3.0 * x * y) + d1 * (x * x)
	return d.normalized() if d.length() > 1e-3 else dv


## Where on the way (0..1) the blade has done the share `share` of all its
## turning. Between two ways of pointing that are nearly opposite the way
## itself runs very fast in one place: 69 degrees in one tick.
static func evenly(d0: Vector3, dv: Vector3, d1: Vector3, share: float) -> float:
	var far := PackedFloat32Array([0.0])
	var was := d0
	for k in range(1, 17):
		var d := _dir(d0, dv, d1, k / 16.0)
		far.append(far[k - 1] + was.angle_to(d))
		was = d
	if far[16] < 0.01:
		return share
	for k in range(1, 17):
		if far[k] >= far[16] * share:
			return (k - 1 + (far[16] * share - far[k - 1]) / maxf(far[k] - far[k - 1], 1e-6)) / 16.0
	return 1.0


## The sword at `x` of the way from d0 by dv to d1, where it will be `to`.
## `held` = [the rotation carried along the way without turning (parallel
## transport), what is left to turn about the blade itself]. The second keeps
## its side: nothing jumps when the rest passes half a turn.
static func along(held: Array, d0: Vector3, dv: Vector3, d1: Vector3, to: Quaternion, x: float) -> Quaternion:
	var d := _dir(d0, dv, d1, x)
	var qa := toward(held[0], d)
	var qb := to
	for k in range(5, -1, -1):
		qb = toward(qb, _dir(d0, dv, d1, x + (1.0 - x) * k / 6.0))
	var rel := qb * qa.inverse()
	var rho: float = held[1]
	rho += wrapf(2.0 * atan2(Vector3(rel.x, rel.y, rel.z).dot(d), rel.w) - rho, -PI, PI)
	held[0] = qa
	held[1] = rho
	return (Quaternion(d, rho * x * x * (3.0 - 2.0 * x)) * qa).normalized()


static func _place(p0: Vector3, pv: Vector3, p1: Vector3, x: float) -> Vector3:
	var y := 1.0 - x
	return p0 * (y * y) + pv * (2.0 * x * y) + p1 * (x * x)


## How far a way turns the blade (rad), and a price on coming near him or
## into the ground and on turning over at once.
func _cost(p0: Vector3, d0: Vector3, pv: Vector3, dv: Vector3, p1: Vector3, d1: Vector3, at: Array[Vector3], up: Vector3, floor_: float) -> float:
	var far := 0.0
	var sharp := 0.0
	var clear := INF
	var low := INF
	var was := d0
	for k in range(1, 9):
		var x := k / 8.0
		var d := _dir(d0, dv, d1, evenly(d0, dv, d1, x))
		var step := was.angle_to(d)
		far += step
		sharp = maxf(sharp, step)
		was = d
		if k == 8:
			break
		var p := _place(p0, pv, p1, x)
		low = minf(low, (p + d * LONG).dot(up) - floor_)
		for l: Array in LINES:
			var c := Geometry3D.get_closest_points_between_segments(p + d * 0.2, p + d * LONG, at[l[0]], at[l[1]])
			clear = minf(clear, c[0].distance_to(c[1]) - float(l[2]))
	return far + 10.0 * (1.0 - smoothstep(-0.02, 0.09, clear)) + 4.0 * clampf(-low / 0.4, 0.0, 1.0) + 2.5 * maxf(0.0, sharp - 1.0)


## The sword on its way out to his right for a roll, and there (all of it seen
## from him upright, from his shoulder).
func _carry_out(sk: Skeleton3D, chest: Transform3D, inv: Transform3D) -> void:
	var a := sk.get_bone_global_pose(_ids[0]).origin
	var to := _out_at(sk)
	var go := TAU_V * (1.0 - exp(-_t / TAU_V))
	var d0 := (BoyInertia.from_scaled_axis(_w0 * go) * _q0 * Vector3.UP).normalized()
	var d1 := to.basis.y.normalized()
	var hb := Basis(along(_held, d0, _dv, d1, to.basis.get_rotation_quaternion(), evenly(d0, _dv, d1, u))) * hand_mount.basis.inverse()
	var hand := a + _place(_p0 + _v0 * go, _pv, to.origin - a, u) - hb * hand_mount.origin
	var off := hand - a
	hand = a + off * lerpf(1.0, _clear_of(off.length()) / maxf(off.length(), 0.01), 4.0 * u * (1.0 - u))
	var way_ := inv.basis * (hand - a).normalized()
	_solve(sk, chest, inv * a, Transform3D(inv.basis * hb, inv * hand), _elbow_at(way_, inv.basis * OUT_ELBOW.normalized()), _between())


func _carry(sk: Skeleton3D, chest: Transform3D, inv: Transform3D) -> void:
	var a := inv * sk.get_bone_global_pose(_ids[0]).origin
	var hc := inv * sk.get_bone_global_pose(_ids[2]).orthonormalized()
	var e1 := _bend(a, inv * sk.get_bone_global_pose(_ids[1]).origin, hc.origin)
	var to := hc * hand_mount
	if phase == Phase.HOME:
		to = _grip(sk, inv)
		e1 = BACK_ELBOW.normalized()
	elif _straight:
		# (into a blow the recording is nearly there too by now; what is still
		# between the two is taken up at the end of the way, or the blade starts
		# with a jerk. After one it is not: it whirls the sword round once more)
		var near := smoothstep(0.75, 1.0, _t / _len) if _strikes else 0.0
		to = _goal.interpolate_with(to, near)
		e1 = _goal_e.lerp(e1, near)
	var go := TAU_V * (1.0 - exp(-_t / TAU_V))
	var d0 := (BoyInertia.from_scaled_axis(_w0 * go) * _q0 * Vector3.UP).normalized()
	var p0 := _p0 + _v0 * go
	var d1 := to.basis.y.normalized()
	var x := evenly(d0, _dv, d1, u)
	var hb := Basis(along(_held, d0, _dv, d1, to.basis.get_rotation_quaternion(), x)) * hand_mount.basis.inverse()
	# (the hand goes by the time itself: led by how far the blade has turned, it
	# ran 24 cm in one tick wherever the blade hardly turns)
	var hand := _place(p0, a + _pv, to.origin, u) - hb * hand_mount.origin
	# (given time, his fist went by 15 cm from his own shoulder)
	var off := hand - a
	hand = a + off * lerpf(1.0, _clear_of(off.length()) / maxf(off.length(), 0.01), 4.0 * u * (1.0 - u))
	_solve(sk, chest, a, Transform3D(hb, hand), _elbow_at((hand - a).normalized(), e1), _between() if phase != Phase.HOME else smoothstep(0.0, 0.3, u))


## 0 at both ends of the way, 1 between them.
func _between() -> float:
	return smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.7, 1.0, u))


## How far from his shoulder his hand goes by on the way, instead of `l` (m).
const ROOM := Vector2(0.20, 0.08)


static func _clear_of(l: float) -> float:
	if l >= ROOM.x + ROOM.y:
		return l
	var x := maxf(l - ROOM.x + ROOM.y, 0.0)
	return ROOM.x + x * x / (4.0 * ROOM.y)


## Where the elbow stands off the line `d` from shoulder to hand, at `u`; `e1`
## where the clip has it.
func _elbow_at(d: Vector3, e1: Vector3) -> Vector3:
	var first := _line == Vector3.ZERO
	if first:
		_en = _e0
	elif _line.dot(d) > -0.999:
		_en = Quaternion(_line, d) * _en
	_line = d
	_en -= d * _en.dot(d)
	_en = _en.normalized() if _en.length() > 0.02 else (_ev - d * _ev.dot(d)).normalized()
	var t := e1 - d * e1.dot(d)
	if t.length() > 0.02:
		var psi := _en.signed_angle_to(t.normalized(), d)
		if first:
			# nearly half way round: by the side of the third pose
			_psi = psi
			if absf(psi) > 1.9 and _en.rotated(d, psi * 0.5).dot(_ev) < 0.0:
				_psi = psi - TAU * signf(psi)
		else:
			_psi += wrapf(psi - _psi, -PI, PI)
	return _en.rotated(d, _psi * u * u * (3.0 - 2.0 * u))
