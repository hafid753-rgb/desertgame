class_name WalkMap
extends NavigationRegion3D
## Where one can walk near the fight: Godot's navigation mesh, built from the
## level's static colliders as the level starts (Godot docs, "Using navigation
## meshes": baked by script from source geometry). 0.1 s for 140 x 90 m.
## AGLS's AI walks on Unreal's own (its MoveTo tasks).

const CELL := 0.25
const CELL_H := 0.10


## `parked`: bodies that are not static but stand in the way (the pickups):
## [corners on the ground, height].
static func build(root: Node, area: AABB, parked: Array = [], city: LastCity = null) -> WalkMap:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = CELL
	nm.cell_height = CELL_H
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 45.0
	nm.filter_baking_aabb = area
	var src := NavigationMeshSourceGeometryData3D.new()
	if city:                                       # (its ground alone is two million faces: only what lies here)
		for q: Array in CityPaths.street(root, city):
			src.merge(q[1])
		src.add_faces(CityPaths.ground(city, area), Transform3D.IDENTITY)
		var here: Array[RuinBlock] = []
		for k: Vector2i in city.blocks:
			if area.grow(40.0).has_point(Vector3((k.x + 0.5) * 64.0 - 512.0, 0.0, (k.y + 0.5) * 64.0 - 512.0)):
				here.append(city.blocks[k])
		for m in city.landmarks:
			here.append_array(m.reaching(area))
		for b in here:
			for f in b.faces():
				src.add_faces(f, Transform3D.IDENTITY)
	else:
		NavigationServer3D.parse_source_geometry_data(nm, src, root)
	for p: Array in parked:
		src.add_projected_obstruction(p[0], area.position.y, area.size.y, false)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := root.get_viewport().world_3d.navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_H)
	var me := WalkMap.new()
	me.name = "WalkMap"
	me.navigation_mesh = nm
	return me


## Is he past corner `i` of his way? On the flat a step before it; on stairs
## only on it, or he cuts across from one flight to the next.
static func past(at: Vector3, w: PackedVector3Array, i: int, flat := 0.45) -> bool:
	var level := absf(w[i + 1].y - w[i].y) < 0.3 and absf(w[i].y - at.y) < 0.5
	return Vector2(w[i].x - at.x, w[i].z - at.z).length() < (flat if level else 0.17)


## The way from one place to another; the straight line where there is none.
static func way(world: World3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var w := NavigationServer3D.map_get_path(world.navigation_map, from, to, true)
	return w if w.size() > 1 else PackedVector3Array([from, to])
