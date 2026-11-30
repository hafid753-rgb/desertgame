class_name BoyFlute
extends Node3D
## The boy seated cross-legged playing the flute (the Mauritanian end-blown
## reed flute, held obliquely down and to the right from the lips). Built on
## the existing rig, no new clip: the hips drop to the sand (KinBones), the
## leg IK puts each foot under the other knee with the knees out, and the
## arm IK puts the hands on the flute. The flute hangs from the MOUTH, which
## is found in the head bone's own frame (its face-forward and up axes are
## picked from the rest pose), so it follows every turn and nod of the head.
## seat_k and flute_k blend the pose in and out (IK influence).

var bm: BoyModel
var seat_k := 0.0
var flute_k := 0.0
var hips: KinBones
var arm_ik: TwoBoneIK3D
var hand_t: Array[Node3D] = []
var elbow_t: Array[Node3D] = []
var flute: Node3D
var _head := -1
var _f_axis := Vector3.FORWARD    # head-bone local axes
var _u_axis := Vector3.UP
var _r_axis := Vector3.RIGHT
const DROP := 0.62
const LENGTH := 0.58
const PALM := 0.075           # wrist to the middle of the closed hand (m)


func setup(model: BoyModel) -> void:
	bm = model
	top_level = true
	hips = KinBones.new()
	bm.skel.add_child(hips)
	bm.skel.move_child(hips, 0)
	arm_ik = TwoBoneIK3D.new()
	bm.skel.add_child(arm_ik)
	arm_ik.set_setting_count(2)
	for i in 2:
		var s := "Left" if i == 0 else "Right"
		var ht := Node3D.new()
		var et := Node3D.new()
		add_child(ht)
		add_child(et)
		hand_t.append(ht)
		elbow_t.append(et)
		arm_ik.set_root_bone_name(i, s + "UpperArm")
		arm_ik.set_middle_bone_name(i, s + "LowerArm")
		arm_ik.set_end_bone_name(i, s + "Hand")
		arm_ik.set_target_node(i, arm_ik.get_path_to(ht))
		arm_ik.set_pole_node(i, arm_ik.get_path_to(et))
	arm_ik.active = false
	var sync := FluteSync.new()
	sync.flute_rig = self
	bm.skel.add_child(sync)      # last: after the hips and the arm IK
	_head = bm.skel.find_bone("Head")
	# which head-bone axes point forward / up / right in the rest pose
	var rest := (bm.skel.global_transform * bm.skel.get_bone_global_rest(_head)).basis.orthonormalized()
	var fwd := -bm.global_basis.z.normalized()
	var axes := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	var best_f := -2.0
	var best_u := -2.0
	var best_r := -2.0
	for ax in axes:
		var w: Vector3 = rest * ax
		if w.dot(fwd) > best_f:
			best_f = w.dot(fwd)
			_f_axis = ax
		if w.dot(Vector3.UP) > best_u:
			best_u = w.dot(Vector3.UP)
			_u_axis = ax
		if w.dot(bm.global_basis.x.normalized()) > best_r:
			best_r = w.dot(bm.global_basis.x.normalized())
			_r_axis = ax
	_build_flute()


func _build_flute() -> void:
	flute = Node3D.new()
	add_child(flute)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0105
	cm.bottom_radius = 0.012
	cm.height = LENGTH
	cm.radial_segments = 10
	body.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.47, 0.3)
	m.roughness = 0.7
	body.material_override = m
	flute.add_child(body)
	for y in [-0.22, -0.06, 0.18, 0.27]:
		var b := MeshInstance3D.new()
		var bc := CylinderMesh.new()
		bc.top_radius = 0.0135
		bc.bottom_radius = 0.0135
		bc.height = 0.022
		bc.radial_segments = 10
		b.mesh = bc
		var bmt := StandardMaterial3D.new()
		bmt.albedo_color = Color(0.24, 0.13, 0.08)
		b.material_override = bmt
		b.position = Vector3(0, y, 0)
		flute.add_child(b)
	flute.visible = false


## World mouth position and the flute's direction this frame.
func mouth_and_dir() -> Array:
	var hx := bm.skel.global_transform * bm.skel.get_bone_global_pose(_head)
	# the pose read here is the clip's, before the hip drop (a uniform shift
	# of the whole upper body): apply the drop to the head too
	hx.origin += Vector3.DOWN * DROP * seat_k
	var b := hx.basis.orthonormalized()
	var f := (b * _f_axis).normalized()
	var u := (b * _u_axis).normalized()
	var r := (b * _r_axis).normalized()
	# lips: in front of and below the head bone's origin (which sits at the
	# base of the skull): 0.07 m up, 0.11 m forward
	var mouth := hx.origin + u * 0.05 + f * 0.115
	var d := (f * 0.62 - u * 0.68 + r * 0.24).normalized()
	return [mouth, d, f, u, r]


func _process(_delta: float) -> void:
	if bm == null:
		return
	hips.hips_offset = bm.skel.global_basis.inverse() * Vector3(0, -DROP * seat_k, 0)
	var mt := bm.global_transform
	if seat_k > 0.0:
		bm.foot_plant = false
		bm._ik.active = true
		bm._ik.influence = seat_k
		bm._foot_l.global_position = mt * Vector3(0.15, 0.07, -0.3)
		bm._foot_r.global_position = mt * Vector3(-0.14, 0.07, -0.38)
		bm._knee_l.global_position = mt * Vector3(-0.8, 0.45, -0.45)
		bm._knee_r.global_position = mt * Vector3(0.8, 0.45, -0.45)
	var md := mouth_and_dir()
	var mouth: Vector3 = md[0]
	var d: Vector3 = md[1]
	var f: Vector3 = md[2]
	var r: Vector3 = md[4]
	flute.visible = flute_k > 0.5
	arm_ik.active = flute_k > 0.0
	arm_ik.influence = flute_k
	# the left hand high on the flute, the right lower (a player's grip).
	# The IK end is the WRIST: it sits a palm's length (PALM) back along the
	# forearm from the grip point, so the closed hand wraps the flute itself.
	var chest := mouth - Vector3.UP * 0.4
	var side := bm.global_basis.x.normalized()
	elbow_t[0].global_position = chest - side * 0.5 - Vector3.UP * 0.25
	elbow_t[1].global_position = chest + side * 0.5 - Vector3.UP * 0.25
	var grips := [mouth + d * 0.18, mouth + d * 0.34]
	for i in 2:
		var g: Vector3 = grips[i]
		var sh := chest + (side if i == 1 else -side) * 0.18 + Vector3.UP * 0.25
		var elbow: Vector3 = (sh + g) * 0.5 + ((elbow_t[i].global_position - (sh + g) * 0.5) * 0.35)
		var fore := (g - elbow).normalized()
		hand_t[i].global_position = g - fore * PALM
