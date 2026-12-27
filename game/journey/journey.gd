extends Node3D
## "North" — the Mauritanian Sahara journey demo (single player).
## A boy wakes at the foot of a dune with an oversized takouba; his village is
## somewhere to the north. Day: read the dunes, surf the slip faces, cross the
## empty ksar and the Adrar escarpment. Dusk: the jinn announce themselves.
## Night: survive, or reach the lantern of the oasis well and rest until dawn.
##
## Command-line (after --): time=<0..1> start time of day, spawn=<name>
## (start|ksar|escarpment|oasis), daylen=<seconds>, nojinn.

var player: Player
var camera_rig: CameraRig
var hud: TouchHud
var terrain: JourneyTerrain
var world: JourneyWorld
var day_night: DayNight
var director: JinnDirector
var oasis: Node3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var sand_mat: ShaderMaterial
var deform: SandDeform
var spray: SandSpray
var graphics: Graphics
var jinn_kills: int:
	get:
		return director.jinn_kills if director else 0

const BOUND := 520.0
const SPAWNS := {
	"start": Vector3(10, 0, 470),
	"ksar": Vector3(-30, 0, 215),
	"escarpment": Vector3(78, 0, 10),
	"north": Vector3(40, 0, -150),
	"oasis": Vector3(18, 0, -380),
}


func _ready() -> void:
	var args := _args()
	Vegetation.painterly = true
	_build_environment()
	terrain = JourneyTerrain.new()
	add_child(terrain)
	world = JourneyWorld.new()
	add_child(world)
	world.plan(terrain)
	sand_mat = _sand_material()
	terrain.build(sand_mat)
	world.build(terrain)
	_far_dunes()
	_spawn_crawlers()
	# the original oasis (pond, palms, acacias, grass, reeds, rocks) with the
	# painterly textures and the turquoise water
	var o := Oasis.new()
	o.name = "Oasis"
	o.reflections = false          # SSR mirrors the water instead
	o.procedural_palms = true      # owner: the original palms, swaying in the wind
	o.position = world.oasis_center
	add_child(o)
	oasis = o
	_painterly_oasis(o)
	var flare := LensFlare.new()
	flare.sun = sun
	add_child(flare)

	day_night = DayNight.new()
	add_child(day_night)
	day_night.day_seconds = float(args.get("daylen", "900"))
	day_night.time = float(args.get("time", "0.30"))
	day_night.setup(sun, env, sky_mat)
	# owner's environment paintings: palette-knife cumulus over the horizon
	var clouds := PaintClouds.new()
	clouds.sun = sun
	clouds.sky = sky_mat
	add_child(clouds)

	player = Player.new()
	player.journey_mode = true
	player.species_id = "boy"
	var sp: Vector3 = SPAWNS.get(args.get("spawn", "start"), SPAWNS["start"])
	player.position = Vector3(sp.x, terrain.height(sp.x, sp.z), sp.z)     # (he stands there; from any height he would be dropped on to it)
	player.rotation.y = 0.0   # facing north (-Z)
	add_child(player)
	player.hover_ground = terrain     # the takouba hovers over this sand

	deform = SandDeform.new()
	add_child(deform)
	deform.setup(terrain, player, sand_mat)
	spray = SandSpray.new()
	spray.player = player
	add_child(spray)

	camera_rig = CameraRig.new()
	camera_rig.follow = player
	add_child(camera_rig)
	camera_rig.camera.far = 2600.0
	player.camera_rig = camera_rig
	Juice.camera = camera_rig

	# what only appears in the middle of the game is made ready now
	Rehearsal.run(self)

	# what the setting Graphics means here, and a resolution that keeps the pace
	graphics = Graphics.new()
	graphics.setup(env, sun, camera_rig.camera)
	graphics.watch(oasis, AABB(Vector3(-7, -1, -7), Vector3(14, 2, 14)))
	add_child(graphics)

	hud = TouchHud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	player.announced.connect(hud.announce)
	player.read_sky.connect(_on_read_sky)

	for w in world.wells:
		w.day_night = day_night
		w.used.connect(func(_w: Well, rested: bool) -> void:
			hud.announce("You rest until dawn" if rested else "Fresh water. The well will remember you.", Color(0.75, 0.9, 1.0)))

	director = JinnDirector.new()
	director.player = player
	director.day_night = day_night
	director.terrain = terrain
	director.safe_zones = world.safe_zones
	director.enabled = not args.has("nojinn")
	add_child(director)
	day_night.phase_changed.connect(func(night: bool) -> void:
		if night:
			hud.announce("Night falls. Something moves on the dunes.", Color(0.7, 0.65, 0.95))
		else:
			hud.announce("Dawn.", Color(1.0, 0.85, 0.6)))
	_opening.call_deferred()


