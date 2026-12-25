class_name BoyFootPlant
extends SkeletonModifier3D
## Foot planting on uneven ground (Guerrilla's Horizon Zero Dawn traversal
## talk; Ubisoft's GDC 2016 "Fitting the World"): the ANIMATION decides when a
## foot is planted (it is near the ground in the clip), the CODE decides
## where: a ray from knee height finds the sand under each foot, the foot
## target moves up or down to it, and the pelvis drops by the deeper of the
## two so the downhill leg can reach. Runs after the clip and before the
## BoyLimbIK that solves the legs to these targets.
##
## Foot locking (Daniel Holden, orangeduck/Motion-Matching controller.cpp
## contact_update, MIT, (c) 2021 Daniel Holden; ported): when a foot comes
## down it is pinned where it landed, so it cannot slide while the body moves
## over it or turns on it. It lets go when the clip lifts it or when the clip
## has carried it more than UNLOCK_RADIUS away; both changes are
## inertialized (BoyInertia.decay) so the foot never pops. A landing reports
## a heel strike (`stepped`): prints, dust and sound come from the real foot.
##
## Standing, the clip lifts no foot; what has to move there (he turned on the
## spot, or came to a stop astride) takes a small step of its own: up, over
## and down in STEP_TIME, one foot at a time.

signal stepped(side: int, at: Vector3, heading: Vector3, speed: float)

# Where he is: the body moves in physics ticks, the picture shows it between
# two of them (physics interpolation). A foot pinned against the ticked place
# shimmers by up to v dt under him wherever pictures and ticks do not fall
# together (120 Hz screens, 24 pictures a second), and its measured speed is
# 0 in one picture and double in the next. So everything here is worked out
# in the place the picture shows.
var _mx := Transform3D.IDENTITY        # the model, as shown
var _sx := Transform3D.IDENTITY        # its skeleton, as shown
## Where the feet are held, in the world as shown (tests).
var shown: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

const ANKLE_H := 0.087          # ankle above the sole in the bind pose (m)
const MAX_ADJUST := 0.4
const SMOOTH := 14.0
## Holden's defaults: ik_unlock_radius 0.2, ik_blending_halflife 0.1.
const UNLOCK_RADIUS := 0.2
const LOCK_HALFLIFE := 0.1
## At a run the freed foot has a fifth of a second to come forward: with 0.1 s
## it was still .3 m behind the clip's when it came down again, under his hips
## instead of ahead of them. So it is taken over quicker the faster he goes.
const LOCK_HALFLIFE_RUN := 0.028
## Turning on the spot: a planted foot lets go once the body has turned this
## far since it landed (people re-step after ~30-40 deg; the radius alone
## would let the legs cross for ~110 deg), and a foot still on the ground
## re-plants after RESTEP s: the small shuffle of turning in place.
const TURN_UNLOCK := 0.5
const RESTEP := 0.15
## The small steps of a standing man: how long one takes (s), after how long
## a stand he brings his feet back under him, and from how far off (m).
const STEP_TIME := 0.27
## Turning round to somebody he goes on his feet: the one on that side first,
## set down as far ahead of him as his hips can follow (rad), then the other;
## one that will be no more than ROUND_FROM behind him in the end stays. A leg
## turns further out in the hip than in (x, y).
const ROUND_TIME := 0.23
const ROUND_FROM := 0.3
const ROUND_AHEAD := Vector2(0.95, 0.75)
const TOES := Vector2(0.95, 0.6)
const SETTLE_AFTER := 0.22
const SETTLE_FROM := 0.07
## Contact from the clip's ankle height with hysteresis (m above standing).
## Faster than this over the ground (m/s) it is on its way, not landing.
const SWEEPS := 5.0
const CONTACT_ON := 0.035
const CONTACT_OFF := 0.075

