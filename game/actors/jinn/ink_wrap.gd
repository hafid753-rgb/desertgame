class_name InkWrap
extends MeshInstance3D
## The shadow figure's body made of brush strokes (owner: "the ink strokes
## should hug their bodies; they should be what determines the shape").
## Each stroke wraps round a bone segment (a helix arc on a cylinder of the
## limb's radius, from joint A to joint B, overrunning the joints a little so
## the outline is ragged), drawn as a camera-facing brush strip
## (ink_ribbon.gdshader). Strokes follow the skeleton with a lag that grows
## toward their free end: a damped spring per point, x' = (target - x) * k,
## k falling from 40/s at the root to 9/s at the tail, so when the figure
## moves the stroke ends trail and settle (follow-through), and the cloak
## strokes hang below the hips and swing.

class Stroke:
	var a: int              # bone ids
	var b: int
	var r := 0.1            # wrap radius (m)
	var th0 := 0.0          # start angle round the limb
	var twist := 1.5        # radians of wrap over the segment
	var s0 := -0.1
	var s1 := 1.1
	var w := 0.05
	var drop := 0.0         # cloak strokes hang below the segment (m)
	var pts: Array[Vector3] = []

const SAMPLES := 7
var skel: Skeleton3D
var strokes: Array[Stroke] = []
var _im := ImmediateMesh.new()
var mat: ShaderMaterial
var _init_done := false


func setup(sk: Skeleton3D, scale_k: float = 1.0, skip: Array = []) -> void:
	skel = sk
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 20.0
	mat = ShaderMaterial.new()
	mat.shader = preload("res://game/shaders/ink_ribbon.gdshader")
	material_override = mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# [bone a, bone b, radius, strokes, width]
	var segs := [
		["Hips", "Chest", 0.17, 7, 0.075], ["Chest", "Neck", 0.16, 7, 0.07], ["Neck", "Head", 0.07, 3, 0.05],
		["Head", "Head", 0.11, 5, 0.06],
		["LeftUpperArm", "LeftLowerArm", 0.06, 3, 0.045], ["LeftLowerArm", "LeftHand", 0.05, 3, 0.04],
		["RightUpperArm", "RightLowerArm", 0.06, 3, 0.045], ["RightLowerArm", "RightHand", 0.05, 3, 0.04],
		["LeftUpperLeg", "LeftLowerLeg", 0.08, 3, 0.055], ["LeftLowerLeg", "LeftFoot", 0.065, 3, 0.05],
		["RightUpperLeg", "RightLowerLeg", 0.08, 3, 0.055], ["RightLowerLeg", "RightFoot", 0.065, 3, 0.05],
	]
	for sg in segs:
		if skip.has(sg[0]):
			continue
		var a := sk.find_bone(sg[0])
		var b := sk.find_bone(sg[1])
		if a < 0 or b < 0:
			continue
		for k in int(sg[3]):
			var st := Stroke.new()
			st.a = a
			st.b = b
			st.r = float(sg[2]) * scale_k * rng.randf_range(0.9, 1.15)
			st.th0 = TAU * (float(k) + rng.randf() * 0.6) / float(sg[3])
			st.twist = rng.randf_range(0.6, 2.2) * (1.0 if rng.randf() < 0.5 else -1.0)
			st.s0 = rng.randf_range(-0.25, 0.0)
			st.s1 = rng.randf_range(1.0, 1.3)
			st.w = float(sg[4]) * scale_k * rng.randf_range(0.8, 1.25)
			strokes.append(st)
	# the cloak: long strokes from the chest hanging past the hips, swinging
	var ch := sk.find_bone("Chest")
	var hp := sk.find_bone("Hips")
	for k in 9:
		var st := Stroke.new()
		st.a = ch
		st.b = hp
		st.r = 0.2 * scale_k
		st.th0 = TAU * float(k) / 9.0 + rng.randf() * 0.3
		st.twist = rng.randf_range(-0.4, 0.4)
		st.s0 = 0.0
		st.s1 = 1.0
		st.drop = rng.randf_range(0.35, 0.65) * scale_k
		st.w = 0.07 * scale_k
		strokes.append(st)


func _bone_pos(b: int) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(b).origin


func _target(st: Stroke, s: float) -> Vector3:
	var pa := _bone_pos(st.a)
	var pb := _bone_pos(st.b)
	var axis := pb - pa
	if axis.length() < 0.01:          # head: a sphere-ish wrap above the neck bone
		pb = pa + skel.global_basis.y.normalized() * 0.24
		axis = pb - pa
	var ax := axis.normalized()
	var u := ax.cross(Vector3.FORWARD if absf(ax.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	var th := st.th0 + st.twist * s
	var p := pa + axis * s + (u * cos(th) + v * sin(th)) * st.r
	if st.drop > 0.0:
		p += Vector3.DOWN * st.drop * s * s
		p += (u * cos(th) + v * sin(th)) * st.r * 0.6 * s   # the hem flares
	return p


func _process(delta: float) -> void:
	if skel == null or not visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for st in strokes:
		if st.pts.size() != SAMPLES:
			st.pts.clear()
			for i in SAMPLES:
				st.pts.append(_target(st, lerpf(st.s0, st.s1, float(i) / (SAMPLES - 1))))
		var rows: Array = []
		for i in SAMPLES:
			var f := float(i) / (SAMPLES - 1)
			var tgt := _target(st, lerpf(st.s0, st.s1, f))
			var k := lerpf(40.0, 9.0 if st.drop > 0.0 else 18.0, f)
			st.pts[i] = st.pts[i].lerp(tgt, 1.0 - exp(-k * delta))
		for i in SAMPLES:
			var p: Vector3 = st.pts[i]
			var tg := st.pts[mini(i + 1, SAMPLES - 1)] - st.pts[maxi(i - 1, 0)]
			var side := tg.cross(cam.global_position - p).normalized()
			var f := float(i) / (SAMPLES - 1)
			var w := st.w * (0.55 + 0.45 * sin(PI * clampf(f * 1.1, 0.0, 1.0))) * (1.0 - 0.5 * f)
			rows.append([p - side * w, p + side * w, f])
		for i in SAMPLES - 1:
			var r0: Array = rows[i]
			var r1: Array = rows[i + 1]
			var q := [[r0[0], 0.0, r0], [r1[0], 0.0, r1], [r1[1], 1.0, r1], [r0[0], 0.0, r0], [r1[1], 1.0, r1], [r0[1], 1.0, r0]]
			for e in q:
				var rr: Array = e[2]
				_im.surface_set_uv(Vector2(e[1], rr[2]))
				_im.surface_set_color(Color(1, 1, 1, 1.0 - float(rr[2]) * 0.3))
				_im.surface_add_vertex(e[0])
	_im.surface_end()
