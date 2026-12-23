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
static func build(root: Node, area: AABB, parked: Array = []) -> WalkMap:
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


## The way from one place to another; the straight line where there is none.
static func way(world: World3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var w := NavigationServer3D.map_get_path(world.navigation_map, from, to, true)
	return w if w.size() > 1 else PackedVector3Array([from, to])