var model: Node3D
var targets: Array[Node3D] = []     # [left foot, right foot] IK targets
var poles: Array[Node3D] = []       # [left knee, right knee] IK poles
## Pin feet while they are planted (off in rolls, jumps and surfing).
var lock_feet := true
## A foot that has let go comes over to the clip's as quickly as at a run (1),
## though he hardly goes: he is struck, and the steps that catch him are quick
## (one that came down with a rest of the way left slid on by 17 cm).
var hurries := 0.0
## Stand tall (deg): the knee bend wanted on the weight-bearing leg; 0 = the
## clip's own stance (fights keep their crouch). Set per state by BoyModel.
var upright_knee := 0.0
const MAX_RAISE := 0.14
## Pelvis drop allowed to keep planted feet in reach, and the fraction of the
## leg's length a planted leg may extend to: 0.996 leaves the knee ~10 deg
## (2 acos(REACH) for thigh ~ shin), short of locked straight.
const MAX_DROP := 0.06
## The widest a leg may swing from vertical under its hip (rad).
const LEG_SIDE := deg_to_rad(30.0)
const LEG_FWD := deg_to_rad(40.0)
## Out of a fight a running stride reaches further fore and aft.
const LEG_FWD_FREE := deg_to_rad(55.0)
## No foot target ever goes past this from vertical (locked or not).
const LEG_HARD := deg_to_rad(50.0)
## How long that cone takes to close round a foot that has let go (s).
const WIDE_TIME := 0.16
var _wide := [0.0, 0.0]
## And whatever makes it narrower (the end of a lunge), it closes at no more
## than this (m/s): his back foot jumped 12 cm after it.
const CLOSING := 1.8
var _lim := [Vector2.ZERO, Vector2.ZERO]
## Whether the ground has a say in where his feet are (set by BoyModel): he
## stands, walks or fights on it. When he leaves it (a roll, a jump, the
## sword) the feet go over to the clip in LET_GO s, and take the ground again
## in TAKE s; switched off and on they jumped up to 60 cm in one tick.
var on_ground := true
var say := 0.0                      # 1 the ground's, 0 the clip's
## How far over his own place the sand is (m; below: he is on his way up on to
## the sword, whose height he has at once while his foot still pushes off).
var sand := 0.0
const LET_GO := 0.15
const TAKE := 0.07
const REACH := 0.996
## While he goes, the leg he stands on keeps this much of a bend: of its whole
## length only so much (0.986: 19 degrees). Straightened all the way the knee
## came out again by 5 to 6 cm for each one the foot came nearer: in the middle
## of a turn it was thrown out by 16 cm from one step to the next.
const REACH_GOING := 0.986
var _reach := REACH
## How softly his legs come to their full length (BoyLimbIK.soft): walking,
## running; not while he stands.
const SOFT := Vector2(0.03, 0.06)
var soft := 0.0
var _over := [false, false]
## From this height on (m) a foot that comes down reaches for the sand with the
## whole leg. (From 16 cm on it had two steps for it: where the sand lay lower
## than he stood it went down by 15 cm in one of them.)
const COMES_DOWN := 0.23
var _falls: Array[float] = [0.0, 0.0]
var _high: Array[float] = [0.0, 0.0]
## The ground folds a leg no further than to this share of its length: rather his
## hips stay up, as far as the other leg reaches. (They went down with the
## deeper foot: in a lunge up the slope of a dune the leg before him had a third
## of its length left, and its knee turned over by 76 cm in one step.)
const FOLD := 0.62
## His hips go down no further than this for the lower foot (m).
const SINKS_MOST := 0.12
var _tilt := Vector2.ZERO                  # how the sand rises to the east and south (m/m)
var _raise := 0.0
var _raise_v := 0.0
const RAISE_HALF := Vector2(0.1, 0.07)     # up and down (s)
## Stride warping (BoyModel._gait): feet spread along stride_dir about the
## hips by this factor before they are pinned; 1 = the clip's own stride.
var stride := 1.0
var stride_dir := Vector3.ZERO
## (followed within STRIDE_TIME: from one gait to the next the factor changes
## at once, and a foot half a metre out went 11 cm with it)
const STRIDE_TIME := 0.06
var _s_now := Vector3.ZERO             # how much is added: of x along x, of z along x (and x along z), of z along z
var _bones := {}
var _off := [0.0, 0.0]
## A break in the ground: this far from where its slope would lead (m).
const BREAK := 0.07
var _step_off := [0.0, 0.0]
var _at: Array[Vector3] = [Vector3.INF, Vector3.INF]      # the sand under each foot, last time
var _pelvis := 0.0
var debug := {}
# contact_update state per foot
var _c_state := [false, false]
var _c_lock := [false, false]
var _c_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_target: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_off_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_off_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_init := false
var _c_yaw := [0.0, 0.0]
var _c_free_t := [0.0, 0.0]
## How long he has been standing (s), 0 while he moves; set by BoyModel.
## In a fight what moves over the sand is off it (1): as high as it is quick
## (m/s from, to; m), and down as it slows. (In the lunge of a cut the
## recording's foot skims the floor; his glided 1.4 m along the sand, flat.)
var steps_over := 0.0
const OVER_SPEED := Vector2(0.3, 3.4)
const OVER_HIGH := 0.085
var _was_at: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _up := [0.0, 0.0]
var standing := 0.0
## What is still to go of a turn on the spot (rad, + to his left).
var round_rest := 0.0
## Where he stands at ease: the clip's stance about the hips made narrower
## (sideways, fore and aft).
var stance := Vector2.ONE
const EASE_TIME := 0.22
var _ease := 0.0
## ... and as it is just now: his feet go from one to the other. (Out of
## standing at ease into a block both jumped 17 cm outward in one tick.)
const STANCE_TIME := 0.06
var _narrow := Vector2.ONE
var _narrow_v := Vector3.ZERO
## A foot that lets go takes the clip's speed over, up to this (m/s): more
## than that is the clip jumping, not the foot.
const FREE_SPEED := 5.0
var _s_t := [-1.0, -1.0]               # a small step's way 0..1, < 0 none
var _s_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _s_long := [STEP_TIME, STEP_TIME]
var _toes := [0.0, 0.0]
var _lift := [0.0, 0.0]
## How far his body has turned over each foot since it came down (rad): the
## sole keeps the way it was set down (BoyFootKeep).
var turned_over := [0.0, 0.0]
var _prev_root := Vector3.INF
var locks := 0                      # heel strikes so far (tests)
## The sand's normal under each foot and how planted the foot is in the
## clip: BoyFootKeep lays the planted soles on the sand after the leg IK.
var ground_n: Array[Vector3] = [Vector3.UP, Vector3.UP]
var planted := [0.0, 0.0]
## Further round than his hips are turned goes the way he walks (rad, + to his
## right; set by BoyModel): the steps go round under him by that.
var round_way := 0.0
var _round := 0.0
var _round_v := 0.0
## His knees go where his hips are turned; from one clip to the next that is cut
## (BoyOrientWarp), so they follow it: they flew over with it, 11 cm in a tick.
var _knees := 0.0
var _knees_v := 0.0
## He walks (set by BoyModel): whoever walks is never off the ground. When a
## clip has both his feet over it (the side step hops as its feet cross; or he
## goes over from one clip to another), all of him comes down by the lower one.
var walks := false
const SINK := 1.1                   # no quicker than this (m/s)
var _sink := 0.0


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for k in ["LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg", "LeftUpperLeg", "RightUpperLeg", "Hips"]:
		_bones[k] = sk.find_bone(k)


