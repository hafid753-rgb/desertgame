class_name AglsCover
extends RefCounted
## AGLS's cover system (UCpp_CoverSystemV2, Jakub W), ported to Godot.
## Unreal centimetres become metres; FHitResult becomes the ray/shape query
## dictionaries; UE's left-handed right vector becomes forward x up.
##
##   TryStartCoverSystemC   -> try_start()
##   MoveCharToWallC        -> move_to_wall()
##   SmoothWallNormalC      -> smooth_wall_normal()
##   CheckCanStartMoveC     -> check_can_start_move()
##   ConvertWallToCapPositionC -> wall_to_capsule()
##   UpdateDirectionValuesC -> update_direction_values()
##
## As in AGLS the character FACES THE WALL in cover (TargetCapRot is
## MakeRotFromX(NormalToVector(Normal)), NormalToVector flipping the normal
## into the wall); the cover clips turn the body sideways (crouched) or put
## its back to the wall (standing).

# FCoverTraceStartConfig
const LEFT_OFFSET := -0.30
const RIGHT_OFFSET := 0.30
const VELOCITY_OFFSET_SCALE := Vector2(1.0, 2.0)
# FCoverSystemMoveConfig
const FIRST_RIGHT_OFFSET := 0.11
const MULTIPLY_OFFSET_RIGHT := 0.11
const LERP_WITH_INPUT_WALL := 0.5
const T_OFFSET_FORWARD := 0.15
const T_OFFSET_BACKWARD := -0.15
const TRACE_RADIUS := 0.04
const ANGLE_TOLERANCE := 0.56
const LOOP_COUNT := 2

var body: CharacterBody3D
var radius := 0.3
var half_height := 0.85
var use_smoothing_normals := true
var wall_pulling_strength := 10.0
var cached_wall_normal := Vector3.ZERO
var smooth_offset := Transform3D.IDENTITY
var axis := Vector2.ZERO            # Axis2d: x forward (toward the wall), y right
var move_direction_axis := 0.0      # MoveDirectionAxisC
var alpha_per_direction := Vector2.ZERO
var move_direction_smooth := Vector2.ZERO
var axis_smooth := 0.0


func _init(p_body: CharacterBody3D, p_radius: float, p_half_height: float) -> void:
	body = p_body
	radius = p_radius
	half_height = p_half_height


func _space() -> PhysicsDirectSpaceState3D:
	return body.get_world_3d().direct_space_state


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [body.get_rid()]
	q.collision_mask = 1
	var h := _space().intersect_ray(q)
	if h.is_empty() or (h["collider"] as Node).is_in_group("sand"):
		return {}
	return h


func _sphere(from: Vector3, to: Vector3, r: float) -> Dictionary:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = to - from
	q.exclude = [body.get_rid()]
	q.collision_mask = 1
	var res := _space().cast_motion(q)
	if res[0] >= 1.0:
		return {}
	# the contact: a ray along the sweep from the safe point
	var at := from + (to - from) * res[0]
	var h := _ray(at, at + (to - from).normalized() * (r * 3.0 + 0.02))
	if h.is_empty():
		return {}
	h["start_penetrating"] = res[0] <= 0.0
	return h


## NormalToVector: the flat direction INTO the wall.
static func normal_to_vector(n: Vector3) -> Vector3:
	var v := Vector3(-n.x, 0, -n.z)
	return v.normalized() if v.length() > 1e-5 else Vector3.FORWARD


## GetRightVector(MakeRotFromX(v)) for a flat v (Godot: right = v x up).
static func right_of(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z).normalized().cross(Vector3.UP)


func _forward() -> Vector3:
	var f := -body.global_basis.z
	f.y = 0.0
	return f.normalized()


## CapsuleHaveRoomWithIgnore: the capsule (scaled) fits at `at`.
func capsule_has_room(at: Vector3, radius_scale: float, height_scale: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = radius * radius_scale
	c.height = maxf(c.radius * 2.0, half_height * 2.0 * height_scale)
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (half_height + 0.05))
	q.exclude = [body.get_rid()]
	q.collision_mask = 1
	for r in _space().intersect_shape(q, 4):
		if not (r["collider"] as Node).is_in_group("sand"):
			return false
	return true


