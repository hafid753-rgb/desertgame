extends Node
## Photographs and films the hero in the Tevragh Zeina level, in the light the game has.
## Stills:
##   godot --path . --rendering-method forward_plus --fixed-fps 60 res://tools/scavenger/street.tscn -- out=/tmp/st [shots=0,1,2]
## Clips, one jpg a frame (out_0001.jpg ...), moved by his own controls:
##   godot --path . --rendering-method forward_plus --fixed-fps 30 res://tools/scavenger/street.tscn -- film=run out=/tmp/run [every=10]
const Film := preload("res://tools/scavenger/film.gd")
## [where he stands, his yaw, what he does, seconds of it, camera from him (right, up, front), look height, fov]; an empty camera: the game's own
const SHOTS := [
	[Vector3(1.0, 0.0, -22.0), 0.0, "idle", 1.6, Vector3(-1.35, 1.25, 3.1), 0.98, 36.0],
	[Vector3(4.0, 0.0, -30.0), PI, "aim", 1.0, Vector3.ZERO, 0.0, 0.0],
	[Vector3(6.0, 0.0, -22.5), 0.0, "idle", 1.6, Vector3(-0.62, 1.62, 1.15), 1.52, 36.0],
	[Vector3(1.0, 0.0, -21.5), 0.0, "run", 1.1, Vector3(-1.9, 0.85, 3.1), 0.95, 40.0],
	[Vector3(4.0, 0.0, -30.0), PI, "run", 1.2, Vector3.ZERO, 0.0, 0.0],
	[Vector3(1.0, 0.0, -21.0), 0.0, "crouch", 1.6, Vector3(-1.9, 0.95, 2.2), 0.62, 38.0],
	[Vector3(1.0, 0.0, -21.0), 0.0, "aim", 1.2, Vector3(-1.5, 1.35, 2.5), 1.18, 36.0],
	[Vector3(1.0, 0.0, -22.0), 0.0, "idle", 1.6, Vector3(1.6, 1.5, -2.6), 1.05, 38.0],
]
## where, yaw, "lead" (steps before the camera rolls), "do" (film.gd's steps, seconds), "cam": "still" stands in the street,
## "with" goes along with him, "orbit" goes once round him, "game" is the game's own; from -> to over the clip as (right, up, front) of his start
const CLIPS := {
	"arrive": {"at": Vector3(1.0, 0, -20.0), "yaw": 0.0, "lead": "idle:0.5,walk:0.8", "do": "walk:4.0", "cam": "still", "from": Vector3(-1.3, 1.0, 9.0), "to": Vector3(-0.95, 1.4, 8.5), "look": [0.95, 1.25], "fov": [34.0, 36.0]},
	"portrait": {"at": Vector3(6.0, 0, -22.5), "yaw": 0.0, "lead": "walk:0.6,idle:1.2", "do": "idle:3.6", "cam": "with", "from": Vector3(-0.95, 1.62, 1.75), "to": Vector3(-0.55, 1.64, 1.2), "look": [1.45, 1.55], "fov": [36.0, 33.0]},
	"orbit": {"at": Vector3(1.0, 0, -22.0), "yaw": 0.0, "lead": "idle:1.6", "do": "idle:6.4", "cam": "orbit", "from": Vector3(-0.9, 1.4, 3.15), "to": Vector3(-0.9, 1.4, 3.15), "look": [0.96, 0.96], "fov": [36.0, 36.0]},
	"run": {"at": Vector3(2.0, 0, -18.0), "yaw": 0.0, "lead": "idle:0.4,run:0.8", "do": "run:3.2", "cam": "with", "from": Vector3(-2.9, 0.95, 1.9), "to": Vector3(-2.3, 1.1, 2.9), "look": [0.95, 1.0], "fov": [38.0, 38.0]},
	"game": {"at": Vector3(4.0, 0, -30.5), "yaw": PI, "lead": "idle:0.5", "do": "idle:0.3,run:2.1,aim:1.8", "cam": "game"},
	"climb": {"at": Vector3(3.4, 0, -11.0), "yaw": PI, "lead": "idle:0.4", "do": "run:0.85,jump:1.2,jump:1.7,walk:0.5,jump:1.4,jump:1.5,idle:1.3", "cam": "still", "from": Vector3(6.0, 1.6, 0.9), "to": Vector3(5.0, 5.3, 0.4), "look": [1.0, 0.95], "fov": [38.0, 31.0]},
	"pack": {"at": Vector3(1.0, 0, -29.0), "yaw": PI, "lead": "idle:0.4,walk:0.8", "do": "walk:3.2", "cam": "with", "from": Vector3(1.5, 1.35, -2.7), "to": Vector3(-0.9, 1.5, -2.5), "look": [1.05, 1.15], "fov": [36.0, 34.0]},
	"strafe": {"at": Vector3(4.0, 0, -22.0), "yaw": 0.0, "lead": "aim:0.9", "do": "aim:0.4,left:1.4,right:1.5", "cam": "with", "from": Vector3(-1.7, 1.3, 2.9), "to": Vector3(-1.5, 1.35, 2.7), "look": [1.1, 1.1], "fov": [38.0, 38.0]},
	"crouch": {"at": Vector3(0.0, 0, -20.0), "yaw": 0.0, "lead": "idle:0.6", "do": "crouch:1.0,crouchwalk:2.4", "cam": "with", "from": Vector3(-2.4, 0.95, 2.0), "to": Vector3(-2.6, 0.9, 1.2), "look": [0.75, 0.62], "fov": [38.0, 38.0]},
	"roll": {"at": Vector3(1.0, 0, -17.0), "yaw": 0.0, "lead": "idle:0.4,run:0.8", "do": "run:0.4,roll:2.2", "cam": "with", "from": Vector3(-3.4, 1.0, 0.8), "to": Vector3(-3.2, 1.0, 1.4), "look": [0.75, 0.85], "fov": [38.0, 38.0]},
	"vault": {"at": Vector3(5.9, 0, -18.4), "yaw": PI, "lead": "idle:0.5,run:0.7", "do": "run:0.42,jump:2.2", "cam": "still", "from": Vector3(4.2, 1.75, 4.6), "to": Vector3(3.9, 1.85, 6.6), "look": [1.0, 1.0], "fov": [42.0, 42.0]},
	"getin": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0", "do": "enter:4.5,drive:1.6", "cam": "still", "from": Vector3(3.6, 1.7, -2.2), "to": Vector3(2.6, 1.5, -2.6), "look": [1.0, 1.1], "fov": [42.0, 46.0], "track": "car"},
	"drive": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0,enter:4.6", "do": "drivefast:2.6,driveright:0.5,drive:0.8,driveleft:0.7,drive:1.4", "cam": "game"},
	"slide": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0,enter:4.6,drivefast:2.2", "do": "drivefast:0.4,slide:1.5,brake:0.8", "cam": "still", "from": Vector3(-16.1, 1.0, -3.3), "to": Vector3(-14.7, 1.15, -2.9), "look": [0.8, 0.85], "fov": [40.0, 50.0], "track": "car"},
	"getout": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0,enter:4.6,drive:0.9,brake:0.5,coast:0.6", "do": "leave:4.4,idle:0.4", "cam": "with", "from": Vector3(3.4, 1.7, -2.6), "to": Vector3(2.9, 1.6, -3.0), "look": [1.0, 1.0], "fov": [44.0, 42.0]},
	"pistol": {"at": Vector3(3.0, 0, -22.5), "yaw": 0.0, "lead": "idle:0.8", "do": "gun2:1.9,aim:1.0,shoot:0.4,shoot:0.4,shoot:0.5", "cam": "with", "from": Vector3(-1.35, 1.45, 2.5), "to": Vector3(-1.75, 1.45, 1.9), "look": [1.1, 1.2], "fov": [40.0, 38.0]},
	"onehand": {"at": Vector3(0.3, 0, -19.0), "yaw": 0.0, "lead": "idle:0.4,gun2:2.0,gun2:0.6", "do": "walk:1.8,aim:0.9,shoot:0.4,shoot:0.5,run:1.4", "cam": "with", "from": Vector3(-1.7, 1.3, 2.7), "to": Vector3(-2.1, 1.25, 2.4), "look": [1.05, 1.1], "fov": [40.0, 40.0]},
	"eagle": {"at": Vector3(3.0, 0, -22.5), "yaw": 0.0, "lead": "idle:0.4,gun2:2.0", "do": "gun3:1.4,aim:0.7,shoot:0.6,shoot:0.6,reload:3.0", "cam": "with", "from": Vector3(-1.2, 1.5, 1.9), "to": Vector3(-1.45, 1.45, 1.6), "look": [1.2, 1.2], "fov": [40.0, 38.0]},
	"pistolgame": {"at": Vector3(4.0, 0, -30.5), "yaw": PI, "lead": "idle:0.5,gun2:2.0", "do": "run:1.8,aim:0.6,shoot:0.4,shoot:0.4,aimwalk:0.8,shoot:0.4", "cam": "game"},
	"prone": {"at": Vector3(1.0, 0, -22.0), "yaw": 0.0, "lead": "idle:0.6", "do": "idle:0.2,prone:2.2,crawl:2.6", "cam": "with", "from": Vector3(-2.3, 0.85, 2.6), "to": Vector3(-2.2, 0.6, 1.9), "look": [0.7, 0.28], "fov": [40.0, 40.0]},
}
## The dead in a clip: "dead": [[which of the level's, where, yaw, "stand" | "rounds" | "sprint" | a clip they play], ...]; the rest are away.
## "on": which of them he aims at while he aims, and where: [seconds from the start, which, bone]
const DEAD_CLIPS := {
	"eavenue": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:4.6", "cam": "at", "from": Vector3(-25.0, 1.55, -24.8), "to": Vector3(-18.6, 1.7, -24.2), "aim": [Vector3(12.0, 2.6, -19.6), Vector3(14.0, 2.9, -19.4)], "fov": [56.0, 56.0]},
	"emarket": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:4.2", "cam": "at", "from": Vector3(2.0, 1.45, -35.4), "to": Vector3(5.6, 1.5, -35.0), "aim": [Vector3(10.0, 0.85, -38.3), Vector3(13.6, 0.95, -38.2)], "fov": [52.0, 50.0]},
	"ehotel": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:4.2", "cam": "at", "from": Vector3(-19.5, 1.1, -30.6), "to": Vector3(-18.0, 3.2, -30.0), "aim": [Vector3(2.0, 6.0, 2.0), Vector3(3.0, 10.5, 4.0)], "fov": [62.0, 64.0]},
	"flags": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:2.6", "cam": "at", "from": Vector3(-17.4, 1.9, -12.0), "to": Vector3(-16.4, 2.0, -11.4), "aim": [Vector3(-12.4, 4.0, -3.4), Vector3(-12.2, 4.1, -3.4)], "fov": [38.0, 34.0]},
	"carry": {"at": Vector3(-4.0, 0, -18.4), "yaw": PI * 1.5, "lead": "idle:0.4", "do": "walk:1.5,run:1.6,sprint:1.5,aim:1.2,burst:0.5,aim:0.7", "cam": "with", "from": Vector3(-3.5, 1.1, 1.9), "to": Vector3(-3.2, 1.2, 2.3), "look": [0.98, 1.05], "fov": [40.0, 38.0]},
	"zwalk": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:4.8", "cam": "at", "from": Vector3(6.6, 1.15, -20.6), "to": Vector3(6.2, 1.25, -20.4), "aim": [Vector3(13.5, 1.05, -19.6), Vector3(11.0, 1.1, -19.7)], "fov": [30.0, 30.0],
		"dead": [[0, Vector3(14.5, 0, -19.4), PI * 0.5, "rounds", Vector3(2, 0, -20.4)], [1, Vector3(19.5, 0, -21.2), PI * 0.5, "rounds", Vector3(4, 0, -21.6)]]},
	"zface": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:3.6", "cam": "head", "who": 0, "from": Vector3(-0.35, 0.02, -1.25), "to": Vector3(0.30, 0.04, -1.05), "fov": [30.0, 28.0],
		"dead": [[0, Vector3(9.0, 0, -20.0), PI * 0.62, "rounds", Vector3(-4, 0, -25.4)]]},
	"zguard": {"at": Vector3(-60.0, 0, -31.0), "yaw": 0.0, "lead": "idle:0.2", "do": "idle:3.4", "cam": "head", "who": 1, "from": Vector3(0.5, -0.1, -1.7), "to": Vector3(-0.2, 0.0, -1.3), "fov": [32.0, 30.0],
		"dead": [[1, Vector3(9.0, 0, -20.0), PI * 0.62, "Z_Screaming_02"]]},
	"zhunt": {"at": Vector3(3.0, 0, -22.0), "yaw": PI * 1.5, "lead": "idle:0.4,gun2:2.0", "do": "idle:0.5,aim:0.9,shoot:0.35,shoot:0.35,shoot:0.35,shoot:0.4,aim:0.5,shoot:0.35,shoot:0.35,shoot:0.35,shoot:0.5,aim:1.4", "cam": "game",
		"dead": [[1, Vector3(14.6, 0, -21.0), PI * 0.5, "sprint"], [0, Vector3(20.0, 0, -22.8), PI * 0.5, "sprint"]], "on": [[0.0, 1, "Spine"], [2.0, 1, "Head"], [2.9, 0, "Spine"], [4.2, 0, "Head"]]},
	"zleg": {"at": Vector3(-2.6, 0, -20.7), "yaw": PI * 1.5, "lead": "idle:0.4,gun1:0.8", "do": "aim:0.7,shoot:0.3,shoot:0.3,shoot:0.3,aim:3.9,shoot:0.3,aim:1.0", "cam": "at", "from": Vector3(5.7, 1.0, -24.7), "to": Vector3(5.0, 0.55, -23.8), "aim": [Vector3(8.0, 0.9, -21.0), Vector3(6.0, 0.5, -21.0)], "on_him": 1, "fov": [44.0, 40.0],
		"dead": [[1, Vector3(8.4, 0, -20.9), PI * 0.5, "rounds", Vector3(-12, 0, -21.4)]], "on": [[0.0, 1, "LeftLowerLeg"], [2.4, 1, "Head"]]},
	"zclaw": {"at": Vector3(1.0, 0, -21.0), "yaw": PI * 1.5, "lead": "idle:0.6", "do": "idle:1.6,back:1.0,sprint:1.6", "cam": "at", "from": Vector3(3.4, 1.35, -25.6), "to": Vector3(2.2, 1.35, -25.8), "aim": [Vector3(2.6, 1.1, -21.0), Vector3(1.0, 1.05, -21.0)], "fov": [42.0, 44.0],
		"dead": [[0, Vector3(6.2, 0, -21.0), PI * 0.5, "sprint"]]},
	"zhit": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0,enter:4.6,drivefast:1.9", "do": "drivefast:0.35,driveright:0.4,drivefast:0.3,driveleft:0.35,drivefast:1.6", "cam": "at", "from": Vector3(46.0, 1.0, -20.4), "to": Vector3(46.3, 0.9, -20.2), "aim": [Vector3(25.0, 1.0, -26.0), Vector3(39.0, 0.8, -24.2)], "fov": [24.0, 48.0],
		"dead": [[0, Vector3(30.0, 0, -24.9), PI * 0.5, "stand"], [1, Vector3(37.0, 0, -24.4), PI * 0.5, "stand"]]},
	"fight": {"at": Vector3(1.0, 0, -30.5), "yaw": PI, "lead": "idle:0.3", "do": "run:1.0,aim:0.9,burst:0.5,aim:0.4,burst:0.5,aim:0.4,burst:0.6,aimwalk:1.2,burst:0.5,aim:0.6,sprint:1.0", "cam": "game",
		"dead": [[0, Vector3(14.0, 0, -18.0), PI * 0.5, "sprint"], [1, Vector3(-13.0, 0, -17.0), PI * 1.5, "sprint"]], "on": [[0.0, 0, "UpperChest"], [3.4, 1, "UpperChest"]]},
	"zcar": {"at": Vector3(5.5, 0, -29.75), "yaw": PI, "lead": "idle:1.0,enter:4.6", "do": "drivefast:3.4,brake:1.6", "cam": "game",
		"dead": [[0, Vector3(27.0, 0, -27.0), PI * 0.5, "stand"], [1, Vector3(38.0, 0, -26.6), PI * 0.5, "stand"]]},
}
var s: Node
var h: ShooterHero
var _aim_on: Array = []
var _clock := 0.0
var _head := Vector3.INF
var eye: Camera3D
var arg := {}


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in (s.zombies if arg.has("raiders") else s.raiders + s.zombies):          # raiders=on: they fight
		r.set_physics_process(false)
		r.visible = false
		if r is Zombie:
			r.remove_from_group("zombies")
	get_viewport().msaa_3d = Viewport.MSAA_2X
	print("STREET loaded %d s, memory %d MB, video %d MB (textures %d, buffers %d)" % [Time.get_ticks_msec() / 1000, OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576])
	for c in s.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = arg.has("hud")
	if arg.has("film"):
		for n in String(arg["film"]).split(","):
			await _clip(n)
	else:
		await _stills()
	get_tree().quit()