## Forget the locks (teleports, respawns, leaving the ground).
func reset_contacts() -> void:
	_c_init = false
	_c_lock = [false, false]
	_c_state = [false, false]
	_s_t = [-1.0, -1.0]
	_was_at = [Vector3.INF, Vector3.INF]
	turned_over = [0.0, 0.0]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null or targets.size() < 2 or int(_bones.get("Hips", -1)) < 0:
		return
	# the skeleton can run its modifiers with no time elapsed (a clip was set
	# to a place within a tick): a foot's speed over ~0 s is enormous, and the
	# spring that takes a freed foot over threw it metres ahead of him, where
	# the leg's cone held it for a second or two
	if delta <= 1e-5:
		return
	say = move_toward(say, 1.0 if on_ground else 0.0, delta / (TAKE if on_ground else LET_GO))
	var g := smoothstep(0.0, 1.0, say)
	_mx = model.get_global_transform_interpolated()
	_sx = _mx * (model.global_transform.affine_inverse() * sk.global_transform)
	var space := sk.get_world_3d().direct_space_state
	var root := _mx.origin
	var root_y := root.y + sand
	var up := Vector3.UP
	var feet := ["LeftFoot", "RightFoot"]
	var knees := ["LeftLowerLeg", "RightLowerLeg"]
	var plant_w := [0.0, 0.0]
	var heights := [0.0, 0.0]
	# a teleport (respawn, cutscene) drops the locks
	if _prev_root != Vector3.INF and root.distance_to(_prev_root) > 2.0:
		reset_contacts()
		_at = [Vector3.INF, Vector3.INF]
	var speed := 0.0 if _prev_root == Vector3.INF else Vector2(root.x - _prev_root.x, root.z - _prev_root.z).length() / maxf(delta, 1e-4)
	_prev_root = root
	var hb: int = _bones["Hips"]
	var hips_w := _sx * sk.get_bone_global_pose(hb).origin
	# (how far and which way in one: when he turned to walk sideways the way
	# changed at once while the steps were still long, and the foot jumped 12 cm)
	_s_now = _s_now.lerp(Vector3(stride_dir.x * stride_dir.x, stride_dir.x * stride_dir.z, stride_dir.z * stride_dir.z) * (stride - 1.0), 1.0 - exp(-delta / STRIDE_TIME))
	_ease = move_toward(_ease, 1.0 if standing > 0.0 else 0.0, delta / EASE_TIME)
	_reach = lerpf(REACH_GOING, REACH, smoothstep(0.0, 1.0, _ease))
	soft = lerpf(SOFT.x, SOFT.y, smoothstep(1.0, 3.0, speed)) * (1.0 - smoothstep(0.0, 1.0, _ease)) * g
	# (it comes after the pose has been carried over from clip to clip, so it
	# never jumps itself)
	var rr := BoyInertia.decay(Vector3(_round - round_way, 0, 0), Vector3(_round_v, 0, 0), BoyOrientWarp.HALFLIFE, delta)
	_round = round_way + (rr[0] as Vector3).x
	_round_v = (rr[1] as Vector3).x
	rr = BoyInertia.decay(Vector3(_knees - float(model.orient.turned if model.get("orient") else 0.0), 0, 0), Vector3(_knees_v, 0, 0), BoyOrientWarp.HALFLIFE, delta)
	_knees = float(model.orient.turned if model.get("orient") else 0.0) + (rr[0] as Vector3).x
	_knees_v = (rr[1] as Vector3).x
	var hips_turn := _knees
	if _ease <= 0.0:
		_narrow = stance
		_narrow_v = Vector3.ZERO
	elif _narrow != stance:
		rr = BoyInertia.decay(Vector3(_narrow.x - stance.x, _narrow.y - stance.y, 0), _narrow_v, STANCE_TIME, delta)
		_narrow = stance + Vector2((rr[0] as Vector3).x, (rr[0] as Vector3).y)
		_narrow_v = rr[1]
		if _narrow.distance_to(stance) < 0.002:
			_narrow = stance
			_narrow_v = Vector3.ZERO
	var place: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var own: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var p := _sx * sk.get_bone_global_pose(_bones[feet[i]]).origin
		# planted in the clip: the ankle is near its standing height
		heights[i] = p.y - root_y - ANKLE_H
		plant_w[i] = 1.0 - smoothstep(0.03, 0.16, heights[i])
		planted[i] = plant_w[i]
		_falls[i] = move_toward(_falls[i], 1.0 if heights[i] < _high[i] else 0.0, delta / 0.1)
		_high[i] = heights[i]
		if absf(_round) > 0.002:
			var flat := Vector3(p.x - hips_w.x, 0.0, p.z - hips_w.z)
			p += (flat.rotated(up, -_round) - flat) * g
		if _s_now.length() > 0.005:
			var out := p - hips_w
			p += Vector3(_s_now.x * out.x + _s_now.y * out.z, 0.0, _s_now.y * out.x + _s_now.z * out.z) * g
		if _ease > 0.0 and _narrow != Vector2.ONE:
			var s := _mx.basis.inverse() * (p - hips_w)
			var n := Vector2.ONE.lerp(_narrow, smoothstep(0.0, 1.0, _ease) * g)
			p = hips_w + _mx.basis * Vector3(s.x * n.x, s.y, s.z * n.y)
		if _tilt.length() > 0.02:
			var ul := _sx * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
			var kn := _sx * sk.get_bone_global_pose(_bones[knees[i]]).origin
			var full := (ul.distance_to(kn) + kn.distance_to(_sx * sk.get_bone_global_pose(_bones[feet[i]]).origin)) * _reach
			p = p.lerp(_on_slope(p, ul, root, root_y, full, 1.0 - smoothstep(0.03, COMES_DOWN, heights[i])), g)
		_lift[i] = 0.0
		own[i] = p
		if lock_feet and on_ground:
			# a lock point already out of the leg's reach (even with the
			# pelvis down by MAX_DROP) lets go now, not a frame late
			if _c_lock[i] and not _reachable(sk, i, Vector3(_c_point[i].x, root_y + ANKLE_H + _off[i], _c_point[i].z)):
				_over[i] = true
			var in_contact: bool = heights[i] < (CONTACT_OFF if _c_state[i] else CONTACT_ON)
			p = _contact_update(i, p, in_contact, delta, speed)
		elif _c_init:
			# what was pinned lets go. (What is left of its way back to the clip
			# is over with the ground's say: cut off then, a foot jumped 15 cm)
			p = own[i].lerp(_contact_update(i, p, false, delta, speed), smoothstep(0.0, 0.6, say))
		var pace := Vector2(p.x - _was_at[i].x, p.z - _was_at[i].z).length() / delta if _was_at[i] != Vector3.INF else 0.0
		_was_at[i] = p
		if steps_over > 0.0 or _up[i] > 0.0:
			var high := OVER_HIGH * steps_over * smoothstep(OVER_SPEED.x, OVER_SPEED.y, pace) if on_ground and pace < 20.0 else 0.0
			_up[i] = lerpf(_up[i], high, 1.0 - exp(-delta / (0.03 if high > _up[i] else 0.02)))
			if _up[i] < 0.0005:
				_up[i] = 0.0
			_lift[i] = maxf(_lift[i], float(_up[i]) - maxf(heights[i], 0.0))
		place[i] = p
		if on_ground:
			_ground_under(i, p, float(heights[i]), root_y, space, delta)
	_sink = move_toward(_sink, maxf(minf(heights[0], heights[1]), 0.0) if walks and on_ground else 0.0, SINK * delta)
	# the pelvis drops by the deeper foot (never rises: the capsule holds it)
	_pelvis = lerpf(_pelvis, clampf(minf(_off[0] * plant_w[0], _off[1] * plant_w[1]), -SINKS_MOST, 0.0), 1.0 - exp(-SMOOTH * delta))
	if on_ground:
		var n := (ground_n[0] + ground_n[1]).normalized()
		_tilt = _tilt.lerp(Vector2(-n.x, -n.z) / maxf(n.y, 0.5), 1.0 - exp(-delta / 0.08))
	sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + _sx.basis.inverse() * Vector3(0, (_pelvis - _sink) * g, 0))
	for i in 2:
		var p := place[i]
		# the sole never goes below the sand: the clip's foot height counts
		# only upward (heel and toe lift), from the ankle's standing height,
		# which on a slope is taken along the sand's normal. The last
		# centimetres do not count: a runner's ankle comes no lower than 1.6 cm
		# above a standing man's, and his flat sole hung that far over the sand
		var stand_h := ANKLE_H / maxf(ground_n[i].y, 0.8)
		var h := maxf(heights[i] - _sink, 0.0)
		h *= smoothstep(0.0, 0.06, h)
		var tgt := Vector3(p.x, lerpf(own[i].y, root_y + stand_h + h + float(_lift[i]) + float(_off[i]), g), p.z)
		# a leg never swings out toward the horizontal: the foot stays in a
		# cone under its hip (LEG_SIDE sideways, LEG_FWD fore and aft); a
		# locked foot outside it lets go and steps
		var hip := _sx * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
		var drop := maxf(hip.y + minf(_raise, 0.0) - 0.04 - tgt.y, 0.2)
		# (fore and aft is the way he walks, also when he circles)
		var legs := _mx.basis.rotated(up, -hips_turn - _round * g)
		var rel := legs.inverse() * Vector3(tgt.x - hip.x, 0.0, tgt.z - hip.z)
		# (what the recording itself does is never too wide: in the lunge of a
		# blow the cone let go of a foot that stood where the clip has it, six
		# times a second)
		var its := legs.inverse() * Vector3(own[i].x - hip.x, 0.0, own[i].z - hip.z)
		var soft_x := maxf(drop * tan(LEG_SIDE), absf(its.x))
		var soft_z := maxf(drop * tan(LEG_FWD if model.get("on_guard") else LEG_FWD_FREE), absf(its.z))
		if on_ground:
			# (a planted foot has the wider cone; from the moment it lets go
			# the cone closes in WIDE_TIME: closed at once it threw the foot 13 cm)
			_wide[i] = 1.0 if _c_lock[i] else maxf(0.0, float(_wide[i]) - delta / WIDE_TIME)
			if _c_lock[i] and (absf(rel.x) > soft_x + 0.01 or absf(rel.z) > soft_z + 0.01):
				# a planted foot is not dragged in: it lets go (the unlock is
				# inertialized next frame) and steps; only the hard limit
				# holds it meanwhile
				_over[i] = true
			var open := smoothstep(0.0, 1.0, float(_wide[i]))
			var lim_x := lerpf(soft_x, maxf(soft_x, drop * tan(LEG_HARD)), open)
			var lim_z := lerpf(soft_z, maxf(soft_z, drop * tan(LEG_HARD)), open)
			lim_x = maxf(lim_x, (_lim[i] as Vector2).x - CLOSING * delta)
			lim_z = maxf(lim_z, (_lim[i] as Vector2).y - CLOSING * delta)
			_lim[i] = Vector2(lim_x, lim_z)
			var cx := clampf(rel.x, -lim_x, lim_x)
			var cz := clampf(rel.z, -lim_z, lim_z)
			if absf(cx - rel.x) > 1e-4 or absf(cz - rel.z) > 1e-4:
				var w := legs * Vector3(cx, 0.0, cz)
				tgt = Vector3(hip.x + w.x, tgt.y, hip.z + w.z)
				# where it is shown is where it goes on from
				if lock_feet and _s_t[i] < 0.0:
					var moved := Vector3(tgt.x - p.x, 0.0, tgt.z - p.z)
					_c_pos[i] += moved
					_c_off_p[i] += moved
		var kb: int = _bones[knees[i]]
		# a leg that swings free reaches no further than the recording's own
		# does. (With the stride drawn out his foot was sought beyond the leg:
		# after every push-off the knee was locked for a tenth of a second and
		# then came forward by 14 cm in one tick. Unreal's stride warping
		# holds the leg to the clip's in the same way.) As the foot comes down
		# to the sand the whole leg is his again. (Off the ground too, for as
		# long as the steps are still drawn out: as he leapt the foot behind
		# him went 13 cm further back in that tick, and home again)
		if kb >= 0:
			var kn := _sx * sk.get_bone_global_pose(kb).origin
			var ft := _sx * sk.get_bone_global_pose(_bones[feet[i]]).origin
			var whole := (hip.distance_to(kn) + kn.distance_to(ft)) * _reach
			var most := lerpf(minf(hip.distance_to(ft), whole), whole, maxf(smoothstep(0.0, 1.0, float(_wide[i])), lerpf(plant_w[i], 1.0 - smoothstep(0.03, COMES_DOWN, heights[i]), _falls[i])))
			var r := tgt - hip
			if r.length() > most:
				tgt = hip + r * (most / r.length())
		targets[i].position = _mx.affine_inverse() * tgt
		shown[i] = tgt
		if kb >= 0 and poles.size() == 2:
			var knee := _sx * sk.get_bone_global_pose(kb).origin
			# (his knees go where his hips look)
			var ahead := (_mx.basis * Vector3(0, 0, -0.6)).rotated(up, -hips_turn - 0.5 * float(turned_over[i]) * float(_toes[i]))
			var at := knee + ahead + up * _pelvis
			if g < 1.0:
				var ft := _sx * sk.get_bone_global_pose(_bones[feet[i]]).origin
				at = (hip + _bend(knee - hip, ft - hip, tgt - hip, ahead)).lerp(at, g)
			poles[i].position = _mx.affine_inverse() * at
	# Reach: a planted foot must stay within the leg's length of the hip.
	# Stride warping and the lock leave the trailing foot behind; past full
	# extension the IK fell short and the foot was dragged up to 7 cm. In
	# human gait the pelvis is lowest in double support (the compass /
	# inverted-pendulum walk): so the pelvis may DROP too, to the height at
	# which every planted leg reaches its foot at REACH of its length,
	#   r_max = sqrt((REACH L)^2 - h^2) - v
	# and a foot still out of reach after MAX_DROP lets go (heel-off).
	var want_raise := 0.0
	var reach_raise := INF
	var unfolds := 0.0
	var first := true
	for i in 2:
		_over[i] = _over[i] and _c_lock[i] and on_ground
		if plant_w[i] < 0.5 or not on_ground:
			continue
		var ul := _sx * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
		var ll := _sx * sk.get_bone_global_pose(_bones[knees[i]]).origin
		var ft := _sx * sk.get_bone_global_pose(_bones[feet[i]]).origin
		var a := ul.distance_to(ll)
		var b := ll.distance_to(ft)
		var tgt := shown[i]
		var hz := Vector2(ul.x - tgt.x, ul.z - tgt.z).length()
		var lmax := (a + b) * _reach
		if hz >= lmax:
			_over[i] = _over[i] or _c_lock[i]
			continue
		var r_max := sqrt(lmax * lmax - hz * hz) - (ul.y - tgt.y)
		if r_max < -MAX_DROP:
			_over[i] = _over[i] or _c_lock[i]
		reach_raise = minf(reach_raise, r_max)
		var fold := minf((a + b) * FOLD, ul.distance_to(ft))
		if hz < fold:
			unfolds = maxf(unfolds, sqrt(fold * fold - hz * hz) - (ul.y - tgt.y))
		# stand tall: the souls-like clips stand and move in a fighter's
		# crouch (knees 30-40 deg at rest, 60-86 deg at a run). Out of a
		# fight a child stands nearly straight, so the pelvis rises until the
		# weight-bearing leg reaches the hip-to-ankle distance of the wanted
		# knee bend phi (law of cosines, knee angle PI - phi):
		#   d^2 = a^2 + b^2 + 2 a b cos(phi),  raise = sqrt(d^2 - h^2) - v
		if upright_knee > 0.0:
			var d := sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(upright_knee)))
			if d > hz:
				var dv := sqrt(d * d - hz * hz) - (ul.y - tgt.y)
				want_raise = dv if first else minf(want_raise, dv)
				first = false
	if on_ground:
		want_raise = clampf(minf(maxf(want_raise, unfolds), reach_raise), -MAX_DROP, MAX_RAISE)
		# his hips gather speed and lose it again (as he set off they sank 3 cm in
		# the first step, and his knees shot forward by 8), only a leg that cannot
		# reach the ground pulls them down at once
		var was := _raise
		var to := BoyInertia.decay(Vector3(0.0, _raise - want_raise, 0.0), Vector3(0.0, _raise_v, 0.0), RAISE_HALF.x if want_raise > _raise else RAISE_HALF.y, delta)
		_raise = want_raise + (to[0] as Vector3).y
		_raise_v = (to[1] as Vector3).y
		var most := reach_raise if reach_raise >= was else lerpf(was, maxf(reach_raise, -MAX_DROP), 1.0 - exp(-30.0 * delta))
		if _raise > most:
			_raise = most
			_raise_v = minf(_raise_v, (most - was) / delta)
	else:
		_raise_v = 0.0
	if absf(_raise) > 1e-4:
		sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + _sx.basis.inverse() * Vector3(0, _raise * g, 0))
	debug = {"off_l": _off[0], "off_r": _off[1], "pelvis": _pelvis, "lock_l": _c_lock[0], "lock_r": _c_lock[1], "raise": _raise,
		"h_l": heights[0], "h_r": heights[1]}


