extends "res://game/journey/journey.gd"
## Shooter proof of concept: a third-person cover shooter in the empty ksar.
## The desert is the journey's: the baked dunes and the sand shader, the sky,
## day/night, the haze and the mud-brick ruins (JourneyWorld). Only the
## terrain near the ksar gets the 1 m mesh (the journey's full sand sea needs
## more memory than a test machine has).
##
## Command-line (after --): demo (scripted run for reels and tests),
## time=<0..1>, enemies=<n>, zombies=<n> (0-6, two in the street), seed=<n>, painted (the owner's painted
## materials instead of the photoscanned CC0 ones, see PbrMaterials),
## map=zeina (Tevragh Zeina: the FASQ hotel district, TevraghZeina, in place
## of the ksar; also game/shooter/zeina.tscn): what is left of Nouakchott, a
## square of ruins between the dunes and the marsh (LastCity). Without a seed
## every game is another: the loot, the doors, the dead. dead=<n> how many of
## them the town keeps near one (0 none), at=x,z where he starts.

const ARENA_R := 170.0

var hero: ShooterHero
var cam: ShooterCamera
var shud: ShooterHud
var raiders: Array[Raider] = []
var zombies: Array[Zombie] = []
var covers: CoverPoints
var ksar_center := Vector3.ZERO
var demo: ShooterDemo
var ready_for_play := false
var realistic := true
var climb_wall_top := 0.0
var climb_tower_top := 0.0
var ledge_wall_base := 0.0
var ground_mat: Material
@export var map := "ksar"
## "breakdown": the pickup, the four who mend it and the four who want it
## (Breakdown; game/shooter/breakdown.tscn, or -- mode=breakdown)
@export var mode := ""
var breakdown: Breakdown
## the owner's scene flag (game/shooter/tevragh_zeina.tscn): map = "zeina"
@export var tevragh_zeina := false
var district: Node3D
var loot: CityLoot
var dead: CityDead
var room_light: RoomLight
var look: Look
var game_seed := 7
var with := {}                 # a test's settings, over those of the command line


func _args() -> Dictionary:
	var a := super()
	a.merge(with, true)
	return a


## (the phone's start screen puts the game beside itself: it is played all the same)
func _enter_tree() -> void:
	if Phone.on and get_parent() == get_tree().root:
		get_tree().current_scene = self


