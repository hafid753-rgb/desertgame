extends Node3D
## Reproduce the ground grab search without loading character animations.
var failures := 0
var ledges: AglsLedges

func _ready() -> void:
	var district := preload("res://game/shooter/tevragh_zeina.gd").new()
	add_child(district)
	district.build()
	var player := CharacterBody3D.new()
	add_child(player)
	ledges = AglsLedges.new(player,0.85)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# (the ruined city's ground, or the old district's)
	var terrain := (district.city.get_node("CityGround") if district.city else district.get_node("DistrictTerrain")) as StaticBody3D
	var layer := terrain.collision_layer
	terrain.collision_layer = 8
	for p in [Vector3(-381,20,205), Vector3(156,20,-250), Vector3(421,20,347), Vector3(-137,20,-396)]:
		var query := PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*28,8)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or absf(hit.position.y-district.height_at(p.x,p.z))>0.01:
			print("FAILED terrain at ",p)
			failures += 1
	terrain.collision_layer = layer
	_path(Vector3(0,0,-8),Vector3(0,0,9.8))
	_path(Vector3(0,0,9.8),Vector3(6.6,0,9.8))
	var base := 0.0
	for i in 7:
		var rise := 4.4 if i==0 else 3.8
		var mid := base+rise/2
		_path(Vector3(6.6,base,9.8),Vector3(6.6,base,11.4))
		_path(Vector3(6.6,base,11.4),Vector3(6.6,mid,16.2))
		_path(Vector3(6.6,mid,16.2),Vector3(6.6,mid,17.2))
		_path(Vector3(6.6,mid,17.2),Vector3(8.6,mid,17.2))
		_path(Vector3(8.6,mid,17.2),Vector3(8.6,mid,16.2))
		base += rise
		_path(Vector3(8.6,mid,16.2),Vector3(8.6,base,11.4))
		_path(Vector3(8.6,base,11.4),Vector3(8.6,base,9.8))
		_path(Vector3(8.6,base,9.8),Vector3(6.6,base,9.8))
		if i>0 and i<6:
			_path(Vector3(-21,base,10),Vector3(21,base,10))
			_path(Vector3(0,base,10),Vector3(0,base,21))
			for j in 3:
				for x in [-8.5-j*5.2,8.5+j*5.2]:
					_path(Vector3(x-1.85,base,10),Vector3(x-1.85,base,6.8))
				var rear := -6.95-j*5.2
				_path(Vector3(rear,base,10),Vector3(rear,base,13.6))
	print("Checked 14 flights and 45 suite entries")
	var floor_y := 0.0
	for edge in district.route:
		_check(edge,Vector3.RIGHT,floor_y)
		floor_y = edge.y
	_check(Vector3(4,2.2,-6.5),Vector3.BACK,0)
	_check(Vector3(4,4.4,-4),Vector3.BACK,2.2)
	var covers := CoverPoints.new()
	add_child(covers)
	covers.terrain_height = district.height_at
	covers.scan([district.cover],Vector3.ZERO,48)
	if covers.points.size()<10:
		failures += 1
	print("16 ledges, ",covers.points.size()," cover points, ",failures," failures")
	get_tree().quit(int(failures!=0))

func _check(edge: Vector3,dir: Vector3,floor_y: float) -> void:
	var feet := edge-dir*0.47
	feet.y = floor_y
	for i in 11:
		var origin := feet+Vector3.UP*(1.6+i*0.2)-dir*0.05
		var hit := ledges.try_create(origin,dir,0.0,true,0.75)
		if hit.valid and hit.origin.location.distance_to(edge)<0.08:
			var at := edge+dir*0.61+Vector3.UP*0.96
			if not ledges.tr.capsule(at,at,0.30,0.9).hit:
				return
	print("FAILED grab or clearance at ",edge)
	failures += 1

func _path(a: Vector3,b: Vector3) -> void:
	var count := ceili(a.distance_to(b)/0.21)
	for i in count+1:
		var feet := a.lerp(b,float(i)/count)
		var pos := feet+Vector3.UP*0.97
		var ground := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.13,feet-Vector3.UP*0.13))
		if ground.is_empty() or ledges.tr.capsule(pos,pos,0.3,0.87).hit:
			print("FAILED route at ",feet)
			failures += 1
			return
