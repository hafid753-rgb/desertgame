extends Node3D
## The hero in the ruined city: pictures and films of what he does there.
##   … --fixed-fps 60 res://tools/ruins/film.tscn -- at=x,z do=wait:0.5,go:x:z,use,… [out=/tmp/f still=0.8,2.0] [log=12] [list=20]
##   … --fixed-fps 30 res://tools/ruins/film.tscn -- shot=<name of reel.gd> out=/tmp/f        (thirty pictures a second of one shot)
## do: wait:<s>  go:<x>:<z> (walks there, the camera behind him)  run:, sprint:
##     look:<yaw>:<pitch> (degrees)  turn:<x>:<z>[:<pitch>] (faces a place)
##     use (takes or opens what is before him)  jump  aim:<s>[:<x>:<y>:<z>]  shoot:<s>[:dead[:<x>:<y>]] (moving so, meanwhile)
##     call (the dead that were put there have noticed him)  reload
##     raise:<x>:<z>:<who>:<yaw>[:<y>] (one more, who is after him at once)
## hand: the camera turns as a hand turns it, gathering speed and slowing down
## rec=from:to films (from:to+from:to: several pieces of one run, numbered on); fly=x,y,z,tx,ty,tz,fov,t/… a camera
## of its own along these places; dead=x:z:who:yaw,… puts some of the dead
## there; eye=x,y,z a camera beside him, clean no display, sound for
## --write-movie (nothing drawn, only heard).
var main: Node3D
var steps: Array = []
var i := -1
var t := 0.0
var all := 0.0
var arg := {}
var frame := 0
var stills: Array = []
var cam2: Camera3D
var fly: Array = []
var rec := Vector2(-1, -1)             # from the first piece's start to the last one's end
var pieces: Array[Vector2] = []
var drawn := 0
var _want := ""
var _placed: Array[Zombie] = []
var _way := PackedVector3Array()
var _way_i := 0
var _way_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	if arg.has("shot"):
		var s: Dictionary = (load("res://tools/ruins/reel.gd") as GDScript).get_script_constant_map()["SHOTS"][arg["shot"]]
		for k: String in s:
			if not arg.has(k):
				arg[k] = s[k]
	for s in String(arg.get("do", "wait:1")).split(",", false):
		steps.append(s.split(":"))
	for s in String(arg.get("still", "")).split_floats(",", false):
		stills.append(s)
	for q in String(arg.get("rec", "")).split("+", false):               # (rec= alone: only stills of a shot)
		var r := q.split_floats(":")
		pieces.append(Vector2(r[0], r[1]))
	if not pieces.is_empty():
		rec = Vector2(pieces[0].x, pieces[-1].y)
	for p in String(arg.get("fly", "")).split("/", false):
		fly.append(p.split_floats(","))
	AglsDetail.spare = false
	Look.asked = "film"
	main = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	main.with = {"auto": "1", "enemies": arg.get("enemies", "0"), "zombies": arg.get("zombies", "0"), "dead": arg.get("keep", "0"), "seed": arg.get("seed", "7")}
	if arg.has("at"):
		main.with["at"] = arg["at"]
	add_child(main)
	get_viewport().disable_3d = true
	RenderingServer.frame_post_draw.connect(_drawn_now)


func _begin() -> void:
	print("FILM starts at frame %d" % Engine.get_process_frames())           # (in the sound that --write-movie takes down)
	var h: ShooterHero = main.hero
	main.shud.visible = not arg.has("clean")
	if arg.has("yaw"):
		h.cam.yaw = deg_to_rad(float(arg["yaw"]))
		h._face_yaw = h.cam.yaw
		h.rotation.y = h.cam.yaw
	if arg.has("all") or not fly.is_empty():
		main.district.city.finish()
	if arg.has("list") and main.loot:
		for e: Dictionary in main.loot.things:
			if (e["at"] as Vector3).distance_to(h.global_position) < float(arg["list"]) and absf(e["at"].y - h.global_position.y) < 3.0:
				var dr: RuinDoor = e.get("door", e.get("holder"))
				print("FILM thing %s %s x%s at %s out %s in %s open %s" % [e["kind"], e["what"], e.get("count", "-"), (e["at"] as Vector3).snappedf(0.01), (e["out"] as Vector3).snappedf(0.01), e.get("where", "-"), dr.opened if dr else "-"])
	for d in String(arg.get("dead", "")).split(",", false):
		_raise(d.split(":"))
	if arg.has("eye") or not fly.is_empty():
		cam2 = Camera3D.new()
		cam2.near = 0.05
		cam2.far = 2600.0
		add_child(cam2)
	_next()


