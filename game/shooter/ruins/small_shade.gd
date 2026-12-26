class_name SmallShade
extends Node
## The shadows of small things, and of what stands in rooms: only from near by.
## (Unreal leaves out of its shadow maps whatever covers too little of the
## picture, r.Shadow.RadiusThreshold; Godot draws everything that stands in the
## light's way four times over.) They lie in squares; those round the eye are
## switched on, the others off. Look says whether this level has them at all.
const REACH := 26.0
const SIDE := 16.0
var on := true
var _all := {}                       # square -> [GeometryInstance3D]
var _lit := {}                       # square -> true
var _t := 0.0
var _at := Vector3.INF


func _ready() -> void:
	add_to_group("small_shade")


func keep(n: GeometryInstance3D, at: Vector3) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var k := Vector2i(floori(at.x / SIDE), floori(at.z / SIDE))
	if not _all.has(k):
		_all[k] = [] as Array[GeometryInstance3D]
	(_all[k] as Array[GeometryInstance3D]).append(n)
	if _lit.has(k):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func set_on(yes: bool) -> void:
	on = yes
	_at = Vector3.INF
	_t = 0.0


func _process(delta: float) -> void:
	_t -= delta
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	var p := c.global_position
	if _t > 0.0 and p.distance_squared_to(_at) < 16.0:
		return
	_t = 0.25
	if p.distance_squared_to(_at) < 1.0:
		return
	_at = p
	var near := {}
	if on:
		var r := ceili(REACH / SIDE)
		var m := Vector2i(floori(p.x / SIDE), floori(p.z / SIDE))
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				var k := m + Vector2i(i, j)
				# (as far as the square's nearest edge)
				var d := Vector2(maxf(maxf(k.x * SIDE - p.x, p.x - (k.x + 1) * SIDE), 0.0), maxf(maxf(k.y * SIDE - p.z, p.z - (k.y + 1) * SIDE), 0.0))
				if d.length() < REACH - SIDE * 0.5 and _all.has(k):
					near[k] = true
	for k: Vector2i in _lit:
		if not near.has(k):
			_switch(k, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for k: Vector2i in near:
		if not _lit.has(k):
			_switch(k, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_lit = near


func _switch(k: Vector2i, to: GeometryInstance3D.ShadowCastingSetting) -> void:
	for n: GeometryInstance3D in _all[k]:
		if is_instance_valid(n):
			n.cast_shadow = to
