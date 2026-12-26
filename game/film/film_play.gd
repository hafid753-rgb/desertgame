extends Control
## The film, to play. First his face, close, while the lights change; then he sits on the crest under the falling stars. Press a button and he takes his
## sword and stands up, just as in the film; then he is yours to walk down the dunes. Space, Enter or a pad's A: stand up (before that: on to the dune). W A S D, the arrows or the left stick: walk (Shift:
## quicker). Mouse or right stick: look round; wheel or two fingers: nearer, farther. R: again. F: whole screen. Esc: let go of the mouse, leave.
## Inside the game's project he is the game's own player from the moment he stands (live/film_hero.gd): he runs, rolls, strikes, jumps and rides the sword
## with the game's own keys; Backspace: again.
## The picture finds out by itself how fine it can be on this computer; 1 2 3: finest, middle, quickest; 0: by itself again. F3: how fast it runs.

enum {SIT, RISE, WALK, FACE}
const T0 := 304.0 / 24.0             ## the film from here ...
const T1 := 612.0 / 24.0             ## ... to here is his standing up
const WIDE := 2.384                  ## the film's own width to its height
const HOME := Vector2(0.029, -0.434) ## where he stands when he has got up
const HERO := "res://game/film/live/film_hero.gd"
## how fine the picture is, from the film's own down to what a small computer can draw: its width; looks round from every point of him; looks to every lamp
## from every point of the picture; and in how many pictures all his points have looked round once
const FINE := [[1920, 4, 2, 1], [1920, 3, 2, 2], [1600, 3, 1, 2], [1360, 2, 1, 2], [1152, 2, 1, 3], [960, 1, 1, 3], [800, 1, 1, 4]]
const MODEST := 4                    ## the coarsest of them that is good enough for sixty pictures a second; rather than go below it he is shown thirty times, but evenly (Pace)
const LONGEST := FilmLive.SLOWEST / FilmLive.RATE      ## ... and the most that happens in one: when they come slower still, everything goes slower, his clothes too

const NORTH := "10,403"             ## the game's journey: which point of it lies where the film has its crest
var A := {"look": "2", "live": "1", "hair": "0.25", "keep": "14", "dressed": "1"}
var state := SIT
var vp: SubViewport
var box: SubViewportContainer
var cam: Camera3D
var scene: FilmScene
var walk: FilmWalk
var signs: Control
var sign_ := ""                      ## which key is shown: wait, bar, arrows
var info: Label
var level := 2                       ## see FINE
var fixed := false                   ## chosen by hand
var dark := true                     ## the screen stays black until it is known how fine the picture can be
var holding := false                 ## ... and until his old footprints are gone, when he starts again
var held := 0                         ## ... for so many pictures
var pace := Pace.new()               ## how fine a picture this computer draws in time
var wide_ := 0
var night := T0                      ## how long the stars have been out, seconds; when he gets up the film's own clock starts again at T0
var pressed := -1.0
var since := 0.0                     ## seconds in this state
var seen := 0.0
var running := false
var sit_q := {}
var next_fire := 0.0
var slot := 5
var dice := RandomNumberGenerator.new()
var wind := 1.0
var presses: Array = []

# him, as the lens sees him: where, how fast, how high the middle of him, which way he faces (0 north, + to his left)
var hero = null                      ## the game's own player, where the game is
var north: RefCounted = null         ## the journey: wells, who waits where, the way (live/film_north.gd)
var fire: RefCounted = null          ## what they throw, and his sign (live/film_fire.gd)
var him := HOME
var spray: FilmSpray                 ## sand that flies
var bot: RefCounted                  ## who plays when nobody does (tests, videos)
var dry := false                     ## tests: only what happens, no picture and no cloth
var him_go := Vector2.ZERO
var him_up := 0.98
var him_rise := 0.0                  ## how fast he goes up or down
var him_way := 0.0

# the lens that follows him
var yaw := 0.0                       ## 0: from behind when he faces north; + when he has turned to his left
var pitch := 0.0
var dist := 6.0
const NEAR := 3.6                      # so far away he fills nearly half of the picture's height (m)
var want_dist := NEAR
var aim := Basis()                   ## how far the film's last picture looks past him
var ease_ := 0.0
var pivot := Vector3.ZERO
var pivot_v := Vector3.ZERO
var lift := -2.0
var spin := Vector2.ZERO             ## what the hand on the mouse asks for
var idle := 9.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var q := a.split("=", true, 1)
		if q.size() == 2:
			A[q[0]] = q[1]
	FilmClock.stages = A.has("stages")
	FilmClock.stage("the engine runs, the scene is read")
	FilmLive.by_line = A.get("cloth", "") != "groups"
	FilmLive.rate = float(A.get("rate", FilmLive.rate))
	FilmLive.rounds = int(A.get("rounds", FilmLive.rounds))
	if RenderingServer.get_rendering_device() == null:                    # (this night is drawn with compute shaders; a phone or an old computer gets the journey as it was painted before)
		if A.has("auto") or not ResourceLoader.exists("res://game/journey/journey.tscn"):
			push_error("This scene needs the Forward+ renderer.")
		else:
			get_tree().change_scene_to_file.call_deferred("res://game/journey/journey.tscn")
		return
	get_tree().node_added.connect(_unseen)
	RenderingServer.frame_pre_draw.connect(_out_of_sight)
	if not A.has("place") and not A.has("auto") and not A.has("dune") and ResourceLoader.exists("res://game/journey/journey_world.gd"):
		A.place = NORTH
	if not OS.has_feature("mobile") and A.get("ahead", "1") == "1":       # (beside what follows; in the hand there is no room for so much at once)
		var first: bool = not A.has("auto") and _begins_with_face() or A.get("intro", "0") == "1"
		FilmAhead.begin(FilmAhead.HIM + (FilmAhead.FACE if first else []), FilmAhead.jobs(first, mini(15000, int(60000 * float(A.hair)))))
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)                  # (from here, inside the tree, the anchors alone would keep it as small as it is)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(PRESET_FULL_RECT)
	black.mouse_filter = MOUSE_FILTER_IGNORE
	mouse_filter = MOUSE_FILTER_IGNORE                                 # (otherwise the black behind the picture would keep the mouse and its wheel to itself)
	add_child(black)
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.positional_shadow_atlas_size = 0
	if A.has("auto"):
		var w := int(A.get("w", "960"))
		vp.size = Vector2i(w, int(round(w / WIDE / 2.0)) * 2)
		vp.use_hdr_2d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
	else:
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED      # (as many points as the screen has)
		var frame := AspectRatioContainer.new()
		frame.ratio = WIDE
		frame.set_anchors_preset(PRESET_FULL_RECT)
		frame.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(frame)
		box = SubViewportContainer.new()
		box.stretch = true
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.modulate.a = 0.0                                                # (the first pictures, before everything has its place, are nobody's business)
		frame.add_child(box)
		box.add_child(vp)
		vp.use_debanding = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED      # (until the desert lies there)
		still = TextureRect.new()                                           # (while everything is made ready one sees the film's own picture of him, waiting)
		still.texture = load("res://game/film/look/wait.jpg")
		still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		still.mouse_filter = MOUSE_FILTER_IGNORE
		frame.add_child(still)
		signs = Control.new()
		signs.set_anchors_preset(PRESET_FULL_RECT)
		signs.mouse_filter = MOUSE_FILTER_IGNORE
		signs.draw.connect(_draw_signs)
		signs.modulate.a = 0.5
		sign_ = "wait"
		add_child(signs)
		marks = Control.new()
		marks.set_anchors_preset(PRESET_FULL_RECT)
		marks.mouse_filter = MOUSE_FILTER_IGNORE
		marks.draw.connect(_draw_marks)
		marks.modulate.a = 0.0
		add_child(marks)
		menu = FilmMenu.new(self)
		add_child(menu)
		if OS.has_feature("mobile") and DisplayServer.is_touchscreen_available() or A.has("touch"):
			touch = FilmTouch.new(self)
			add_child(touch)
			move_child(touch, menu.get_index())                         # (under the menu)
		info = _label(14, 0.6)
		info.position = Vector2(12, 8)
		info.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if not A.has("auto"):
		if not OS.has_feature("mobile"):                                    # (the steps of the start do not wait for the screen; when it runs _beat() gives it its beat back)
			free_ = true
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for i in 2:
			await get_tree().process_frame
	FilmPipes.begin(A.has("place"))
	FilmScene.ahead(not A.has("auto") and _begins_with_face())
	FilmClock.stage("shaders read")
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.near = 0.05
	cam.far = 9000.0
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	cam.environment = env
	dice.seed = int(A.get("seed", str(Time.get_ticks_usec())))
	scene = FilmScene.new()
	scene.opt = A
	scene.ends = false
	if A.has("place"):                                                  # the game's journey instead of the film's dunes: which point of it lies where the film has its crest
		var q := str(A.place).split(",")
		scene.place = load("res://game/film/live/film_place.gd").new(float(q[0]), float(q[1]), str(A.place) == NORTH)
		scene.place.build(self, A.has("bare"))
		FilmClock.stage("place built")
		await _breathe()
		await scene.place.measure(self)
		FilmClock.stage("place measured")
		await _breathe()
	vp.add_child(scene)
	_own_night()
	scene.face_later = true
	scene.build(cam)
	FilmClock.stage("scene built")
	await _breathe()
	if scene.place:
		await scene.place.show_in(scene)
	FilmClock.stage("place shown in it")
	await _breathe()
	scene.look.fade = 1.0 if A.has("auto") else 0.0                     # nothing is seen of it before it is ready
	if box and A.get("own", "1") != "0":                                 # (own=0, a test: the engine itself spreads the picture over the screen, grain and all)
		scene.look.own = true
		scene.look.open_most = 0.6                                         # (a film's half and a little)
		last_ = ShaderMaterial.new()
		last_.shader = load("res://game/film/look/screen.gdshader")
		last_.set_shader_parameter("pic", scene.look.screen)
		last_.set_shader_parameter("grain", scene.look.speck)
		box.material = last_
	scene.film_camera(T0, true)
	scene.land.alone = A.has("auto")
	scene.land.exact = A.has("bot") and not A.has("tiles")
	scene.look.moments = int(A.get("moments", "15"))
	scene.look.smear = float(A.get("smear", "1"))
	scene.live.leashed = float(A.get("leashed", "1"))
	scene.live.looks = int(A.get("looks", "0"))
	scene.live.from = "start_612" if A.has("skip") else "start_304"
	spray = FilmSpray.new(scene.look, scene.land)
	if A.has("home"):                                                   # he begins somewhere else than on the film's crest
		var q := str(A.home).split(",")
		var to := Vector2(float(q[0]), float(q[1]))
		scene.rig.moved = Vector3(to.x - HOME.x, to.y - HOME.y, scene.land.height(to) - scene.land.formula(HOME))
	walk = FilmWalk.new(scene.rig, scene.land)
	sit_q = scene.rig.at_frame(304.0)
	if A.get("hero", "1") == "1" and ResourceLoader.exists(HERO) and ResourceLoader.exists("res://game/actors/player/player.gd"):
		hero = load(HERO).new(self)
		hero.ground.spray = spray
		if scene.place and (not A.has("auto") or A.has("north")):
			north = load("res://game/film/live/film_north.gd").new(self, hero)
			hero.foes.north = north
		if scene.place:
			fire = load("res://game/film/live/film_fire.gd").new(self, hero)
		if A.has("bot"):
			bot = load("res://game/film/live/film_bot.gd").new(self, hero)
	FilmClock.stage("player, journey, fire")
	await _breathe()
	if _has_face() and not (north and north.home != Vector3.INF):       # (whoever goes on from a well does not see that shot)
		scene.face_there(true)
		FilmClock.stage("his face")
		await _breathe()
	FilmData.done()
	_sounds()
	FilmClock.stage("sounds")
	if A.has("auto"):
		dark = false
		_auto()
		return
	while not scene.land.ready_:                                        # the desert is drawn up, some pieces at a time
		scene.land.follow(Vector2.ZERO, false, 8.0 / 60.0)
		await get_tree().process_frame
	FilmClock.stage("the desert is drawn up")
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS              # (only now: until here all of it would have been drawn again and again, and nobody would have seen it)
	if scene.face and scene.face.there:                                 # what his face is made of and what lights it is new to the graphics card: it draws it while nobody sees it, or the shot would begin late
		for t: float in [0.1, 3.0, 6.0, 9.0, 12.0]:
			scene.film_camera(t)
			scene.at(t, 0.016)
			await RenderingServer.frame_post_draw
		scene.first = true
		scene.film_camera(T0, true)
	var hz := DisplayServer.screen_get_refresh_rate()
	pace.screen = hz if hz > 0.0 else 60.0
	pace.goal = maxf(1.0 / 60.0, 1.0 / pace.screen)
	pace.longer = 5.0                                                   # (a try that fails is seen: for a second it does not run evenly. So not again and again)
	pace.wait_max = 600.0
	pace.enough = MODEST
	if OS.has_feature("mobile"):                                        # (in the hand: an even thirty, but finer, and it does not get hot)
		pace.goal = 1.0 / 30.0
		pace.enough = FINE.size() - 1
		level = MODEST
	if A.has("fine"):                                                   # (a test: this fine, and it stays)
		fixed = true
		level = int(A.fine)
	else:
		level = _last_time(level)
	_search(level)
	_show_early()
	FilmClock.stage("all is ready")
	running = true
	if A.has("try"):
		add_child(FilmTry.new(self))


