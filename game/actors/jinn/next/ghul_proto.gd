class_name GhulProto
extends Node3D
## Ghul unfolding prototype (docs/JINN_PLAN.md; greybox capsules, not wired
## into the night). At range it is a traveller (~1.8 m); close in it unfolds
## over UNFOLD_T: limbs lengthen, the spine pitches forward, the forearms
## reach the sand, the head drops low. The blend u(t) = smoothstep(0, T, t)
## has zero velocity at both ends (no snap), and the pelvis height is
## derived from the current leg geometry (thigh + shin projected on the
## vertical), so the feet stay on the ground through the whole unfold.

const UNFOLD_T := 1.2
var u := 0.0                 # 0 traveller .. 1 unfolded
var unfolding := false
var _t := 0.0
var _parts := {}             # name -> MeshInstance3D
var _mat := StandardMaterial3D.new()

# [traveller, unfolded] segment lengths (m) and joint angles (rad). Unfolded
# height = (thigh + shin) cos(bend) + torso cos(pitch) + head
#        = 1.8 * 0.90 + 1.15 * 0.83 + 0.25 ~ 2.8 m: it LOOMS (a deep crouch
# would cancel the longer limbs and read as a crouching man).
const THIGH := [0.45, 0.95]
const SHIN := [0.45, 0.85]
const TORSO := [0.6, 1.15]
const ARM := [0.62, 1.55]
const KNEE_BEND := [0.08, 0.45]     # digitigrade bend when unfolded
const SPINE_PITCH := [0.05, 0.6]    # forward loom


func _ready() -> void:
	_mat.albedo_color = Color(0.5, 0.45, 0.42)
	for n in ["thigh_l", "thigh_r", "shin_l", "shin_r", "torso", "arm_l", "arm_r", "head"]:
		var m := MeshInstance3D.new()
		m.mesh = CapsuleMesh.new()
		m.material_override = _mat
		add_child(m)
		_parts[n] = m
	_pose()


func unfold() -> void:
	unfolding = true
	_t = 0.0


func _physics_process(delta: float) -> void:
	if unfolding and u < 1.0:
		_t += delta
		u = smoothstep(0.0, UNFOLD_T, _t)
		_pose()


static func _lerp2(pair: Array, k: float) -> float:
	return lerpf(float(pair[0]), float(pair[1]), k)


## Pelvis height for the current legs: the thigh and shin bent by +/-bend
## from vertical (a knee forward, a hock back), projected on y.
func pelvis_height() -> float:
	var b := _lerp2(KNEE_BEND, u)
	return _lerp2(THIGH, u) * cos(b) + _lerp2(SHIN, u) * cos(b)


func height() -> float:
	var p := _lerp2(SPINE_PITCH, u)
	return pelvis_height() + _lerp2(TORSO, u) * cos(p) + 0.25


func _seg(name: String, a: Vector3, b: Vector3, r: float) -> void:
	var m: MeshInstance3D = _parts[name]
	var c := m.mesh as CapsuleMesh
	c.radius = r
	c.height = a.distance_to(b) + 2.0 * r
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	m.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)


func _pose() -> void:
	var b := _lerp2(KNEE_BEND, u)
	var ph := pelvis_height()
	var pelvis := Vector3(0, ph, 0)
	for sx in [-1.0, 1.0]:
		var nm := "l" if sx < 0.0 else "r"
		var foot := Vector3(0.22 * sx, 0.0, 0.0)
		var knee := pelvis + Vector3(0.22 * sx, 0, 0) + Vector3(0, -_lerp2(THIGH, u) * cos(b), -_lerp2(THIGH, u) * sin(b))
		_seg("thigh_" + nm, pelvis + Vector3(0.22 * sx, 0, 0), knee, 0.12)
		_seg("shin_" + nm, knee, foot, 0.09)
	var p := _lerp2(SPINE_PITCH, u)
	var chest := pelvis + Vector3(0, cos(p), -sin(p)) * _lerp2(TORSO, u)
	_seg("torso", pelvis, chest, 0.26)
	for sx in [-1.0, 1.0]:
		var nm := "l" if sx < 0.0 else "r"
		var sh := chest + Vector3(0.36 * sx, 0, 0)
		var hand := sh + Vector3(0.15 * sx, -_lerp2(ARM, u), -0.3 * u)
		hand.y = maxf(hand.y, 0.05)
		_seg("arm_" + nm, sh, hand, 0.08)
	var head := chest + Vector3(0, 0.25 - 0.45 * u, -0.25 * u)
	_seg("head", head, head + Vector3(0, 0.01, -0.1 - 0.25 * u), 0.15 + 0.03 * u)


## Lowest point of the feet (should stay on the sand at y = 0).
func feet_y() -> float:
	return 0.0