## Off the ground a knee bends the way it does in the clip, also while the foot
## is still on its way there: the clip's own plane, turned with the leg. (It was
## read from where the clip's knee is; with the leg nearly straight and the foot
## a few centimetres off it bent over to the other side, 40 cm in one step.)
static func _bend(knee: Vector3, foot: Vector3, to: Vector3, ahead: Vector3) -> Vector3:
	if foot.length() < 1e-4 or to.length() < 1e-4:
		return knee + ahead
	var d := foot.normalized()
	var n := knee - d * knee.dot(d) + (ahead - d * ahead.dot(d)) * 0.02
	if n.length() < 1e-5:
		return knee + ahead
	return Quaternion(d, to.normalized()) * n.normalized() * 0.6 + to * 0.5


## On a slope a step is as long as it is on the flat, measured along the sand,
## and one downhill no longer than his leg reaches with his hips SINKS_MOST
## lower. (The steps kept the length they have on the flat and his hips went
## down to the lower foot: in the lunge of a cut across the steep side of a dune
## he sat 10 cm above the sand with the other foot beside his hip.) With x the
## way from under the hip joint to the foot, m the rise of the sand along it and
## H the height of the joint over the ankle on the sand beneath it:
##   x^2 + (H - m x)^2 = full^2
## (`down` 0..1: how much the foot is on its way to the sand; in the air his
## leg need not reach it.)
func _on_slope(p: Vector3, hip: Vector3, root: Vector3, root_y: float, full: float, down: float) -> Vector3:
	var way := Vector2(p.x - hip.x, p.z - hip.z)
	var x := way.length()
	if x < 0.02:
		return p
	var u := way / x
	var m := _tilt.dot(u)
	var goes := x / sqrt(1.0 + m * m)
	var under := root_y + _tilt.dot(Vector2(hip.x - root.x, hip.z - root.z))
	if m < 0.0:
		var h := clampf(hip.y - under - ANKLE_H - SINKS_MOST, 0.05, full * 0.9)
		var most := (h * m + sqrt(h * h * m * m + (1.0 + m * m) * (full * full - h * h))) / (1.0 + m * m)
		goes = lerpf(goes, minf(goes, most), down)
	return Vector3(hip.x + u.x * goes, p.y, hip.z + u.y * goes)


