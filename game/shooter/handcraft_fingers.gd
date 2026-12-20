class_name HandcraftFingers
extends SkeletonModifier3D
## The animation's fingers retargeted onto his hands by Handcraft's hand
## retarget (github.com/kevintngo/handcraft, retarget/adapter.js, MIT,
## (c) 2026 Kevin Ngo: axes(), adapter() and track(); ported to GDScript).
##
## Every AGLS clip carries the UE mannequin's finger rotations. Played as
## locals under his own finger rests they came out wrong: his support
## fingers lay flat over the handguard, his right hand clawed beside the
## pistol grip, and his fingers splayed on a ledge. The import's Fix
## Silhouette aligns bone directions but not their rolls or the fingers'
## curl axes, so the mannequin's curls bent his fingers the wrong way.
##
## Handcraft's adapter matches hands by anatomy instead. On each skeleton's
## reference pose (the mannequin's Unreal rest; his rest):
##   palm frame   x from the wrist to between the middle and ring knuckles,
##                z = x cross (index knuckle - little knuckle), y = z cross x
##   bone frames  x along each finger bone, the palm's y as the second axis
##   align        = palm_his * palm_source^-1
##   fix[i]       = rest_source[i]^-1 * frame_source[i] * frame_his[i]^-1
## and per frame, for the source's finger rotations relative to its hand
## (rel[i]):
##   delta[i]     = align * rest_source[hand] * rel[i] * fix[i]
##   local_his[i] = rest_his[parent]^-1 * delta[parent]^-1 * delta[i] * rest_his[i]
## Not ported: its fitter, which only turns neighbouring fingers apart where
## a target's fingers are thicker; and its clip library: its takes hold a
## rod, a case handle and a climbing jug, and on the AK and a flat ledge they
## closed the fingers into the gun and the stone, where AGLS's own poses
## (retargeted) hold the trigger discipline and drape over the edge.
##
## Runs in AglsMan's stack after every layer that writes fingers, so every
## finger rotation it reads (base clips, the rifle overlay, cover, climbing)
## is AGLS's, and before the contact layer, which reads his fingertips.

## The profile's bones in Handcraft's canonical order (hand, then index,
## middle, ring, little, thumb, proximal to distal).
const DIGITS := ["Index", "Middle", "Ring", "Little", "Thumb"]
const LINKS := ["Proximal", "Intermediate", "Distal"]
const THUMB := ["Metacarpal", "Proximal", "Distal"]


## The profile's 16 hand bones for "l" / "r" in canonical order.
static func target_bones(side: String) -> Array:
	var s := "Left" if side == "l" else "Right"
	var out := [s + "Hand"]
	for d in DIGITS:
		for k in 3:
			out.append(s + d + (THUMB[k] if d == "Thumb" else LINKS[k]))
	return out


static func _basis(forward: Vector3, radial: Vector3) -> Quaternion:
	var x := forward.normalized()
	var z := x.cross(radial).normalized()
	var y := z.cross(x)
	return Basis(x, y, z).get_rotation_quaternion()


## The palm frame (adapter.js axes()) from the wrist and the index, middle,
## ring and little knuckles; origin between the middle and ring knuckles.
static func palm(p: Array) -> Transform3D:
	var k: Vector3 = (p[2] as Vector3).lerp(p[3], 0.5)
	return Transform3D(Basis(_basis(k - (p[0] as Vector3), (p[1] as Vector3) - (p[4] as Vector3))), k)


## adapter.js axes(): the palm frame, then one frame per finger bone, from
## the 16 joint positions (canonical order).
static func _axes(p: Array) -> Array[Quaternion]:
	var palm_q := palm([p[0], p[1], p[4], p[7], p[10]]).basis.get_rotation_quaternion()
	var y := palm_q * Vector3.UP
	var out: Array[Quaternion] = [palm_q]
	for i in range(1, 16):
		var fwd: Vector3 = ((p[i + 1] as Vector3) - (p[i] as Vector3)) if i % 3 != 0 else ((p[i] as Vector3) - (p[i - 1] as Vector3))
		out.append(_basis(fwd, y))
	return out


## The canonical parent: the hand for each digit's first bone.
static func _par(i: int) -> int:
	return 0 if (i - 1) % 3 == 0 else i - 1


