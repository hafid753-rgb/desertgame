class_name AglsRifleLayer
extends SkeletonModifier3D
## The Rifle overlay state of AGLS (ALS v4 layering), on the boy's rig.
##
## OVERLAY (before the foot plant): the upper body takes AGLS's rifle pose
## clips over whatever the base layer plays: Relaxed / Ready from
## ALS_Props_Rifle_Poses (stand: frames 0 / 9, crouch: 2 / 4), Aiming from
## ALS_Props_Rifle_Aim_Sweep(_Crouched) sampled at AimSweepTime, actions
## (reload, shot recoil) on top. Then ALS's spine rotation: the aim yaw / 4
## on each of Spine, Chest, UpperChest, Neck.
##   AimSweepTime = MapRangeClamped(AimingAngle.Pitch, -90, 90, 1, 0)
##   SpineRotation.Yaw = AimingAngle.Yaw / 4
## (UHelpfulFunctionsBPLibrary::UpdateAimingValues, AGLS)
## HANDS (last): ALS hand IK. The clips carry the hand targets as the
## mannequin's ik_hand_r / ik_hand_l bones (the arm bones of the overlay
## poses are not on the weapon); they are evaluated from the same clips at
## the same times, taken relative to UpperChest, scaled to the boy's arms,
## and both arms are solved onto them. The weapon rides AGLS's
## hand_RifleSocket on the solved right hand.

## GRIP (after every other pose layer, inertialization included): the
## weapon rides the final right hand, and the left hand is put exactly on the
## AK's handguard where AGLS's AK-47 poses hold it (the grip relative to the
## gun, from ALS_Props_Rifle_AK-47_Poses: the overlay AGLS assigns the AK in
## RifleDefinition_AK47), so no later layer can move a hand off the gun.
enum Phase { OVERLAY, HANDS, GRIP }

## AGLS's AK-47 overlay poses (RifleDefinition_AK47 -> OverlayPosesPart01):
## the generic rifle poses hold the support hand ~20 cm further back, on an
## M4-length handguard (on the AK that is the magazine well).
const POSES := "agls_rifle/ALS_Props_Rifle_AK-47_Poses"
const SWEEP := "agls_rifle/ALS_Props_Rifle_Aim_Sweep"
const SWEEP_C := "agls_rifle/ALS_Props_Rifle_Aim_Sweep_Crouched"
const F_RELAXED := 0.0
const F_READY := 9.0
const F_RELAXED_C := 2.0
const F_READY_C := 4.0
const FPS := 30.0
## Bone weights of the overlay (ALS layering curves, flattened per bone).
const LAYER := {
	"Spine": 0.55, "Chest": 0.7, "UpperChest": 0.85, "Neck": 0.6, "Head": 0.5,
	"LeftShoulder": 1.0, "LeftUpperArm": 1.0, "LeftLowerArm": 1.0, "LeftHand": 1.0,
	"RightShoulder": 1.0, "RightUpperArm": 1.0, "RightLowerArm": 1.0, "RightHand": 1.0,
}
const SPINE_ROT := ["Spine", "Chest", "UpperChest", "Neck"]

var phase := Phase.OVERLAY
var model: BoyModel
var rifle: Node3D
var aim_point := Vector3.INF
var aiming := 0.0           # 0..1: blend to the aim sweep
var ready_amount := 1.0     # 0 relaxed .. 1 ready (when not aiming)
var crouched := 0.0         # 0 stand .. 1 crouch pose set
var spine_weight := 1.0     # 0 in cover: the cover clip keeps the trunk
var action := ""            # an AGLS clip over the upper body (reload, recoil)
var action_t := 0.0
var action_w := 0.0
var left_ik := 1.0
var socket := Transform3D.IDENTITY   # hand_RifleSocket relative to RightHand
var solved_left := Vector3.ZERO      # the left wrist after the hands IK (tests)
var solved_hand := Vector3.ZERO      # the right wrist the weapon was placed on (tests)
## Blends the rifle from the hand to this transform (slung on the back while
## the layer fades out for a climb or a roll).
var rifle_to := Transform3D.IDENTITY
var rifle_to_w := 0.0
var source: AglsRifleLayer           # HANDS reads the overlay's blend from it

var _ids := {}
var _tracks := {}           # clip -> {bone: track index}
var _fingers: Array[String] = []