## How much higher or lower than his own place the sand is under foot i, where
## that foot really is (pinned, stepping or swinging). The path of a foot in
## the clip is a path over the ground, so it follows the ground all the way: a
## foot that found its height only when it came down was centimetres in the
## sand on every step downhill, and over it uphill. Only a break in the ground
## (a stair, a ledge) is eased.
func _ground_under(i: int, p: Vector3, h: float, root_y: float, space: PhysicsDirectSpaceState3D, delta: float) -> void:
	_step_off[i] = float(_step_off[i]) * exp(-SMOOTH * delta)
	var top := root_y + ANKLE_H + 0.55
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, top - 1.25, p.z), Combat.LAYER_WORLD))
	var y := root_y
	ground_n[i] = Vector3.UP
	if not hit.is_empty():
		y = (hit["position"] as Vector3).y
		ground_n[i] = (hit["normal"] as Vector3).normalized()
	if _at[i] != Vector3.INF:
		var n := ground_n[i]
		var goes_on: float = _at[i].y - (n.x * (p.x - _at[i].x) + n.z * (p.z - _at[i].z)) / maxf(n.y, 0.3)
		if absf(y - goes_on) > BREAK:
			_step_off[i] = clampf(float(_step_off[i]) + goes_on - y, -MAX_ADJUST, MAX_ADJUST)
	_at[i] = Vector3(p.x, y, p.z)
	# (high in the swing the leg is folded under him: half of it is enough)
	_off[i] = clampf(y - root_y + float(_step_off[i]), -MAX_ADJUST, MAX_ADJUST) * lerpf(1.0, 0.5, smoothstep(0.12, 0.4, h))


