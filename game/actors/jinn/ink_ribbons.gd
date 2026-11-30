class_name InkRibbons
extends MeshInstance3D
## Ink ribbons streaming off a shadow figure (owner reference). Each ribbon
## is the path of ink shed from an anchor (a bone): new points are laid at
## the anchor, old points drift with the air. The air is a free vortex
## around the figure's vertical axis, v_theta = Gamma / (2 pi r) (the outer
## part of a Rankine vortex, Rankine.v_theta), plus the wind and a slow
## buoyant lift, so ribbons sweep in arcs around the body as in the
## reference. Drawn as camera-facing strips (ink_ribbon.gdshader).

const LIFE := 0.6
const STEP := 0.05
var anchors: Array[Node3D] = []
var widths: Array[float] = []
var centre: Node3D
var gamma := 7.0             # circulation (m^2/s)
var core_r := 0.35
var wind := Vector3(0.45, 0.0, 0.15)
var lift := 0.35
var _paths: Array = []       # per ribbon: Array of [pos, age]
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 50.0
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shaders/ink_ribbon.gdshader")
	material_override = m
	for i in anchors.size():
		_paths.append([])


func add_anchor(n: Node3D, width: float) -> void:
	anchors.append(n)
	widths.append(width)
	_paths.append([])


## Air velocity at p: free vortex about the centre's vertical axis + wind + lift.
func air(p: Vector3) -> Vector3:
	var c := centre.global_position if centre else Vector3.ZERO
	var d := Vector3(p.x - c.x, 0.0, p.z - c.z)
	var r := maxf(d.length(), 0.05)
	var tang := Vector3(-d.z, 0.0, d.x) / r
	return tang * Rankine.v_theta(r, gamma, core_r) + wind + Vector3.UP * lift + d / r * 0.12


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_im.clear_surfaces()
	var any := false
	for i in anchors.size():
		var path: Array = _paths[i]
		for pt in path:
			pt[1] += delta
			pt[0] += air(pt[0]) * delta
		while not path.is_empty() and float(path[0][1]) > LIFE:
			path.pop_front()
		var a := anchors[i]
		if a and a.is_inside_tree():
			var head := a.global_position
			if path.is_empty() or (path[path.size() - 1][0] as Vector3).distance_to(head) > STEP:
				path.append([head, 0.0])
			else:
				path[path.size() - 1][0] = head
		if path.size() < 3:
			continue
		if not any:
			_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		var n := path.size()
		var rows: Array = []
		for k in n:
			var p: Vector3 = path[k][0]
			var t := (path[mini(k + 1, n - 1)][0] as Vector3) - (path[maxi(k - 1, 0)][0] as Vector3)
			var side := t.cross(cam.global_position - p).normalized()
			var along := 1.0 - float(k) / float(n - 1)          # 0 at the anchor (newest)
			var life := 1.0 - float(path[k][1]) / LIFE
			# a brush stroke: full at the body, swelling a little, tapering to the tail
			var w := widths[i] * (0.65 + 0.35 * sin(PI * minf(along * 2.0, 1.0))) * pow(1.0 - along, 0.8) * (0.5 + 0.5 * life)
			rows.append([p - side * w, p + side * w, along, life])
		for k in n - 1:
			var r0: Array = rows[k]
			var r1: Array = rows[k + 1]
			var q := [[r0[0], 0.0, r0], [r1[0], 0.0, r1], [r1[1], 1.0, r1], [r0[0], 0.0, r0], [r1[1], 1.0, r1], [r0[1], 1.0, r0]]
			for e in q:
				var rr: Array = e[2]
				_im.surface_set_uv(Vector2(e[1], rr[2]))
				_im.surface_set_color(Color(1, 1, 1, rr[3]))
				_im.surface_add_vertex(e[0])
	if any:
		_im.surface_end()