func _ready() -> void:
	var args := _args()
	var t0 := Time.get_ticks_msec()
	realistic = not args.has("painted")
	map = String(args.get("map", "zeina" if tevragh_zeina else map))
	mode = String(args.get("mode", mode))
	# played, every game is another one; for tests and films it is the seed's
	game_seed = int(args["seed"]) if args.has("seed") else (randi() % 1000000 if get_tree().current_scene == self and not args.has("demo") else 7)
	if mode == "breakdown" and not Breakdown.available():
		push_warning("The breakdown needs the people, the dead and AGLS's work clips (all local): the street opens without it")
		mode = ""
	_build_environment()
	if map == "zeina":
		_build_zeina()
		# without the private AGLS export the map opens as a survey (MAP.patch)
		if args.has("survey") or not ResourceLoader.exists("res://game/art/third_party/agls/agls_cover.glb"):
			_zeina_light()
			if district.city:
				room_light = RoomLight.new()
				add_child(room_light)
				room_light.setup(district.city, env)
			print("[Tevragh Zeina] Map survey. Shooter mode requires the private AGLS export.")
			add_child(preload("res://game/shooter/district_survey.gd").new())
			return
	else:
		_build_desert()
	print("[shooter] %s %d ms" % [map, Time.get_ticks_msec() - t0])
	if map == "zeina":
		_zeina_light()
	elif realistic:
		_sky3d(float(args.get("time", "0.36")))
	else:
		day_night = DayNight.new()
		add_child(day_night)
		day_night.day_seconds = 100000.0
		day_night.time = float(args.get("time", "0.36"))
		day_night.setup(sun, env, sky_mat)
		var clouds := PaintClouds.new()
		clouds.sun = sun
		clouds.sky = sky_mat
		add_child(clouds)
	# cover points along every wall (AI); the hero finds walls by tracing
	covers = CoverPoints.new()
	if map == "zeina":
		covers.terrain_height = district.height_at
	elif terrain:
		covers.terrain_height = terrain.height
	add_child(covers)

	await _breathe()
	hero = ShooterHero.new()
	hero.autopilot = args.has("demo") or args.has("auto")
	if map == "zeina":
		# across the avenue from the hotel, facing it (+z)
		var at := String(args.get("at", "")).split_floats(",", false)
		hero.position = _ground(Vector3(at[0], 0, at[1]) if at.size() > 1 else ZEINA_START) + Vector3.UP * 0.2
	else:
		# north of the ksar, facing south: the ruins ahead, the fortress beyond
		hero.position = _ground(ksar_center + Vector3(3, 0, -52)) + Vector3.UP * 0.2
	hero.rotation.y = PI
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	cam.yaw = PI
	add_child(cam)
	cam.camera.far = 2600.0
	hero.cam = cam
	cam.exclude = [hero.get_rid()]

	await _breathe()
	var n := int(args.get("enemies", "7" if mode == "" else "0"))
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	# the raiders hold the camp, between its walls and the ksar's north wall
	var spots := [Vector3(-11, 0, -20.2), Vector3(-1, 0, -20.0), Vector3(9, 0, -20.4), Vector3(16.5, 0, -20.6), Vector3(4, 0, -19.8), Vector3(-17, 0, -21), Vector3(19.5, 0, -25.0), Vector3(-6, 0, -19.6)]
	if map == "zeina":
		spots = ZEINA_RAIDERS
	for i in n:
		var r := Raider.new()
		var s: Vector3 = spots[i % spots.size()] + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
		r.position = _ground(ksar_center + s) + Vector3.UP * 0.2
		r.target = hero
		r.covers = covers
		r.seed_value = rng.randi()
		add_child(r)
		raiders.append(r)
	hero.enemies = raiders

	await _breathe()
	if ZombieModel.available():
		_raise_zombies(int(args.get("zombies", ("2" if map == "zeina" else "0") if mode == "" else "0")), rng)
	print("[shooter] actors %d ms" % (Time.get_ticks_msec() - t0))
	shud = ShooterHud.new()
	shud.hero = hero
	shud.main = self
	add_child(shud)
	if Phone.on and not hero.autopilot:
		var pad := PhoneTouch.new()
		pad.hero = hero
		add_child(pad)
	if map == "zeina":
		look = Look.new()
		add_child(look)
		look.setup(env, sun, cam, shud)
	if district and district.city:
		_stock(district.city)
	if Phone.on:
		_spare()

	# the walls' collision is in the physics space after one physics frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if map == "zeina":
		# the street cover only (MAP.patch): the hotel and district bodies are
		# structure for climbing, not AI cover
		covers.scan(district.get_children().filter(func(n): return n.name == "StreetCover"), ZEINA_COVER_CENTER, 48.0)
	else:
		covers.scan(world.get_children(), ksar_center, 48.0)
	var stopped: DrivenPickup = Breakdown.place_truck(self) if mode == "breakdown" and map == "zeina" else null
	if map == "zeina" and district.city and mode == "" and ZombieModel.available():
		# the whole town can be walked: its ways are made as he goes
		var paths := CityPaths.new()
		add_child(paths)
		paths.setup(district.city, district)
		dead = CityDead.new()
		add_child(dead)
		dead.setup(self, district.city, paths, int(args.get("dead", ("8" if Phone.on else "12") if get_tree().current_scene == self and not args.has("demo") else "0")), game_seed)
	elif map == "zeina" and (not zombies.is_empty() or stopped):
		_walkable()
	print("[shooter] covers %d points, %d ms" % [covers.points.size(), Time.get_ticks_msec() - t0])
	if stopped:
		for i in 3:
			await get_tree().physics_frame                # (the navigation map takes the mesh in)
		breakdown = Breakdown.new()
		breakdown.name = "Breakdown"
		breakdown.main = self
		breakdown.truck = stopped
		add_child(breakdown)
	ready_for_play = true
	if args.has("demo"):
		demo = ShooterDemo.new()
		demo.main = self
		add_child(demo)