## One source hand onto one of his hands (adapter.js adapter()), from the 16
## joints' world rotations and positions at a reference pose of each
## skeleton (any frame per skeleton) and his parent bones' rest rotations.
class Retarget:
	var align := Quaternion.IDENTITY
	var fix: Array[Quaternion] = []
	var src_hand := Quaternion.IDENTITY
	var rest: Array[Quaternion] = []
	var parent_rest_inv: Array[Quaternion] = []

	func _init(src_rot: Array, src_pos: Array, tgt_rot: Array, tgt_pos: Array, tgt_parent_rot: Array) -> void:
		var f := HandcraftFingers._axes(src_pos)
		var g := HandcraftFingers._axes(tgt_pos)
		align = (g[0] * f[0].inverse()).normalized()
		src_hand = (src_rot[0] as Quaternion).normalized()
		for i in 16:
			rest.append((tgt_rot[i] as Quaternion).normalized())
			parent_rest_inv.append((tgt_parent_rot[i] as Quaternion).normalized().inverse())
			fix.append(((src_rot[i] as Quaternion).normalized().inverse() * f[i] * g[i].inverse()).normalized())

	## His 15 finger locals for the source's 15 finger rotations relative
	## to its hand bone (adapter.js track()).
	func locals(rel: Array[Quaternion]) -> Array[Quaternion]:
		var delta: Array[Quaternion] = [Quaternion.IDENTITY]
		for i in range(1, 16):
			delta.append((align * src_hand * rel[i - 1] * fix[i]).normalized())
		var out: Array[Quaternion] = []
		for i in range(1, 16):
			out.append((parent_rest_inv[i] * delta[HandcraftFingers._par(i)].inverse() * delta[i] * rest[i]).normalized())
		return out


## A Retarget onto sk's hand from a source's 16 reference-pose world
## rotations and positions (canonical order); null if sk lacks a bone.
static func retarget_onto(sk: Skeleton3D, side: String, src_rot: Array, src_pos: Array) -> Retarget:
	var tr := []
	var tp := []
	var pr := []
	for n in target_bones(side):
		var b := sk.find_bone(n)
		if b < 0:
			return null
		var g := sk.get_bone_global_rest(b)
		tr.append(g.basis.get_rotation_quaternion())
		tp.append(g.origin)
		var p := sk.get_bone_parent(b)
		pr.append(sk.get_bone_global_rest(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY)
	return Retarget.new(src_rot, src_pos, tr, tp, pr)


## Finger rotations relative to the hand from the 15 finger locals of a
## chain with no joints in between (Handcraft's rig, the UE mannequin).
static func rel_of_locals(local: Array[Quaternion]) -> Array[Quaternion]:
	var rel: Array[Quaternion] = []
	for i in range(1, 16):
		var p := _par(i)
		rel.append(local[i - 1] if p == 0 else (rel[p - 1] * local[i - 1]).normalized())
	return rel


var _src := {}          # side -> [16 rest rotations, 16 positions] of the animation's rig
var _conv := {}         # side -> Retarget
var _bones := {}        # side -> his 16 bone indices
var _bound := false


## The animation's fingers are this rig's: its 16 hand joints (canonical
## order) at a reference pose, world rotations and positions.
func convert_from(side: String, rot: Array, pos: Array) -> void:
	_src[side] = [rot, pos]
	_bound = false


func _bind(sk: Skeleton3D) -> void:
	_bound = true
	_conv.clear()
	for side in _src:
		var rt := retarget_onto(sk, side, _src[side][0], _src[side][1])
		if rt == null:
			push_warning("HandcraftFingers: %s hand bones missing" % side)
			continue
		_conv[side] = rt
		var ids := PackedInt32Array()
		for n in target_bones(side):
			ids.append(sk.find_bone(n))
		_bones[side] = ids


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _bound:
		_bind(sk)
	for side in _conv:
		var ids: PackedInt32Array = _bones[side]
		var local: Array[Quaternion] = []
		for j in 15:
			local.append(sk.get_bone_pose_rotation(ids[j + 1]))
		var mine := (_conv[side] as Retarget).locals(rel_of_locals(local))
		for j in 15:
			sk.set_bone_pose_rotation(ids[j + 1], mine[j])