func _place(at: Vector3, yaw: float) -> void:
	h.state = "MOVE"
	h.velocity = Vector3.ZERO
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = false
	h.global_position = at + Vector3.UP * 0.05
	h.rotation.y = yaw
	h._face_yaw = yaw
	s.cam.target = h.model
	s.cam.yaw = yaw
	s.cam.pitch = -0.05


func _own_eye(on: bool) -> void:
	if on and eye == null:
		eye = Camera3D.new()
		eye.near = 0.03
		add_child(eye)
	elif not on and eye:
		eye.queue_free()
		eye = null
	if not on:
		(s.cam.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()


## Runs film.gd's steps; each_frame is called once for every frame he is in.
func _act(steps: String, each_frame: Callable) -> void:
	for st in steps.split(",", false):
		var p := st.split(":")
		var q: Array = Film.STEPS[p[0]]
		var n := int(round(float(p[1]) * Engine.physics_ticks_per_second * 0.5))          # 30 frames a second, two steps of physics each
		var held := maxi(int(float(q[3]) * 30.0), 1)
		h.gait = AglsMovement.Gait.WALK if String(p[0]).ends_with("walk") else AglsMovement.Gait.RUN      # his walk key
		for i in n:
			h.ctl["move"] = q[0]
			h.ctl["aim"] = q[1]
			for k: String in q[2]:
				h.ctl[k] = q[2][k] if i < held else (Vector2.ZERO if q[2][k] is Vector2 else (0 if q[2][k] is int else false))
			await get_tree().process_frame
			await each_frame.call()


## The dead take their places; they start moving with the clip.
func _wake(c: Dictionary) -> void:
	for row: Array in c.get("dead", []):
		var z: Zombie = s.zombies[row[0]]
		if z.dead or z.crawling or z.health < 100.0:          # a new one for each clip
			var n := Zombie.new()
			n.who = z.who
			n.seed_value = z.seed_value + 1
			s.add_child(n)
			s.zombies[row[0]] = n
			s.cam.exclude.append(n.get_rid())
			z.queue_free()
			z = n
		z.global_position = s._ground(row[1]) + Vector3.UP * 0.03
		z._yaw = row[2]
		z.control_yaw = row[2]
		z.rotation.y = row[2]
		z.rounds = PackedVector3Array()
		z.target = null                      # (he stands and sees nobody until the clip begins)
		z.visible = true
		z.add_to_group("zombies")
		z.set_physics_process(true)


func _loose(c: Dictionary) -> void:
	for row: Array in c.get("dead", []):
		var z: Zombie = s.zombies[row[0]]
		z.target = h
		z.global_position = s._ground(row[1]) + Vector3.UP * 0.03
		match String(row[3]):
			"stand":
				pass
			"rounds":
				z.rounds = PackedVector3Array([s._ground(row[4])])
				z._wait = 0.0
				z._round = 0
			"sprint":
				z.detection = 1.0
			_:
				z._play(row[3], 1.0, 9.0, Vector2(0.5, 3.0))


## He looks at the part of the zombie he is to hit, as a player's hand would move.
func _take_aim(dt: float) -> void:
	if _aim_on.is_empty() or not bool(h.ctl["aim"]):
		return
	var row: Array = _aim_on[0]
	for r: Array in _aim_on:
		if _clock >= float(r[0]):
			row = r
	var z: Zombie = s.zombies[row[1]]
	var at := z.model.at_bone(row[2]) + z.velocity * 0.03
	var to: Vector3 = (at - s.cam.camera.global_position).normalized()
	var k := 1.0 - exp(-9.0 * dt)
	s.cam.yaw = lerp_angle(s.cam.yaw, atan2(-to.x, -to.z), k)
	s.cam.pitch = lerpf(s.cam.pitch, asin(to.y), k)


func _clip(n: String) -> void:
	var c: Dictionary = CLIPS[n] if CLIPS.has(n) else DEAD_CLIPS[n]
	_aim_on = c.get("on", [])
	_head = Vector3.INF
	_clock = 0.0
	RenderingServer.render_loop_enabled = false
	_place(c["at"], c["yaw"])
	_wake(c)
	for i in 20:
		await get_tree().process_frame
	h.ctl["move"] = Vector2(0, 1)                                    # a few steps, so that he faces that way
	for i in 14:
		await get_tree().process_frame
	h.ctl["move"] = Vector2.ZERO
	for i in 24:
		await get_tree().process_frame
	h.global_position = c["at"] + Vector3.UP * 0.02
	await _act(c.get("lead", ""), func() -> void: pass)
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, c["yaw"])
	var right := fwd.cross(Vector3.UP)
	var start := h.global_position
	var total := 0.0
	for st in String(c["do"]).split(","):
		total += float(st.split(":")[1])
	_own_eye(c["cam"] != "game")
	_loose(c)
	var every := int(arg.get("every", "1"))
	var count := [0, 0]
	var t0 := Time.get_ticks_msec()
	var shoot := func() -> void:
		count[0] += 1
		_clock += 1.0 / 30.0
		_take_aim(1.0 / 30.0)
		if arg.has("log") and h.vehicle.car and count[0] % 6 == 0:
			var car: Node3D = h.vehicle.car
			print("  %.1f car %s nose %.0f %.0f km/h" % [_clock, car.global_position.snapped(Vector3.ONE * 0.1), rad_to_deg(atan2(-car.global_basis.x.z, car.global_basis.x.x)), h.vehicle.car.speed_kmh()])
		if arg.has("log") and count[0] % 15 == 0:
			for row: Array in c.get("dead", []):
				var z: Zombie = s.zombies[row[0]]
				print("  %.1f %s %s v %.1f d %.1f hp %.0f %s %s near %.1f on %s" % [_clock, z.who, Zombie.Mind.keys()[z.mind], Vector2(z.velocity.x, z.velocity.z).length(), z.global_position.distance_to(h.global_position), z.health, "dead" if z.dead else "crawls" if z.crawling else "", z.model.stack.top_clip(), z.model.layer.near, s.cam.aim_collider])
		if c["cam"] in ["at", "head"]:
			var t := clampf(count[0] / (total * 30.0), 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t)
			var o: Vector3 = (c["from"] as Vector3).lerp(c["to"], t)
			eye.fov = lerpf(c["fov"][0], c["fov"][1], t)
			if c["cam"] == "at":
				eye.global_position = s._ground(o) + Vector3.UP * o.y
				var see: Vector3 = s._ground((c["aim"][0] as Vector3).lerp(c["aim"][1], t)) + Vector3.UP * lerpf(c["aim"][0].y, c["aim"][1].y, t)
				if c.has("on_him"):                       # goes along with one of the dead
					var z: Zombie = s.zombies[c["on_him"]]
					var mid := z.model.ragdoll.hips() if z.model.ragdoll and z.model.ragdoll.started else z.model.at_bone("Chest")
					_head = mid if _head == Vector3.INF else _head.lerp(mid, 0.12)
					see = _head
				eye.look_at(see)
			else:
				var z: Zombie = s.zombies[c["who"]]
				var head := z.model.at_bone("Head") + Vector3.UP * 0.06
				_head = head if _head == Vector3.INF else _head.lerp(head, 0.25)
				eye.global_position = _head + Basis(Vector3.UP, z._yaw) * o
				eye.look_at(_head)
			eye.make_current()
		elif c["cam"] != "game":
			var t := clampf(count[0] / (total * 30.0), 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t)
			var o: Vector3 = (c["from"] as Vector3).lerp(c["to"], t)
			if c["cam"] == "orbit":
				var round := TAU * clampf(count[0] / (total * 30.0), 0.0, 1.0)
				o = Vector3((c["from"] as Vector3).x, 0, (c["from"] as Vector3).z).rotated(Vector3.UP, round) + Vector3.UP * (c["from"] as Vector3).y
			var base := start if c["cam"] == "still" else h.global_position
			var on: Vector3 = h.global_position
			if c.get("track", "") == "car" and h.vehicle.car:
				on = on.lerp(h.vehicle.car.global_position, clampf(h.vehicle.t if h.vehicle.phase == "seat" else 0.0, 0.0, 1.0))
			eye.fov = lerpf(c["fov"][0], c["fov"][1], t)
			eye.global_position = base + right * o.x + Vector3.UP * o.y + fwd * o.z
			eye.look_at(on + Vector3.UP * lerpf(c["look"][0], c["look"][1], t))
			eye.make_current()
		if count[0] % every != 0:
			return
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		count[1] += 1
		get_viewport().get_texture().get_image().save_jpg("%s_%04d.jpg" % [arg.get("out", "/tmp/clip"), count[1]] if not String(arg["film"]).contains(",") else "%s_%s_%04d.jpg" % [arg.get("out", "/tmp/clip"), n, count[1]], 0.95)
		RenderingServer.render_loop_enabled = false
	await _act(c["do"], shoot)
	print("CLIP %s %d frames, %.1f s each, he went %.1f m" % [n, count[1], (Time.get_ticks_msec() - t0) / 1000.0 / maxi(count[1], 1), h.global_position.distance_to(start)])
	if h.get("stance") != null:
		print("stance ", h.get("stance"))
	h.ctl["drop"] = false
	await _act("idle:1.0", func() -> void: pass)
	for row: Array in c.get("dead", []):
		var z: Zombie = s.zombies[row[0]]
		z.set_physics_process(false)
		z.visible = false
		z.remove_from_group("zombies")