## FindNearPointToWallSurface (simplified to its result): the wall along
## `dir` at the capsule's chest, within reach.
func find_near_point_to_wall(dir: Vector3, reach: float = 0.9) -> Dictionary:
	var from := body.global_position + Vector3.UP * half_height * 0.8
	var h := _ray(from, from + dir.normalized() * reach)
	if h.is_empty() or absf((h["normal"] as Vector3).y) > 0.5:
		return {}
	return h


## TryStartCoverSystemC: two box probes ahead, left and right of the body
## (further ahead the faster it moves), then the wall point and room for the
## capsule against it.
func try_start() -> Dictionary:
	var fwd := _forward()
	var right := fwd.cross(Vector3.UP)
	var vxy := Vector2(body.velocity.x, body.velocity.z).length()
	var by_vel := remap(clampf(vxy, 0.5, 5.5), 0.5, 5.5, VELOCITY_OFFSET_SCALE.x, VELOCITY_OFFSET_SCALE.y)
	for dire in [LEFT_OFFSET, RIGHT_OFFSET]:
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.02, half_height * 0.7 * 2.0, 0.22 * 2.0 * by_vel)
		q.shape = box
		var centre: Vector3 = body.global_position + Vector3.UP * half_height + right * dire + fwd * 0.25 * by_vel
		q.transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), centre)
		q.exclude = [body.get_rid()]
		q.collision_mask = 1 | 4
		var hit_wall := false
		for r in _space().intersect_shape(q, 8):
			var col: Node = r["collider"]
			if col is CharacterBody3D:
				return {}
			if not col.is_in_group("sand"):
				hit_wall = true
		if not hit_wall:
			return {}
	var wall := find_near_point_to_wall(fwd, radius + 0.47 * by_vel + 0.2)
	if wall.is_empty():
		return {}
	var at := (wall["position"] as Vector3) + normal_to_vector(wall["normal"]) * radius * -1.06
	at.y = body.global_position.y
	if capsule_has_room(at, 0.98, 0.9):
		cached_wall_normal = wall["normal"]
		return wall
	return {}


## MoveCharToWallC: hold the capsule against the wall, facing it.
func move_to_wall(move_to_wall_speed: float, delta: float) -> Dictionary:
	var wall := find_near_point_to_wall(normal_to_vector(cached_wall_normal))
	if wall.is_empty():
		cached_wall_normal = cached_wall_normal.move_toward(-_forward(), 15.0 * delta)
		return {}
	cached_wall_normal = cached_wall_normal.lerp(wall["normal"], 0.5)
	# 1) delta multiply
	var delta_multiply := wall_pulling_strength * (0.25 if axis.x < 0.0 else 1.0) * delta
	# 2) target capsule location and rotation
	var n: Vector3 = wall["normal"]
	var target_loc := (wall["position"] as Vector3) + normal_to_vector(n) * radius * -1.0
	var face := normal_to_vector(smooth_wall_normal(wall["position"], n, move_direction_axis))
	var target_rot := Basis.looking_at(face, Vector3.UP)
	# 3) delta offset in the target frame: toward the wall full, sideways scaled
	var local := target_rot.inverse() * (target_loc - body.global_position)
	# Godot frame: -Z is forward (UE X), X is right (UE Y)
	local = Vector3(local.x * move_to_wall_speed, 0.0, local.z) * delta_multiply
	var offset := target_rot * local
	# 4) smoothing
	smooth_offset = smooth_offset.interpolate_with(Transform3D(target_rot, offset), clampf(10.0 * delta, 0.0, 1.0))
	# 5) rotation toward the wall's yaw
	var cur := body.rotation.y
	var want := atan2(-face.x, -face.z)
	var drot := wrapf(want - cur, -PI, PI) * clampf(delta_multiply * 0.5, 0.0, 1.0)
	# 6) apply (swept, like AddActorWorldOffset with sweep)
	body.move_and_collide(smooth_offset.origin)
	body.rotation.y = cur + drot
	return wall