var still: TextureRect               ## the picture one sees while everything is made ready ...
var loading := true                  ## ... and under it how far it is

## Lets the screen be drawn once in between, so that one sees how far it has got.
func _breathe() -> void:
	if still:
		signs.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame


## What the game itself would draw is never seen here: its own world is not shown at all (film_hero.gd, film_place.gd). The engine would get all of it ready even so, a
## program for every old material and at the very moment a jinn comes, and the game would halt until that is done. So before it draws again it is told that there is
## nothing in those things. (For the game they are what they were: nodes, meshes, bones, materials.)
var _old: Array[VisualInstance3D] = []

func _unseen(n: Node) -> void:
	if n is VisualInstance3D and n.get_viewport() == get_viewport():
		_old.append(n)


func _out_of_sight() -> void:
	for n in _old:
		if is_instance_valid(n) and n.is_inside_tree():
			var id := n.get_instance()
			RenderingServer.instance_set_scenario(id, RID())
			if n is GeometryInstance3D:
				RenderingServer.instance_set_base(id, RID())
	_old.clear()


## What comes only later is drawn once while nobody sees it, in the middle of the picture and very small: what the graphics card has to learn for it, it has learnt then.
var early := []

func _show_early() -> void:
	if hero == null:
		return
	for q: Array in hero.foes.make_ready():
		var g := MeshInstance3D.new()
		g.mesh = q[0]
		g.material_override = scene.own("early%d" % early.size(), q[1])
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.01), Vector3(0.0, 0.0, -1.5))
		cam.add_child(g)
		early.append(g)


func _shown_early() -> void:
	for i in early.size():
		scene._m.erase("early%d" % i)
		early[i].queue_free()
	early.clear()


## the film's first shot, thirteen seconds: nothing to do but look at him
func _look_at_him() -> void:
	state = FACE
	since = 0.0
	seen = 0.0
	scene.first = true
	_play("face", 0.0)


## (before anything is there: whoever goes on from a well does not see that shot)
func _begins_with_face() -> bool:
	return A.get("intro", "1") == "1" and not A.has("skip") and A.get("face", "1") != "0" and not FileAccess.file_exists("user://hafid_north.json")


func _has_face() -> bool:
	return scene.face != null and A.get("intro", "0" if A.has("auto") else "1") == "1" and not A.has("skip")


## one picture of it. It goes by the clock of what is heard, however fast the pictures come
func _face(dt: float) -> void:
	var was := since - dt
	if snd.has("face") and snd.face.playing:
		var off: float = snd.face.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - since
		since = maxf(since + (off if absf(off) > 0.25 else clampf(off * 0.1, -0.004, 0.004)), was)
	if since < FilmScene.CUT:
		scene.film_camera(since)
		scene.look.fade = 1.0
		scene.at(since, since - was)
		_air_heard(FilmScene.lerp_table(since, FilmScene.GUST[0], FilmScene.GUST[1]) * ss(0.0, 0.8, since))
		return
	night = T0 + minf(since - FilmScene.CUT, 0.1)                       # the cut: from here he is seen from behind, and waits
	state = SIT
	since = 0.0
	next_fire = night + 2.6
	scene.follows = true
	tick(1e-4)


## this night goes its own way: the film's meteors wait until he gets up
func _own_night() -> void:
	FilmNight.EV = film_.duplicate(true)
	for i in FilmNight.EV.size():
		var e: Dictionary = FilmNight.EV[i]
		e.own = e.t
		e.t = 1e6
		if scene.look:
			scene.look.learn(i)
	next_fire = T0 + 2.6


## once more from the beginning; or, when he has fallen, from the last well he drank from
func again(forget := true) -> void:
	if not running or dark:
		return
	state = SIT
	if north and forget:
		north.forget()
	_begin_at()
	if hero:
		hero.stop()
	_own_night()
	scene.look.wait(0.0)
	scene.land.clear()
	if spray:
		spray.clear()
	if fire:
		fire.clear()
	scene.gust_ = -1.0
	scene.mica = Vector2(0.0, 1.4)
	scene.live.from = "start_304"
	scene.first = true
	scene.follows = false
	scene.film_camera(T0, true)
	walk = FilmWalk.new(scene.rig, scene.land)
	presses.clear()
	night = T0
	pressed = -1.0
	since = 0.0
	seen = 0.0
	seen_steps = 0
	want_dist = NEAR
	spin = Vector2.ZERO
	stick = Vector2.ZERO
	holding = true
	for n in ["stand", "face"]:
		if snd.has(n):
			snd[n].stop()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


