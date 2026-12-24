class_name AglsStepUp
extends RefCounted
## Going up a step, as the character under AGLS does it: UE's
## UCharacterMovementComponent::StepUp with the engine's MaxStepHeight of
## 45 cm. A move that a low edge stops is made once more: up by the step
## height, on, and down again; it counts if what it comes down on can be
## walked on and is no higher than the step.
## UE looks at the face below a touched edge (ImpactNormal), Godot's floor
## test at the edge itself; so the body goes on far enough for its round
## bottom to lie on the tread (at most 8 cm; 16 where it comes on from the
## side, as on a flight of stairs).
const MAX_STEP := 0.45
const ON := [0.0, 0.04, 0.08, 0.12, 0.16]


## move_and_slide(), and up a step if one is in the way. Gives how far the
## body was lifted (for the hips, which follow by their spring).
static func slide(body: CharacterBody3D, delta: float, most := MAX_STEP) -> float:
	var go := Vector3(body.velocity.x, 0.0, body.velocity.z) * delta
	if go.length() > 0.0003 and body.is_on_floor() and body.velocity.y <= 0.01:
		var to := _over(body, go, most)
		if to != Vector3.INF:
			var lift := to.y - body.global_position.y
			var v := body.velocity
			body.global_position = to
			body.velocity = Vector3.ZERO
			body.move_and_slide()                 # (finds the floor there)
			body.velocity = v
			return lift
	body.move_and_slide()
	return 0.0


static func _over(body: CharacterBody3D, go: Vector3, most: float) -> Vector3:
	var from := body.global_transform
	var hit := KinematicCollision3D.new()
	if not body.test_move(from, go, hit, 0.001, true):
		return Vector3.INF
	var wall := false
	for i in hit.get_collision_count():
		if hit.get_collider(i) is CharacterBody3D:
			return Vector3.INF
		var n := hit.get_normal(i)
		if n.angle_to(Vector3.UP) > body.floor_max_angle + 0.01 and n.dot(go) < 0.0:
			wall = true
			if hit.get_position(i).y > from.origin.y + 1.35:      # the top of the capsule
				return Vector3.INF
	if not wall:
		return Vector3.INF
	var rise := most
	if body.test_move(from, Vector3.UP * rise, hit):
		rise = hit.get_travel().y
	if rise < 0.02:
		return Vector3.INF
	var top := from.translated(Vector3.UP * rise)
	for on: float in ON:
		var step := go.normalized() * maxf(go.length(), on)
		if body.test_move(top, step, hit):
			step = hit.get_travel()
			if step.length() < 0.004:
				return Vector3.INF
		var low := top.translated(step)
		if not body.test_move(low, Vector3.DOWN * (rise + 0.02), hit):
			return Vector3.INF
		var h := rise + hit.get_travel().y
		if h > 0.012 and h <= most and hit.get_normal().angle_to(Vector3.UP) <= body.floor_max_angle and not hit.get_collider() is CharacterBody3D:
			return from.origin + step + Vector3.UP * h
	return Vector3.INF