func _ready() -> void:
	var sk := get_skeleton()
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		_ids[n] = i
		if n.contains("Thumb") or n.contains("Index") or n.contains("Middle") or n.contains("Ring") or n.contains("Little"):
			_fingers.append(n)


func _anim(clip: String) -> Animation:
	return model.anim.get_animation(clip) if model.anim.has_animation(clip) else null


func _track_map(clip: String) -> Dictionary:
	if not _tracks.has(clip):
		var m := {}
		var a := _anim(clip)
		if a:
			for t in a.get_track_count():
				if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
					m[String(a.track_get_path(t).get_concatenated_subnames())] = t
		_tracks[clip] = m
	return _tracks[clip]


## A bone's local rotation in an AGLS clip at a time (or null).
func _sample(clip: String, bone: String, t: float):
	var tm := _track_map(clip)
	if not tm.has(bone):
		return null
	var a := _anim(clip)
	return a.rotation_track_interpolate(tm[bone], clampf(t, 0.0, a.length))


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null or _ids.is_empty():
		return
	if phase == Phase.OVERLAY:
		_overlay(sk)
	elif phase == Phase.HANDS:
		_hands(sk)
	else:
		_grip(sk)


func _fwd() -> Vector3:
	var f := -model.global_basis.z
	f.y = 0.0
	return f.normalized()


## AGLS UpdateAimingValues: the aim angle relative to the actor.
func aiming_angle() -> Vector2:
	if aim_point == Vector3.INF:
		return Vector2.ZERO
	var sk := get_skeleton()
	var chest := (sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])).origin
	var to := aim_point - chest
	var fwd := _fwd()
	var flat := Vector3(to.x, 0, to.z).normalized()
	var yaw := rad_to_deg(atan2(fwd.cross(flat).y, fwd.dot(flat)))
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	return Vector2(yaw, pitch)


func _overlay(sk: Skeleton3D) -> void:
	var ang := aiming_angle()
	var sweep_t := remap(clampf(ang.y, -90.0, 90.0), -90.0, 90.0, 1.0, 0.0)
	var sw := SWEEP_C if crouched > 0.5 else SWEEP
	var sweep_len := _anim(sw).length if _anim(sw) else 1.0
	var bones: Array[String] = []
	bones.assign(LAYER.keys())
	bones.append_array(_fingers)
	for b in bones:
		if not _ids.has(b):
			continue
		var id: int = _ids[b]
		var relaxed = _sample(POSES, b, lerpf(F_RELAXED, F_RELAXED_C, crouched) / FPS)
		var readyq = _sample(POSES, b, lerpf(F_READY, F_READY_C, crouched) / FPS)
		if relaxed == null or readyq == null:
			continue
		var q: Quaternion = (relaxed as Quaternion).slerp(readyq, ready_amount)
		var aimq = _sample(sw, b, sweep_t * sweep_len)
		if aimq != null and aiming > 0.001:
			q = q.slerp(aimq, aiming)
		if action != "" and action_w > 0.001:
			var aq = _sample(action, b, action_t)
			if aq != null:
				q = q.slerp(aq, action_w)
		var w: float = LAYER.get(b, 1.0)
		if b in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
			w *= spine_weight
		var base := sk.get_bone_pose_rotation(id)
		sk.set_bone_pose_rotation(id, base.slerp(q, w))
	# ALS spine rotation: yaw / 4 on four bones, around the actor's up
	var yaw := deg_to_rad(clampf(ang.x, -89.0, 89.0)) / 4.0 * maxf(aiming, ready_amount * 0.5)
	if absf(yaw) > 1e-4:
		for b in SPINE_ROT:
			_rotate_global(sk, _ids[b], Vector3.UP, yaw)


func _rotate_global(sk: Skeleton3D, id: int, axis: Vector3, angle: float) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var g := (sk.global_transform * sk.get_bone_global_pose(id)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * Quaternion(axis.normalized(), angle) * g).normalized())