## Tevragh Zeina (Nouakchott): the FASQ hotel district, 1 km of OSM-mapped
## streets and compounds on the GLO-30 terrain (TevraghZeina, owner's
## MAP.patch). Climbs: the valet kiosk to the porte-cochère canopy and the
## terrace; the rear scaffold up to the roof; the stairs inside.
const ZEINA_START := Vector3(1.0, 0.0, -31.0)
const ZEINA_COVER_CENTER := Vector3.ZERO
## the raiders hold the forecourt and the porte-cochère (MAP.patch spots)
const ZEINA_RAIDERS := [Vector3(-10, 0, -8), Vector3(7, 0, -8), Vector3(16, 0, -4), Vector3(-24, 0, -6),
	Vector3(0, 0, 7), Vector3(32, 0, -6), Vector3(-31, 0, -8)]


## The dead who walk the avenue: [who, his rounds]. The first is the hotel's
## own worker, the second stood guard at the checkpoint.
const ZEINA_ZOMBIES := [
	["worker", [Vector3(25, 0, -19.5), Vector3(13, 0, -17.5), Vector3(20, 0, -23.5)]],
	["guard", [Vector3(-27, 0, -22.5), Vector3(-15, 0, -18.0), Vector3(-22, 0, -16.5)]],
	["worker", [Vector3(38, 0, -24), Vector3(30, 0, -18)]], ["guard", [Vector3(-40, 0, -18), Vector3(-33, 0, -23)]],
	["worker", [Vector3(4, 0, -2), Vector3(-6, 0, -4)]], ["guard", [Vector3(18, 0, -9), Vector3(26, 0, -11)]]]


func _raise_zombies(n: int, rng: RandomNumberGenerator) -> void:
	for i in mini(n, 6):
		var row: Array = ZEINA_ZOMBIES[i]
		var z := Zombie.new()
		z.who = row[0]
		z.target = hero
		z.seed_value = rng.randi()
		for p: Vector3 in row[1]:
			z.rounds.append(_ground(ksar_center + p))
		z._round = 1
		z.position = z.rounds[0] + Vector3.UP * 0.1
		z.rotation.y = AglsMovement.yaw_of(z.rounds[1] - z.rounds[0])
		add_child(z)
		zombies.append(z)
		cam.exclude.append(z.get_rid())


## What lies in the houses, drawn for this game (CityLoot), block by block as
## they rise.
func _stock(city: LastCity) -> void:
	loot = CityLoot.new()
	loot.name = "Loot"
	add_child(loot)
	for b: RuinBlock in city.blocks.values():
		loot.stock(b, game_seed)
	city.raised.connect(func(b: RuinBlock) -> void: loot.stock(b, game_seed))
	city.gone.connect(loot.clear)
	if city.stream:
		city.stream.who = hero
	if hero.looting:
		hero.looting.store = loot
	room_light = RoomLight.new()
	add_child(room_light)
	room_light.setup(city, env)
	room_light.who = hero
	Footfalls.city = city
	var air := TownAir.new()
	air.light = room_light
	add_child(air)
	RoomLight.wear(hero)
	for r in raiders + zombies:
		RoomLight.wear(r)
	loot.taken.connect(func(what: String, n: int) -> void: shud.announce("%s%s" % [what, "  +%d" % n if n > 1 else ""], Color(1.0, 0.95, 0.82), 1.6))


