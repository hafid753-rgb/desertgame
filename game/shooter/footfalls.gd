class_name Footfalls
extends RefCounted
## What a step sounds like and who hears it, as AGLS's Footstep_AnimNotify has
## it (its blueprint's pins): the ground under the foot chooses the cue
## (CUE_Footstep_<ground>, tools/agls/sounds.py), the gait its volume; and the
## step is reported to the hearing of the dead, by gait and ground, within the
## gait's range, crouched nearly not at all. On sand and in water they do not
## hear him, on a house's floor they do.
const VOLUME := [0.6, 0.8, 1.0]                          # walking, running, sprinting
const RANGE := [2.0, 6.0, 13.0]
const LOUD := [[0.2, 0.7, 1.0], [0.02, 0.08, 0.25]]      # standing, crouched
const HEARD := {"concrete": 0.6, "wood": 1.0, "sand": 0.0, "water": 0.0}
const DB := {"concrete": -9.0, "wood": -4.0, "sand": 7.0, "water": -10.0}      # (the cues' own proportion is kept in the files; sand is raised here to be heard at all)
static var city: LastCity                                # the ruined town's ground, if there is one


## What lies under a foot.
static func ground(at: Vector3, space: PhysicsDirectSpaceState3D) -> String:
	if city and at.y < city.water + 0.10 and city.depth_at(at) > 0.03:
		return "water"
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.30, at - Vector3.UP * 0.45, 1))
	if hit.is_empty():
		return "sand"
	var on := hit["collider"] as Node
	if on and on.is_in_group("sand") and not (city and on.name == &"CityGround" and city.paved(at)):
		return "sand"
	return "concrete"


## `gait` as in AglsMovement.Gait. `quiet`: crouched. `who` sets the dead on him.
static func step(at: Vector3, w: World3D, gait: int, quiet := false, who: Node = null, db := 0.0, kind := "walk") -> void:
	var g := clampi(gait, 0, 2)
	var on := ground(at, w.direct_space_state)
	ShooterFx.sound("%s_%s" % [kind, on], at + Vector3.UP * 0.05, float(DB[on]) + db + linear_to_db(VOLUME[g]) - (5.0 if quiet else 0.0), 3.5)
	var loud := float(LOUD[1 if quiet else 0][g]) * float(HEARD[on])
	if who and loud > 0.0:
		for z: Node in who.get_tree().get_nodes_in_group("zombies"):
			if (z as Node3D).global_position.distance_to(at) < RANGE[g]:
				z.hear(at, loud)