## where he is when it begins: on the crest, or at a well
var at_well := false
func _begin_at() -> void:
	at_well = north != null and north.home != Vector3.INF
	var to := Vector2(north.home.x, north.home.y) if at_well else HOME
	scene.rig.moved = Vector3(to.x - HOME.x, to.y - HOME.y, scene.land.height(to) - scene.land.formula(HOME)) if at_well else Vector3.ZERO
	scene.rig.turned = 0.0


func _label(size_: int, strong: float) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_)
	l.modulate = Color(1, 1, 1, strong)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(l)
	return l


## tests (cost=1): what takes how long on the processor
var costs := {}


func _cost(n: String, from: int) -> int:
	var now := Time.get_ticks_usec()
	if A.has("cost"):
		var q: Array = costs.get_or_add(n, [0, 0, 0])
		q[0] += now - from
		q[1] += 1
		q[2] = maxi(q[2], now - from)
	return Time.get_ticks_usec()


static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------- the hands on the controls
var stick := Vector2.ZERO            ## to the right, away from the lens
var quick := false


func _unhandled_input(e: InputEvent) -> void:
	if menu and menu.takes(e):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if hero == null:                                                    # (with the game's player there, GameInput turns the view)
			spin += (e as InputEventMouseMotion).relative * 0.0022
	elif e is InputEventMouseButton and e.pressed:
		var b: MouseButton = (e as InputEventMouseButton).button_index
		if b == MOUSE_BUTTON_WHEEL_UP:
			want_dist = maxf(want_dist * 0.92, 2.0)
		elif b == MOUSE_BUTTON_WHEEL_DOWN:
			want_dist = minf(want_dist * 1.08, 9.0)
		elif running:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventPanGesture:                                       # two fingers on a Mac's pad
		want_dist = clampf(want_dist * (1.0 + 0.03 * (e as InputEventPanGesture).delta.y), 2.0, 9.0)
	elif e is InputEventMagnifyGesture:
		want_dist = clampf(want_dist / maxf((e as InputEventMagnifyGesture).factor, 0.2), 2.0, 9.0)
	elif e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_A:
		stand_up()
	elif e is InputEventJoypadButton and e.pressed and (e as InputEventJoypadButton).button_index == JOY_BUTTON_START:
		_pause()
	elif e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).physical_keycode:
			KEY_SPACE, KEY_ENTER, KEY_E:
				stand_up()
			KEY_1, KEY_2, KEY_3:
				fixed = true
				_level_to([0, 3, 6][(e as InputEventKey).physical_keycode - KEY_1])
			KEY_0:
				fixed = false
				dark = true
				_search(level)
			KEY_F, KEY_F11:
				if hero and state == WALK and (e as InputEventKey).physical_keycode == KEY_F:      # (there F is the game's: he stops and reads the sky)
					return
				var w := get_window()
				w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_F3:
				show_speed()
			KEY_R:
				if hero == null:                                              # (in the game R is his fire sign)
					again()
			KEY_BACKSPACE:
				again()
			KEY_ESCAPE, KEY_P:
				_pause()


## F3, or the menu: how fast it runs, in small letters
func show_speed() -> void:
	info.visible = not info.visible
	info.add_theme_font_size_override("font_size", maxi(14, roundi(size.y / 46.0)))
	info.position = Vector2(size.x * 0.07, size.y * 0.03) if touch else Vector2(12, 8)


var menu: FilmMenu
var touch: FilmTouch                 ## where there is a touch screen


func _pause() -> void:
	if running and not dark:
		menu.open()
	else:
		get_tree().quit()


func _level_to(k: int) -> void:
	level = clampi(k, 0, FINE.size() - 1)
	var f: Array = FINE[level]
	if wide_ != vp.size.x:
		wide_ = vp.size.x
		pace.steps.assign(FINE.map(func(q: Array) -> float: return minf(float(q[0]) / wide_, 1.0)))
	var s := minf((f[0] + 0.5) / wide_, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if s == 1.0 or f[0] >= 1600 or (scene.look and scene.look.own) else Viewport.SCALING_3D_MODE_FSR      # (a fine picture is only spread over the screen, as a film would be)
	vp.scaling_3d_scale = s
	var drawn := Vector2i(vp.get_visible_rect().size * vp.scaling_3d_scale)
	scene.boy.fits(drawn)
	if scene.look and scene.look.own:                                    # what is finished and shown has up to twice as many points each way (look/keep.glsl)
		var w := mini(mini(int(drawn.x * float(A.get("finer", "1.5" if OS.has_feature("mobile") else "2"))), FINE[0][0]), vp.size.x)
		scene.look.drawn = drawn.x
		scene.look.full = Vector2i(w, roundi(float(w) * vp.size.y / vp.size.x)) if w > drawn.x else drawn
		if last_:
			last_.set_shader_parameter("each", maxf(float(vp.size.x) / FINE[0][0], 1.0))
	scene.boy.rays = f[1]
	scene.boy.edge = f[2]
	scene.boy.every = f[3]
	if scene.look and scene.look.smoke:
		scene.look.smoke.fine = [1.0, 1.0, 1.0, 0.92, 0.84, 0.75, 0.67][level]
	if scene.place:
		for m in [scene.mat("sand")] + scene.solids_():
			m.set_shader_parameter("u_steps", 12 if level < 2 else 7)
	if not A.has("auto"):
		_beat()


var last_: ShaderMaterial            ## shows the finished picture, and adds the grain (look/screen.gdshader)
var black := 0.0                     ## s of looking for the right fineness, unseen


## while the screen is still black it finds out how fine a picture this computer can draw; later it gives way when that turns out to be too much
func _judge(dt: float) -> void:
	if fixed:
		_beat()
		_light_up()
		return
	var was := pace.looking
	if pace.feed(dt):
		_level_to(pace.level)
	_beat()
	if was and not pace.looking:
		_keep_level()
	black = black + dt if dark else 0.0
	if black > 12.0 and pace.looking:                                   # (so slow that it cannot even be measured: then the quickest picture, but he is seen)
		pace.looking = false
		pace.level = FINE.size() - 1
		_level_to(pace.level)
	if not pace.looking:
		_light_up()


## from this fineness on it finds out what the computer can do. The screen's own beat is switched off for that (not on a phone, there it cannot be): what a picture really takes
## says how much room there is for all that comes unasked, sand to be drawn up, a jinn out of it. Without room every such picture would come late
func _search(at: int) -> void:
	if not OS.has_feature("mobile"):
		pace.room = 0.8
		pace.costs.assign([236.0, 193.0, 145.0, 124.0, 101.0, 78.0, 66.0])     # (ms, measured on a Mac of GitHub's, see tools/apple/timed.sh)
	pace.look(at)
	_level_to(at)


var free_ := false                   ## the pictures come as fast as they can, the screen's beat is switched off

func _beat() -> void:
	var free := pace.loose() and not fixed
	if free != free_:
		free_ = free
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if free else DisplayServer.VSYNC_ENABLED)
	Engine.max_fps = 0 if fixed or free else pace.cap()


## how fine it was the last time, on this card and in a window of this size: then it is found sooner
const LEVEL := "user://fineness.json"

func _last_time(or_: int) -> int:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LEVEL)) if FileAccess.file_exists(LEVEL) else null
	return clampi(int(d.level), 0, FINE.size() - 1) if d is Dictionary and d.get("for") == _card() and d.has("level") else or_


func _keep_level() -> void:
	var f := FileAccess.open(LEVEL, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"for": _card(), "level": pace.level}))


func _card() -> String:
	return "%s %d" % [RenderingServer.get_video_adapter_name(), vp.size.x]


func _light_up() -> void:
	if dark:
		dark = false
		_shown_early()
		if still:
			var t := create_tween()
			t.tween_property(still, "modulate:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE)
			t.tween_callback(still.queue_free)
			still = null
			FilmClock.share = 1.0
		if state == SIT:
			since = 0.0
			seen = 0.0
			next_fire = night + 2.6
			if north:
				_begin_at()
				if at_well:                                           # (he goes on from the well he last drank from, and the lens is there already)
					again(false)
					return
			if A.has("skip"):
				_standing()
			elif _has_face():
				_look_at_him()


## tests (skip=1): he stands already, as at the end of the film's shot
func _standing() -> void:
	scene.live.from = "start_612"
	seen = 2.0
	stand_up()
	pressed = night - (T1 - T0)
	next_fire = 0.0


func _hands(dt: float) -> void:
	var k := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	stick = Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_W, KEY_UP) - k.call(KEY_S, KEY_DOWN)).limit_length(1.0)
	quick = Input.is_physical_key_pressed(KEY_SHIFT)
	if touch and touch.push() != Vector2.ZERO:
		stick = touch.push()
		quick = stick.length() > 0.96
	for p in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(p, JOY_AXIS_LEFT_X), -Input.get_joy_axis(p, JOY_AXIS_LEFT_Y))
		if s.length() > 0.18:
			stick = s.limit_length(1.0)
			quick = s.length() > 0.96
		var r := Vector2(Input.get_joy_axis(p, JOY_AXIS_RIGHT_X), Input.get_joy_axis(p, JOY_AXIS_RIGHT_Y))
		if r.length() > 0.15:
			spin += r * dt * 1.9


