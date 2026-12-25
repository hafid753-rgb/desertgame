class_name BoyRide
extends SkeletonModifier3D
## He rides his sword as a skater rides.
##
## The poses are a real skateboarder's (CMU motion capture, subject 134, laid
## on the boy by tools/moves): a calm cruise with loose knees, the way down
## into a deep tuck, arms spread in a turn, and a jump. BoyModel measures what
## the board does to him (springs on the measured acceleration, see "rider
## dynamics" there) and this blends the poses by it:
##   * crouch 0..1 reads the tuck clip by DEPTH, not by time: the springs in
##     his knees move him along it
##   * arms 0..1 lays the spread arms over the trunk (hard turns, wobbles,
##     braking)
##   * air 0..1 and air_u read the jump by the phase of the flight
## On top, what depends on this turn and this slope: the hips go in on a turn
## towards his toes and sit back on one towards his heels, the trunk folds
## against the lean, the head keeps level and looks where he is going. And he
## sits down into his knees until both feet reach the blade: down a slope it falls
## away from under the front one, which hung 5 cm over it at the end of a straight leg.
## The skeleton looks along the way he goes (+Z); he stands sideways in it,
## left foot in front, chest to his right (-X).

const NOSE := Vector3(0, 0, 1)
const PITCH := Vector3(1, 0, 0)          # +angle: the trunk goes down towards the nose
const UPPER: Array[String] = ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]
const ARMS: Array[String] = ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]

var model: Node3D
# --- what BoyModel sets every tick
var crouch := 0.3
var arms := 0.0
var air := 0.0
var air_u := 0.5
var fa := 0.0                 # the trunk pitched towards the nose (rad)
var bank := 0.0               # the whole body's lean, already on the rig (rad, + = to his right)
var look := Vector2.ZERO      # yaw (+ = left), pitch (+ = up) from straight ahead
var swing := 0.0              # the arms wind up against a change of turn (rad)
var feet: Array[Node3D] = []  # where they stand on the blade, left and right ...
var on := 0.0                 # ... and how much they do, 0..1
## No leg is stretched farther than this, as a share of its length; and he sits
## down for it by so much at most (m).
const REACH := 0.93
const SITS := 0.24

var _lib := {}
var _ids: PackedInt32Array = []
var _up: PackedByteArray = []            # 1 trunk, 2 arm, 0 the rest
var _bone := {}
var _t := 0.0


## Takes the four clips out of the library: per bone its track in each.
func take(anim: AnimationPlayer, sk: Skeleton3D) -> void:
	for n in ["Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"] + UPPER:
		var b := sk.find_bone(n)
		if b < 0:
			continue
		_ids.append(b)
		_up.append(2 if n in ARMS else (1 if n in UPPER else 0))
		_bone[n] = b
	for c in ["RideCruise", "RideCrouch", "RideArms", "RideJump"]:
		var a := anim.get_animation("moves/" + c)
		var tr := PackedInt32Array()
		for b in _ids:
			tr.append(a.find_track(NodePath("%GeneralSkeleton:" + sk.get_bone_name(b)), Animation.TYPE_ROTATION_3D))
		_lib[c] = [a, tr, a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D), a.length]


func start() -> void:
	_t = 0.0


