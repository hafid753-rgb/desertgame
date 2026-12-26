class_name AglsDetail
extends RefCounted
## How much of a character is worked out, as AGLS has it for its zombies
## (AGLS_ZombieCharacter_Base, decompiled: UpdateCurrentLOD_State, every 0.4
## to 0.8 s): a state from 0 to 3 by how far the camera is, a long lens
## counted in. What a state leaves out:
##   1  smaller databases to match in (the chooser's LOD_State column)
##   2  one database for all it does; no foot IK (FootsIK_Alpha), no looking
##      at the hero (SetAimAtEnemyProperties)
##   3  posed thirty times a second (OnDetailsModeChanged), no footsteps
## and how often he looks for the hero (RefreshSightValuesTickRate). And its
## mesh is posed only while it is drawn (VisibilityBasedAnimTickOption
## OnlyTickPoseWhenRendered): in_view() is that, by the camera's own planes,
## with his shadow, which in the evening is longer than he is.

const AT := [15.0, 25.0, 40.0]            # LOD1_Distance, LOD2_Distance, LOD3_Distance (m)
const SIGHT := [1, 2, 5, 10]
static var force := -1                    # (AGLS.HumanAI.Optimization.ForceLodState; -- lod=0..3)
static var spare := true                  # false: nothing is left out (a film: its sound is made in another run, with no picture)
static var sun: DirectionalLight3D
static var _tick := -1
static var _eye := Vector3.INF
static var _planes: Array[Plane] = []
static var _lens := 1.0
static var _shade := Vector3.ZERO         # from a man to the end of his shadow
static var _args := false


static func _look(n: Node3D) -> void:
	if _tick == Engine.get_physics_frames():
		return
	_tick = Engine.get_physics_frames()
	if not _args:
		_args = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("lod="):
				force = int(a.trim_prefix("lod="))
	var v := n.get_viewport()
	var c := v.get_camera_3d() if v else null
	if c == null:
		_eye = Vector3.INF
		return
	_eye = c.global_position
	_planes = c.get_frustum()
	var s := v.get_visible_rect().size
	var fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(c.fov) * 0.5) * s.x / maxf(s.y, 1.0)))
	_lens = remap(clampf(fov, 20.0, 80.0), 20.0, 80.0, 3.0, 1.0)
	_shade = Vector3.ZERO
	if is_instance_valid(sun) and sun.is_inside_tree():
		var d := -sun.global_basis.z
		if d.y < -0.1:
			_shade = Vector3(d.x, 0.0, d.z) / -d.y * 1.8


## The state for someone here.
static func state(n: Node3D) -> int:
	if not spare:
		return 0
	_look(n)
	if force >= 0:
		return mini(force, 3)
	if _eye == Vector3.INF:
		return 0
	var d := _eye.distance_to(n.global_position) / _lens
	return 3 if d > AT[2] else 2 if d > AT[1] else 1 if d > AT[0] else 0


## Whether he, or his shadow, can be in the picture (a little beyond its
## edges: the camera turns before the next picture is drawn).
static func in_view(n: Node3D) -> bool:
	if not spare:
		return true
	_look(n)
	if _eye == Vector3.INF:
		return true
	var p := n.global_position + Vector3.UP * 0.9
	var r := 1.3 + 0.10 * _eye.distance_to(p)
	for q: Vector3 in [p, p + _shade]:
		var out := false
		for i in mini(_planes.size(), 6):
			if _planes[i].distance_to(q) > r:
				out = true
				break
		if not out:
			return true
	return false


## RefreshSightValuesTickRate: the tenths of a second in which he looks.
static func looks_now(lod: int) -> bool:
	return int(round(fmod(Engine.get_physics_frames() / float(Engine.physics_ticks_per_second), 1.0) * 10.0)) % int(SIGHT[lod]) == 0