## One of the dead: x:z:who:yaw:y.
func _raise(q: PackedStringArray) -> Zombie:
	var h: ShooterHero = main.hero
	var z := Zombie.new()
	z.who = q[2] if q.size() > 2 else "worker"
	z.target = h
	z.seed_value = 40 + _placed.size()
	var at := Vector3(float(q[0]), 0, float(q[1]))
	at.y = float(q[4]) if q.size() > 4 else main.district.height_at(at.x, at.z)
	z.position = at + Vector3.UP * 0.08
	z.rotation.y = deg_to_rad(float(q[3])) if q.size() > 3 else 0.0
	main.add_child(z)
	RoomLight.wear(z)
	main.zombies.append(z)
	h.cam.exclude.append(z.get_rid())
	_placed.append(z)
	return _placed[-1]


func _notice(z: Zombie) -> void:
	z.alerted(main.hero.global_position)
	z.detection = 1.0
	z._heard_at = main.hero.global_position
	z._set_mind(Zombie.Mind.HEARD)


func _physics_process(delta: float) -> void:
	if main == null or not main.ready_for_play:
		return
	var h: ShooterHero = main.hero
	if i < 0:
		_begin()
	all += delta
	t += delta
	h.ctl["move"] = Vector2.ZERO
	for k in ["cover", "walk", "sprint", "aim", "fire", "jump", "climb"]:
		h.ctl[k] = false
	frame += 1
	if i < steps.size():
		_step(h, delta)
	if arg.has("log") and frame % int(arg.get("log", "5")) == 0:
		var hb := h.model.skel.global_transform * h.model.skel.get_bone_global_pose(h.model.skel.find_bone("LeftHand")).origin
		print("FILM t %.2f pos %s phase %s clip %s hand %s hint %s" % [all, h.global_position.snappedf(0.01), h.looting.phase if h.looting else "-", h._clip, hb.snappedf(0.01), h.hint])
		if main.room_light:
			print("FILM   eye %.2f, sees %.2f of the sky, %.2f of the picture bright" % [main.room_light.eye, main.room_light.seen, main.room_light.bright])
		for z in _placed:
			if is_instance_valid(z):
				print("FILM   %s %.1f m away, %s%s" % [z.who, z.global_position.distance_to(h.global_position), Zombie.Mind.keys()[z.mind], " down" if z.dead else ""])
		for k in h.get_slide_collision_count():
			var c := h.get_slide_collision(k)
			if c.get_normal().y < 0.6:
				print("FILM   against %s at %s normal %s" % [c.get_collider().name if c.get_collider() else "?", c.get_position().snappedf(0.01), c.get_normal().snappedf(0.01)])
	if rec.x < 0.0:
		_still(i >= steps.size())
	elif all > rec.y + 0.05:
		_end()


func _end() -> void:
	print("FILM done, %d pictures, bag %s" % [drawn, main.loot.bag if main.loot else {}])
	get_tree().quit()
	set_physics_process(false)


# --- thirty a second ------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if rec.x < 0.0 or main == null or not main.ready_for_play or i < 0:
		return
	_eye()
	# (every picture belongs to a thirtieth of a piece)
	_want = ""
	var near := false
	var before := 0
	for q in pieces:
		var n := roundi((q.y - q.x) * 30.0)
		near = near or (all >= q.x - 0.12 and all <= q.y + 0.05)
		var k := roundi((all - q.x) * 30.0)
		if k >= 0 and k < n and not arg.has("sound"):
			_want = "%s_%04d.jpg" % [arg.get("out", "/tmp/f"), before + k]
		before += n
	get_viewport().disable_3d = not near or arg.has("sound")


func _drawn_now() -> void:
	if _want == "":
		return
	get_viewport().get_texture().get_image().save_jpg(_want, 0.95)
	_want = ""
	drawn += 1
	if drawn % 60 == 1:
		print("FILM picture %d at %.2f s of the clock, %d thousand triangles, %d ms since the start" % [drawn, all, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Time.get_ticks_msec()])


