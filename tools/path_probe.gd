extends Node
## Lists what a capsule would hit along a straight line (path planning for
## the flute short's 120 km/h run).
func _ready() -> void:
	var j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await get_tree().create_timer(0.3).timeout
	await get_tree().physics_frame
	var t: JourneyTerrain = j.terrain
	var oc: Vector3 = j.world.oasis_center
	var space := get_viewport().get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = 0.6
	for start in [Vector2(300, -60), Vector2(260, -40), Vector2(-330, -80), Vector2(-300, -150), Vector2(200, -60), Vector2(-250, -60)]:
		var a := Vector3(start.x, 0, start.y)
		var b := oc + Combat.flat(a - oc).normalized() * 22.0
		var n := int(a.distance_to(b) / 1.5)
		var hits := {}
		for i in n:
			var pt := a.lerp(b, float(i) / n)
			pt.y = t.height(pt.x, pt.z) + 1.0
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = sh
			q.transform = Transform3D(Basis(), pt)
			q.collision_mask = Combat.LAYER_WORLD
			for r in space.intersect_shape(q, 4):
				var c: Object = r["collider"]
				if c == t or (c is Node and (c as Node).name.contains("Terrain")):
					continue
				hits[str((c as Node).name) + "@" + str(Vector2i(int(pt.x), int(pt.z)))] = true
		print("LINE ", start, " len %.0f " % a.distance_to(b), " hits ", hits.keys().size(), " ", hits.keys().slice(0, 6))
	get_tree().quit()