## SmoothWallNormalC: three traces along the wall in the move direction.
func smooth_wall_normal(trace_location: Vector3, normal: Vector3, direction_axis: float) -> Vector3:
	if not use_smoothing_normals or direction_axis == 0.0:
		return normal
	var avg := Vector3.ZERO
	var hits := 0
	var into := normal_to_vector(normal)
	for i in 3:
		var a := i * 0.18 + 0.18
		var start := trace_location + right_of(into) * direction_axis * a
		var end := start + into * 0.12
		start += into * -0.35
		var h := _ray(start, end)
		if not h.is_empty() and normal.dot(h["normal"]) > 0.65:
			avg += h["normal"]
			hits += 1
	if hits > 0:
		return (avg / hits).lerp(normal, 0.25)
	return normal


## CheckCanStartMoveC: can the body slide along the wall that way?
## Returns [can_move, desired_walk_axis].
func check_can_start_move(wall: Dictionary) -> Array:
	if wall.is_empty() or axis == Vector2.ZERO:
		return [false, 0.0]
	var n: Vector3 = wall["normal"]
	var desired := axis.y
	var vel := Vector3(body.velocity.x, 0, body.velocity.z)
	var face_right := right_of(normal_to_vector(n))   # the facing-the-wall right
	if vel.length() > 0.005:
		desired = (1.0 if vel.normalized().dot(face_right) >= 0.0 else -1.0) * absf(axis.y)
	var p: Vector3 = wall["position"]
	var hn: Vector3 = n
	var dot_avg := 0.0
	var next_valid := false
	var index := 0
	for i in LOOP_COUNT + 1:
		var right_offset := FIRST_RIGHT_OFFSET if next_valid else i * MULTIPLY_OFFSET_RIGHT + FIRST_RIGHT_OFFSET
		var into := normal_to_vector(hn.lerp(n, LERP_WITH_INPUT_WALL))
		var start := p - Vector3(0, 0.025, 0) + right_of(normal_to_vector(hn)) * desired * right_offset
		var end := start + into * -T_OFFSET_BACKWARD
		start = start + into * -T_OFFSET_FORWARD
		var h := _sphere(start, end, TRACE_RADIUS)
		next_valid = not h.is_empty()
		if not next_valid:
			return [false, desired]
		p = (h["position"] as Vector3) + Vector3(0, 0.025, 0)
		hn = h["normal"]
		dot_avg += hn.dot(n)
		index = i
	if capsule_has_room(wall_to_capsule(p, hn), 0.6, 0.9):
		if dot_avg / float(index + 1) > ANGLE_TOLERANCE:
			return [true, desired]
	return [false, desired]


## ConvertWallToCapPositionC
func wall_to_capsule(wall_location: Vector3, wall_normal: Vector3) -> Vector3:
	var f := Vector3(wall_location.x, body.global_position.y, wall_location.z)
	return f + normal_to_vector(wall_normal) * -1.0 * radius


## UpdateDirectionValuesC: smoothed values the cover clips blend on.
func update_direction_values(is_crouch: bool, direction_state: int, per_direction_speed: float, movement_speed: float, axis_speed: float, delta: float) -> void:
	var c := 1.0 if is_crouch else 0.0
	var want := Vector2(absf(clampf(move_direction_axis, -1.0, 0.0)) * c, absf(clampf(move_direction_axis, 0.0, 1.0)) * c)
	alpha_per_direction = alpha_per_direction.lerp(want, clampf(per_direction_speed * delta, 0.0, 1.0))
	move_direction_smooth = move_direction_smooth.lerp(Vector2(move_direction_axis, 0.0), clampf(movement_speed * delta, 0.0, 1.0))
	var state := 1.0 if direction_state == 1 else (-1.0 if direction_state == 2 else 0.0)
	axis_smooth = lerpf(axis_smooth, state, clampf(axis_speed * delta, 0.0, 1.0))