func _stills() -> void:
	for n in String(arg.get("shots", "0,1,2,3,4,5,6,7")).split(","):
		var q: Array = SHOTS[int(n)]
		_place(q[0], q[1])
		await _frames(10)
		h.ctl["move"] = Vector2(0, 1)                               # a few steps, so that he faces that way
		await _frames(45)
		h.ctl["move"] = Vector2.ZERO
		await _frames(40)
		if q[2] == "crouch":
			h.ctl["drop"] = true
			await _frames(6)
			h.ctl["drop"] = false
		h.ctl["move"] = Vector2(0, 1) if q[2] == "run" else Vector2.ZERO
		h.ctl["aim"] = q[2] == "aim"
		await _frames(int(float(q[3]) * 60.0))
		_own_eye(q[4] != Vector3.ZERO)
		if q[4] != Vector3.ZERO:
			var sk := h.model.skel                                      # from where he really faces
			var f := sk.global_basis * (sk.get_bone_global_pose(sk.find_bone("Hips")).basis * sk.get_bone_global_rest(sk.find_bone("Hips")).basis.inverse() * Vector3.BACK)
			f = Vector3(f.x, 0.0, f.z).normalized()
			var r := f.cross(Vector3.UP)
			eye.fov = q[6]
			var at := h.global_position
			eye.global_position = at + r * q[4].x + Vector3.UP * q[4].y + f * q[4].z
			eye.look_at(at + Vector3.UP * float(q[5]))
			eye.make_current()
		h.set_physics_process(false)
		RenderingServer.render_loop_enabled = true
		for i in int(arg.get("settle", "3")):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [arg.get("out", "/tmp/st"), n], 0.95)
		print("STREET %s %d s" % [n, Time.get_ticks_msec() / 1000])
		RenderingServer.render_loop_enabled = false
		h.set_physics_process(true)
		if q[2] == "crouch":
			h.ctl["drop"] = true
			await _frames(6)
			h.ctl["drop"] = false
			await _frames(40)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