## Swap the oasis's pixel-art surfaces for the journey look: turquoise water
## (water_smooth) and painted, smooth-filtered triplanar ground and rocks.
func _painterly_oasis(o: Node) -> void:
	for mi in o.find_children("*", "MeshInstance3D", true, false):
		var m = (mi as MeshInstance3D).material_override
		if not (m is ShaderMaterial) or (m as ShaderMaterial).shader == null:
			continue
		var path := (m as ShaderMaterial).shader.resource_path
		if path.ends_with("pixel_water.gdshader"):
			continue    # owner: keep the original water (ripples where things move in it)
		elif path.ends_with("pixel_world.gdshader"):
			var tex: Texture2D = (m as ShaderMaterial).get_shader_parameter("tex")
			var tint: Color = (m as ShaderMaterial).get_shader_parameter("tint")
			var sm := StandardMaterial3D.new()
			if tex:
				sm.albedo_texture = load(Vegetation.tex_path(tex.resource_path))
			sm.albedo_color = tint if tint != Color(0, 0, 0, 0) else Color.WHITE
			sm.uv1_triplanar = true
			sm.uv1_world_triplanar = true
			sm.uv1_scale = Vector3.ONE * 0.25
			sm.roughness = 1.0
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			(mi as MeshInstance3D).material_override = sm


func _opening() -> void:
	await get_tree().create_timer(1.2).timeout
	if is_inside_tree():
		hud.announce("North. The village is to the north.", Color(1.0, 0.9, 0.7))