func _hands(sk: Skeleton3D) -> void:
	if rifle == null:
		return
	if source:
		aim_point = source.aim_point
		aiming = source.aiming
		ready_amount = source.ready_amount
		crouched = source.crouched
		action = source.action
		action_t = source.action_t
		action_w = source.action_w
	var uc := sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])
	uc = uc.orthonormalized()
	# ALS hand IK: the clip's own ik_hand_r / ik_hand_l (relative to
	# UpperChest, profile axes), for the same blend the overlay used
	var tg := ik_targets()
	var k := _arm_scale(sk)
	var fwd := _fwd()
	var side := fwd.cross(Vector3.UP)
	var inv := sk.global_transform.affine_inverse()
	var comp := _component(sk)
	var want_r := _want(uc, comp, tg, "r", k)
	var rsh := (sk.global_transform * sk.get_bone_global_pose(_ids["RightUpperArm"])).origin
	BoyLimbIK._solve(sk, _ids["RightUpperArm"], _ids["RightLowerArm"], _ids["RightHand"], inv * want_r.origin, inv * (rsh + Vector3.DOWN * 0.5 + side * 0.25))
	_set_global_basis(sk, _ids["RightHand"], want_r.basis)
	var hand := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var at := hand.orthonormalized() * socket
	rifle.global_transform = at.interpolate_with(rifle_to, rifle_to_w) if rifle_to_w > 0.0 else at
	solved_hand = hand.origin
	if left_ik > 0.001:
		var want_l := _want(uc, comp, tg, "l", k)
		var lsh := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"])).origin
		var lh := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).origin
		BoyLimbIK._solve(sk, _ids["LeftUpperArm"], _ids["LeftLowerArm"], _ids["LeftHand"], inv * lh.lerp(want_l.origin, left_ik), inv * (lsh + Vector3.DOWN * 0.5 - side * 0.2))
		var lg := (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).basis.get_rotation_quaternion()
		_set_global_basis(sk, _ids["LeftHand"], Basis(lg.slerp(want_l.basis.get_rotation_quaternion(), left_ik)))
	solved_left = (sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"])).origin


## The support hand on the gun: AGLS's AK-47 ready pose, left wrist relative
## to the right (the gun rides the right hand), in the profile's hand axes.
## Unscaled: the gun is its real size whatever the arms.
var _left_grip := Transform3D.IDENTITY
var _left_grip_ok := false
func left_grip() -> Transform3D:
	if not _left_grip_ok:
		var t := _ik_of(POSES, F_READY / FPS)
		_left_grip = (t["rc"] as Transform3D).orthonormalized().affine_inverse() * (t["lc"] as Transform3D).orthonormalized()
		_left_grip_ok = true
	return _left_grip


## How an AK is held, aimed: the butt plate in the right shoulder pocket
## (just inside the shoulder joint), the bore on the line to the target, the
## rifle upright; the firing hand high on the pistol grip (AGLS's
## hand_RifleSocket, inverted); the support hand on the handguard where
## AGLS's AK poses put it, slid back toward the receiver only as far as the
## arm needs to reach it. Relaxed and ready keep AGLS's own carry.
const BUTT := Vector3(0.0, 0.037, -0.307)    # butt plate centre, rifle space
const POCKET_IN := 0.05                      # m inside the shoulder joint
const POCKET_FWD := 0.02
const POCKET_DOWN := 0.03
const GUARD_SLIDE := 0.16                    # m the support hand may slide back
## A shouldered rifle blades the torso: the trunk turns toward the firing
## side so the support shoulder comes forward to the handguard; the neck and
## head turn back so the eyes stay on the target (over the sights).
const BLADE := deg_to_rad(32.0)
const CHEEK := deg_to_rad(14.0)
const BLADE_SPLIT := {"Spine": 0.3, "Chest": 0.35, "UpperChest": 0.35}


func _grip(sk: Skeleton3D) -> void:
	if rifle == null or source == null or not source.active:
		return
	var g := sk.global_transform
	var inv := g.affine_inverse()
	var fwd := _fwd()
	var side := fwd.cross(Vector3.UP)             # the body's right
	var hand := (g * sk.get_bone_global_pose(_ids["RightHand"])).orthonormalized()
	var gun := hand * source.socket
	var aim_w := smoothstep(0.0, 1.0, source.aiming)
	if aim_w > 0.001:
		for b in BLADE_SPLIT:
			_rotate_global(sk, _ids[b], Vector3.UP, -BLADE * aim_w * float(BLADE_SPLIT[b]))
		_rotate_global(sk, _ids["Neck"], Vector3.UP, BLADE * aim_w * 0.55)
		_rotate_global(sk, _ids["Head"], Vector3.UP, BLADE * aim_w * 0.45)
		# cheek down onto the stock: the eye comes over the sights
		_rotate_global(sk, _ids["Neck"], side, -CHEEK * 0.4 * aim_w)
		_rotate_global(sk, _ids["Head"], side, -CHEEK * 0.6 * aim_w)
		var rsh := (g * sk.get_bone_global_pose(_ids["RightUpperArm"])).origin
		var pocket := rsh - side * POCKET_IN + fwd * POCKET_FWD + Vector3.DOWN * POCKET_DOWN
		var d := gun.basis.z.normalized()
		if source.aim_point != Vector3.INF:
			d = (source.aim_point - pocket).normalized()
		var x := Vector3.UP.cross(d).normalized()
		var shouldered := Basis(x, d.cross(x).normalized(), d)
		var aimed := Transform3D(shouldered, pocket - shouldered * BUTT)
		gun = gun.interpolate_with(aimed, aim_w)
		# the firing hand to the grip of the shouldered rifle
		var want_r := gun * source.socket.affine_inverse()
		BoyLimbIK._solve(sk, _ids["RightUpperArm"], _ids["RightLowerArm"], _ids["RightHand"], inv * want_r.origin, inv * (rsh + Vector3.DOWN * 0.5 + side * 0.3))
		_set_global_basis(sk, _ids["RightHand"], want_r.basis)
		hand = (g * sk.get_bone_global_pose(_ids["RightHand"])).orthonormalized()
		gun = hand * source.socket
	solved_hand = hand.origin
	butt = gun * BUTT
	var away := source.rifle_to_w
	rifle.global_transform = gun.interpolate_with(source.rifle_to, away) if away > 0.0 else gun
	var w := source.left_ik * (1.0 - away)
	if w <= 0.001:
		return
	var want := hand * left_grip()
	var lh := (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin
	var lsh := (g * sk.get_bone_global_pose(_ids["LeftUpperArm"])).origin
	# along the handguard toward the receiver until the arm reaches
	var reach := (g * sk.get_bone_global_pose(_ids["LeftLowerArm"])).origin.distance_to(lsh) \
		+ (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin.distance_to((g * sk.get_bone_global_pose(_ids["LeftLowerArm"])).origin)
	var back := -gun.basis.z.normalized()
	var over := lsh.distance_to(want.origin) - reach * 0.97
	if over > 0.0:
		var t := 0.0
		for i in 8:
			t += GUARD_SLIDE / 8.0
			if lsh.distance_to(want.origin + back * t) <= reach * 0.97:
				break
		want.origin += back * t
	BoyLimbIK._solve(sk, _ids["LeftUpperArm"], _ids["LeftLowerArm"], _ids["LeftHand"], inv * lh.lerp(want.origin, w), inv * (lsh + Vector3.DOWN * 0.5 - side * 0.2))
	var lg := (g * sk.get_bone_global_pose(_ids["LeftHand"])).basis.get_rotation_quaternion()
	_set_global_basis(sk, _ids["LeftHand"], Basis(lg.slerp(want.basis.get_rotation_quaternion(), w)))
	solved_left = (g * sk.get_bone_global_pose(_ids["LeftHand"])).origin
	grip_error = solved_left.distance_to(want.origin)
	grip_reach = lsh.distance_to(want.origin) / reach


var butt := Vector3.ZERO     # the butt plate after the grip (tests)
var grip_error := 0.0     # the left wrist's distance from its grip (tests)
var grip_reach := 0.0


func _set_global_basis(sk: Skeleton3D, id: int, b: Basis) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * b.orthonormalized().get_rotation_quaternion()).normalized())


## A hand target: chest-relative when relaxed / in cover, component space
## when aiming (blended by the aim weight).
func _want(uc: Transform3D, comp: Transform3D, tg: Dictionary, side: String, k: float) -> Transform3D:
	var chest: Transform3D = tg[side]
	chest.origin *= k
	var a := uc * chest
	var c: Transform3D = tg[side + "c"]
	var b := Transform3D(comp.basis * c.basis, comp * (c.origin * _comp_scale))
	return a.interpolate_with(b, smoothstep(0.0, 1.0, aiming))


## The boy's component space against the mannequin's: his skeleton's frame,
## positions scaled by the hips' rest height.
func _component(sk: Skeleton3D) -> Transform3D:
	var gs: Skeleton3D = _ghost()["sk"]
	var h := sk.get_bone_global_rest(_ids["Hips"]).origin.y / gs.get_bone_global_rest(gs.find_bone("Hips")).origin.y
	_comp_scale = h * sk.global_transform.basis.get_scale().y
	return sk.global_transform.orthonormalized()


## The boy's arms against the AGLS mannequin's (the IK offsets scale by it).
var _k := 0.0
var _comp_scale := 1.0
func _arm_scale(sk: Skeleton3D) -> float:
	if _k == 0.0:
		var a := sk.get_bone_global_rest(_ids["RightUpperArm"]).origin.distance_to(sk.get_bone_global_rest(_ids["RightLowerArm"]).origin) \
			+ sk.get_bone_global_rest(_ids["RightLowerArm"]).origin.distance_to(sk.get_bone_global_rest(_ids["RightHand"]).origin)
		var g := _ghost()
		var gs: Skeleton3D = g["sk"]
		var b := gs.get_bone_global_rest(gs.find_bone("RightUpperArm")).origin.distance_to(gs.get_bone_global_rest(gs.find_bone("RightLowerArm")).origin) \
			+ gs.get_bone_global_rest(gs.find_bone("RightLowerArm")).origin.distance_to(gs.get_bone_global_rest(gs.find_bone("RightHand")).origin)
		_k = a / b if b > 0.0 else 1.0
	return _k


# --- the AGLS mannequin's IK bones, evaluated from the clips ------------------------

static var _ghost_cache := {}
## The retargeted AGLS skeleton (rests, parents, motion scale), loaded once.
static func _ghost() -> Dictionary:
	if _ghost_cache.is_empty():
		# kept out of the tree for the life of the game (rests and parents only)
		var src := (load(AglsLibrary.SETS["agls_rifle"]) as PackedScene).instantiate()
		var sk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		_ghost_cache["src"] = src
		_ghost_cache["sk"] = sk
		_ghost_cache["scale"] = sk.motion_scale
	return _ghost_cache


## A bone's transform in skeleton space for a clip at a time (FK through its
## parents: animated tracks where the clip has them, rests elsewhere).
func _clip_global(clip: String, bone: String, t: float, cache: Dictionary) -> Transform3D:
	var key := bone
	if cache.has(key):
		return cache[key]
	var g := _ghost()
	var gs: Skeleton3D = g["sk"]
	var id := gs.find_bone(bone)
	var local := gs.get_bone_rest(id)
	var a := _anim(clip)
	if a:
		var path := NodePath("%GeneralSkeleton:" + bone)
		var rt := a.find_track(path, Animation.TYPE_ROTATION_3D)
		var pt := a.find_track(path, Animation.TYPE_POSITION_3D)
		if rt >= 0:
			local.basis = Basis(a.rotation_track_interpolate(rt, clampf(t, 0.0, a.length)))
		if pt >= 0:
			local.origin = a.position_track_interpolate(pt, clampf(t, 0.0, a.length)) * float(g["scale"])
	var parent := gs.get_bone_parent(id)
	var out := local if parent < 0 else _clip_global(clip, gs.get_bone_name(parent), t, cache) * local
	cache[key] = out
	return out


## ik_hand_r / ik_hand_l of one clip pose, relative to UpperChest, turned
## into the profile hands' axes (the ik bones keep Unreal's: at rest they
## coincide with hand_r / hand_l, so the fix is their rest difference).
func _ik_of(clip: String, t: float) -> Dictionary:
	var c := {}
	var uc := _clip_global(clip, "UpperChest", t, c).orthonormalized().affine_inverse()
	var fix := _axis_fix()
	var r: Transform3D = _clip_global(clip, "ik_hand_r", t, c) * (fix["r"] as Transform3D)
	var l: Transform3D = _clip_global(clip, "ik_hand_l", t, c) * (fix["l"] as Transform3D)
	# chest-relative (follows the body) and component space (ALS: the ik
	# bones are children of root, the weapon line is the character's)
	return {"r": uc * r, "l": uc * l, "rc": r, "lc": l}


static var _fix := {}
static func _axis_fix() -> Dictionary:
	if _fix.is_empty():
		var gs: Skeleton3D = _ghost()["sk"]
		for side in [["r", "ik_hand_r", "RightHand"], ["l", "ik_hand_l", "LeftHand"]]:
			var ik := gs.get_bone_global_rest(gs.find_bone(side[1]))
			var hand := gs.get_bone_global_rest(gs.find_bone(side[2]))
			_fix[side[0]] = Transform3D(ik.basis.inverse() * hand.basis, Vector3.ZERO)
	return _fix


func _blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w <= 0.0:
		return a
	if w >= 1.0:
		return b
	var out := {}
	for k in a:
		out[k] = (a[k] as Transform3D).interpolate_with(b[k], w)
	return out


## The hand targets for the current overlay blend (relaxed / ready / aim /
## action), exactly as the overlay chose its poses.
func ik_targets() -> Dictionary:
	var ang := aiming_angle()
	var sweep_t := remap(clampf(ang.y, -90.0, 90.0), -90.0, 90.0, 1.0, 0.0)
	var sw := SWEEP_C if crouched > 0.5 else SWEEP
	var sweep_len := _anim(sw).length if _anim(sw) else 1.0
	var relaxed := _ik_of(POSES, lerpf(F_RELAXED, F_RELAXED_C, crouched) / FPS)
	var readyp := _ik_of(POSES, lerpf(F_READY, F_READY_C, crouched) / FPS)
	var out := _blend(relaxed, readyp, ready_amount)
	out = _blend(out, _ik_of(sw, sweep_t * sweep_len), aiming)
	if action != "" and action_w > 0.001:
		out = _blend(out, _ik_of(action, action_t), action_w)
	return out


## hand_RifleSocket (AGLS skeleton) expressed relative to the profile's
## RightHand: from the mannequin's socket (sockets.json, mannequin space) and
## the retargeted mannequin skeleton's RightHand rest.
static var _socket_cache := {}
static func socket_relative(name: String = "hand_RifleSocket") -> Transform3D:
	if _socket_cache.has(name):
		return _socket_cache[name]
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/art/third_party/agls/sockets.json"))
	var m: Array = js[name]["global"]
	# row-major 4x4 (glTF/mannequin space)
	var b := Basis(Vector3(m[0], m[4], m[8]), Vector3(m[1], m[5], m[9]), Vector3(m[2], m[6], m[10]))
	var g := Transform3D(b, Vector3(m[3], m[7], m[11]))
	var src := (load(AglsLibrary.SETS["agls_rifle"]) as PackedScene).instantiate()
	var sk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hand := sk.get_bone_global_rest(sk.find_bone("RightHand"))
	var rel := hand.affine_inverse() * g
	src.free()
	_socket_cache[name] = rel
	return rel


## Puts the AGLS rifle layers on a BoyModel: its animation sets, the
## overlay before the foot plant, the hands just before the blade tracker
## (which must stay last). Returns [overlay, hands].
static func equip(model: BoyModel, weapon: Node3D) -> Array:
	AglsLibrary.attach(model)
	var overlay := AglsRifleLayer.new()
	overlay.phase = Phase.OVERLAY
	var hands := AglsRifleLayer.new()
	hands.phase = Phase.HANDS
	hands.socket = socket_relative()
	hands.source = overlay
	for r in [overlay, hands]:
		r.model = model
		r.rifle = weapon
		model.skel.add_child(r)
	var plant_i := 0
	for c in model.skel.get_children():
		if c is BoyFootPlant:
			plant_i = c.get_index()
	model.skel.move_child(overlay, plant_i)
	model.skel.move_child(hands, model.skel.get_child_count() - 2)
	var grip := AglsRifleLayer.new()
	grip.name = "RifleGrip"
	grip.phase = Phase.GRIP
	grip.model = model
	grip.rifle = weapon
	grip.source = hands
	model.skel.add_child(grip)
	return [overlay, hands]


## Plays an AGLS clip over the upper body (reload, shot recoil).
func play_action(clip: String) -> void:
	action = clip
	action_t = 0.0
	action_w = 1.0


func tick_action(delta: float, fade_after: float = INF) -> void:
	if action == "":
		return
	action_t += delta
	var a := _anim(action)
	var length := a.length if a else 0.0
	var end := minf(length, fade_after)
	if action_t > end:
		action_w = maxf(0.0, action_w - delta * 6.0)
		if action_w <= 0.0:
			action = ""