func stand_up() -> void:
	if state == FACE and since > 0.6:                                     # (whoever has seen it goes straight on to the dune)
		since = FilmScene.CUT
		if snd.has("face"):
			create_tween().tween_property(snd.face, "volume_db", -50.0, 0.5).finished.connect(snd.face.stop)
		return
	if state != SIT or not running or dark or holding or seen < 1.0:
		return
	state = RISE
	since = 0.0
	pressed = night
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not A.has("auto") else Input.MOUSE_MODE_VISIBLE
	var later := night - T0
	for i in FilmNight.EV.size():                                       # the film's own sky from here: every meteor comes when it comes in the film
		var e: Dictionary = FilmNight.EV[i]
		if e.has("mine") and night < e.t + e.d + 0.5 and night > e.t:
			continue                                                      # (one still burns: its place is given back when it is out)
		_film_fire(i, later)
	scene.look.wait(later)
	_play("stand", 0.0)


func _film_fire(i: int, later: float) -> void:
	var e: Dictionary = film_[i].duplicate(true)
	e.own = e.t
	e.t += later
	FilmNight.EV[i] = e
	scene.look.learn(i)


static var film_: Array = FilmNight.EV.duplicate(true)


# ---------------------------------------------------------------- falling stars of its own, before and after the film's
func _sky() -> void:
	if state == RISE:
		for i in 7:
			var e: Dictionary = FilmNight.EV[i]
			if e.has("mine") and night > e.t + e.d + 0.5:
				_film_fire(i, pressed - T0)
		return
	if state == WALK and night < pressed - T0 + 27.8 and not A.has("fires"):
		next_fire = maxf(next_fire, pressed - T0 + 30.0)
		return
	if night < next_fire:
		return
	var way := rad_to_deg(_view_heading())                              # they fall where he, and who looks at him, can see them
	var from := way + dice.randf_range(-30.0, 30.0)
	var right := dice.randf() < 0.5
	var c: Vector3 = [FilmNight.GOLD, FilmNight.ROSE, FilmNight.ICE, FilmNight.VIOLET][dice.randi() % 4]
	var strong := dice.randf()
	# (azimuth in the film's way of counting: to the right of north is +)
	var a := Vector2(-from, dice.randf_range(20.0, 28.0))
	var e := {"t": night + 0.15, "d": dice.randf_range(0.75, 1.2), "a": a, "b": a + Vector2((1.0 if right else -1.0) * dice.randf_range(16.0, 27.0), -dice.randf_range(12.0, 18.0)), "c": c, "p": 2.2 + 1.2 * strong + (1.2 if strong > 0.9 else 0.0), "soft": 0.06, "mine": true}
	slot = 8 - slot if state == SIT else (slot + 1) % 6                 # sitting: 3 and 5 in turn, whose places the film needs last
	FilmNight.EV[slot] = e
	scene.look.learn(slot)
	_play("star_%d" % (dice.randi() % 3), -8.0 + 3.0 * strong - 10.0 * hush)
	var gap := str(A.get("fires", "4.0,9.0")).split(",")
	next_fire = night + (dice.randf_range(3.6, 6.5) if state == SIT else dice.randf_range(float(gap[0]), float(gap[1])))


## one falls towards the horizon there: he has asked for the way
func fall_there(way: float) -> void:
	var w := rad_to_deg(way)
	var side := -1.0 if dice.randf() < 0.5 else 1.0
	slot = (slot + 1) % 6
	FilmNight.EV[slot] = {"t": night + 1.3, "d": 2.0, "a": Vector2(-w + side * 13.0, 34.0), "b": Vector2(-w, 4.5), "c": FilmNight.GOLD, "p": 4.2, "soft": 0.045, "mine": true}
	scene.look.learn(slot)
	_play("star_%d" % (dice.randi() % 3), -3.0 - 10.0 * hush)
	next_fire = maxf(next_fire, night + 6.0)


func _view_heading() -> float:
	var b := FilmBoy.to_film(-cam.global_transform.basis.z)
	return atan2(b.x, -b.y)


# ---------------------------------------------------------------- one picture
var _clock := 0


func _process(delta: float) -> void:
	if not running or A.has("auto"):
		return
	var real := (Time.get_ticks_usec() - _clock) / 1e6
	_clock = Time.get_ticks_usec()
	menu.step(minf(real, 0.1))
	if touch:
		touch.step(minf(real, 0.1))
	if menu.on:
		return
	if vp.size.x != wide_:
		_level_to(level)
	if not dark:                                                        # (one picture later: the one in which this was decided still shows him from behind)
		box.modulate.a = 1.0
	_judge(delta)                                                       # (before anything is worked out for this picture: all of it has to know how large it will be)
	_hands(delta)
	tick(minf(delta, 0.25 if state == FACE else LONGEST))
	if last_:
		last_.set_shader_parameter("now", Vector4(scene.look.grain, (scene.look.frame * 197 + 31) % 512, (scene.look.frame * 331 + 77) % 512, scene.look.gone))
	if info.visible:
		info.text = "%d pictures a second (%s)   %.1f ms   %d x %d for %d (%s %d)   cloth: %d small steps   %.1f million triangles   %s, %s" % [Engine.get_frames_per_second(), "as many as it can" if fixed else "aims at %d" % roundi(1.0 / pace.due()), delta * 1000.0, int(vp.size.x * vp.scaling_3d_scale), int(vp.size.y * vp.scaling_3d_scale), int(vp.size.x * vp.scaling_3d_scale * scene.look.finer()), "by hand" if fixed else "by itself", level + 1, scene.live.steps, RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1e6, RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()]
		if touch:                                                       # (a phone is not as wide)
			info.text = "%d pictures a second (%s)   %.1f ms   %d x %d (%s %d)" % [Engine.get_frames_per_second(), "as many as it can" if fixed else "aims at %d" % roundi(1.0 / pace.due()), delta * 1000.0, int(vp.size.x * vp.scaling_3d_scale), int(vp.size.y * vp.scaling_3d_scale), "by hand" if fixed else "by itself", level + 1]
	_words(delta)


func tick(dt: float) -> void:
	since += dt
	if state == FACE:
		seen += dt
		_face(dt)
		return
	night += dt
	held = held + 1 if holding else 0
	if held == 3 and not at_well:                                       # (the picture is black by now)
		scene.boy.sits()
		if _has_face() and not fell:
			scene.face_there(true)
		FilmData.done()
	if held > 3 and (dry or not scene.land.bare and not scene.land.busy):
		holding = false
		if at_well:
			fell = false
			_standing()
			return
		if _has_face() and not fell:
			_look_at_him()
			return
		fell = false
	seen = 0.0 if dark or holding else seen + dt
	if seen > 0.5 and since > 0.5 and scene.face and scene.face.there:   # (its shot is over)
		scene.face_there(false)
	_sky()
	var film := T0
	var place := Vector2.ZERO
	var rig := scene.rig
	var live := scene.live
	if state == SIT:
		rig.pose(_sitting())
		scene.boy.hold = rig.sword_at(304.0)
		live.wind = FilmWind.WAY * (0.95 * FilmWind.sway(night))
		live.gauze = 3.95 * FilmWind.sway_gauze(night)
		live.share = 1.0
		wind = 0.95
	elif state == RISE:
		film = minf(T0 + night - pressed, T1)
		var e := ss(0.0, 0.8, film - T0)
		rig.pose(FilmRig.blend(_sitting(), rig.at_frame(film * 24.0), e))
		scene.boy.hold = rig.sword_at(film * 24.0)
		live.wind = (FilmWind.WAY * (0.95 * FilmWind.sway(night))).lerp(FilmWind.at(film), e)
		live.gauze = lerpf(3.95 * FilmWind.sway_gauze(night), FilmWind.gauze(film), e)
		live.share = 1.0 - e
		if film >= T1:
			scene.film_camera(T1, true)
			_free()
	if state == WALK:
		film = T1
		place = _walking(dt)
	if state != WALK:
		scene.film_camera(film, true)
	scene.look.fade = 1.0
	if not dry:
		var c := Time.get_ticks_usec()
		scene.at(film, dt, place, night)
		_cost("scene", c)
	scene.look.fade = ss(0.15, 2.2, seen)
	if state == WALK and hero and hero.player.is_dead():                  # he falls: it grows dark, and he sits on the crest again
		scene.look.fade *= 1.0 - ss(2.0, 3.4, hero.player.state_time)
		if hero.player.state_time > 3.55 and not fell:
			fell = true
			again.call_deferred(false)
	var g := scene.gust_ if state == WALK else FilmScene.lerp_table(film, FilmScene.GUST[0], FilmScene.GUST[1])
	_air_heard(g, scene.look.fade)
	# in a fight the film's own track (the rumble of its great meteor) steps back behind the blows
	var fights: bool = state == WALK and hero != null and not hero.foes.all.is_empty()
	hush = move_toward(hush, float(fights), dt * (1.2 if fights else 0.3))
	if snd.has("stand"):
		snd.stand.volume_db = -16.0 * hush