static func _rot(sk: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if absf(angle) < 1e-5:
		return
	var parent := sk.get_bone_parent(bone)
	var pg := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bone, (pg.inverse() * Quaternion(axis, angle) * pg * sk.get_bone_pose_rotation(bone)).normalized())


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or _lib.is_empty():
		return
	_t += dt
	var cr: Array = _lib["RideCruise"]
	var tk: Array = _lib["RideCrouch"]
	var ar: Array = _lib["RideArms"]
	var ju: Array = _lib["RideJump"]
	var tc := fposmod(_t, cr[3])
	var ta := fposmod(_t * 0.8, ar[3])
	var d := clampf(crouch, 0.0, 1.0)
	var td: float = d * (float(tk[3]) - 0.001)
	var wd := smoothstep(0.02, 0.4, d)
	var tj: float = clampf(air_u, 0.0, 1.0) * (float(ju[3]) - 0.001)
	var wa := clampf(arms, 0.0, 1.0)
	for k in _ids.size():
		var q: Quaternion = (cr[0] as Animation).rotation_track_interpolate(cr[1][k], tc)
		if wd > 0.0:
			q = q.slerp((tk[0] as Animation).rotation_track_interpolate(tk[1][k], td), wd)
		if wa > 0.0 and _up[k] > 0:
			q = q.slerp((ar[0] as Animation).rotation_track_interpolate(ar[1][k], ta), wa * (1.0 if _up[k] == 2 else 0.35 * (1.0 - d)))
		if air > 0.0:
			q = q.slerp((ju[0] as Animation).rotation_track_interpolate(ju[1][k], tj), air)
		sk.set_bone_pose_rotation(_ids[k], q)
	var h: Vector3 = (cr[0] as Animation).position_track_interpolate(cr[2], tc)
	if wd > 0.0:
		h = h.lerp((tk[0] as Animation).position_track_interpolate(tk[2], td), wd)
	if air > 0.0:
		h = h.lerp((ju[0] as Animation).position_track_interpolate(ju[2], tj), air)
	h *= sk.motion_scale
	# the hips in a turn: over his toes on one side, sat back over his heels on the other
	var b := clampf(bank / 0.5, -1.0, 1.0)
	var toe := maxf(b, 0.0)
	var heel := maxf(-b, 0.0)
	h += Vector3(-0.13 * toe + 0.10 * heel, 0.02 * toe - 0.07 * heel, clampf(fa, -0.5, 0.5) * 0.16)
	sk.set_bone_pose_position(_bone["Hips"], h)
	# the trunk: over the front foot with the push, folded against the lean, turned into the turn
	_rot(sk, _bone["Spine"], PITCH, fa * 0.45)
	_rot(sk, _bone["Chest"], PITCH, fa * 0.35)
	# (towards his toes he does not bow into the turn: the hips lead, the
	# back stays long, all the more the deeper the recorded tuck folds him)
	var long := toe * (0.35 + 0.45 * d)
	_rot(sk, _bone["Hips"], NOSE, -0.45 * long)
	if on > 0.0 and feet.size() == 2:
		h.y -= _sits(sk) * on
		sk.set_bone_pose_position(_bone["Hips"], h)
	_rot(sk, _bone["Spine"], NOSE, 0.30 * heel - 0.40 * long)
	_rot(sk, _bone["Chest"], NOSE, -bank * 0.22 - 0.25 * long)
	_rot(sk, _bone["UpperChest"], Vector3.UP, look.x * 0.28)
	if absf(swing) > 0.001:
		_rot(sk, _bone["Chest"], Vector3.UP, -swing * 0.5)
		_rot(sk, _bone["LeftUpperArm"], PITCH, -swing * 0.6)
		_rot(sk, _bone["RightUpperArm"], PITCH, swing * 0.6)
	# the head: level, and where he is going
	_rot(sk, _bone["Neck"], Vector3.UP, look.x * 0.30)
	_rot(sk, _bone["Head"], Vector3.UP, look.x * 0.42)
	_rot(sk, _bone["Neck"], NOSE, -bank * 0.22)
	_rot(sk, _bone["Head"], NOSE, -bank * 0.30)
	_rot(sk, _bone["Neck"], PITCH, -fa * 0.35 - look.y * 0.4)
	_rot(sk, _bone["Head"], PITCH, -fa * 0.35 - look.y * 0.6)


## How far his hips have to come down so that both feet reach the blade (m).
func _sits(sk: Skeleton3D) -> float:
	var inv := sk.global_transform.affine_inverse()
	var most := 0.0
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var hip := sk.get_bone_global_pose(_bone[side + "UpperLeg"]).origin
		var knee := sk.get_bone_global_pose(_bone[side + "LowerLeg"]).origin
		var ankle := sk.get_bone_global_pose(_bone[side + "Foot"]).origin
		var leg := (hip.distance_to(knee) + knee.distance_to(ankle)) * REACH
		var to := inv * feet[i].global_position - hip
		var across := Vector2(to.x, to.z).length()
		var by := -to.y - sqrt(maxf(leg * leg - across * across, 0.0))
		most = maxf(most, 0.5 * (by + sqrt(by * by + 0.0009)))        # (it sets in softly)
	return minf(most, SITS)
