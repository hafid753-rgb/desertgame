class_name PhoneLook
extends RefCounted
## What a phone can bear of the ruined town: fewer about, a smaller picture,
## shorter shadows, none of the screen effects.

## Settings in place of the command line's (Shooter.with).
const WITH := {"enemies": "0", "zombies": "2", "dead": "5"}

const REACH := 140.0               # how much of the town stands round him, metres


static func apply(main: Node3D, env: Environment, sun: DirectionalLight3D) -> void:
	var v := main.get_viewport()
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = 0.6
	v.msaa_3d = Viewport.MSAA_DISABLED
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.use_taa = false
	v.mesh_lod_threshold = 4.0
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = false
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_max_distance = 32.0


## The man's hair alone is 170,000 triangles: a phone draws its coarse levels.
static func thin(man: Node) -> void:
	var view := man.get_viewport().get_camera_3d()
	if view:
		view.far = 700.0
	for m: MeshInstance3D in man.find_children("Man*", "MeshInstance3D", true, false):
		m.lod_bias = 0.05
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
