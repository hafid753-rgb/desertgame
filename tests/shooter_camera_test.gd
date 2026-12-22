extends Node3D

func _ready() -> void:
	var body := CharacterBody3D.new()
	add_child(body)
	var target := Node3D.new()
	body.add_child(target)
	var rig := preload("res://game/shooter/shooter_camera.gd").new()
	add_child(rig)
	rig.target = target
	rig.pitch = 0
	rig.set_process(false)
	var frame := 1.0 / 60
	rig._process(frame)
	assert(is_equal_approx(rig.position.z,rig.DIST))
	# A jamb whose edge is just beyond the centre ray.
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1,4,0.1)
	col.shape = box
	wall.add_child(col)
	wall.position = Vector3(0.84,1,1.4)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	rig._process(frame)
	var tight := rig.position.z
	assert(tight < 1.4 and tight > 1.0)
	wall.free()
	await get_tree().physics_frame
	rig._process(frame)
	assert(rig.position.z > tight and rig.position.z < 2.0)
	body.velocity = Vector3.FORWARD * 5
	for i in 60:
		rig._process(frame)
	assert(rig.position.z > 3.39 and rig.camera.fov > 65)
	rig.aim_amount = 1
	rig._process(frame)
	assert(is_equal_approx(rig.camera.fov,rig.FOV_AIM))
	print("PASS camera clearance, recovery, sprint and aim")
	get_tree().quit()