## Whether the leg i can reach an ankle position p with the pelvis lowered
## by at most MAX_DROP (REACH of its length).
func _reachable(sk: Skeleton3D, i: int, p: Vector3) -> bool:
	var ul := _sx * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
	var ll := _sx * sk.get_bone_global_pose(_bones[["LeftLowerLeg", "RightLowerLeg"][i]]).origin
	var ft := _sx * sk.get_bone_global_pose(_bones[["LeftFoot", "RightFoot"][i]]).origin
	var lmax := (ul.distance_to(ll) + ll.distance_to(ft)) * _reach
	var hz := Vector2(ul.x - p.x, ul.z - p.z).length()
	if hz >= lmax:
		return false
	return sqrt(lmax * lmax - hz * hz) - (ul.y + _raise - p.y) >= -MAX_DROP


## How far behind him foot i will be when he has turned round, if it stays (rad).
func _is_behind(i: int, yaw: float) -> float:
	return signf(round_rest) * wrapf(yaw - float(_c_yaw[i]), -PI, PI) + absf(round_rest)


## Holden's contact_update for foot i (world space): returns the foot
## position to solve to.
func _contact_update(i: int, input: Vector3, input_state: bool, dt: float, speed: float) -> Vector3:
	if not _c_init:
		for j in 2:
			_c_pos[j] = input
			_c_point[j] = input
			_c_target[j] = input
			_c_off_p[j] = Vector3.ZERO
			_c_off_v[j] = Vector3.ZERO
			_c_vel[j] = Vector3.ZERO
		_c_init = true
	var input_vel := (input - _c_target[i]) / (dt + 1e-8)
	_c_target[i] = input
	# a foot that only sweeps low over the sand has not landed (it was held for
	# one tick there as he braked, and hung back by 24 cm)
	if input_state and not _c_state[i] and input_vel.length() > SWEEPS:
		input_state = false
	var yaw := _mx.basis.get_euler().y
	var out := 1.0 if i == 0 else -1.0                      # (his left foot turns out to his left)
	var goes_round := standing > 0.0 and absf(round_rest) > 0.02
	_toes[i] = move_toward(_toes[i], float(goes_round), dt / 0.15)
	var toes_out := lerpf(TURN_UNLOCK, TOES.x, _toes[i])
	var toes_in := lerpf(TURN_UNLOCK, TOES.y, _toes[i])
	var over := out * clampf(out * angle_difference(_c_yaw[i], yaw), -toes_out, toes_in) if _c_lock[i] else 0.0
	var over_was: float = turned_over[i]
	turned_over[i] = over if _c_lock[i] else lerpf(turned_over[i], 0.0, 1.0 - exp(-dt / 0.06))
	# (in a turn a foot is set where he will stand on it)
	var ahead := out * clampf(out * round_rest, -ROUND_AHEAD.y, ROUND_AHEAD.x) if standing > 0.0 else 0.0
	var at := _mx.origin + (input - _mx.origin).rotated(Vector3.UP, ahead)
	if _s_t[i] >= 0.0:
		turned_over[i] = lerpf(over_was, out * clampf(-out * ahead, -toes_out, toes_in), 1.0 - exp(-dt / 0.06))
		_s_t[i] += dt / _s_long[i]
		if not input_state or standing <= 0.0:
			# he sets off in the middle of it: the stride takes the foot over
			_s_t[i] = -1.0
			_c_off_p[i] = _c_pos[i] - input
			_c_off_v[i] = Vector3.ZERO
			_c_free_t[i] = 0.0
		elif _s_t[i] >= 1.0:
			_s_t[i] = -1.0
			_c_lock[i] = true
			_c_state[i] = true
			_c_point[i] = at
			_c_pos[i] = at
			_c_off_p[i] = Vector3.ZERO
			_c_off_v[i] = Vector3.ZERO
			_c_yaw[i] = yaw + ahead
			stepped.emit(i, Vector3(at.x, _mx.origin.y, at.z), Combat.flat(-_mx.basis.z).rotated(Vector3.UP, ahead).normalized(), 0.0)
			return at
		else:
			_c_pos[i] = _s_from[i].lerp(at, smoothstep(0.0, 1.0, _s_t[i]))
			_lift[i] = sin(PI * float(_s_t[i])) * clampf(_s_from[i].distance_to(at) * 0.3, 0.02, 0.06)
			_c_state[i] = true
			return _c_pos[i]
	# inertialize_update toward the lock point (or the clip's foot)
	var r := BoyInertia.decay(_c_off_p[i], _c_off_v[i], lerpf(LOCK_HALFLIFE, LOCK_HALFLIFE_RUN, maxf(smoothstep(2.0, 5.5, speed), hurries)), dt)
	_c_off_p[i] = r[0]
	_c_off_v[i] = r[1]
	var goal := _c_point[i] if _c_lock[i] else input
	_c_pos[i] = goal + _c_off_p[i]
	_c_vel[i] = (Vector3.ZERO if _c_lock[i] else input_vel) + _c_off_v[i]
	# a turn frees one foot at a time (the other stays planted): he steps
	# round, he does not hop
	var turned: bool = absf(angle_difference(_c_yaw[i], yaw)) > TURN_UNLOCK and _c_lock[1 - i]
	var off := (_c_point[i] - input).length()
	var settles: bool = standing > SETTLE_AFTER and off > SETTLE_FROM and _c_lock[1 - i]
	var steps: bool = off > UNLOCK_RADIUS and _c_lock[1 - i] or turned or settles
	var free_from := UNLOCK_RADIUS * (1.0 + 0.6 * steps_over)      # (in a fight one clear step, not a shuffle)
	if standing > 0.0 and absf(round_rest) > 0.05:
		# (he goes round: the foot that will be further behind him in the end)
		steps = _c_lock[1 - i] and _is_behind(i, yaw) > ROUND_FROM and _is_behind(i, yaw) > _is_behind(1 - i, yaw) + (-0.1 if (i == 0) == (round_rest > 0.0) else 0.1)
		free_from = UNLOCK_RADIUS * 1.6
		turned = false
	if _c_lock[i] and standing > 0.0 and input_state and steps:
		_c_lock[i] = false
		_s_t[i] = 0.0
		_s_long[i] = STEP_TIME if absf(round_rest) < ROUND_FROM else ROUND_TIME
		_s_from[i] = _c_pos[i]
		return _c_pos[i]
	var unlock: bool = _c_lock[i] and (off > free_from or turned or _over[i])
	if not _c_lock[i]:
		_c_free_t[i] += dt
	var restep: bool = not _c_lock[i] and _c_state[i] and input_state and _c_free_t[i] > RESTEP and _c_off_p[i].length() < 0.02
	if (not _c_state[i] and input_state) or restep:
		_c_lock[i] = true
		_c_point[i] = _c_pos[i]
		# inertialize_transition(src = input, dst = lock point at rest), with
		# one change: the ground stops the heel (an impulse), so the landing
		# velocity is not carried into the spring (Holden carries it, which
		# lets the planted foot glide ~v0 / (e y) ~ 5 cm and come back)
		_c_off_p[i] = (input + _c_off_p[i]) - _c_point[i]
		_c_off_v[i] = Vector3.ZERO
		_c_yaw[i] = yaw
		if restep:
			_c_state[i] = input_state
			return _c_pos[i]
		locks += 1
		var heading := Combat.flat(-_mx.basis.z).normalized()
		stepped.emit(i, Vector3(_c_point[i].x, _mx.origin.y, _c_point[i].z), heading, speed)
	elif (_c_lock[i] and _c_state[i] and not input_state) or unlock:
		_c_lock[i] = false
		_c_free_t[i] = 0.0
		# inertialize_transition(src = lock point at rest, dst = input)
		_c_off_p[i] = (_c_point[i] + _c_off_p[i]) - input
		_c_off_v[i] = (_c_off_v[i] - input_vel).limit_length(FREE_SPEED)
	_c_state[i] = input_state
	return _c_pos[i]
