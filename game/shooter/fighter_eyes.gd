class_name FighterEyes
extends ShooterCamera
## What someone the game plays has where the player has a camera and a mouse:
## a place to look from, a line that turns towards what he wants to look at as
## a hand would turn it, and the point it ends on.

var want := Vector3.ZERO       # what he turns to
var rate := 8.0
var at := Vector3.ZERO


func _ready() -> void:
	top_level = true
	set_process(false)


func look(from: Vector3, delta: float) -> void:
	at = from
	var d := want - at
	var far := maxf(d.length(), 0.6)
	d /= far
	var k := 1.0 - exp(-rate * delta)
	yaw = lerp_angle(yaw, atan2(-d.x, -d.z), k)
	pitch = lerpf(pitch, asin(clampf(d.y, -0.95, 0.95)), k)
	aim_point = at + _basis() * Vector3.FORWARD * far
	global_transform = Transform3D(_basis(), at)


## How far his line still is from what he wants to look at (radians).
func off() -> float:
	return (_basis() * Vector3.FORWARD).angle_to((want - at).normalized())


func shake(_amount: float) -> void:
	pass


func jolt(_what: String, _much := 1.0) -> void:
	pass


func kick(_much := 1.0) -> void:
	pass
