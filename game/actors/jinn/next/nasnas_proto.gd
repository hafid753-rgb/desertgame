class_name NasnasProto
extends Node3D
## Nasnas behaviour prototype (docs/JINN_PLAN.md; greybox body, not wired into
## the night yet). It moves only by hopping: CROUCH (anticipation 0.7 s, its
## landing shadow appears on the sand) -> AIR (exact projectile arc,
## Ballistic.gd) -> SLAM (0.1 s active, radius 1.6 m) -> RECOVER (0.9 s
## rebalancing on one leg: the punish window, Dark Souls style).

enum S { IDLE, CROUCH, AIR, SLAM, RECOVER }
const CROUCH_T := 0.7
const SLAM_T := 0.1
const RECOVER_T := 0.9
const SLAM_R := 1.6
const LAUNCH_ANGLE := deg_to_rad(55.0)

var state: int = S.IDLE
var state_t := 0.0
var target_pos := Vector3.ZERO
var ground_at: Callable          # (x, z) -> ground height; flat 0 by default
var _from := Vector3.ZERO
var _v := Vector3.ZERO
var _flight := 0.0
var _shadow: MeshInstance3D
var slam_hits := 0
signal slammed(at: Vector3)


func _ready() -> void:
	_shadow = MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = SLAM_R
	d.bottom_radius = SLAM_R
	d.height = 0.02
	_shadow.mesh = d
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.15, 0.08, 0.06, 0.0)
	_shadow.material_override = m
	_shadow.top_level = true
	add_child(_shadow)


func _ground(x: float, z: float) -> float:
	return ground_at.call(x, z) if ground_at.is_valid() else 0.0


## Start a hop toward `to` (the landing point is fixed now: fair telegraph).
func hop_to(to: Vector3) -> void:
	target_pos = Vector3(to.x, _ground(to.x, to.z), to.z)
	state = S.CROUCH
	state_t = 0.0
	_shadow.global_position = target_pos + Vector3(0, 0.01, 0)


func _physics_process(delta: float) -> void:
	state_t += delta
	var sm := _shadow.material_override as StandardMaterial3D
	match state:
		S.CROUCH:
			# the shadow darkens as the crouch deepens
			sm.albedo_color.a = 0.55 * clampf(state_t / CROUCH_T, 0.0, 1.0)
			if state_t >= CROUCH_T:
				_from = global_position
				_v = Ballistic.launch(_from, target_pos, LAUNCH_ANGLE)
				_flight = Ballistic.flight_time(_from, target_pos, LAUNCH_ANGLE)
				state = S.AIR
				state_t = 0.0
		S.AIR:
			# the shadow shrinks to the landing as the body falls toward it
			sm.albedo_color.a = 0.55 + 0.35 * clampf(state_t / maxf(_flight, 0.01), 0.0, 1.0)
			if state_t >= _flight:
				global_position = target_pos
				state = S.SLAM
				state_t = 0.0
				slam_hits += 1
				slammed.emit(target_pos)
			else:
				global_position = Ballistic.at(_from, _v, state_t)
		S.SLAM:
			if state_t >= SLAM_T:
				state = S.RECOVER
				state_t = 0.0
				sm.albedo_color.a = 0.0
		S.RECOVER:
			if state_t >= RECOVER_T:
				state = S.IDLE
				state_t = 0.0


func vulnerable() -> bool:
	return state == S.RECOVER