func _args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		d[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return d


func _process(_delta: float) -> void:
	if player == null:
		return
	day_night.follow(camera_rig.camera)
	# soft world boundary: the desert goes on, the demo doesn't
	var p := player.global_position
	var flat := Vector2(p.x, p.z)
	if flat.length() > BOUND or absf(p.x) > BOUND or absf(p.z) > BOUND:
		var back := Vector3(-p.x, 0, -p.z).normalized()
		player.global_position += back * 0.25
		if Engine.get_process_frames() % 120 == 0:
			hud.announce("The sand here is too deep. Turn back.", Color(1, 0.8, 0.6))
	# the haze thickens slightly at night
	env.fog_depth_end = lerpf(520.0, 300.0, day_night.night_amount())


func _sand_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/world/sand_dunes.gdshader")
	m.set_shader_parameter("sand_color", Color("DC967A"))
	m.set_shader_parameter("shadow_color", Color("C58474"))
	# the driving game's sand light (owner: bring back the glitter and sheen):
	# full grain glitter and mica glints, the sun's sheen across the faces
	m.set_shader_parameter("glitter_strength", 6.0)
	m.set_shader_parameter("ocean_strength", 0.35)
	m.set_shader_parameter("ripple_strength", 0.06)
	return m


## A low ring of dunes beyond the playable square so the horizon is sand.
func _far_dunes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 14
	var segs := 96
	var r0 := terrain.size * 0.5 * 1.38
	var r1 := 2200.0
	var pts := []
	for i in rings + 1:
		var t := float(i) / rings
		var r := lerpf(r0 * 0.7, r1, t * t)
		var row := []
		for k in segs:
			var a := TAU * k / segs
			var x := cos(a) * r
			var z := sin(a) * r
			var h := terrain.dunes(x * 0.8, z * 0.8) * lerpf(1.0, 1.8, t) - 3.0 + z * float(terrain.layout.get("tilt", 0.024)) * 0.4
			row.append(Vector3(x, h, z))
		pts.append(row)
	for i in rings:
		for k in segs:
			var k2 := (k + 1) % segs
			var a: Vector3 = pts[i][k]
			var b: Vector3 = pts[i][k2]
			var c: Vector3 = pts[i + 1][k]
			var d: Vector3 = pts[i + 1][k2]
			for v in [a, c, b, b, c, d]:
				st.set_uv(Vector2(v.x, v.z) / 8.0)
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	# (no grain, ripple or track of it is ever seen from the playable square: the far sand's program does)
	var m := sand_mat.duplicate() as ShaderMaterial
	m.shader = load("res://game/world/sand_dunes_far.gdshader")
	m.set_shader_parameter("terrain_span", 0.0)
	m.set_shader_parameter("glitter_strength", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_environment() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_blur = 0.45
	sun.light_angular_distance = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 22.0
	sky_mat.sun_curve = 0.06
	var sky := Sky.new()
	sky.sky_material = sky_mat
	# the sun and the colours move all day long, so the sky's reflection is made
	# anew for every picture: it is a soft gradient, 64 points a side hold it
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	# distant dust haze ("smog"): the foreground stays clear, the haze builds
	# with distance and swallows the horizon in warm dust; a low layer pools
	# in the dune troughs; it glows toward the sun
	env.fog_depth_begin = 25.0
	env.fog_depth_end = 420.0
	env.fog_depth_curve = 1.9
	env.fog_density = 0.94
	env.fog_sun_scatter = 0.55
	env.fog_aerial_perspective = 0.65
	env.fog_sky_affect = 0.62
	env.fog_height = -8.0
	env.fog_height_density = 0.01
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.05
	env.glow_intensity = 0.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.9
	env.adjustment_contrast = 0.97
	# Forward+ atmosphere: a thin warm haze that scatters the low sun (shafts
	# at dusk), soft contact shadows, filmic glow
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0026
	env.volumetric_fog_albedo = Color(1.0, 0.86, 0.72)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 260.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_sky_affect = 0.15
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssil_enabled = true
	env.ssil_intensity = 0.6
	# the turquoise oasis water mirrors palms and sky
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	Graphics.smooth(get_viewport())
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA


## The boy reads the sun or the stars; the wind turns and carries him toward
## the nearest working well he is not standing at (Guiding Wind).
func _on_read_sky() -> void:
	var best: Node3D = null
	var bd := INF
	for w in world.wells:
		if not w.working:
			continue
		var d := Vector2(w.global_position.x - player.global_position.x, w.global_position.z - player.global_position.z).length()
		if d > 12.0 and d < bd:
			bd = d
			best = w
	if best == null:
		return
	Wind.guide_to(best.global_position, 25.0)
	hud.announce("The wind turns toward water", Color(0.85, 0.92, 1.0))


## Spider-like ink jinn haunt the ABANDONED ksars (dry well): a few per
## village, idling in the ruins until the boy comes near.
var crawlers: Array[Node3D] = []
func _spawn_crawlers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6061
	for k in terrain.layout["ksars"]:
		if String(k["well"]) != "dry":
			continue
		var c := Vector3(float(k["center"][0]), 0, float(k["center"][1]))
		for i in 4:
			var a := rng.randf() * TAU
			var at := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(4.0, 12.0)
			at.y = terrain.height(at.x, at.z) + 0.4
			var cr := InkCrawler.new()
			cr.position = at
			add_child(cr)
			crawlers.append(cr)