## how loud the wind is, and the sand it carries
func _air_heard(g: float, part := 1.0) -> void:
	_level("wind", linear_to_db(maxf(g * 0.5 * part, 1e-4)))
	_level("sing", linear_to_db(maxf(pow(g, 1.9) * 0.5 * part, 1e-4)))


## he sits and breathes
func _sitting() -> Dictionary:
	var q := sit_q.duplicate()
	var br := sin(night * TAU / 3.4) - sin(T0 * TAU / 3.4)
	var dr := 0.020 * (sin(night * 0.8) - sin(T0 * 0.8)) + 0.012 * (sin(night * 1.7 + 1.0) - sin(T0 * 1.7 + 1.0))
	q.chest_R = Basis(Vector3(1, 0, 0), deg_to_rad(-0.9) * br) * (sit_q.chest_R as Basis)
	q.clavL = sit_q.clavL + Vector2(0.02 * br, 0.0)
	q.head_R = Basis(Vector3(0, 0, 1), dr) * Basis(Vector3(1, 0, 0), 0.010 * (sin(night * 1.1) - sin(T0 * 1.1))) * (sit_q.head_R as Basis)
	return q


## the film is over, he stands: from here he does what he is told
func _free() -> void:
	state = WALK
	scene.boy.wear(true)                                                    # (his undershirt: from here on the robe may fly open)
	scene.boy.stands()
	since = 0.0
	scene.live.share = 1.0
	walk.clock = night
	walk.start(scene.rig.at_frame(612.0), scene.rig.sword_at(612.0))
	him = walk.at
	him_go = Vector2.ZERO
	him_rise = 0.0
	him_up = walk._hip + 0.36
	him_way = 0.0
	if bot and A.has("home") and not bot.way.is_empty():                 # (a clip: he looks where he will run)
		him_way = atan2(bot.way[0].x - him.x, him.y - bot.way[0].y)
		walk.turned(him_way)
		scene.rig.turned = him_way
		scene.rig.about = him
	for sd: String in ["L", "R"]:
		_print(walk.feet[sd].a, him_way, 1.0 if sd == "L" else -1.0)
	if hero:
		hero.begin()
	pivot = _pivot()
	pivot_v = Vector3.ZERO
	var xf := cam.global_transform
	var d := FilmBoy.to_film(xf.origin) - pivot
	dist = d.length()
	want_dist = float(A.get("dist", str(NEAR)))
	pitch = asin(d.z / dist)
	yaw = atan2(-d.x, d.y)
	ease_ = 0.0
	lift = -2.0
	if at_well:                                                           # (the film's lens stands on the film's crest, far away; and he wakes slowly)
		yaw = him_way
		pitch = 0.10
		dist = 6.2
		seen = 0.0
	lift_v = 0.0
	aim = _towards(yaw, pitch).inverse() * xf.basis
	if A.has("home"):                                                   # somewhere else: the lens is already behind him
		var w := Vector2(0, -1)
		if bot and not bot.way.is_empty():
			w = (bot.way[0] - him).normalized()
		yaw = atan2(w.x, -w.y)
		pitch = 0.10
		dist = float(A.get("behind", "3.0"))
		want_dist = dist
		aim = Basis()
		ease_ = 1.0
	wind = FilmWind.keys(T1, FilmWind.BLOWS)
	spin = Vector2.ZERO


func _pivot() -> Vector3:
	return Vector3(him.x, him.y, him_up)


## the way a lens faces that looks at him from there (engine axes)
static func _towards(y: float, p: float) -> Basis:
	var back := FilmBoy.from_film(Vector3(-sin(y) * cos(p), cos(y) * cos(p), sin(p)))
	var right := Vector3.UP.cross(back).normalized()
	return Basis(right, back.cross(right), back)


func _walking(dt: float) -> Vector2:
	scene.land.learn(him, him_go)
	if hero:
		var c := Time.get_ticks_usec()
		_trod(hero.step(dt))
		c = _cost("him: the game's pose on the film's boy", c)
		hero.foes.step(dt)
		c = _cost("jinn: strokes and strands", c)
		if bot == null and (not A.has("auto") or A.has("waves")):
			hero.foes.come(dt)
		if north:
			north.step(dt)
		if scene.place:
			scene.place.step(him, him_go)
			scene.place.burning = fire.step(dt, night)
	else:
		_walk(dt)
	var c2 := Time.get_ticks_usec()
	_sink(dt)
	c2 = _cost("footprints", c2)
	# the wind gets up and lies down again, slowly
	var target := 2.35 + 0.75 * sin(night * 0.11 + 1.0) + 0.45 * sin(night * 0.29)
	wind = lerpf(wind, target, 1.0 - exp(-dt / 3.0))
	scene.live.wind = FilmWind.WAY * (wind * FilmWind.sway(night - (pressed - T0)))
	var v := him_go.length()                                              # (the air goes a little with him when he runs: a robe this light would otherwise stand out behind him like a flag)
	scene.live.wind += Vector3(him_go.x, him_go.y, him_rise) * (1.0 - 1.0 / (1.0 + v / 7.5))
	scene.live.gauze = lerpf(1.5, 2.6, ss(3.0, 10.0, since)) * FilmWind.sway_gauze(night - (pressed - T0))
	scene.gust_ = clampf(0.55 + wind * 0.28, 0.6, 1.5) if since > 0.5 else lerpf(1.4, clampf(0.55 + wind * 0.28, 0.6, 1.5), since * 2.0)
	c2 = Time.get_ticks_usec()
	_follow(dt)
	c2 = _cost("lens", c2)
	spray.step(dt, night, FilmWind.WAY * (wind * FilmWind.sway(night)), FilmBoy.to_film(cam.global_transform.origin))
	c2 = _cost("flying sand", c2)
	return him - HOME


func _walk(dt: float) -> void:
	var fast := (1.25 if quick else 0.88) * clampf(stick.length() * 1.05, 0.0, 1.0)
	var way := yaw - atan2(stick.x, stick.y) if stick.length() > 0.05 else 0.0             # (to the right of the picture is to his right: less heading)
	walk.want = Vector2(sin(way), -cos(way)) * fast if stick.length() > 0.05 else Vector2.ZERO
	var off := wrapf(yaw - walk.heading, -PI, PI)
	walk.look = Vector2(clampf(off, -0.75, 0.75) * 0.8 if absf(off) < 2.0 else 0.0, 0.10)
	var q := walk.step(dt)
	scene.rig.limbs(q)
	scene.boy.hold = walk.hold
	_trod(walk.landed)
	him = walk.at
	him_go = walk.go
	him_up = walk._hip + 0.36
	him_way = walk.heading


## feet of the film's walk that came down: a print and a sound each
func _trod(feet: Array) -> void:
	for f: Array in feet:
		_print(f[0], f[1] + (0.16 if f[2] > 0.0 else -0.20), f[2])
		last_step = (last_step + 1 + dice.randi() % 5) % 6
		_play("step_%d" % last_step, -6.0 + linear_to_db(clampf(0.35 + 0.8 * walk.go.length(), 0.3, 1.3)), dice.randf_range(0.93, 1.07))


func _exit_tree() -> void:
	FilmAhead.done()
	if scene == null:
		return
	if hero:
		hero.leave()
	scene.land.rest()


## in the game: its own camera (CameraRig), seen through the film's lens. It takes the picture over where the film leaves it.
func _follow_game(dt: float) -> void:
	var eye: CameraRig = hero.eye
	var high := Vector3(0, FilmGround.UP * FilmMirror.K, 0)
	var form := float(vp.size.x) / vp.size.y
	eye.wide = form
	eye.lens = rad_to_deg(2.0 * atan(18.0 / LENS / form))
	eye.fill = clampf(1.70 / want_dist, 0.18, 0.80)
	if not eye.has_meta("begun"):
		eye.set_meta("begun", true)
		eye.light = MOON_SIDE
		if A.has("home") or at_well:
			eye.yaw = yaw - PI + deg_to_rad(float(A.get("open", "0")))        # (open=130: the lens begins almost in front of him and comes round when he runs)
			eye.jump_to_him()
		else:
			eye.take_over(Transform3D(cam.global_transform.basis, (cam.global_transform.origin + high) / FilmMirror.K), rad_to_deg(2.0 * atan(18.0 / scene.look.lens / form)))
	hero.look(spin)
	spin = Vector2.ZERO
	if A.has("close") and _near_him(eye, form, high):
		return
	eye.step(clampf(dt / maxf(Engine.time_scale, 0.05), 0.0, 0.1))                    # (a blow holds the world, not the lens)
	yaw = wrapf(eye.yaw + PI, -PI, PI)
	pitch = -eye.pitch
	var g := eye.camera.global_transform
	cam.global_transform = Transform3D(g.basis, g.origin * FilmMirror.K - high)
	scene.look.lens = 18.0 / (tan(deg_to_rad(eye.camera.fov) * 0.5) * form)
	cam.size = 36.0 / scene.look.lens * cam.near
	pivot = FilmBoy.to_film(eye.focus * FilmMirror.K - high)
	scene.look.focus = maxf((g.origin - eye.focus).dot(g.basis.z) * FilmMirror.K, 0.5)
	var m := him + Vector2(g.basis.z.x, -g.basis.z.z).normalized() * 1.83
	scene.mica = scene.mica.lerp(m, 1.0 - exp(-dt / 0.5)) if since > 0.3 else scene.mica