func _eye() -> void:
	var h: ShooterHero = main.hero
	if cam2 == null:
		return
	if fly.is_empty():
		var e := String(arg["eye"]).split_floats(",")
		cam2.global_position = h.global_position + h.global_basis * Vector3(e[0], e[1], e[2]) if e.size() < 6 else Vector3(e[0], e[1], e[2])
		cam2.look_at(h.global_position + Vector3.UP * 1.1 if e.size() < 6 else Vector3(e[3], e[4], e[5]))
		cam2.fov = float(arg.get("fov", "50"))
	else:
		# through its places by their times, smoothly (Catmull-Rom)
		var u := clampf(all - maxf(rec.x, 0.0), float(fly[0][7]), float(fly[-1][7]))
		var k := 0
		while k < fly.size() - 2 and u > float(fly[k + 1][7]):
			k += 1
		var a: PackedFloat64Array = fly[maxi(k - 1, 0)]
		var b: PackedFloat64Array = fly[k]
		var c: PackedFloat64Array = fly[mini(k + 1, fly.size() - 1)]
		var d: PackedFloat64Array = fly[mini(k + 2, fly.size() - 1)]
		var w := inverse_lerp(b[7], c[7], u) if c[7] > b[7] else 0.0
		if fly.size() == 2:
			w = smoothstep(0.0, 1.0, w)
		var v := []
		for j in 7:
			v.append(cubic_interpolate(b[j], c[j], a[j], d[j], w))
		cam2.global_position = Vector3(v[0], v[1], v[2])
		cam2.look_at(Vector3(v[3], v[4], v[5]))
		cam2.fov = v[6]
	cam2.make_current()


# --- single pictures ------------------------------------------------------------------------------------

func _still(last: bool) -> void:
	var want := not stills.is_empty() and (all >= float(stills[0]) or last)
	if want and arg.has("out") and DisplayServer.get_name() != "headless":
		stills.pop_front()
		set_physics_process(false)
		_eye()
		get_tree().paused = true
		get_viewport().disable_3d = false
		for k in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%05d.jpg" % [arg["out"], frame], 0.92)
		get_viewport().disable_3d = true
		get_tree().paused = false
		set_physics_process(true)
		if cam2:
			(main.hero as ShooterHero).cam.camera.make_current()
	if last and (stills.is_empty() or not arg.has("out")):
		_end()


# --- what he does -----------------------------------------------------------------------------------------

