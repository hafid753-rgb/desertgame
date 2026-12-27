extends Node3D
## Photographs the district from fixed places, without the hero (survey mode).
##   godot --path . --rendering-method forward_plus --resolution 1280x720 res://tools/zeina/look.tscn -- survey map=zeina out=/tmp/z shots=street,hotel [cam=x,y,z,tx,ty,tz,fov]
## Every shot is out_<name>.jpg. Times and memory go to stdout.
const SHOTS := {
	"start": [Vector3(1.6, 1.75, -34.5), Vector3(0.4, 2.6, 0.0), 62.0],          # what the player sees first
	"avenue": [Vector3(-22, 1.7, -27.0), Vector3(40, 2.2, -21.0), 58.0],
	"avenue2": [Vector3(26, 1.7, -28.5), Vector3(-40, 3.0, -17.0), 58.0],
	"across": [Vector3(2, 1.7, -9.0), Vector3(-6, 3.0, -70.0), 62.0],
	"hotel": [Vector3(-17, 2.0, -31.0), Vector3(3, 11.0, 4.0), 66.0],
	"ground": [Vector3(8.5, 0.75, -26.0), Vector3(12.0, 0.45, -21.0), 50.0],
	"forecourt": [Vector3(13.0, 1.7, -12.5), Vector3(-6.0, 2.0, -3.0), 62.0],
	"side": [Vector3(48, 1.8, -28), Vector3(110, 3.0, -52), 58.0],
	"roof": [Vector3(-8.0, 29.6, 3.0), Vector3(-40.0, 8.0, -90.0), 66.0],
	"lobby": [Vector3(5.0, 1.7, 3.0), Vector3(-3.0, 1.6, 14.0), 66.0],
	"air": [Vector3(-46, 30, -78), Vector3(6, 3, -8), 52.0],
	"far": [Vector3(-4, 1.8, -52), Vector3(70, 6.0, -160), 58.0],
}
var eye: Camera3D


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	var t0 := Time.get_ticks_msec()
	add_child((load("res://game/shooter/tevragh_zeina.tscn") as PackedScene).instantiate())
	print("LOOK built %d ms, static %d MB" % [Time.get_ticks_msec() - t0, OS.get_static_memory_usage() / 1048576])
	eye = Camera3D.new()
	eye.near = 0.05
	eye.far = 2600.0
	add_child(eye)
	for i in 6:
		await get_tree().process_frame
	if arg.has("all"):           # the whole town, not only what is near the start
		for c in find_children("*", "Node3D", true, false):
			if c is LastCity:
				c.finish()
	if arg.has("nofog"):
		for w: WorldEnvironment in find_children("*", "WorldEnvironment", true, false):
			w.environment.fog_enabled = false
			w.environment.volumetric_fog_enabled = false
	if arg.has("contact"):       # how much the contact shading takes from direct light
		for w: WorldEnvironment in find_children("*", "WorldEnvironment", true, false):
			w.environment.ssao_light_affect = float(arg["contact"])
	for l: DirectionalLight3D in find_children("*", "DirectionalLight3D", true, false):
		l.shadow_normal_bias = float(arg.get("nbias", l.shadow_normal_bias))
		l.shadow_bias = float(arg.get("bias", l.shadow_bias))
	if arg.has("shadows"):
		RenderingServer.directional_shadow_atlas_set_size(int(arg["shadows"]), true)
	var list := []
	for n in String(arg.get("shots", "")).split(",", false):
		list.append([n, SHOTS[n]])
	if arg.has("cam"):
		for c in String(arg["cam"]).split("/", false):
			var v := c.split_floats(",")
			list.append(["cam%d" % list.size(), [Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), v[6] if v.size() > 6 else 60.0]])
	for s in list:
		eye.global_position = s[1][0]
		eye.look_at(s[1][1])
		eye.fov = s[1][2]
		eye.make_current()
		for i in 2:
			await get_tree().physics_frame
		for n in find_children("RoomLight", "", true, false):          # (the eye used to the place)
			(n as RoomLight).settle()
		for n in find_children("*", "", true, false):
			if n is Landmark:
				(n as Landmark).look(eye.global_position)
		var t := Time.get_ticks_msec()
		RenderingServer.render_loop_enabled = true
		for i in int(arg.get("warm", "4")):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [arg.get("out", "/tmp/z"), s[0]], 0.93)
		RenderingServer.render_loop_enabled = false
		print("LOOK %s %d ms, %d draws, %d k tris, video %d MB" % [s[0], (Time.get_ticks_msec() - t), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	print("LOOK done")
	get_tree().quit()