## What costs a phone more than it shows (PhoneSlim): the raiders' hair in the
## shadows, the shadows of the hotel's railings and blinds.
func _spare() -> void:
	for r in raiders:
		PhoneSlim.people(r)
	for m: MeshInstance3D in hero.model.find_children("*hair*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n in ["Steel", "Fabric", "Glazing", "Rail", "Light", "Window"]:
		var m := district.get_node_or_null(n) as GeometryInstance3D
		if m:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## On a phone a picture is shown between the steps of the beginning (the start's
## own screen lies over it), so that the system does not take it for hung.
func _breathe() -> void:
	if Phone.on:
		await get_tree().process_frame


func alive_zombies() -> int:
	var c := 0
	for z in zombies:
		if is_instance_valid(z) and not z.dead:
			c += 1
	return c


## Where the dead can go: the walkable mesh of the avenue and the forecourt.
func _walkable() -> void:
	var parked := []
	for c: Node3D in get_tree().get_nodes_in_group("vehicles"):
		var t := c.global_transform
		var corners := PackedVector3Array()
		for q in [Vector2(-2.6, -1.0), Vector2(2.6, -1.0), Vector2(2.6, 1.0), Vector2(-2.6, 1.0)]:
			corners.append(t * Vector3(q.x, 0, q.y))
		parked.append([corners])
	add_child(WalkMap.build(district, AABB(Vector3(-75, -6, -62), Vector3(150, 16, 96)), parked, district.city))


func _build_zeina() -> void:
	ground_mat = PbrMaterials.sand() if realistic else _sand_material()
	# the district carries its own terrain (DistrictTerrain, 1024 m)
	district = (load("res://game/shooter/tevragh_zeina.gd") as GDScript).new()
	district.name = "TevraghZeina"
	district.game_seed = game_seed
	district.ruined = not _args().has("old_district")
	add_child(district)
	district.call("build")
	if district.city and get_tree().current_scene == self:
		district.city.finish()                    # (played: no block rises while one walks)
	ksar_center = Vector3.ZERO


## Late afternoon in the dry season (the owner's sun, MAP.patch: 17 degrees
## up, over the avenue): Poly Haven's qwantani_late_afternoon sky (CC0) gives
## the light in the shadows, turned so that its sun is the level's; the haze
## is dust, thicker towards the ground.
const ZEINA_SKY := "res://game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr"
const ZEINA_SKY_SUN := 216.0        # where the picture's own sun is, degrees from -Z towards +X


func _zeina_light() -> void:
	sun.rotation_degrees = Vector3(-18, -129, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 3.1
	# (no size for the sun: Godot's contact-hardening shadows let it through the houses' walls)
	sun.light_angular_distance = 0.0
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.20
	sun.directional_shadow_split_3 = 0.45
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	AglsDetail.sun = sun
	var photo := ShaderMaterial.new()
	photo.shader = preload("res://game/shooter/look/sky_photo.gdshader")
	photo.set_shader_parameter("photo", load(ZEINA_SKY))
	env.sky.sky_material = photo
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	var to_sun := sun.global_basis.z
	env.sky_rotation = Vector3(0, deg_to_rad(ZEINA_SKY_SUN) - atan2(to_sun.x, -to_sun.z), 0)
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_exposure = 1.22
	env.fog_light_color = Color(0.80, 0.68, 0.53)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.22
	env.fog_aerial_perspective = 0.45
	env.fog_depth_begin = 18
	env.fog_depth_end = 620
	env.fog_depth_curve = 1.15
	env.fog_density = 0.90
	env.fog_sky_affect = 0.30
	env.volumetric_fog_density = 0.0016
	env.volumetric_fog_albedo = Color(1.0, 0.88, 0.74)
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_length = 150.0
	env.volumetric_fog_sky_affect = 0.0
	env.ssr_enabled = false


func _build_desert() -> void:
	terrain = JourneyTerrain.new()
	add_child(terrain)
	sand_mat = _sand_material()
	ground_mat = PbrMaterials.sand() if realistic else sand_mat
	_build_local_terrain()
	world = JourneyWorld.new()
	add_child(world)
	world.plan(terrain)
	_build_ksar()
	_far_dunes()
	if realistic:
		# the horizon ring too (last node _far_dunes added)
		(get_child(get_child_count() - 1) as MeshInstance3D).material_override = ground_mat


func _ground(p: Vector3) -> Vector3:
	if map == "zeina":
		return Vector3(p.x, district.height_at(p.x, p.z), p.z)
	return Vector3(p.x, terrain.height(p.x, p.z), p.z)


func alive_raiders() -> int:
	var c := 0
	for r in raiders:
		if is_instance_valid(r) and not r.dead:
			c += 1
	return c


## Sky3D (TokisanGames, MIT, addons/sky_3d): atmospheric-scattering sky,
## sun and moon at the real solar position over the Adrar, and its volumetric
## cumulus, in place of the painted sky, DayNight and PaintClouds. The
## journey's Environment (dust haze, volumetric fog, SSAO, SSIL) is kept; only
## its sky and sun are handed to Sky3D. Time frozen at `t` of the day.
func _sky3d(t: float) -> void:
	for c in get_children():
		if c is WorldEnvironment:
			remove_child(c)
			c.free()
	var shadow := sun
	var s := Sky3D.new()
	s.name = "Sky3D"
	add_child(s)
	env.sky = s.environment.sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.fog_light_color = Color(0.86, 0.74, 0.6)
	env.fog_sun_scatter = 0.3
	s.environment = env
	s.fog_enabled = false
	s.game_time_enabled = false
	s.editor_time_enabled = false
	s.tod.latitude = deg_to_rad(20.5)
	s.tod.longitude = deg_to_rad(-11.6)
	s.tod.utc = 0.0
	s.tod.month = 3
	s.tod.day = 15
	s.current_time = t * 24.0
	# Sahel dry-season sky: dusty (more turbidity and Mie haze), sparse cumulus
	s.sky.atm_turbidity = 0.008
	s.sky.atm_mie = 0.085
	s.sky.atm_horizon_light_tint = Color(0.95, 0.78, 0.6)
	s.sky.cumulus_coverage = 0.3
	s.sky.cirrus_coverage = 0.35
	s.camera_exposure = 0.8
	# hard desert sun over a soft sky fill
	s.sun_energy = 3.2
	env.ambient_light_sky_contribution = 0.55
	env.adjustment_saturation = 1.08
	sun = s.sun
	sun.shadow_enabled = true
	sun.shadow_blur = shadow.shadow_blur
	sun.light_angular_distance = shadow.light_angular_distance
	sun.directional_shadow_mode = shadow.directional_shadow_mode
	sun.directional_shadow_max_distance = shadow.directional_shadow_max_distance
	shadow.free()


## The ruins only: the abandoned ksar (houses, walls, dry well) and the
## fortress on its mesa behind it, from the journey's own builders.
func _build_ksar() -> void:
	var k0: Dictionary = terrain.layout["ksars"][0]
	ksar_center = Vector3(float(k0["center"][0]), float(k0["ground"]), float(k0["center"][1]))
	world.terrain = terrain
	world._rng.seed = 1979
	world._materials()
	if realistic:
		PbrMaterials.apply_to_world(world._mats)
	world._ksar_from(k0)
	world._citadel(Vector3(ksar_center.x, 0.0, ksar_center.z + 44.0))
	_build_camp()
	_build_climb()
	if realistic:
		PbrMaterials.apply_late(world._mats, world)
	world._commit()


## The raiders' camp on the open sand north of the ksar: broken mud-brick
## walls (chest-high, the cover lines) and stacks of crates, built with the
## journey's own mud-brick block so they match the ruins.
const CAMP_WALLS := [
	# dx, dz, length, height, yaw  (relative to the ksar centre; north is -z)
	[-2.0, -34.5, 4.2, 1.1, 0.0], [10.5, -34.0, 3.8, 1.12, 0.08], [-13.0, -33.0, 3.2, 1.2, -0.15],
	[4.0, -28.0, 3.4, 1.15, -0.05], [-9.0, -27.5, 3.0, 1.18, 0.1], [15.5, -28.5, 2.6, 1.6, 0.3],
	[-12.0, -22.5, 4.2, 1.15, 0.0], [-1.5, -22.3, 4.4, 1.2, 0.04], [9.5, -22.6, 4.2, 1.1, -0.06],
]
const CAMP_CRATES := [[17.0, -22.8], [18.1, -22.5], [17.5, -22.7, 1], [-6.5, -30.5], [-6.0, -31.4], [21.0, -27.0]]


func _build_camp() -> void:
	var c := ksar_center
	for w in CAMP_WALLS:
		var p := Vector3(c.x + w[0], 0.0, c.z + w[1])
		var g := terrain.height(p.x, p.z)
		world._mud_block(Vector3(p.x, g, p.z), Vector3(w[2], w[3], 0.8), w[4], g, Color(0.98, 0.94, 0.9), 0.22, "rock", 0.45, "mud", 0.0)
		# fallen bricks at its foot
		for k in 3:
			var o := Vector3(world._rng.randf_range(-1, 1) * w[2] * 0.5, 0, world._rng.randf_range(-1.2, 1.2))
			var q := p + Basis(Vector3.UP, w[4]) * o
			world._box("mud", Vector3(q.x, terrain.height(q.x, q.z) + 0.1, q.z), Vector3(0.45, 0.22, 0.3), world._rng.randf() * PI, Color(0.95, 0.9, 0.86))
	for cr in CAMP_CRATES:
		var p := Vector3(c.x + cr[0], 0.0, c.z + cr[1])
		var g := terrain.height(p.x, p.z)
		var up: float = 0.8 if cr.size() > 2 else 0.0
		world._box("wood", Vector3(p.x, g + 0.38 + up, p.z), Vector3(0.8, 0.8, 0.8), world._rng.randf_range(-0.3, 0.3), Color(0.5, 0.33, 0.18), "rock", g)


## Somewhere to climb, east of the start (clear of the camp and the fight):
## a 3 m mud wall (hang, shimmy, corners, climb up) and a 4.2 m watchtower with
## a stone ledge at 2.6 m (jump between ledges). The journey's own mud-plaster
## box: square, so the plaster's edge is the collision's edge the hands hold.
const CLIMB_WALL := [14.0, -46.0, 6.0, 3.0, 1.0]       # dx, dz, length, height, thickness
const CLIMB_TOWER := [22.0, -46.0, 2.5, 4.2, 2.6]      # dx, dz, side, height, ledge height


func _build_climb() -> void:
	var c := ksar_center
	var w := CLIMB_WALL
	var wp := Vector3(c.x + w[0], 0.0, c.z + w[1])
	var g := minf(terrain.height(wp.x - w[2] * 0.5, wp.z), terrain.height(wp.x + w[2] * 0.5, wp.z))
	climb_wall_top = g + w[3]
	world._box("mud", Vector3(wp.x, g + (w[3] - 0.4) * 0.5, wp.z), Vector3(w[2], w[3] + 0.4, w[4]), 0.0, Color(0.97, 0.93, 0.88), "rock", g - 0.4)
	var t := CLIMB_TOWER
	var tp := Vector3(c.x + t[0], 0.0, c.z + t[1])
	var tg := terrain.height(tp.x, tp.z - t[2] * 0.5)
	world._box("mud", Vector3(tp.x, tg + (t[3] - 0.4) * 0.5, tp.z), Vector3(t[2], t[3] + 0.4, t[2]), 0.0, Color(0.95, 0.9, 0.84), "rock", tg - 0.4)
	# the stone ledge: a flat lintel stone along the north face
	world._box("masonry", Vector3(tp.x, tg + t[4] - 0.05, tp.z - t[2] * 0.5 - 0.12), Vector3(t[2] - 0.3, 0.1, 0.24), 0.0, Color.WHITE, "rock")
	climb_tower_top = tg + t[3]
	_build_ledge_wall()


## A copy of the climbing wall in AGLS's demo map (owner's request
## 2026-12-19, for like-for-like comparison with the AGLS v1.7 video at
## 2:32-2:55): a tall flat wall covered in small rectangular holds sticking
## out of its face, climbed from the ground to the top. Holds: [x along the
## wall (m, from its centre), height above the ground (m), width (m)].
const LEDGE_WALL := [34.0, -46.0, 10.0, 8.0, 1.2]       # dx, dz, length, height, thickness
const LEDGE_HOLDS := [
	# the route (the climber faces -z, so his right is +x): up, across to his
	# right, up the right-hand holds to the top
	[-0.6, 2.0, 1.2], [-0.6, 3.0, 0.8], [1, 3.1, 0.8], [1, 4.0, 1.0],
	[1.1, 5.0, 0.9], [0.9, 5.9, 1.0], [1, 6.8, 1.0],
	# the rest of the face
	[3.2, 1.9, 1.0], [-3, 2.2, 0.9], [3.6, 3.0, 0.7], [-2.4, 3.2, 0.8],
	[-1.6, 4.1, 0.9], [3.4, 4.2, 0.8], [-3.6, 4.0, 0.7], [-0.9, 5.2, 0.8],
	[3.3, 5.1, 0.9], [-2.8, 5.0, 1.0], [-1.4, 6.1, 1.1], [3, 6.2, 0.8],
	[-3.4, 6.0, 0.7], [-0.6, 7.1, 0.9], [3.4, 7.0, 0.9], [-2.6, 7.1, 0.8],
]


func _build_ledge_wall() -> void:
	var c := ksar_center
	var w := LEDGE_WALL
	var wp := Vector3(c.x + w[0], 0.0, c.z + w[1])
	var g := minf(terrain.height(wp.x - w[2] * 0.5, wp.z), terrain.height(wp.x + w[2] * 0.5, wp.z))
	ledge_wall_base = g
	world._box("mud", Vector3(wp.x, g + (w[3] - 0.4) * 0.5, wp.z), Vector3(w[2], w[3] + 0.4, w[4]), 0.0, Color(0.78, 0.42, 0.3), "rock", g - 0.4)
	var face := wp.z + float(w[4]) * 0.5   # the south face, in the sun as the demo wall is lit
	for hd in LEDGE_HOLDS:
		# 20 cm proud of the face, 25 cm tall (as the demo wall's grey blocks): a
		# flat top the hands hold
		world._box("masonry", Vector3(wp.x + float(hd[0]), g + float(hd[1]) - 0.125, face + 0.1), Vector3(float(hd[2]), 0.25, 0.2), 0.0, Color(0.35, 0.36, 0.4), "rock")


## JourneyTerrain.build, limited to the arena: 1 m chunks near the ksar,
## 4 m chunks out to the haze, the heightmap collision whole (cheap).
func _build_local_terrain() -> void:
	var t := terrain
	var c := Vector3(-36, 0, 175)
	var root := Node3D.new()
	root.name = "Dunes"
	t.add_child(root)
	t.mesh_root = root
	var normals := t._normals()
	var chunks := int(ceil(float(t.n - 1) / JourneyTerrain.CHUNK))
	for cj in chunks:
		for ci in chunks:
			var i0 := ci * JourneyTerrain.CHUNK
			var j0 := cj * JourneyTerrain.CHUNK
			var centre := Vector3(-t.half + (i0 + JourneyTerrain.CHUNK * 0.5) * t.cell, 0, -t.half + (j0 + JourneyTerrain.CHUNK * 0.5) * t.cell)
			var d := Vector2(centre.x - c.x, centre.z - c.z).length()
			if d > 520.0:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = t._chunk_mesh(i0, j0, 1 if d < ARENA_R else 4, normals)
			mi.material_override = ground_mat
			root.add_child(mi)
	sand_mat.set_shader_parameter("terrain_span", 0.0)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_to_group("sand")
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = t.n
	hm.map_depth = t.n
	hm.map_data = t.heights
	shape.shape = hm
	shape.scale = Vector3(t.cell, 1.0, t.cell)
	body.add_child(shape)
	t.add_child(body)
	t.collision_body = body
	var img := Image.create_from_data(t.n, t.n, false, Image.FORMAT_RF, t.heights.to_byte_array())
	t.height_texture = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("terrain_height", t.height_texture)
	RenderingServer.global_shader_parameter_set("terrain_rect", Vector4(-t.half, -t.half, t.size, float(t.n)))


func _process(_delta: float) -> void:
	if cam == null:
		return
	if day_night:
		day_night.follow(cam.camera)
	if district and district.city:
		cam.tight = room_light.under if room_light else 0.0
		hero.wading = maxf(float(district.city.water) - hero.global_position.y, 0.0) if hero.is_on_floor() else 0.0