## (a clip) close=metres,millimetres,seconds: it begins near his face, with a longer lens, and only then does the game's camera take over
func _near_him(eye: CameraRig, form: float, high: Vector3) -> bool:
	var c := str(A.close).split(",")
	if since > float(c[2]):
		if not eye.has_meta("near"):
			return false
		eye.remove_meta("near")
		eye.take_over(Transform3D(cam.global_transform.basis, (cam.global_transform.origin + high) / FilmMirror.K), rad_to_deg(2.0 * atan(18.0 / scene.look.lens / form)))
		return false
	eye.set_meta("near", true)
	var a := yaw - PI + deg_to_rad(float(A.get("open", "0"))) - 0.05 * since
	var back := Vector3(sin(a), 0.03, cos(a)).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var B := Basis(right, back.cross(right), back)
	var mm := float(c[1])
	var far := float(c[0]) * (1.0 + 0.05 * since)
	var w := far * 18.0 / mm                                              # half of what the picture shows across, there where he is
	var face := FilmBoy.from_film(scene.rig.X[scene.rig.ix["head"]] + Vector3(0, 0, 0.02))
	cam.global_transform = Transform3D(B, face + back * far + right * w * 0.26 - B.y * w / form * 0.05)
	scene.look.lens = mm
	cam.size = 36.0 / mm * cam.near
	scene.look.focus = far - 0.06
	pivot = FilmBoy.to_film(eye.focus * FilmMirror.K - high)
	scene.mica = him + Vector2(back.x, -back.z).normalized() * 1.83
	return true


func _follow(dt: float) -> void:
	if hero:
		_follow_game(dt)
		return
	# (without the game: the film's boy walks by himself, and so does the lens) It goes after him like something heavy: no jolt from his steps reaches it
	var W := 5.5
	pivot_v += ((_pivot() - pivot) * W * W - (pivot_v - Vector3(him_go.x * 0.80, him_go.y * 0.80, him_rise * 0.95) * ss(0.0, 0.5, since)) * 2.0 * W) * dt      # (it knows how fast he goes, or he would run away from it, or down out of the picture)
	pivot += pivot_v * dt
	var asked := spin
	spin = Vector2.ZERO
	idle = 0.0 if asked.length() > 1e-4 else idle + dt
	var v := him_go.length()
	yaw = wrapf(yaw - asked.x, -PI, PI)
	pitch = clampf(pitch + asked.y, -0.16, 1.0)
	if idle > 1.6 and v > 0.2:                                           # left alone, it comes round behind him
		var off := wrapf(him_way - yaw, -PI, PI)
		if absf(off) < 2.4:
			yaw = wrapf(yaw + off * (1.0 - exp(-dt * 0.42 * minf(v, 1.6))), -PI, PI)
	ease_ = minf(ease_ + dt * (0.10 + 0.14 * v + (0.5 if idle < 0.1 else 0.0)) , 1.0)
	var s := ease_ * ease_ * (3.0 - 2.0 * ease_)
	dist += (lerpf(6.2, want_dist, s) - dist) * (1.0 - exp(-dt / 0.6))
	# over the sand, and never so far behind a crest that he is not seen down to his knees; it begins to rise before it has to
	var far := dist * (1.0 + 0.2 * ss(0.05, 0.45, maxf(pitch, lift)))                # looking down on him it stands back a little, so that his feet stay in the picture
	var least := _over(pivot, far)
	var ahead := pivot + Vector3(him_go.x, him_go.y, 0.0) * (0.8 if v < 1.5 else 1.2 / v)
	ahead.z += scene.land.height(Vector2(ahead.x, ahead.y)) - scene.land.height(Vector2(pivot.x, pivot.y))
	var soon := maxf(least, _over(ahead, far))
	if lift < -1.0:
		lift = soon
	lift_v += ((soon - lift) * 9.0 - lift_v * 6.0) * dt
	lift += lift_v * dt
	if lift < least:
		lift = least
		lift_v = maxf(lift_v, 0.0)
	var up := maxf(pitch, lift)
	var b := _towards(yaw, up)
	var at_ := FilmBoy.from_film(pivot) + b.z * far
	var see := b * Basis(aim.get_rotation_quaternion().slerp(Quaternion(Vector3(1, 0, 0), lerpf(0.055, 0.145, ss(0.05, 0.45, up))), s))      # he stands a little below the middle, the sky above him
	cam.global_transform = Transform3D(see.orthonormalized(), at_)
	scene.look.focus = maxf((at_ - FilmBoy.from_film(pivot)).dot(cam.global_transform.basis.z), 0.5)
	var m := him + Vector2(-sin(yaw), cos(yaw)) * 1.83
	scene.mica = scene.mica.lerp(m, 1.0 - exp(-dt / 0.5)) if since > 0.3 else scene.mica


## how high above him the lens has to be, as an angle, to see him from there down to his knees
func _over(at_: Vector3, far: float) -> float:
	var flat_ := far * cos(maxf(pitch, 0.0))
	var knee := scene.land.height(Vector2(at_.x, at_.y)) + 0.24
	var up := -1.2
	for i in 10:
		var k := (i + 1) / 10.0
		var sand := scene.land.height(Vector2(at_.x, at_.y) + Vector2(-sin(yaw), cos(yaw)) * flat_ * k) + lerpf(0.02, 0.28, k)
		up = maxf(up, atan2((sand - knee * (1.0 - k)) / k - at_.z, flat_))
	return up


var lift_v := 0.0
const LENS := 22.5                   ## the film's lens, millimetres on a picture 36 wide
const MOON_SIDE := PI - PI / 3.0     ## the way to the moon, as the game counts it: figures stand out against that sky


# ---------------------------------------------------------------- his feet in the sand: it gives way while his weight comes on it
func _print(at_: Vector2, heading: float, foot: float) -> void:
	presses.append([scene.land.new_print(at_, -heading, foot), 0.0, 0.0])


func _sink(dt: float) -> void:
	for p: Array in presses:
		p[1] += dt
		var deep := 0.85 * ss(0.0, 0.16, p[1])
		if deep > p[2] + 0.12 or (p[1] > 0.16 and deep > p[2]):
			scene.land.press(p[0], deep - p[2])
			p[2] = deep
	presses = presses.filter(func(p: Array) -> bool: return p[2] < 0.849)


# ---------------------------------------------------------------- what is heard: the film's own sound, taken apart (tools/play_sound.py)
var snd := {}
var heard: Array = []                ## when it plays by itself: what was heard when, how loud, how high (tools/play_mix.py lays it under the pictures)
var last_step := 0
var hush := 0.0                      ## 1: a fight