func _step(h: ShooterHero, delta: float) -> void:
	var s: PackedStringArray = steps[i]
	match s[0]:
		"wait":
			if t >= float(s[1]):
				_next()
		"go", "run", "sprint":
			var to := Vector3(float(s[1]), h.global_position.y, float(s[2])) - h.global_position
			to.y = 0.0
			if to.length() < 0.35 or t > 14.0:
				if t > 14.0:
					print("FILM stuck at ", h.global_position.snappedf(0.01), " going to ", s)
				_next()
			else:
				_face(h, to, delta, 3.2)
				if s.size() > 3:
					h.cam.pitch = lerpf(h.cam.pitch, deg_to_rad(float(s[3])), 1.0 - exp(-3.0 * delta))
				h.ctl["move"] = Vector2(0, 1) if absf(angle_difference(h.cam.yaw, atan2(-to.x, -to.z))) < 0.7 else Vector2.ZERO
				h.ctl["walk"] = s[0] == "go"
				h.ctl["sprint"] = s[0] == "sprint"
		"way", "runway":
			# along the ways of the town (CityPaths) to a place: way:x:y:z
			_way_t -= delta
			if t < 0.03 or _way_t <= 0.0:                    # (asked for anew twice a second, as the dead do)
				_way_t = 0.4
				_way = WalkMap.way(h.get_world_3d(), h.global_position, Vector3(float(s[1]), float(s[2]), float(s[3])))
				_way_i = 1
				if t < 0.03:
					print("FILM way of %d corners, ends at %s%s" % [_way.size(), _way[-1].snappedf(0.01), " " + str(_way) if arg.has("log") else ""])
			while _way_i < _way.size() - 1 and WalkMap.past(h.global_position, _way, _way_i, 0.30):
				_way_i += 1
			var to: Vector3 = _way[mini(_way_i, _way.size() - 1)] - h.global_position
			to.y = 0.0
			if _way_i >= _way.size() - 1 and to.length() < 0.35 or t > 30.0:
				_next()
			else:
				_face(h, to, delta, 4.0)
				h.ctl["move"] = Vector2(0, 1) if absf(angle_difference(h.cam.yaw, atan2(-to.x, -to.z))) < 0.9 else Vector2.ZERO
				h.ctl["walk"] = s[0] == "way"
		"turn":
			var to := Vector3(float(s[1]), 0, float(s[2])) - h.global_position
			to.y = 0.0
			_face(h, to, delta, 4.0)
			if s.size() > 3:
				h.cam.pitch = lerpf(h.cam.pitch, deg_to_rad(float(s[3])), 1.0 - exp(-5.0 * delta))
			if absf(angle_difference(h.cam.yaw, atan2(-to.x, -to.z))) < 0.03 and t > 0.4:
				_next()
		"look":
			h.cam.yaw = lerp_angle(h.cam.yaw, deg_to_rad(float(s[1])), 1.0 - exp(-3.0 * delta))
			h.cam.pitch = lerpf(h.cam.pitch, deg_to_rad(float(s[2])), 1.0 - exp(-3.0 * delta))
			if t > (float(s[3]) if s.size() > 3 else 0.9):
				_next()
		"use":
			if t < 0.03:
				print("FILM %.2f use: %s at %s" % [all, h.hint, h.global_position.snappedf(0.01)])
			h.ctl["cover"] = t < 0.06
			if t > 0.3 and (h.looting == null or not h.looting.busy()):
				_next()
		"call":
			for z in _placed:
				_notice(z)
			_next()
		"raise":
			_raise(s.slice(1)).hunts = true
			_next()
		"reload":
			h.ctl["reload"] = t < 0.06
			if t > 0.1:
				h.ctl["reload"] = false
				_next()
		"jump":
			h.ctl["jump"] = t < 0.06
			if t > 1.2:
				_next()
		"aim", "shoot":
			h.ctl["aim"] = true
			if s.size() > 2 and s[2] == "dead":
				# at the head of the nearest of the dead
				var best: Zombie
				for z: Zombie in main.zombies:
					if is_instance_valid(z) and not z.dead and (best == null or z.global_position.distance_to(h.global_position) < best.global_position.distance_to(h.global_position)):
						best = z
				if best:
					_aim_at(h, best.model.at_bone("Head") - Vector3.UP * 0.06, delta)
				elif t > 0.5:
					_next()
					return
			elif s.size() > 4 and s[2] != "dead":
				_aim_at(h, Vector3(float(s[2]), float(s[3]), float(s[4])), delta)
			h.ctl["fire"] = s[0] == "shoot" and t > 0.55 and fmod(t, 0.55) < 0.22
			if s.size() == 5 and s[2] == "dead":
				h.ctl["move"] = Vector2(float(s[3]), float(s[4]))
				h.ctl["walk"] = true
			if t > float(s[1]):
				_next()


func _aim_at(h: ShooterHero, at: Vector3, delta: float) -> void:
	var to := at - h.cam.camera.global_position
	var k := 1.0 - exp(-11.0 * delta)
	if arg.has("hand"):
		_by_hand(h, atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()), delta, 12.0)
		return
	h.cam.yaw = lerp_angle(h.cam.yaw, atan2(-to.x, -to.z), k)
	h.cam.pitch = lerpf(h.cam.pitch, atan2(to.y, Vector2(to.x, to.z).length()), k)


func _face(h: ShooterHero, to: Vector3, delta: float, rate: float) -> void:
	if arg.has("hand"):
		_by_hand(h, atan2(-to.x, -to.z) + 0.035 * sin(all * 1.3) + 0.02 * sin(all * 2.9), -0.075 + 0.015 * sin(all * 1.7), delta, rate * 1.9)
		return
	h.cam.yaw = lerp_angle(h.cam.yaw, atan2(-to.x, -to.z), 1.0 - exp(-rate * delta))
	h.cam.pitch = lerpf(h.cam.pitch, -0.10, 1.0 - exp(-2.0 * delta))


## Critically damped: it starts from rest, is quickest half way and settles.
var _turning := Vector2.ZERO
func _by_hand(h: ShooterHero, yaw: float, pitch: float, delta: float, quick: float) -> void:
	var off := Vector2(angle_difference(h.cam.yaw, yaw), pitch - h.cam.pitch)
	_turning += (off * quick * quick - _turning * 2.0 * quick) * delta
	_turning = _turning.limit_length(9.0)
	h.cam.yaw = wrapf(h.cam.yaw + _turning.x * delta, -PI, PI)
	h.cam.pitch += _turning.y * delta


func _next() -> void:
	i += 1
	t = 0.0
	if i < steps.size():
		print("FILM %.2f %s, he is at %s" % [all, steps[i], (main.hero as Node3D).global_position.snappedf(0.01)])