func _sounds() -> void:
	if A.has("auto"):
		return
	for n in ["face", "stand", "wind", "sing", "star_0", "star_1", "star_2", "step_0", "step_1", "step_2", "step_3", "step_4", "step_5"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://game/film/sound/%s.ogg" % n)
		p.max_polyphony = 2
		add_child(p)
		snd[n] = p
	for n in ["wind", "sing"]:
		(snd[n].stream as AudioStreamOggVorbis).loop = true
		snd[n].volume_db = -80.0
		snd[n].play()


func _play(n: String, loud: float, high := 1.0) -> void:
	if snd.has(n):
		snd[n].volume_db = loud
		snd[n].pitch_scale = high
		snd[n].play()
	if A.has("auto"):
		heard.append([seen, n, loud, high])


func _level(n: String, loud: float) -> void:
	if snd.has(n):
		snd[n].volume_db = loud
	elif A.has("auto"):
		heard.append([seen, n, loud, 1.0])


# ---------------------------------------------------------------- which key, without a word
func _words(dt: float) -> void:
	var on := ""
	if dark or holding:
		on = "wait"
	elif state == SIT and since > 3.0:
		on = "bar"
	elif state == WALK and since > 0.4 and him_go.length() < 0.3 and seen_steps < 1:
		on = "arrows"
	elif state == WALK and hero:                                             # each only until he has done it, or for a while
		var in_fight: bool = not hero.foes.all.is_empty()
		if hero.player.state == Player.State.SURF:
			told_.ride = maxf(told_.ride, 60.0)
			if int(hero.player.stats.get("boosts", 0)) > 0:
				told_.boost = 60.0
			elif told_.boost < 9.0 and him_go.length() > 4.0:
				on = "boost"
		var use: Node3D = hero.player.current_interactable if north else null
		if use and use.can_interact() and not in_fight:
			on = "drink"
		elif on == "boost":
			pass
		elif in_fight and told_.fight < 9.0:
			on = "fight"
		elif north and not in_fight and told_.ride >= 8.0 and told_.sky < 9.0:
			on = "sky"
		elif not in_fight and seen_steps > 0 and since > 5.0 and told_.ride < 8.0:
			on = "ride"
		if on == sign_ and told_.has(on):
			told_[on] += dt
	if state == WALK and him_go.length() > 0.5:
		seen_steps = 1
	marks_a = move_toward(marks_a, 1.0 if state == WALK and hero and not hero.foes.living().is_empty() else 0.0, dt * 1.2)
	marks.modulate.a = 0.55 * marks_a
	if marks_a > 0.0:
		marks.queue_redraw()
	signs.modulate.a = move_toward(signs.modulate.a, 0.0 if on != sign_ else (0.5 if loading else 0.3) if on == "wait" else 0.42, dt * 0.6)
	if signs.modulate.a <= 0.0 and on != sign_:
		sign_ = on
		loading = false
	signs.queue_redraw()


var seen_steps := 0
var told_ := {"ride": 0.0, "fight": 0.0, "sky": 0.0, "boost": 0.0}      ## how long a hint was shown
var marks: Control                   ## in a fight: how much life and breath he has left, two thin lines
var marks_a := 0.0
var fell := false                    ## he was beaten: he begins on the crest, not with the close-up


func _draw_marks() -> void:
	if hero == null:
		return
	var high := minf(size.y, size.x / WIDE)
	var u := high / 540.0
	var mid := size / 2.0 + Vector2(0.0, high / 2.0 + (14.0 if (size.y - high) / 2.0 > 84.0 * u else -24.0) * u)      # (just under the picture, where there is room)
	var p: Player = hero.player
	for q: Array in [[p.hp / p.max_hp, 0.0, 210.0, 2.4, Color.WHITE], [p.stamina / p.max_stamina, 7.0, 150.0, 1.4, Color(0.62, 0.78, 1.0)]]:
		var w: float = q[2] * u
		var at_ := mid + Vector2(-w / 2.0, q[1] * u)
		marks.draw_rect(Rect2(at_, Vector2(w, q[3] * u)), Color(q[4], 0.16))
		marks.draw_rect(Rect2(at_ + Vector2(w * (1.0 - clampf(q[0], 0.0, 1.0)) / 2.0, 0), Vector2(w * clampf(q[0], 0.0, 1.0), q[3] * u)), q[4])


func _draw_signs() -> void:
	var high := minf(size.y, size.x / WIDE)
	var u := high / 540.0
	var bar := (size.y - high) / 2.0                                       # under the picture, where the screen has room there, else at its foot
	var mid := size / 2.0 + Vector2(0.0, high / 2.0 + (bar / 2.0 + (16.0 * u if sign_ == "arrows" else 0.0) if bar > 84.0 * u else -52.0 * u))
	var pad := not Input.get_connected_joypads().is_empty()
	var key := func(at_: Vector2, w: float, h: float) -> void:
		var b := StyleBoxFlat.new()
		b.draw_center = false
		b.border_color = Color.WHITE
		b.set_border_width_all(maxi(1, roundi(1.4 * u)))
		b.set_corner_radius_all(roundi(5.0 * u))
		signs.draw_style_box(b, Rect2(at_ - Vector2(w, h) * u / 2.0, Vector2(w, h) * u))
	var arrow := func(at_: Vector2, way: float) -> void:
		var p := PackedVector2Array()
		for q in [Vector2(5.0, 0.0), Vector2(-3.2, -4.6), Vector2(-3.2, 4.6)]:
			p.append(at_ + (q as Vector2).rotated(way) * u)
		signs.draw_colored_polygon(p, Color.WHITE)
	var row := func(words: Array) -> void:                                     # keys and what they do, side by side
		var f := ThemeDB.fallback_font
		var s := maxi(8, roundi(12.0 * u))
		var wide := 0.0
		for q: Array in words:
			wide += (f.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, s).x + f.get_string_size(q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, s).x) + 58.0 * u
		var x := mid.x - wide / 2.0 + 14.0 * u
		for q: Array in words:
			var a := f.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
			key.call(Vector2(x + a / 2.0, mid.y), a / u + 16.0, 24.0)
			signs.draw_string(f, Vector2(x, mid.y + 4.3 * u), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, s)
			signs.draw_string(f, Vector2(x + a + 16.0 * u, mid.y + 4.3 * u), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, s)
			x += a + f.get_string_size(q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, s).x + 58.0 * u
	match sign_:
		"ride", "fight", "boost", "drink", "sky", "arrows" when touch != null:
			pass                                                         # (on a phone the words stand beside the rings, see live/film_touch.gd)
		"bar" when touch != null:
			signs.draw_string(ThemeDB.fallback_font, mid + Vector2(-150.0, 4.3) * u, "touch the night", HORIZONTAL_ALIGNMENT_CENTER, 300.0 * u, maxi(8, roundi(15.0 * u)))
		"ride":
			row.call([["RB", "ride the sword"], ["A", "jump"]] if pad else [["L", "ride the sword"], ["Space", "jump"]])
		"fight":
			row.call([["X", "strike"], ["B", "roll, hold: guard"], ["LB", "look at one"]] if pad else [["J", "strike"], ["K", "roll, hold: guard"], ["Tab", "look at one"]])
		"boost":
			row.call([["Y", "faster"], ["A", "jump"], ["RB", "get off"]] if pad else [["E", "faster"], ["Space", "jump"], ["L", "get off"]])
		"drink":
			row.call([["press the left stick", "drink"]] if pad else [["F", "drink"]])
		"sky":
			row.call([["press the left stick", "read the sky"]] if pad else [["F", "read the sky"]])
		"wait" when loading:                                               # how far it is
			var w := Vector2(168.0, 0.0) * u
			signs.draw_line(mid - w / 2.0, mid + w / 2.0, Color(1.0, 1.0, 1.0, 0.25), maxf(1.0, 1.6 * u))
			signs.draw_line(mid - w / 2.0, mid + w * (clampf(FilmClock.share, 0.0, 1.0) - 0.5), Color.WHITE, maxf(1.0, 1.6 * u))
			signs.draw_string(ThemeDB.fallback_font, mid + Vector2(-300.0 * u, maxf(25.0 * u, 18.0)), "getting the night ready; the first start takes longer", HORIZONTAL_ALIGNMENT_CENTER, 600.0 * u, maxi(8, roundi(12.0 * u)))
		"wait":                                                            # one small star
			var p := PackedVector2Array()
			for k in 8:
				p.append(size / 2.0 + Vector2.from_angle(k * PI / 4.0) * (9.0 if k % 2 == 0 else 1.9) * u)
			signs.draw_colored_polygon(p, Color.WHITE)
		"bar":
			if pad:
				signs.draw_arc(mid, 15.0 * u, 0.0, TAU, 48, Color.WHITE, 1.4 * u, true)
				signs.draw_string(ThemeDB.fallback_font, mid + Vector2(-20.0, 6.0) * u, "A", HORIZONTAL_ALIGNMENT_CENTER, 40.0 * u, maxi(8, roundi(17.0 * u)))
			else:
				key.call(mid, 170.0, 28.0)
				signs.draw_string(ThemeDB.fallback_font, mid + Vector2(-85.0, 4.3) * u, "S P A C E", HORIZONTAL_ALIGNMENT_CENTER, 170.0 * u, maxi(8, roundi(12.0 * u)))
		"arrows":
			if pad:
				signs.draw_arc(mid, 15.0 * u, 0.0, TAU, 48, Color.WHITE, 1.4 * u, true)
				signs.draw_circle(mid, 5.0 * u, Color.WHITE)
				for k in 4:
					arrow.call(mid + Vector2.from_angle(k * PI / 2.0) * 25.0 * u, k * PI / 2.0)
			else:
				for q: Array in [[Vector2(0, -32), -PI / 2.0], [Vector2(-32, 0), PI], [Vector2(0, 0), PI / 2.0], [Vector2(32, 0), 0.0]]:
					key.call(mid + (q[0] as Vector2) * u, 28.0, 28.0)
					arrow.call(mid + (q[0] as Vector2) * u, q[1])


# ---------------------------------------------------------------- played by itself, picture by picture, for checking
## auto=OUT press=1.5 plan="0:0,0,0;1:0,1,0" (seconds after he stands: stick right, stick away, quick) to=30 fps=48 every=2 w=960
## skip=1: he stands from the start   press_="1.5:dodge;2.4:attack" (the game's own buttons, seconds after he stands: which, how long)
func _auto() -> void:
	var fps := float(A.get("fps", "48"))
	var every := int(A.get("every", "2"))
	var press := float(A.get("press", "1.5"))
	var to := float(A.get("to", "30"))
	var from := float(A.get("from", "0"))                             # nothing is drawn before this moment (seconds from the start), and little for a while before
	var peek := int(A.get("peek", "0"))                               # only every so many-th picture, for looking through
	var plan := []
	for p: String in str(A.get("plan", "0:0,0,0")).split(";"):
		var q := p.split(":")
		var v := q[1].split(",")
		plan.append([float(q[0]), Vector2(float(v[0]), float(v[1])), float(v[2]) > 0.0, float(v[3]) if v.size() > 3 else 0.0])
	running = true
	dry = A.has("dry")
	var timed: RefCounted = load("res://game/film/tests/timed.gd").new(self, A.timed) if A.has("timed") else null
	seed(int(A.get("seed", "1")))
	if A.has("fine"):                                                 # (as fine as in play, see FINE; without it every point is worked out for every picture)
		fixed = true
		scene.look.own = A.has("finer")                                    # (the finished picture as it is in play, before the screen's grain)
		_level_to(int(A.fine))
	if A.has("skip"):
		_standing()
	elif _has_face():
		_look_at_him()
	var n := 0
	var t0 := Time.get_ticks_msec()
	while n / fps < to:
		if state == SIT and n / fps >= press:
			stand_up()
		if state == WALK:
			for p: Array in plan:
				if since >= p[0]:
					stick = p[1]
					quick = p[2]
					spin.x = p[3] / fps
			if bot:
				bot.step(1.0 / fps)
				if bot.over:
					break
			if hero:
				hero.told(stick, str(A.get("press_", "")), since, 1.0 / fps)
		tick(1.0 / fps * (Engine.time_scale if state == WALK else 1.0))                # (as in play: a blow that holds the world holds his clothes too)
		if A.has("cost"):
			var q: Array = costs.get_or_add("the game itself (all its physics steps)", [0, 0, 0])
			var s := int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1e6)
			q[0] += s
			q[1] += 1
			q[2] = maxi(q[2], s)
		var draw := n / fps > from - 0.6 and not dry and (peek == 0 or n % peek == 0 or n % peek > peek - 3)
		scene.boy.every = (FINE[level][3] if A.has("fine") else 1) if draw else 48
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE if draw else SubViewport.UPDATE_DISABLED
		await RenderingServer.frame_post_draw
		if timed and timed.note(n / fps):
			break
		_heard_in_game()
		if n / fps >= from and n % every == 0 and not dry and (peek == 0 or n % peek == 0):
			var im := scene.look.finished() if scene.look and scene.look.own else vp.get_texture().get_image()
			var o := FileAccess.open(A.auto + "_%04d.raw" % (n / every), FileAccess.WRITE)
			o.store_32(im.get_width())
			o.store_32(im.get_height())
			o.store_32(im.get_format())
			o.store_buffer(im.get_data())
			o.close()
		if n % int(fps) == 0:
			print("%.1f s: state %d, at %s, going %.2f, middle %.3f, wind %.2f, %d ms%s" % [n / fps, state, him, him_go.length(), him_up, scene.live.wind.length(), Time.get_ticks_msec() - t0, "  " + hero.player.state_name() + " " + hero.player.model.anim_name if hero else ""])
		if A.has("watch") and n % int(A.watch) == 0:
			print("   %.2f s: his clothes from their place: %s" % [n / fps, scene.live.slipped()])
			if A.has("dump"):
				for q in ["x", "shape_now", "t"]:
					var o := FileAccess.open("%s_%s_%04d.bin" % [A.auto, q, n], FileAccess.WRITE)
					o.store_buffer(scene.live.rd.buffer_get_data(scene.live.buf[q]))
					o.close()
		if A.has("lens") and n % int(A.lens) == 0 and state == WALK:
			if hero and hero.player.state == Player.State.SURF:
				print("   ride %.2f s: %.2f m over the sand (game), in the air %s, %.1f m/s, up %.1f, lean %.2f" % [since, hero.player.surf.ride, hero.player.surf.airborne, hero.player.surf.v3.length(), hero.player.surf.v3.y, hero.player.surf.lean])
			var c := FilmBoy.to_film(cam.global_transform.origin)
			var q := (Vector3(him.x, him.y, him_up) - c)
			var e := FilmBoy.from_film(q) * cam.global_transform.basis                 # in the picture: right, up, ahead
			print("   lens %.2f s: %.2f m from him (asked %.2f), he goes %.2f, looks down %.3f, his chest at %.0f %% right, %.0f %% up, feet %.0f %%, over the sand %.2f" % [since, q.length(), want_dist, him_go.length(), pitch,
				100.0 * e.x / -e.z * 22.5 / 36.0, 100.0 * e.y / -e.z * 22.5 / 15.1, 100.0 * (e.y - 1.0) / -e.z * 22.5 / 15.1, c.z - scene.land.height(Vector2(c.x, c.y))])
			if hero:
				var l := ""
				for k: Node3D in hero.foes.living():
					var o := cam.global_transform.affine_inverse() * (k.get_global_transform_interpolated().origin * FilmMirror.K + Vector3(0, -FilmGround.UP * FilmMirror.K + 0.8, 0))
					l += "  %.0f %% right %.0f %% up %.1f m" % [100.0 * o.x / -o.z * 22.5 / 36.0, 100.0 * o.y / -o.z * 22.5 / 15.1, -o.z]
				if l != "":
					print("      foes %.2f s:%s" % [since, l])
		if bot and state == WALK:                                          # who stood where
			var l := "%.4f %s %.3f %.3f %.4f" % [since, bot.part, him.x, him.y, him_way]
			for k: Array in hero.foes.all:
				if is_instance_valid(k[0]):
					var f := FilmBoy.to_film(k[0].global_position) * FilmMirror.K
					l += " %d,%.3f,%.3f,%.2f,%s,%.0f,%d" % [hero.foes.all.find(k), f.x, f.y, k[0].visual_scale / 0.75, k[0].state_name(), k[0].hp, int(k[0] == hero.player.lock_target)]
			where_.append(l)
		n += 1
	if not where_.is_empty():
		var o := FileAccess.open(A.auto + ".where", FileAccess.WRITE)
		o.store_string("\n".join(where_))
		o.close()
	var h := FileAccess.open(A.auto + ".heard", FileAccess.WRITE)
	for q: Array in heard:
		h.store_line("%.4f %s %.2f %.3f" % q)
	h.close()
	if A.has("cost"):                                                  # who is at work each picture and each step of the game
		var look_ := [get_tree().root]
		while look_.size() > 0:
			var q: Node = look_.pop_back()
			look_.append_array(q.get_children())
			if q.is_processing() or q.is_physics_processing() or q.is_processing_internal() or q.is_physics_processing_internal():
				print("AT WORK ", q.get_path(), "  ", q.get_class(), "  ", (q.get_script() as Script).resource_path if q.get_script() else "", "  ", "p" if q.is_processing() else "", "P" if q.is_physics_processing() else "", "i" if q.is_processing_internal() else "", "I" if q.is_physics_processing_internal() else "")
	FilmClock.tell()
	for q: String in costs:
		print("%8.2f ms a picture, most %7.2f, %5d times  %s" % [costs[q][0] / 1000.0 / costs[q][1], costs[q][2] / 1000.0, costs[q][1], q])
	print("done")
	get_tree().quit()


var where_: Array = []


## the game's own sounds (Juice), noted down as they come
var _juice := 0


func _heard_in_game() -> void:
	if hero == null:
		return
	var pool: Array = Juice._pool
	if hero.player.state == Player.State.SURF:                              # the blade on the sand, for as long as he rides it
		heard.append([seen, "ride", linear_to_db(clampf(him_go.length() / 9.0, 0.05, 1.4)), clampf(him_go.length() / 9.0, 0.3, 1.5)])
	for k: Array in hero.foes.all:                                          # and who comes up out of the sand, or falls apart
		var j: Variant = k[1]
		if j != null and is_instance_valid(j) and not j.has_meta("told"):
			j.set_meta("told", true)
			heard.append([seen, "game/rise", 0.0, 0.8 if j.size > 1.1 else 1.0])
	while _juice != Juice._next:
		var p: AudioStreamPlayer3D = pool[_juice]
		if p.stream:
			var off := FilmBoy.to_film(p.global_position) * FilmMirror.K + Vector3(0, 0, -FilmGround.UP * FilmMirror.K) - FilmBoy.to_film(cam.global_position)
			heard.append([seen, "game/" + p.stream.resource_path.get_file().get_basename(), p.volume_db - 20.0 * log(maxf(off.length(), 2.5) / 2.5) / log(10.0), p.pitch_scale])
		_juice = (_juice + 1) % pool.size()
