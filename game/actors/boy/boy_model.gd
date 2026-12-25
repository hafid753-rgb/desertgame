class_name BoyModel
extends Node3D
## The journey protagonist: a young Mauritanian boy (tools/blender/build_boy2.py)
## on a full humanoid skeleton retargeted to Godot's SkeletonProfileHumanoid,
## animated with the 85-clip melee/traversal library from Cat's Godot 4
## Souls-Like Template (Unlicense/CC0, game/art/third_party/souls_like).
## Same contract as CreatureModel (player.gd calls build(), animate(),
## set_armed(), emote(), flash(), puff()).
##
## Sword (oversized takouba): on the back when calm, two-handed in fights
## (heavy two-handed clip set), flat under the feet while sword-surfing.
## Combat reads: hit frames measured from the clips (peak hand speed), a blade
## trail during the active frames, guard / parry / blocked reactions.
## On foot he runs, leaps and stops as recorded people do (MOVES_PATH), the
## takouba trailing low; near a foe it comes up on guard (on_guard).
## On the sword he rides as a skater rides (BoyRide): the poses are recorded,
## how deep, how far over and where he looks comes from the board's motion.

const BOY_PATH := "res://game/art/boy/boy2.glb"
const FACE_SHADER := preload("res://game/shaders/toon_face.gdshader")
const FACE_PAINT := preload("res://game/art/boy/face_paint.png")
const DUST_SHADER := preload("res://game/shaders/dust_puff.gdshader")
const LIB_PATH := "res://game/art/third_party/souls_like/melee_lib.res"
## His own moves: motion capture (CMU) laid on his skeleton by tools/moves:
## the runs with the sword trailing, the guard, the leap and its landing, the
## stop, on to the sword and off it, and the skater's poses BoyRide blends.
const MOVES_PATH := "res://game/art/boy/moves.res"
## The takouba built from the museum record (tools/blender/build_takouba.py):
## the sword and its scabbard (the old KayKit two-hander stays in third_party)
const SWORD_PATH := "res://game/art/boy/takouba2.glb"
const LOOPS: Array[String] = ["LightIdle", "HeavyIdle", "LightWalking", "HeavyWalking", "LightRunning",
	"HeavyRunning", "Sprint", "Guarding", "LightFalling", "HeavyFalling", "InjuredIdle", "Ladder_Climbing02",
	"HeavyStrafeL", "HeavyStrafeR"]
## The light chain is Quaternius' Universal Animation Library 2 sword set
## (CC0; game/art/third_party/ual2): cut A, cut B and the dash cut as the
## finisher (cut C sweeps 43 deg to his right; the dash lands square ahead),
## played two-handed
## through BoyOffHand. The charged blow keeps the souls-like two-handed
## release, which follows its own charge clip.
## Cut_A and Cut_B are the two cuts with their own recorded way back into the
## guard put behind them (`_join`); the dash and the release have theirs.
const ATTACK_CLIPS: Array[String] = ["ual2/Cut_A", "ual2/Cut_B", "ual2/Sword_Dash_RM"]
## Each blow in its recording (s): the cut begins, passes the enemy, ends; the
## way back into the guard begins; how much of the recording the live window
## showed when the damage was balanced (`blow_tempo`); he is back in the guard.
## Read off the tip's speed at 240 pictures a second; tests/blade_test checks
## that they still fit the clips.
const BLOWS := {
	"ual2/Cut_A": [0.196, 0.239, 0.312, 0.58, 0.0347, 1.00],
	"ual2/Cut_B": [0.200, 0.250, 0.312, 0.86, 0.0427, 1.43],
	"ual2/Sword_Dash_RM": [0.267, 0.310, 0.379, 1.03, 0.1253, 1.42],
	"HeavyRelease": [0.408, 0.473, 0.512, 1.00, 0.1253, 1.48, 0.52]}
## The way of the cut in each: how long the tip's is (m), the first moment of the
## recording that is shown, then its moments at equal shares of that way, from
## the top of the wind-up to where the sword comes to rest (BoyBlow.thrown; read
## off at 240 pictures a second as well). The way is counted by whichever is
## the hardest pressed, the blade (30 degrees a tick), his shoulders (20) or his
## hips (17), so none of them snaps round while the others wait. The spinning cut's recording begins
## with 130 degrees of turning round in .12 s: the way there is left to
## BoyInertia, which has the whole wind-up for it. So is the first picture of the
## first cut (his hips are thrown 10 cm ahead in it).
const BLOW_WAYS := {
	"ual2/Cut_A": [7.5, 0.0333, 0.1542, 0.1763, 0.1881, 0.1975, 0.2055, 0.2128, 0.2195, 0.2260, 0.2324, 0.2388, 0.2454, 0.2522, 0.2596, 0.2678, 0.2777, 0.2899, 0.3083],
	"ual2/Cut_B": [10.1, 0.0, 0.1708, 0.1852, 0.1978, 0.2076, 0.2157, 0.2229, 0.2297, 0.2361, 0.2423, 0.2484, 0.2545, 0.2610, 0.2681, 0.2763, 0.2863, 0.2998, 0.3333],
	"ual2/Sword_Dash_RM": [10.4, 0.125, 0.2333, 0.2464, 0.2581, 0.2689, 0.2781, 0.2862, 0.2937, 0.3008, 0.3075, 0.3140, 0.3205, 0.3273, 0.3345, 0.3428, 0.3526, 0.3657, 0.4000],
	"HeavyRelease": [4.8, 0.0, 0.3875, 0.4030, 0.4145, 0.4238, 0.4313, 0.4377, 0.4433, 0.4485, 0.4535, 0.4585, 0.4637, 0.4690, 0.4746, 0.4807, 0.4873, 0.4954, 0.5083]}
## Their wind-ups: the moments of the recording at equal shares of the way his
## body goes in it (BoyBlow.risen; whichever goes furthest, his head, his hips or
## one of his shoulders; read off at 960 pictures a second).
const BLOW_RISES := {
	"ual2/Cut_A": [0.0333, 0.0469, 0.0612, 0.0743, 0.0868, 0.0998, 0.1143, 0.1314, 0.1542],
	"ual2/Cut_B": [0.0, 0.0345, 0.0529, 0.0744, 0.0985, 0.1241, 0.1443, 0.1597, 0.1708],
	"ual2/Sword_Dash_RM": [0.125, 0.1325, 0.1460, 0.1662, 0.2023, 0.2128, 0.2206, 0.2273, 0.2333]}
## ... and their ways back into the guard, by the way his body and his feet go
## (read off at 480 pictures a second; slower than 1.35 m/s counts as 1.35, or the
## recording would race through where he hardly moves).
const BLOW_HOMES := {
	"ual2/Cut_A": [0.5800, 0.6239, 0.6501, 0.6731, 0.6947, 0.7159, 0.7370, 0.7589, 0.7832, 0.8127, 0.8659, 0.9329, 1.0000],
	"ual2/Cut_B": [0.8600, 0.9187, 0.9580, 0.9916, 1.0233, 1.0548, 1.0877, 1.1233, 1.1637, 1.2209, 1.2906, 1.3603, 1.4300],
	"ual2/Sword_Dash_RM": [1.0300, 1.0907, 1.1280, 1.1468, 1.1627, 1.1823, 1.2046, 1.2382, 1.2761, 1.3124, 1.3457, 1.3770, 1.4200],
	"HeavyRelease": [1.0000, 1.0405, 1.0700, 1.0953, 1.1199, 1.1454, 1.1737, 1.2096, 1.2509, 1.3014, 1.3609, 1.4205, 1.4800]}
const HEAVY_CLIP := "HeavyRelease"
## A blow that lands on his guard: UAL2's block meets it and turns it aside
## (holding the guard keeps the souls-like stance, which sits close to the
## armed run: entering the block clip from a run carried a ~107 deg offset
## and jumped the forearm 23-26 deg a frame).
const BLOCKED_CLIP := "moves/Blocked"
## The roll fills the journey dodge (Player.JOURNEY_ROLL_TIME).
const ROLL_TIME := 1.0
## How long he ducks when the button goes down, before the blade comes up
## (Player.TAP_MAX: a shorter press is a roll).
const DUCK_TIME := 0.12
const UAL2_PATH := "res://game/art/third_party/ual2/UAL2_Standard.glb"
const CHARGE_CLIP := "HeavyCharge"
## Diagonal across the back, hilt over the right shoulder (model space).
const BACK_ANGLE := 0.72
const BACK_GRIP := Vector3(0.16, 1.27, 0.162)
const BACK_TILT := 0.085               # its lower end farther out: it lies ON the robe (that hangs 4 cm farther back at the waist than at the shoulder), not in it
var BACK_SWORD := Transform3D.IDENTITY
## In the right hand: the mount FITTED to the heavy clips' own swings. The
## clips came with a weapon mounted differently from the template's sword,
## so neither the thumb-side nor the little-finger grip made the blade
## follow the arc: the arms swept sideways while the blade stood up like a
## pole. Fitted over the fast frames (hand speed > 50 % of peak) of Heavy1,
## Heavy2, HeavySpin and HeavyRelease (38 frames):
##  * direction: the blade in the swing plane (span of shoulder->hand and the
##    hand's velocity) and near the arm's line, as a cut extends the arms:
##    out of plane 74.9 -> 7.5 deg, against the arm line 88.6 -> 31.7 deg
##  * roll about the blade: the edge leads along the direction of travel
##    (hasuji, the test-cutter's rule: no twist between blade and path):
##    edge-lead error 55.3 -> 11.7 deg
## Grip point unchanged: the fist's centre on the sword's grip.
const HAND_SWORD_Q := Quaternion(0.423523, 0.904531, 0.014315, -0.047404)
var HAND_SWORD := Transform3D(Basis(HAND_SWORD_Q.normalized()), Vector3(0.0, 0.085, 0.025))
const STANCE := 0.21
## Grip position when the takouba is the board: the blade (guard 0.3 m,
## tip 1.3 m from the grip) is centred under the rider.
const BOARD_AT := Vector3(0, 0.035, 0.8)
## IK ankle targets: the foot's middle (not the ankle) over the blade's
## centreline (toes point +X in the sideways stance, the foot's centre is
## ~7 cm toe-ward of the ankle), the sandal sole on the blade's top face
## (blade top ~0.05, sole 1.6 cm, ankle 8.7 cm above the sole).
const FOOT_X := -0.07
const FOOT_Y := 0.155
## The rig's floor while he rides: his soles on the blade's top face.
const RIDE_FLOOR := FOOT_Y - BoyFootPlant.ANKLE_H
const HAWLI := Color(0.15, 0.23, 0.53)   # matches the fitted wrap (#263A86)
const HAWLI_TRIM := Color(0.29, 0.36, 0.63)
const STRIDE := 0.62


var rig: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var anim_name := ""
var sword: Node3D
var scabbard: Node3D
var hang: BoyScabbard                  # how it hangs and swings
## The sword is his to use (drawn, or on its way into his hand).
var armed := false
## The sword is in his hand; else it hangs on his back.
var in_hand := false
var enchanted := false
var garment = null
var hand_r: Node3D
var hand_l: Node3D
var scarf: HawliScarf
var surfing := false
var surf_crouch := 0.3
var surf_lean := 0.0
var surf_brake := 0.0
## World attitude of the board (SwordSurf.board) while hovering: the blade
## lies on the slope and flies by physics; the feet stay on it.
var board_world := Basis.IDENTITY
var has_board := false

var _sword_back: BoneAttachment3D
var blade: BladeTracker
var swing: SwingWeight
var inertia: BoyInertia
var weight: BoyWeight
## Where he looks (the threat, something worth a glance); INF = ahead.
var look_target := Vector3.INF
## Inertialized clip changes (BoyInertia); off = the AnimationPlayer's crossfade.
var use_inertia := true
var _sword_hand: BoneAttachment3D
var _anim_state := ""
var _since := INF                    # how long he is in it (s), if the player says so
var _hit_flip := false
const REELS_ON := 0.6                    # (rad)
const STRUCK_IN := 0.05                   # (a blow does not wait for him)
## ... but out of a lunge, his hips this much lower than where the blow takes
## him (m), he comes up only while it throws him. (He was upright in a tenth of
## a second, as if the fire had pulled him to his feet.)
const STRUCK_LOW := 0.12
const STRUCK_UP := 0.17
var _land_t := 0.0
var _land_clip := "LandSoft"
var _react_t := 0.0
var _react_clip := ""
var _react_held := 0.0
var _emote_t := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE
var _mats: Array[ShaderMaterial] = []
var _dust: Array[CPUParticles3D] = []
var _dust_i := 0
var _print_from := Vector3.INF
var _print_right := false
var _ik: BoyLimbIK
var foot_keep: BoyFootKeep
var orient: BoyOrientWarp
## Play this clip ("library/name") instead of the state's own (reels and
## cutscenes); the state still drives the body layers.
var clip_override := ""
var clip_speed_scale := 1.0
var _foot_l: Node3D
var _foot_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var ride: BoyRide
var sword_path: BoySwordPath
## The takouba hangs on nobody's hand: thrown ahead of him, under his feet, on
## its way back up. It is then a child of the model itself.
var loose := false
var _plant: BoyFootPlant
## Foot planting on uneven ground (BoyFootPlant); off = the clip as authored.
var foot_plant := true
var _last_yaw := 0.0
var _turn := 0.0
# --- rider dynamics (sword surf) ---------------------------------------------
# The body is driven by the board's measured acceleration, not by keyframes:
#  * fore-aft: an inverted pendulum on the board. The rider wants to lean
#    INTO acceleration (theta* = atan(a_fwd / g_eff)) so the board does not
#    shoot out from under him, but he reacts ~0.12 s late, and the inertial
#    pseudo-force (-a_fwd / L) throws the trunk back first. Kick the thrust
#    on: shoulders snap back, then he pitches forward over the front foot.
#  * bank: lean so gravity + centripetal pass through the feet,
#    phi* = atan(a_lat / g_eff); a 2nd-order spring gives the small overshoot
#    on turn entry and the settle on exit.
#  * crouch: knees as a spring-damper on the measured load (g's). Landings
#    and compressions over crests bounce through the legs.
#  * arms: respond to the balance ERROR (where the trunk wants to be minus
#    where it is), so they only fly out when he is actually caught out.
# g_eff = g * load, load = (a_y + g) / g; in the air (load ~ 0) he tucks.
const RIDER_G := 9.8
const RIDER_L := 0.95          # hips-to-chest pendulum length (m)
const FA_W := 7.5              # fore-aft spring (rad/s)
const FA_Z := 0.55
const FA_REACT := 0.12         # reaction delay (s)
const BANK_W := 9.0
const BANK_Z := 0.6
const KNEE_W := 13.0
const KNEE_Z := 0.42
## Stylised inertia: the trunk snap on a thrust kick is exaggerated (BotW
## proportions read small at gameplay distance).
const FA_PASSIVE := 4.0
var _v_prev := Vector3.INF
var _acc := Vector3.ZERO
var _fa := 0.0
var _fa_v := 0.0
var _fa_goal := 0.0
var _afwd_lp := 0.0
var _bank := 0.0
var _bank_v := 0.0
var _knee := 0.3
var _knee_v := 0.0
var rider_debug := {}
var _last_stats := {}
# blade trail
var _trail: PathSheet
var _trail_on := false
var _t := 0.0
var _duck_t := 0.0
var _fall_v := 0.0


func has_rig() -> bool:
	return rig != null


func build(_data: Dictionary = {}) -> void:
	rig = (load(BOY_PATH) as PackedScene).instantiate()
	add_child(rig)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	anim = AnimationPlayer.new()
	rig.add_child(anim)
	anim.root_node = anim.get_path_to(rig)
	var lib: AnimationLibrary = _clean_library()
	anim.add_animation_library("", lib)
	anim.add_animation_library("ual2", _ual2_library())
	anim.add_animation_library("moves", _moves_library())
	# UAL2 clips carry a Root track: its travel is extracted, not posed (the
	# controller moves the body; reels read get_root_motion_position)
	anim.root_motion_track = NodePath("%GeneralSkeleton:Root")
	for n in LOOPS:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.playback_default_blend_time = 0.15
	_apply_materials()
	hand_r = _attach("RightHand")
	hand_l = _attach("LeftHand")
	_build_sword()
	_build_scarf()
	_build_dust()
	_build_trail()
	_build_surf_ik()
	# the blade's real path for hit detection (BladeTracker, last modifier)
	blade = BladeTracker.new()
	skel.add_child(blade)
	blade.calibrate(sword)
	# the blade's weight on the body (before the leg IK and the tracker)
	swing = SwingWeight.new()
	swing.tracker = blade
	skel.add_child(swing)
	skel.move_child(swing, 0)
	# clip changes carry their momentum (inertialization, first modifier)
	inertia = BoyInertia.new()
	skel.add_child(inertia)
	skel.move_child(inertia, 0)
	# directional locomotion: the legs take the residual angle (before the
	# inertialization, which then smooths the clip switches with it)
	orient = BoyOrientWarp.new()
	orient.model = self
	skel.add_child(orient)
	skel.move_child(orient, 0)
	# the ride's pose stands in for the clip's, before the inertialization
	ride = BoyRide.new()
	ride.model = self
	ride.feet = [_foot_l, _foot_r]
	ride.take(anim, skel)
	skel.add_child(ride)
	skel.move_child(ride, 1)
	ride.active = false
	# after the legs: the blade's way round him
	sword_path = BoySwordPath.new()
	sword_path.model = self
	sword_path.inertia = inertia
	sword_path.hand_mount = HAND_SWORD
	skel.add_child(sword_path)
	_build_off_hand()
	# the scabbard swings from the pose the picture shows
	if scabbard:
		hang = BoyScabbard.new()
		skel.add_child(hang)
		hang.setup(scabbard, BACK_SWORD)
		hang.robe = skel.get_node_or_null("Clothes") as MeshInstance3D
		if not in_hand and not loose:
			hang.blade = sword
			sword.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# the blade tracker samples the FINAL pose: keep it last
	skel.move_child(blade, -1)
	skel.skeleton_updated.connect(_after_pose)
	# what the sword shows while it carries him is made now and waits hidden:
	# made when he first leapt on to it, it held up that very picture
	_build_streak()
	_build_glow()
	_mark_boy_layer()
	_play("LightIdle", 0.0)


static var _lib_clean: AnimationLibrary = null


## The retargeted clips carry 2-3 % non-uniform scale tracks on the limbs (a
## retargeting artifact, not acting). The leg IK solves with the bones' rest
## lengths, so a scaled thigh made it bend the knee for the wrong lengths and
## stop the planted foot ~2 cm short of the sand. Scale tracks are dropped
## once (shared by every boy): bones keep their real lengths.
static var _lib_ual2: AnimationLibrary = null


## Universal Animation Library 2, retargeted to the humanoid profile on import
## (UAL2_Standard.glb.import), loops as imported, scale tracks dropped as for
## the souls-like set. Built once, shared by every boy.
static func _ual2_library() -> AnimationLibrary:
	if _lib_ual2 == null:
		_lib_ual2 = AnimationLibrary.new()
		var src := (load(UAL2_PATH) as PackedScene).instantiate()
		var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for n in ap.get_animation_list():
			var a := ap.get_animation(n).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
			_lib_ual2.add_animation(n, a)
		var sk := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var bones := {}                              # (where each bone of his back sits on the one before it)
		for n in BACK:
			bones[n] = sk.get_bone_rest(sk.find_bone(n)).origin
		src.free()
		_lib_ual2.add_animation("Cut_A", _join(_lib_ual2.get_animation("Sword_Regular_A"), _lib_ual2.get_animation("Sword_Regular_A_Rec")))
		_lib_ual2.add_animation("Cut_B", _join(_lib_ual2.get_animation("Sword_Regular_B"), _lib_ual2.get_animation("Sword_Regular_B_Rec")))
		for n in ATTACK_CLIPS:
			_calm(_lib_ual2.get_animation(n.get_file()), n, bones)
			_round_cut(_lib_ual2.get_animation(n.get_file()), n)
	return _lib_ual2


## One recording after the other (the second begins in the pose the first ends
## in).
static func _join(a: Animation, b: Animation) -> Animation:
	var j := a.duplicate(true) as Animation
	j.length = a.length + b.length
	j.loop_mode = Animation.LOOP_NONE
	for t in b.get_track_count():
		var at := j.find_track(b.track_get_path(t), b.track_get_type(t))
		if at < 0:
			continue
		for k in b.track_get_key_count(t):
			var when := b.track_get_key_time(t, k)
			if when > 1e-4:
				j.track_insert_key(at, a.length + when, b.track_get_key_value(t, k))
	return j


## The cuts are drawn by hand, and before each of them he folds up sideways, by 42
## to 53 degrees within .15 s: his head went down at 5 m/s, more than twice as
## fast as in the blow itself. What he leans out beyond LEANS.x (degrees) before
## the cut comes only by the share LEANS.y; with the blow it all comes back.
const LEANS := Vector2(14.0, 0.4)
const BACK: Array[String] = ["Spine", "Chest", "UpperChest", "Neck"]


## `bones`: where each of BACK sits on the one before it. (The recording has no
## track for the lowest of them: the two above it straighten him.)
static func _calm(a: Animation, clip: String, bones: Dictionary) -> void:
	var top: float = BLOW_WAYS[clip][2]
	var hit: float = BLOWS[clip][1]
	var tracks := {}
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			tracks[String(a.track_get_path(t)).get_slice(":", 1)] = t
	var step := 1.0 / 120.0
	var n := int(hit / step)
	var made := {"Chest": [], "UpperChest": []}
	for i in n + 1:
		var x := i * step
		var hips := a.rotation_track_interpolate(tracks["Hips"], x).normalized()
		var chest := hips * a.rotation_track_interpolate(tracks["Chest"], x).normalized()
		var upper := chest * a.rotation_track_interpolate(tracks["UpperChest"], x).normalized()
		var foot := hips * ((bones["Spine"] as Vector3) + (bones["Chest"] as Vector3))
		var one := chest * (bones["UpperChest"] as Vector3)
		var two := upper * (bones["Neck"] as Vector3)
		var at := foot + one + two
		var lean := at.angle_to(Vector3.UP)
		var out := maxf(lean - deg_to_rad(LEANS.x), 0.0) * (1.0 - LEANS.y) * (1.0 - smoothstep(top, hit, x))
		var axis := at.cross(Vector3.UP).normalized()
		var by := out
		for k in 6:
			if out < 1e-4:
				break
			var now := foot + Quaternion(axis, by * 0.6) * one + Quaternion(axis, by) * two
			by += now.angle_to(Vector3.UP) - (lean - out)
		if out >= 1e-4:
			chest = Quaternion(axis, by * 0.6) * chest
			upper = Quaternion(axis, by) * upper
		(made["Chest"] as Array).append((hips.inverse() * chest).normalized())
		(made["UpperChest"] as Array).append((chest.inverse() * upper).normalized())
	for k: String in made:
		var t: int = tracks[k]
		for i in range(a.track_get_key_count(t) - 1, -1, -1):
			if a.track_get_key_time(t, i) < n * step + 1e-4:
				a.track_remove_key(t, i)
		for i in n + 1:
			a.rotation_track_insert_key(t, i * step, made[k][i])


static func _clean_library() -> AnimationLibrary:
	if _lib_clean == null:
		_lib_clean = (load(LIB_PATH) as AnimationLibrary).duplicate(true)
		for n in _lib_clean.get_animation_list():
			var a := _lib_clean.get_animation(n)
			for t in range(a.get_track_count() - 1, -1, -1):
				if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
				elif a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
					_drop_lone_keys(a, t)
		_round_cut(_lib_clean.get_animation(HEAVY_CLIP), HEAVY_CLIP)
		for n in HARD_CLIPS:
			_soften(_lib_clean.get_animation(n), 0.0, INF, ROUND_ALL)
	return _lib_clean


static var _lib_moves: AnimationLibrary = null


## The moves made from recorded people. In one of them, throwing the sword under
## his feet, the right hand was still flung round between two pictures.
static func _moves_library() -> AnimationLibrary:
	if _lib_moves == null:
		_lib_moves = (load(MOVES_PATH) as AnimationLibrary).duplicate(true)
		_soften(_lib_moves.get_animation("Mount"), 0.0, 0.3, ROUND_ALL)
	return _lib_moves


## The recordings have thirty pictures a second and go straight from one to the
## next. In a cut the blade turns by 110 degrees between two of them: however
## slowly it was played, it was off at full speed from one step of the game to
## the next (its tip from 9 to 29 m/s). So in the cut they are rounded: every
## moment is the mean of what lies about it (a bell curve, ROUND s wide), and
## the blade gathers speed and runs out.
const ROUND := 0.012


static func _round_cut(a: Animation, clip: String) -> void:
	var way: Array = BLOW_WAYS[clip]
	_soften(a, way[2] - 0.12, way[-1] + 0.12, ROUND)


## The same for the moves of the old set that stop and start as hard: a hand
## changed its way by 17 to 36 cm from one step to the next (in the ones made
## from recorded people by less than 5).
const HARD_CLIPS: Array[String] = ["Roll", "GuardParry", "Parried", "Hurt1", "Hurt2", "Jump", "LandSoft", "LandHard"]
const ROUND_ALL := 0.02


static func _soften(a: Animation, from: float, to: float, width: float) -> void:
	from = maxf(from, 0.0)
	to = minf(to, a.length)
	var step := 1.0 / 240.0
	var reach := int(ceilf(3.0 * width / step))
	var n := int((to - from) / step)
	for t in a.get_track_count():
		var turns := a.track_get_type(t) == Animation.TYPE_ROTATION_3D
		if a.track_get_key_count(t) < 3 or not (turns or a.track_get_type(t) == Animation.TYPE_POSITION_3D):
			continue
		var was: Array[Vector4] = []
		var most := 0.0
		for i in range(-reach, n + reach + 1):
			var x := clampf(from + i * step, 0.0, a.length)
			var v := Vector4.ZERO
			if turns:
				var q := a.rotation_track_interpolate(t, x)
				v = Vector4(q.x, q.y, q.z, q.w)
				if was.size() > 0 and v.dot(was[-1]) < 0.0:
					v = -v
			else:
				var p := a.position_track_interpolate(t, x)
				v = Vector4(p.x, p.y, p.z, 0.0)
			was.append(v)
			most = maxf(most, v.distance_to(was[0]))
		if most < 0.01:
			continue                              # (it hardly moves)
		for k in range(a.track_get_key_count(t) - 1, -1, -1):
			var at := a.track_get_key_time(t, k)
			if at > from + 1e-4 and at < to - 1e-4:
				a.track_remove_key(t, k)
		for i in range(0, n + 1, 2):
			# (towards both ends less and less, or it would jump there)
			var wide := width * smoothstep(0.0, 0.08, minf(i * step, (n - i) * step)) / step
			var sum := was[i + reach]
			for j in range(1, int(ceilf(3.0 * wide)) + 1):
				sum += (was[i + reach - j] + was[i + reach + j]) * exp(-0.5 * j * j / (wide * wide))
			if turns:
				sum = sum.normalized()
				a.rotation_track_insert_key(t, from + i * step, Quaternion(sum.x, sum.y, sum.z, sum.w))
			else:
				var weight := 1.0
				for j in range(1, int(ceilf(3.0 * wide)) + 1):
					weight += 2.0 * exp(-0.5 * j * j / (wide * wide))
				sum /= weight
				a.position_track_insert_key(t, from + i * step, Vector3(sum.x, sum.y, sum.z))


## How fast the clip of the roll runs, thirtieth by thirtieth of a second. Played
## evenly he went over in a third of a second, his hips at 1200 degrees a second;
## so they turn at 700, and he goes down and comes up a little sooner for it.
const ROLL_PACE: Array[float] = [0.62, 0.62, 0.66, 0.72, 0.8, 0.88, 0.93, 0.9, 0.8, 0.65, 0.72, 0.68, 0.53, 0.48, 0.55, 0.55, 0.65, 0.8]
const ROLL_RISES := 0.95
## The recording lets him drop into his crouch in .07 s, three times as fast as
## anything falls (his hips by 31 cm). That is left out: it begins with the
## crouch, and he sinks into it out of whatever he was doing (BoyInertia).
const ROLL_FROM := 0.075
const DUCK_PACE := 0.2


func _roll_pace() -> float:
	var at := maxf(anim.current_animation_position * 30.0 - 0.5, 0.0) if anim_name == "Roll" else 0.0
	var k := int(at)
	var a := ROLL_PACE[k] if k < ROLL_PACE.size() else ROLL_RISES
	var b := ROLL_PACE[k + 1] if k + 1 < ROLL_PACE.size() else ROLL_RISES
	return lerpf(a, b, at - k) / ROLL_TIME


## A few clips have a joint thrown round for a single picture, 1/30 s, and back
## in the next: in the roll both his feet pointed backward for that long just as
## he came up on them. Such a key goes; the ones beside it carry him across.
static func _drop_lone_keys(a: Animation, t: int) -> void:
	for k in range(a.track_get_key_count(t) - 2, 0, -1):
		var q0: Quaternion = a.track_get_key_value(t, k - 1)
		var q1: Quaternion = a.track_get_key_value(t, k)
		var q2: Quaternion = a.track_get_key_value(t, k + 1)
		var off := minf(q0.angle_to(q1), q1.angle_to(q2))
		if off > LONE_KEY and off > 1.6 * q0.angle_to(q2):
			a.track_remove_key(t, k)


const LONE_KEY := deg_to_rad(60.0)


## Two hands on the grip (BoyOffHand): place the left wrist target on the
## handle, solve the left arm, turn the hand to wrap the grip.
var off_place: BoyOffHand
var off_align: BoyOffHand
var off_ik: BoyLimbIK
var off_weight := 0.0
## How far the right arm draws the grip in for the left hand (m, BoyOffHand):
## out of reach of that, the left hand lets go, and takes it again when it is
## OFF_TAKES nearer. The heavy blow is struck with both, down into the sand.
## (Charging, the blade lies behind his head: there it may not come in far.)
const OFF_PULL := {"HEAVY": 0.24, "HEAVY_CHARGE": 0.07}
const OFF_TAKES := 0.03
## The second and the third cut go out as far as his right arm reaches: they
## land with both hands, and then the left one lets go at once. (It had held on
## till the grip ran away from it, his wrist bent back by 120 degrees.)
const LONG_BLOWS: Array[String] = ["ual2/Cut_B", "ual2/Sword_Dash_RM"]
var _off_on := true
var _off_u := 0.0
var _off_v := 0.0
const OFF_TURNS := 0.05                   ## s in which it gets going or stops on its way
var blade_ground: BoyBladeGround


func _build_off_hand() -> void:
	var tgt := Node3D.new()
	var pole := Node3D.new()
	add_child(tgt)
	add_child(pole)
	off_place = BoyOffHand.new()
	off_place.phase = BoyOffHand.Phase.PLACE
	off_ik = BoyLimbIK.new()
	off_align = BoyOffHand.new()
	off_align.phase = BoyOffHand.Phase.ALIGN
	# the sand stops the blade (after the off hand's chest turn, before the
	# left arm's IK follows the corrected grip)
	blade_ground = BoyBladeGround.new()
	blade_ground.hand_mount = HAND_SWORD
	blade_ground.tip_local = blade.tip_local
	blade_ground.off_hand = off_place
	for m in [off_place, blade_ground, off_ik, off_align]:
		skel.add_child(m)
	for o in [off_place, off_align]:
		o.model = self
		o.hand_mount = HAND_SWORD
		o.target = tgt
		o.pole = pole
	off_ik.set_setting_count(1)
	off_ik.set_root_bone_name(0, "LeftUpperArm")
	off_ik.set_middle_bone_name(0, "LeftLowerArm")
	off_ik.set_end_bone_name(0, "LeftHand")
	off_ik.set_target_node(0, off_ik.get_path_to(tgt))
	off_ik.set_pole_node(0, off_ik.get_path_to(pole))
	_set_off_hand(0.0)


func _set_off_hand(w: float, wanted := false) -> void:
	off_weight = w
	var on := w > 0.001 or off_place.lag > 0.02
	blade_ground.active = in_hand and not surfing
	off_place.weight = w
	off_align.weight = w
	off_place.active = on or wanted          # (it tells whether the hand could reach)
	if not off_place.active:
		off_place.forget()
	off_align.active = on
	off_ik.active = on
	# (how far it is on its way BoyOffHand's target says)


## How much the left hand holds the grip, by state: both hands through every
## swing, the charge and the guard, and while he stands or walks on guard; it
## lets go to run, roll, fall, take a hit, cast or surf, and as long as the
## blade is on its way round him.
const TWO_HANDED: Array[String] = ["moves/Guard", "moves/GuardWalk", "moves/GuardStrafeR", "moves/GuardStrafeL"]


var _hop_clip := "moves/HopBack"


func _off_hand_want(state: String) -> float:
	if not armed or surfing:
		return 0.0
	match state:
		"ATTACK", "HEAVY", "HEAVY_CHARGE":
			return 1.0
		"GUARD":                                  # (it lies behind the blade: BLOCKS)
			return 1.0 if anim_name == "moves/Parry" and anim.current_animation_position > PALM_OFF.y else 0.0
		"DODGE":
			return 1.0 if anim_name == _hop_clip else 0.0
		"MOVE":
			return 1.0 if anim_name in TWO_HANDED else 0.0
	return 0.0


func _attach(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skel.add_child(a)
	return a


func _apply_materials() -> void:
	var outline := Color(0.12, 0.08, 0.07)
	var skin := CharacterArt.toon_material(outline, 0.005, "skin")
	# thinner hull on cloth: the folds are concave and a 5 mm hull poked
	# through them as dark scratches across the poncho
	var cloth := CharacterArt.toon_material(outline, 0.003, "fabric")
	cloth.shader = CharacterArt.TOON_DARAA
	(cloth.next_pass as ShaderMaterial).shader = CharacterArt.OUTLINE_DARAA
	cloth.set_shader_parameter("damask_strength", 0.0)
	# less cel, deeper cooler shadows and the baked fold AO at full strength:
	# the tailored daraa's folds must read (the old flat look came from here)
	cloth.set_shader_parameter("sheen_strength", 0.22)
	cloth.set_shader_parameter("toon_amount", 0.55)
	cloth.set_shader_parameter("band_softness", 0.3)
	cloth.set_shader_parameter("wrap", 0.3)
	cloth.set_shader_parameter("shadow_tint", Color(0.52, 0.56, 0.72))
	cloth.set_shader_parameter("ao_strength", 1.0)
	cloth.set_shader_parameter("rim_strength", 0.5)
	var metal := CharacterArt.toon_material(outline, 0.004, "skin")
	metal.set_shader_parameter("spec_strength", 0.9)
	# the face: the owner's painting projected onto the head (boy_face.py)
	# no ink outline on the face: the painting draws its own lines (the hull
	# outline inked the nose and mouth creases like a moustache)
	var face := CharacterArt.toon_material(outline, 0.0, "skin")
	face.shader = FACE_SHADER
	CharacterArt.preset(face, "skin")
	face.set_shader_parameter("paint_tex", FACE_PAINT)
	# the leather on his clothes: the sword's strap runs under the scabbard
	var strap := CharacterArt.toon_material(outline, 0.005, "skin")
	strap.shader = CharacterArt.TOON_STRAP
	(strap.next_pass as ShaderMaterial).shader = CharacterArt.OUTLINE_DARAA
	_mats = [skin, cloth, metal, face, strap]
	for m in _mats:
		m.set_shader_parameter("vertex_color_linear", true)
		m.set_shader_parameter("pixel_detail_strength", 0.0)
	# painted eyes (sclera / iris / pupil in vertex colours, build_boy2.py)
	var eye := StandardMaterial3D.new()
	eye.vertex_color_use_as_albedo = true
	eye.albedo_color = Color(0.92, 0.9, 0.88)
	eye.roughness = 0.15
	eye.metallic_specular = 0.9
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var painted := m.mesh.get_surface_count() > 0 and m.mesh.surface_get_material(0) != null and m.mesh.surface_get_material(0).resource_name == "face"
		if m.name in ["Eyes", "Lashes"] and not painted:
			for s in m.mesh.get_surface_count():
				m.set_surface_override_material(s, eye)
		else:
			_assign(m)
			if m.name == "Clothes" and m.mesh.get_surface_count() > 1:
				m.set_surface_override_material(1, strap)


func _assign(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var nm := mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else "skin"
		var m: ShaderMaterial = _mats[3] if nm == "face" else (_mats[1] if nm.begins_with("cloth") else (_mats[2] if nm.begins_with("metal") else _mats[0]))
		mi.set_surface_override_material(s, m)


func _build_sword() -> void:
	sword = (load(SWORD_PATH) as PackedScene).instantiate()
	# the scabbard comes out of the sword's scene: it stays on the back
	var scab := sword.find_child("Scabbard", true, false) as Node3D
	if scab:
		scab.get_parent().remove_child(scab)
		scab.transform = Transform3D.IDENTITY
		scabbard = scab
	# keep the KayKit blade's own painted texture; the takouba built here
	# takes the toon steel / brass / leather materials
	if not SWORD_PATH.contains("third_party"):
		for mi in sword.find_children("*", "MeshInstance3D", true, false):
			_assign(mi as MeshInstance3D)
		if scabbard:
			for mi in [scabbard] + scabbard.find_children("*", "MeshInstance3D", true, false):
				if mi is MeshInstance3D:
					_assign(mi as MeshInstance3D)
	_sword_back = _attach("UpperChest")
	_sword_hand = _attach("RightHand")
	var desired := Transform3D(Basis(Vector3.BACK, PI - BACK_ANGLE) * Basis(Vector3.RIGHT, BACK_TILT), BACK_GRIP)
	var chest_rest := _model_xform(skel) * skel.get_bone_global_rest(skel.find_bone("UpperChest"))
	BACK_SWORD = chest_rest.affine_inverse() * desired
	_sword_back.add_child(sword)
	sword.transform = BACK_SWORD
	if scabbard:
		# hangs where the sheathed blade sits (the blade inside it)
		scabbard.owner = null
		_sword_back.add_child(scabbard)
		scabbard.transform = BACK_SWORD


func _model_xform(n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x


func _build_scarf() -> void:
	var head := _attach("Head")
	var anchor := Node3D.new()
	head.add_child(anchor)
	anchor.position = Vector3(0, 0.08, -0.12)
	scarf = HawliScarf.new()
	scarf.segments = 10
	scarf.seg_len = 0.09
	scarf.width = 0.12
	scarf.head_node = head
	scarf.head_radius = 0.15
	scarf.daraa_rx = 0.26
	scarf.daraa_rz = 0.18
	scarf.daraa_cz = 0.0
	scarf.shoulder_y = 1.2
	scarf.color = HAWLI
	scarf.anchor = anchor
	scarf.body_root = self
	add_child(scarf)
	var rib := _mats[1].duplicate() as ShaderMaterial
	rib.next_pass = null
	rib.shader = CharacterArt.TOON_RIBBON
	# the cloth material reads vertex colours as LINEAR: convert, or the
	# indigo tail renders washed-out lavender next to the wrap
	scarf.set_cloth(rib, HAWLI.srgb_to_linear(), HAWLI_TRIM.srgb_to_linear())


func _build_dust() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = DUST_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	quad.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.6))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	for i in 4:
		var p := CPUParticles3D.new()
		p.top_level = true
		p.mesh = quad
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.9
		p.amount = 16
		p.lifetime = 1.1
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 1.2
		p.gravity = Vector3(0, -0.6, 0)
		p.damping_min = 1.5
		p.damping_max = 2.5
		p.color_ramp = fade
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_dust.append(p)


func _build_trail() -> void:
	_trail = PathSheet.new(load("res://game/shaders/blade_light.gdshader"), 2, false, 0.2, 0.01, 1.5, 6)
	add_child(_trail)


func _build_surf_ik() -> void:
	_foot_l = Node3D.new()
	_foot_r = Node3D.new()
	_knee_l = Node3D.new()
	_knee_r = Node3D.new()
	for n in [_foot_l, _foot_r, _knee_l, _knee_r]:
		add_child(n)
	# foot planting on slopes runs before the leg IK (it sets the targets)
	_plant = BoyFootPlant.new()
	_plant.model = self
	_plant.targets = [_foot_l, _foot_r]
	_plant.poles = [_knee_l, _knee_r]
	_plant.stepped.connect(_on_step)
	skel.add_child(_plant)
	_plant.active = false
	# the body's weight on foot: lean, heel-strike compression, gaze, breath
	weight = BoyWeight.new()
	weight.model = self
	skel.add_child(weight)
	_ik = BoyLimbIK.new()
	skel.add_child(_ik)
	_ik.set_setting_count(2)
	var sides := [["Left", _foot_l, _knee_l], ["Right", _foot_r, _knee_r]]
	for i in 2:
		var s: String = sides[i][0]
		_ik.set_root_bone_name(i, s + "UpperLeg")
		_ik.set_middle_bone_name(i, s + "LowerLeg")
		_ik.set_end_bone_name(i, s + "Foot")
		_ik.set_target_node(i, _ik.get_path_to(sides[i][1]))
		_ik.set_pole_node(i, _ik.get_path_to(sides[i][2]))
	_ik.swivel = 14.0
	_ik.active = false
	# the feet get their own angle back after the leg IK (soles on the sand)
	foot_keep = BoyFootKeep.new()
	foot_keep.plant = _plant
	foot_keep.model = self
	skel.add_child(foot_keep)
	foot_keep.active = false


# --- Public API (CreatureModel parity) -------------------------------------------

const ROLLS: Array[String] = ["DODGE", "MOBILITY"]


func set_armed(on: bool, force: bool = false) -> void:
	if surfing:
		return
	if _off_t >= 0.0:
		_want_armed = on          # (the sword is still on its way to his hand)
		return
	if on == armed and not force:
		return
	if _anim_state in ROLLS and not force:
		return                    # (it stays where it is until he is on his feet again)
	if force or sword_path == null or not is_inside_tree():
		_hold(on, on and not armed)
		return
	armed = on
	if on:
		sword_path.draw(hang.place if hang else BACK_SWORD)
	else:
		sword_path.put_back(hang.place if hang else BACK_SWORD)


func emote(_pose: String, seconds: float = 1.6) -> void:
	_emote_t = seconds


func is_emoting() -> bool:
	return _emote_t > 0.0


func set_enchant(on: bool, _color: Color) -> void:
	enchanted = on


func set_hand_pose(_side: String, _pose: String) -> void:
	pass


func flash(color: Color, amount: float = 1.0) -> void:
	_flash = amount
	_flash_color = color


func puff(at: Vector3, amount: int = 10) -> void:
	var p := _dust[_dust_i]
	_dust_i = (_dust_i + 1) % _dust.size()
	p.global_position = at + Vector3(0, 0.05, 0)
	p.amount = clampi(amount, 2, 24)
	p.restart()


func attack_trail(on: bool) -> void:
	_trail_on = on


## Hit frame of a clip: where the blade (its point at 70 % of the length)
## moves fastest while it is in front of the body, argmax over the clip of
##   |v_blade| * max(0, cos(bearing))
## sampled at 48 frames on the retargeted skeleton (the fastest-hand frame
## used before could fall on a follow-through behind the shoulder).
## Cached with the cut's bearing off the facing (rad, + = right; the model
## faces -Z): a right-handed diagonal chop lands ~45 deg front-right, so the
## attack faces left of the target by that much and the cut line crosses it
## (player._tick_attack), as a swordsman aims the cut, not the nose.
func impact_of(clip: String) -> float:
	return cut_of(clip)[1] / maxf(anim.get_animation(clip).length, 0.01)


func cut_of(clip: String) -> PackedFloat32Array:
	return PackedFloat32Array(BLOWS.get(clip, [0.2, 0.25, 0.32, 0.6, 0.05]))


func impact_bearing(clip: String) -> float:
	if not _bearing_cache.has(clip):
		_measure_cut(clip)
	return _bearing_cache.get(clip, 0.0)


static var _bearing_cache := {}


func way_of(clip: String) -> PackedFloat32Array:
	return PackedFloat32Array(BLOW_WAYS.get(clip, []))


## Whether he is down in a lunge (0..1), for a blow that throws him into `clip`.
func crouches(clip: String) -> float:
	var a := anim.get_animation(clip) if anim.has_animation(clip) else null
	var k := a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D) if a else -1
	if k < 0:
		return 0.0
	return smoothstep(0.02, STRUCK_LOW, a.position_track_interpolate(k, 0.0).y * skel.motion_scale - skel.get_bone_pose_position(skel.find_bone("Hips")).y)


func rise_of(clip: String) -> PackedFloat32Array:
	return PackedFloat32Array(BLOW_RISES.get(clip, []))


func home_of(clip: String) -> PackedFloat32Array:
	return PackedFloat32Array(BLOW_HOMES.get(clip, []))


## Which way the blade points as it passes the enemy: the middle of its way
## through the moment of the hit.
func _measure_cut(clip: String) -> void:
	var a := anim.get_animation(clip) if anim else null
	if a == null or blade == null:
		return
	var prev_clip := anim.current_animation
	var prev_t := anim.current_animation_position
	var mx := _model_xform(skel)
	var hb := skel.find_bone("RightHand")
	var point := blade.base_local.lerp(blade.tip_local, 0.7)
	var mid := Vector3.ZERO
	anim.play(clip, 0.0)
	for h: float in [-0.006, 0.006]:
		anim.seek(cut_of(clip)[1] + h, true)
		mid += mx * skel.get_bone_global_pose(hb) * HAND_SWORD * point * 0.5
	_bearing_cache[clip] = atan2(mid.x, -mid.z)
	if prev_clip != "":
		anim.play(prev_clip, 0.0)
		anim.seek(prev_t, true)


## The cut is shown at the pace of a real one (BoyBlow); the damage was
## balanced on the blade's speed as the live window used to show it. What a
## measured blade speed has to be multiplied by to be that speed.
func blow_tempo() -> float:
	if _blow.is_empty():
		return 1.0
	return clampf(_blow[4] / maxf(_blow_live, 0.02) / maxf(BoyBlow.pace(_blow_t, _windup, _blow_whole, _blow, _blow_way), 0.02), 0.05, 2.5)


## How long before the wind-up is over the blade begins to cut (s): from then on
## it hurts whom it passes, or the ones beside him would be spared.
func blow_lead() -> float:
	return 0.02 if _blow.is_empty() else maxf(BoyBlow.lead_of(_windup, _blow, _blow_way), 0.02)


## After the follow-through the sword comes back into the guard by the short way,
## in all the time there is. (The recordings whirl it round once more: after
## the finishing blow 140 degrees in .3 s, as if there were another to hit.)
func _bring_back(clip: String) -> void:
	if _blow_t < BoyBlow.goes_back(_windup, _blow_whole, _blow, _blow_way):
		_brought = false
	elif not _brought:
		_brought = true
		if sword_path and _blow_whole - _blow_t > 0.12:
			sword_path.change(_blow_whole - _blow_t, anim.get_animation(clip), BoyBlow.at(_blow_whole, _windup, _blow_whole, _blow, _blow_way, rise_of(clip), home_of(clip)), true)


var _brought := false                    # ... it is on its way
var _blow := PackedFloat32Array()        # the blow under way (cut_of), empty = none
var _blow_way := PackedFloat32Array()
var _blow_t := 0.0
var _blow_live := 0.14
var _blow_whole := 1.0


## The clip a light combo step or the heavy plays (for impact_bearing).
func attack_clip(heavy: bool, combo: int) -> String:
	return HEAVY_CLIP if heavy else ATTACK_CLIPS[posmod(combo, ATTACK_CLIPS.size())]


# --- Animation --------------------------------------------------------------------

## Whoever carries him faces another way all at once, by so much (rad): his body
## keeps the way it faced and comes round in a tenth of a second (the same
## spring as between two clips, BoyInertia).
## A turn that begins or ends all at once goes the same way: with the stick
## thrown back at a sprint his body was 33 degrees round in one tick.
const TURN_HALF := 0.05
const TURN_HALF_ROLL := 0.08             # into a roll (to the side out of a run his feet were flung round, 22 cm in one step)
var _round := Vector3.ZERO                # what is left of it, in x; how fast it goes
var _round_v := Vector3.ZERO
var _way := INF                           # which way he faced a tick ago, and how fast he turned (rad/s)
var _way_v := 0.0


func turns(by: float) -> void:
	_round.x = wrapf(_round.x - by, -PI, PI)
	_way += by


var _looked := 0.0                        # the way he was shown to face a tick ago, and how fast that turned
var _looked_v := 0.0


func _come_round(delta: float, free: bool, rolls: bool = false) -> void:
	var way := (get_parent() as Node3D).global_rotation.y if get_parent() is Node3D else 0.0
	if _way != INF and delta > 1e-5:
		var looks := _way + rotation.y
		_looked_v = clampf(angle_difference(_looked, looks) / delta, -20.0, 20.0)
		_looked = looks
	var v := angle_difference(_way, way) / delta if _way != INF and delta > 1e-5 else 0.0
	if absf(v) > 60.0:                      # (he was put there)
		v = _way_v
	if free:
		_round_v.x -= v - _way_v
	_way = way
	_way_v = v
	if _round == Vector3.ZERO and _round_v == Vector3.ZERO:
		return
	var d := BoyInertia.decay(_round, _round_v, TURN_HALF_ROLL if rolls else TURN_HALF, delta)
	_round = d[0]
	_round_v = d[1]
	if absf(_round.x) < 0.001 and absf(_round_v.x) < 0.01:
		_round = Vector3.ZERO
		_round_v = Vector3.ZERO
	rotation.y = _round.x


func animate(delta: float, info: Dictionary) -> void:
	_t += delta
	var state: String = info.get("state", "MOVE")
	_come_round(delta, state != "SURF", state == "DODGE")
	if state != "MOVE":
		_back_t = -1.0
	var move: float = info.get("move", 0.0)
	var t: float = info.get("t", 0.0)
	var sprinting: bool = info.get("sprinting", false)
	var vel: Vector3 = info.get("vel", Vector3.ZERO)
	_emote_t = maxf(0.0, _emote_t - delta)
	_set_surfing(state == "SURF" or (state == "AIR" and info.get("on_board", false)))
	# the hand has closed on the grip, or has let go of it at his shoulder
	if not loose and sword_path and sword_path.has_it() != in_hand:
		_put_sword(sword_path.has_it())
	_tick_guard(delta, info, vel)
	_watch_reactions()
	# (out of a roll straight into a roll, hit again while he reels: the same
	# state, but it begins anew)
	var since: float = info.get("since", INF)
	var entered := state != _anim_state or since < _since
	_since = since
	var prev := _anim_state
	_anim_state = state
	var combo: int = info.get("combo", 0)
	_react_t = maxf(0.0, _react_t - delta)
	if not state in ["GUARD", "DEFENSE", "MOVE"]:
		_brace_t = 0.0
	# struck he goes on catching himself, until he does anything else
	var reels := _react_clip.begins_with("moves/Struck")
	# (or has to turn round to somebody)
	var round_: float = info.get("round", 0.0)
	if reels and state != "HITSTUN" and (state != "MOVE" or (info.get("want", Vector3.ZERO) as Vector3).length() > 0.1 or absf(round_) > REELS_ON):
		_react_t = 0.0
		_react_clip = ""
		reels = false
	# a blow caught or thrown back is over when he goes on his way (he slid along
	# in it until it was)
	elif _react_t > 0.0 and state == "MOVE" and _react_clip in BLOCKS and (info.get("want", Vector3.ZERO) as Vector3).length() > 0.1 and _react_t < anim.get_animation(_react_clip).length - BLOCK_SEEN:
		_react_t = 0.0
	_stand_t += delta
	var stood := _stand_t
	_stand_t = 0.0                   # (_stand() gives it back)
	# the legs face ahead unless a directional gait warps them (_gait)
	if orient:
		orient.delta = 0.0
		_dir_was = gait_dir
		gait_dir = 0
	if _plant:
		_plant.round_way = 0.0
	if clip_override != "":
		# a clip played directly (reels, cutscenes): the body layers still run
		_play(clip_override, 0.2, clip_speed_scale)
	elif surfing:
		_tick_mount(delta)
	elif _tick_dismount(delta, state, move, vel):
		pass
	elif state == "HITSTUN" and String(info.get("struck", "")) != "":
		# struck: he goes with the blow and catches himself. He answers again
		# before it is over
		_react_clip = "moves/" + String(info["struck"])
		if entered:
			anim_name = ""
			_react_t = anim.get_animation(_react_clip).length / Player.STRUCK_PACE + delta
		var pace: float = info.get("struck_pace", Player.STRUCK_PACE)
		_react_t += delta * (1.0 - pace / Player.STRUCK_PACE)
		_play(_react_clip, lerpf(STRUCK_IN, STRUCK_UP, crouches(_react_clip)) if entered else STRUCK_IN, pace)
	elif _react_t > 0.0 and reels:
		_play(_react_clip, STRUCK_IN, Player.STRUCK_PACE)
	elif _react_t > 0.0 and (state in ["GUARD", "MOVE"] or (state == "HITSTUN" and _react_clip == "Parried")):
		if _react_clip == "Parried":
			_play(_react_clip, 0.10, 1.5)
		else:
			_duck_t = 0.0
			_brace_t = 0.0
			# (the blow stays on his blade for a moment before he gives way)
			var pace := 1.0
			if _react_held > 0.0:
				_react_held -= delta
				pace = Player.STRUCK_HELD_PACE
				_react_t += delta * (1.0 - pace)
			_play(_react_clip, 0.08, pace)
	else:
		match state:
			"ATTACK", "HEAVY":
				var clip := attack_clip(state == "HEAVY", combo)
				var w: float = maxf(info.get("windup_frac", 0.25), 0.01)
				var a: float = info.get("active_frac", 0.45)
				_blow = cut_of(clip)
				_blow_way = way_of(clip)
				_blow_whole = _windup / w
				_blow_live = (a - w) * _blow_whole
				_blow_t = t * _blow_whole
				if entered and anim_name == clip:     # (the same cut once more)
					anim_name = ""
				_scrub(clip, BoyBlow.at(_blow_t, _windup, _blow_whole, _blow, _blow_way, rise_of(clip), home_of(clip)), 0.11 if _blow_way.size() > 1 and _blow_way[1] > 0.1 else 0.07)
				attack_trail(t > w * 0.6 and t < a + 0.1)
				_bring_back(clip)
			"HEAVY_CHARGE":
				var cl := anim.get_animation(CHARGE_CLIP).length
				# he winds up and then ever slower: no pose that freezes, and none
				# where the left hand has to leave the grip
				var ct := _t - _charge_start(entered)
				if ct > 0.55:
					ct = 0.55 + 0.35 * (1.0 - exp(-(ct - 0.55) / 0.35))
				_scrub(CHARGE_CLIP, minf(cl * 0.95, ct))
			"GUARD", "DEFENSE":
				_blocks(delta, vel, entered, state == "GUARD" and prev == "MOVE")
				if Vector2(vel.x, vel.z).length() < 0.15 and _brace_t <= 0.0:     # (he stands: round to a foe he goes on his feet)
					# (and into the stance at once, one foot and then the other)
					_stand_t = maxf(stood, BoyFootPlant.SETTLE_AFTER + delta)
			"DODGE", "MOBILITY":
				if entered and not (prev == "GUARD" and anim_name == "Roll" and _duck_t > 0.0):
					anim_name = ""
				if entered and sword_path:
					# (nor does he draw it or put it away while he turns over)
					if sword_path.phase == BoySwordPath.Phase.REACH:
						armed = false
						sword_path.put_back(hang.place if hang else BACK_SWORD)
					elif sword_path.phase == BoySwordPath.Phase.HOME:
						armed = true
						sword_path.draw(hang.place if hang else BACK_SWORD)
				if info.get("hops", false):
					# (off the foot that is ahead)
					if entered:
						_hop_clip = "moves/HopBack" + _foot_ahead()
						if _plant:
							_plant.stance = Vector2.ONE
						_set_stride(1.0, Vector3.ZERO)
					_play(_hop_clip, 0.10)
				else:
					_play("Roll", 0.08, _roll_pace())
			"HITSTUN":
				if entered:
					_hit_flip = not _hit_flip
					anim_name = ""
				if entered or anim_name in ["Hurt1", "Hurt2"] and anim.is_playing():
					_play("Hurt1" if _hit_flip else "Hurt2", 0.09, 0.95)
				else:                                 # (a long stun: he gathers himself)
					_stand()
					_stand_t = stood
			"SIGN":
				# the off hand goes back beside his shoulder and out again with the
				# fire in it (a recorded throw, as long as the sign itself; in the
				# clip before it his hips shot ahead at 8 m/s and the hand at 17,
				# .4 s after the fire)
				_play("moves/Cast", 0.18)
			"DEAD":
				_play("Die1", 0.1, FALLS_PACE)
			"REST":
				_play("InjuredIdle", 0.4, _with_breath("InjuredIdle"))
			"DRINK":
				# (over the rim, a handful out of the bucket, up to his mouth)
				_play("moves/Drink", 0.2)
			"AIR", "GLIDE":
				_fall_v = minf(_fall_v, vel.y)
				if entered:
					_air_t = 0.0
					_leap_v = maxf(vel.y, 3.5) if prev in ["MOVE", "DODGE"] and info.get("rising", false) else 0.0
					_leap_clip = ("moves/Leap" if Vector2(vel.x, vel.z).length() > LEAP_FROM else JUMP_CLIP) + ("Sword" if armed else "")
				_air_t += delta
				if _leap_v > 0.0 and _fall_v > -_leap_v * 1.35:
					# a jump, read by the phase of the flight: the clip has the
					# push-off at v0, the tuck at the top, the legs reaching for
					# the ground at -v0 (on the spot he goes into his knees and
					# off first: "dips")
					var lc := anim.get_animation(_leap_clip)
					_scrub(_leap_clip, lerpf(lc.get_meta("push", 0.0), lc.length, clampf((_leap_v - vel.y) / (2.0 * _leap_v), 0.0, 1.0)), 0.05)
				else:
					_play("HeavyFalling" if armed else "LightFalling", 0.2)
			"CLIMB":
				_play("Ladder_Climbing02", 0.15, clampf(absf(t) * 0.7, 0.0, 1.4))
			"MANTLE":
				_play("LadderTop_dismount", 0.08, 1.5)
			_:
				if entered and prev in ["AIR", "GLIDE"] and Vector2(vel.x, vel.z).length() > SKID_FROM:
					_off_clip = SKID_CLIP
					_off_t = SKID_REACH
					_rig_from = RIG_HOME
					_want_armed = armed
				var goes: bool = (info.get("want", Vector3.ZERO) as Vector3).length() > 0.15
				if entered and prev in ["AIR", "GLIDE"]:
					var fast := Vector2(vel.x, vel.z).length()
					_land_t = 0.35
					_land_clip = "LandSoft"
					if _fall_v < -2.0 and goes and fast > LEAP_FROM:
						# he comes down running: knees, then the next step
						_land_clip = "moves/LandRun"
					elif _fall_v < -LANDS_DEEP:
						# he stays where he lands: he gives deep in the knees, on
						# both feet or, out of a run, over the next step, and comes
						# up slowly. (He stood upright again after .15 s, as if he
						# had weighed nothing.)
						_land_clip = "moves/LandStop" if fast > LANDS_STILL else "moves/LandDeep"
					if _land_clip.begins_with("moves/"):
						_land_clip += "Sword" if armed else ""
						_land_t = anim.get_animation(_land_clip).length / LAND_RATE
					_landed_t = 0.0
					_fall_v = 0.0
					anim_name = ""
				_land_t = maxf(0.0, _land_t - delta)
				_landed_t += delta
				var landing := _land_t > 0.0 and (move < 0.5 or _land_clip.begins_with("moves/"))
				if landing and (move < 0.2 if _land_clip.begins_with("moves/LandRun") else goes and _landed_t > LANDS_LEAST and _land_clip.begins_with("moves/")):
					landing = false         # he stops where he lands; or he runs on
					_land_t = 0.0
				if float(info.get("dips", -1.0)) >= 0.0:
					# into his knees and off (the clip's beginning, up to its "push")
					_land_t = 0.0
					_scrub(JUMP_CLIP + ("Sword" if armed else ""), float(info["dips"]), 0.045)
				elif landing:
					_play(_land_clip, 0.05, LAND_RATE if _land_clip.begins_with("moves/") else 1.15)
					_set_stride(1.0 if move < 0.5 else clampf(Vector2(vel.x, vel.z).length() / 4.0, 0.9, 1.35), vel)
				elif _turns_back(delta, vel, info.get("want", Vector3.ZERO)):
					pass
				elif _brakes(delta, Vector2(vel.x, vel.z).length()):
					pass
				elif move < 0.06:
					_stand()
					_stand_t = stood
				else:
					_gait(Vector2(vel.x, vel.z).length(), sprinting, vel, float(info.get("heading_for", 0.0)))
	if not state in ["ATTACK", "HEAVY"]:
		attack_trail(false)
	if swing:
		swing.strength = lerpf(swing.strength, 1.0 if state in ["ATTACK", "HEAVY"] else 0.0, 1.0 - exp(-8.0 * delta))
	# grounded: plant the feet on the sand (slopes, dune crests); the same
	# two-bone IK carries the feet on the board while surfing
	var grounded := foot_plant and not surfing and (_off_t < 0.0 or _off_t > OFF_LAND) and (state in ["MOVE", "ATTACK", "HEAVY", "GUARD", "HITSTUN", "CAST", "DEFENSE", "HEAVY_CHARGE"] or state == "DODGE" and anim_name == _hop_clip)
	# (ducking on the run he is on his way into the roll: held to the sand for
	# those few steps, his feet let go of it again one after the other)
	if state == "GUARD" and _duck_t > 0.0 and anim_name == "Roll" and Vector2(vel.x, vel.z).length() > 1.5:
		grounded = false
	if off_ik:
		# (out of the guard into a cut both hands stay on it: the left one let
		# go half way and took it again within a fifth of a second)
		var stays := state in ["ATTACK", "HEAVY"] and _off_u > 0.5
		var ow := _off_hand_want(state) * (1.0 if stays else smoothstep(0.6, 1.0, sword_path.u))
		var wanted := ow > 0.0
		off_place.pull = float(OFF_PULL.get(state, 0.165))
		if not wanted:
			_off_on = true
		elif off_place.active and off_place.miss > off_place.pull - (0.0 if _off_on else OFF_TAKES) == _off_on:
			_off_on = not _off_on
		var landed := state == "ATTACK" and anim_name in LONG_BLOWS and _blow_t > _windup
		if not _off_on or landed:
			ow = 0.0
		# it takes the grip in a fifth of a second
		# (a hand that came ever slower was beside the grip for half a second)
		# (called back half way it brakes first: it used to turn round within one
		# step)
		var span := 0.22 if ow > _off_u else (0.18 if landed else 0.26)
		_off_v = move_toward(_off_v, signf(ow - _off_u) / span, delta / (span * OFF_TURNS))
		if absf(ow - _off_u) <= maxf(_off_v * signf(ow - _off_u), 0.0) * delta or ow == _off_u:
			_off_u = ow
			_off_v = 0.0
		else:
			_off_u = clampf(_off_u + _off_v * delta, 0.0, 1.0)
		_set_off_hand(smoothstep(0.0, 1.0, _off_u), wanted)
	if blade_ground:
		blade_ground.lifts = move_toward(blade_ground.lifts, 1.0 if state in ["ATTACK", "HEAVY"] else 0.0, delta / 0.1)
	if weight:
		# (the lean of his run goes with him on to the sword and fades there, and
		# off it he begins upright: switched off and on with what was left in it,
		# his whole body tilted by 10 degrees in one step)
		var leans := move_toward(weight.share, 0.0 if surfing else 1.0, delta / 0.22)
		if weight.share == 0.0 and leans > 0.0:
			weight.rest()
		weight.share = leans
		weight.active = leans > 0.0
		var ws: float = WEIGHT_BY_STATE.get(state, 0.0)
		weight.strength = lerpf(weight.strength, ws, 1.0 - exp(-6.0 * delta))
		weight.look_target = info.get("look_at", look_target)
		weight.eyes = on_guard or state in ["ATTACK", "HEAVY", "HEAVY_CHARGE", "GUARD", "CAST", "SIGN"]
		weight.idle = state == "MOVE" and move < 0.06 and _land_t <= 0.0 and _stop_t <= 0.0 and not on_guard
		weight.alert = on_guard
		weight.along = 0.9 if state in ["ATTACK", "HEAVY", "HEAVY_CHARGE"] else 0.0
		if _plant and _plant.active:
			weight.ground_up = (_plant.ground_n[0] + _plant.ground_n[1]).normalized()
	if _plant:
		# a roll, the air, the board: the feet go over to the clip in LET_GO s
		var going := not grounded and _plant.say > 0.0 and not (surfing and _mount_t < 0.0)
		if not (grounded or going):
			_plant.say = 0.0
			_plant.reset_contacts()
		_plant.on_ground = grounded
		_plant.active = grounded or going
		_plant.sand = 0.0
		if grounded and _slides(state, Vector2(vel.x, vel.z).length()):
			_plough(Vector2(vel.x, vel.z).length())
		else:
			skids = false
		_plant.lock_feet = (state in LOCK_STATES or state == "HITSTUN" and anim_name.begins_with("moves/Struck") or anim_name == _hop_clip) and not skids
		_plant.hurries = 0.85 if anim_name.begins_with("moves/Struck") else 0.0
		_plant.steps_over = move_toward(_plant.steps_over, 1.0 if state in ["ATTACK", "HEAVY", "GUARD", "DEFENSE"] and _brace_t <= 0.0 else 0.0, delta / 0.1)
		_plant.standing = _stand_t
		_plant.round_rest = round_ - rotation.y if round_ != 0.0 else 0.0
		_plant.walks = state in ["MOVE", "GUARD"] and _pace == 0 and _land_t <= 0.0
		_plant.upright_knee = _upright_knee(state, Vector2(vel.x, vel.z).length())
		# his legs reach for the blade while he is over it and have it when he
		# lands (they jumped on to it by up to 43 cm in that tick), and as he
		# springs off it they come away from it
		if surfing:
			_on_blade = 1.0 if _mount_t < 0.0 else clampf((_mount_t - MOUNT_REACH) / (MOUNT_LAND - MOUNT_REACH), 0.0, 1.0)
		else:
			_on_blade = move_toward(_on_blade, 0.0, delta / 0.16) if not _plant.active else 0.0
		_ik.active = _on_blade > 0.0 or _plant.active
		_ik.share = 1.0 if _plant.active else smoothstep(0.0, 1.0, _on_blade)
		_ik.soft = _plant.soft if _plant.active else BoyFootPlant.SOFT.y
		foot_keep.active = _ik.active
		foot_keep.share = _ik.share
		foot_keep.on_board = _on_blade > 0.0
	_goes_down(state == "DEAD" and not surfing)
	if surfing:
		_surf_pose(delta, info)
	else:
		_tick_streak(delta, 0.0)      # off the board: the light fades out
	_flash = maxf(0.0, _flash - delta * 6.0)
	for m in _mats:
		m.set_shader_parameter("flash", _flash * 0.9)
		m.set_shader_parameter("flash_color", _flash_color)


## He is beaten: he sinks on to his knees and falls on his face, and stays down.
## The recording is made on a level floor. On the side of a dune one hand went a
## foot deep into the sand and his feet hung in the air: as he goes down he
## comes to lie along it, half when he kneels, all of it when he has fallen; and
## the blade comes down out of his hand. Times of the recording (s).
const FALLS_PACE := 0.75
const KNEELS := Vector2(0.12, 0.45)
const LIES := Vector2(0.95, 1.30)
const SINKS := Vector2(1.05, 1.42)           # the blade
var _down := 0.0                             # 1: he lies along the sand


func _goes_down(falls: bool) -> void:
	if not falls:
		if _down > 0.0:
			_down = 0.0
			rig.transform = RIG_HOME
			if blade_ground:
				blade_ground.falls = 0.0
		return
	var at := anim.current_animation_position if anim_name == "Die1" else 0.0
	_down = 0.5 * smoothstep(KNEELS.x, KNEELS.y, at) + 0.5 * smoothstep(LIES.x, LIES.y, at)
	if blade_ground:
		blade_ground.falls = smoothstep(0.0, 1.0, inverse_lerp(SINKS.x, SINKS.y, at))
	var sand := _sand_along()
	if sand.is_empty():
		return
	var up: Vector3 = (global_basis.inverse() * (sand[0] as Vector3)).normalized()
	rig.transform = Transform3D(Basis(Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, up), _down)) * RIG_HOME.basis, Vector3(0, float(sand[1]) * _down, 0))


## The sand he comes to lie on, from his feet to his hand: [which way it faces,
## how far (m) it is over his place]. As even as it is there: at the foot of a
## steep side it rises before him.
func _sand_along() -> Array:
	var space := get_world_3d().direct_space_state
	var o := global_position
	var ahead := -global_basis.z
	var right := global_basis.x
	var mean := 0.0
	var by := Vector2.ZERO
	for u: float in [-1.0, 0.0, 1.0]:
		for w: float in [-1.0, 0.0, 1.0]:
			var at := o + ahead * (0.12 + 0.62 * u) + right * (0.08 + 0.42 * w)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.2, 0), at + Vector3(0, -1.6, 0), Combat.LAYER_WORLD))
			if hit.is_empty():
				return []
			var y := (hit["position"] as Vector3).y - o.y
			mean += y / 9.0
			by += Vector2(u, w) * y / 6.0
	by /= Vector2(0.62, 0.42)
	return [Vector3.UP - ahead * by.x - right * by.y, mean - 0.12 * by.x - 0.08 * by.y]


var _charge_t0 := 0.0


func _charge_start(entered: bool) -> float:
	if entered:
		_charge_t0 = _t
	return _charge_t0


## Where a blow takes him (metres by the skeleton's axes, sixty a second).
func struck_way(what: String) -> PackedVector2Array:
	if not _struck_ways.has(what):
		var w := PackedVector2Array()
		if anim and anim.has_animation("moves/" + what):
			for q: Array in anim.get_animation("moves/" + what).get_meta("way", []):
				w.append(Vector2(q[0], q[1]) * scale.x)
		_struck_ways[what] = w
	return _struck_ways[what]


var _struck_ways := {}


## Parries and blocks register in the player's stats; play the reaction.
func _watch_reactions() -> void:
	var body := get_parent()
	if body == null or not ("stats" in body):
		return
	var st: Dictionary = body.stats
	for key in ["parries", "blocks", "wall_bounces"]:
		var v := int(st.get(key, 0))
		if _last_stats.has(key) and v > int(_last_stats[key]):
			# a blade rebounding off a wall plays the being-deflected recoil
			_react_clip = {"parries": "moves/Parry", "blocks": BLOCKED_CLIP + _block_side, "wall_bounces": "Parried"}[key]
			_react_t = 0.6 if key == "wall_bounces" else anim.get_animation(_react_clip).length
			_react_held = Jinn.CAUGHT if key == "blocks" and Juice.enabled_hitstop else 0.0
			anim_name = ""
		_last_stats[key] = v


## His body moves in steps of a sixtieth of a second; the picture shows him
## between two of them, in the pose worked out for this picture. What is drawn
## in the world by itself (the scarf, the light behind the blade, the board's
## light) has to start there, or it comes loose from him: in a sprint the scarf
## hung 14 cm beside his neck, and the light ran 30 cm behind the tip.
func _after_pose() -> void:
	if Engine.is_in_physics_frame() or not is_inside_tree():
		return
	var frame := Engine.get_process_frames()
	if frame == _posed:
		return
	_posed = frame
	var delta := get_process_delta_time()
	var shown := get_global_transform_interpolated() * global_transform.affine_inverse()
	var blade_at := shown * sword.global_transform
	if scarf:
		scarf.follow(delta, shown)
	if _trail_on:
		var tip := blade_at * Vector3(0, 1.3, 0)
		_trail.follow(tip, tip - blade_at * Vector3(0, 0.36, 0), Vector3.ZERO)
	else:
		_trail.rest()
	_trail.tick(delta)
	if _streak:
		if _streak_k > 0.01:
			# the board's rear: the guard end of the blade, at blade height
			_streak.follow(blade_at * Vector3(0, 0.45, 0), (shown.basis * global_basis.x).normalized(), Vector3.ZERO, _streak_k, 0.0, _streak_v)
			(_streak.material_override as ShaderMaterial).set_shader_parameter(&"u_glow", Vector3(blade_col.r, blade_col.g, blade_col.b))
		else:
			_streak.rest()
		_streak.tick(delta)
	if _flare:
		_flare.source = blade_at * Vector3(0, 0.75, 0)
		_flare.blade_axis = blade_at.basis.y
		_flare.blade_normal = blade_at.basis.z
		_flare.look(delta)


var _posed := -1


# --- Light streak behind the board at speed -------------------------------------
# A long ribbon of the blade's light laid along the path (light painting):
# soft cyan edges, a white-hot core, ~1 s of path so at 12 m/s it trails
# ~12 m; it only appears above ~6 m/s and grows with speed.
const STREAK_LIFE := 0.7
const STREAK_STEP := 0.12
var _streak: PathSheet
var _streak_k := 0.0
var _streak_v := 0.0


func _build_streak() -> void:
	_streak = PathSheet.new(load("res://game/shaders/board_light.gdshader"), 6, false, STREAK_LIFE, STREAK_STEP, 0.4)
	add_child(_streak)


var _boost_k := 0.0


## The boost lights the blade: a flash, then a hot glow and a full streak.
func boost_burst() -> void:
	_boost_k = 1.0


func _tick_streak(delta: float, speed: float) -> void:
	var bst := 0.0
	var body := get_parent()
	if body is Player and (body as Player).surf.boosting():
		bst = 1.0
	_boost_k = lerpf(_boost_k, bst, 1.0 - exp(-6.0 * delta))
	_streak_k = maxf(smoothstep(6.0, 13.0, speed), _boost_k) if surfing else 0.0
	_streak_v = speed
	if _streak == null and _streak_k > 0.01:
		_build_streak()


# --- The takouba's light while it carries the boy -----------------------------
# Owner: "the boy shouldn't be glowing, just the sword", with light like the
# reference clip (red through skin, then a white-blue burst with rainbow
# diffraction spokes). The blade is a hot body: its colour is a blackbody
# temperature (Blackbody.color, Planck x CIE), its brightness rises steeply
# with temperature (Stefan-Boltzmann, compressed for the screen). Cruising it
# sits at 6500 K (white) rising to 10000 K with speed. A boost first drops it
# to an ember (1500 K, the red of the clip) and heats it toward 16000 K
# (blue-white) with a first-order lag (tau 0.18 s), so it passes red ->
# orange -> white -> blue in ~0.5 s; afterwards it cools back by Newton's
# law (tau 0.6 s). The light falls on the sand and the world but not on the
# boy (his meshes sit on BOY_LAYER, outside the light's cull mask); the lens
# flare is sword_flare.gdshader (crossed diffraction grating).

const BOY_LAYER := 1 << 11       # render layer 12: the boy, unlit by the blade
const T_CRUISE := 6500.0
const T_FAST := 10000.0
const T_EMBER := 1500.0
const T_BOOST := 16000.0
const TAU_HEAT := 0.18
const TAU_COOL := 0.6
var _glow_light: OmniLight3D
var _glow_motes: GPUParticles3D
var _mote_mat: StandardMaterial3D
var _glow_mats := {}       # MeshInstance3D -> Array[Material] (emissive copies; null = no glow)
var _glow_base := {}       # MeshInstance3D -> Array[Material] (its own materials, restored)
var _glow_t := 0.0
var _flare: SwordFlare
var blade_temp := T_CRUISE
var blade_bright := 0.0
var blade_col := Color(0.8, 0.88, 1.0)
var _was_boosting := false


func _build_glow() -> void:
	var twins: Array[MeshInstance3D] = []
	for mi in sword.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var arr: Array = []
		var base: Array = []
		for si in m.mesh.get_surface_count():
			var src := m.get_active_material(si)
			base.append(m.get_surface_override_material(si))
			# only the steel glows (the brass hilt and leather grip do not)
			var sname := m.mesh.surface_get_material(si).resource_name if m.mesh.surface_get_material(si) else ""
			if sname != "" and not sname.begins_with("metal_steel") and not SWORD_PATH.contains("third_party"):
				arr.append(null)
				continue
			var g: StandardMaterial3D = (src.duplicate() as StandardMaterial3D) if src is StandardMaterial3D else StandardMaterial3D.new()
			g.emission_enabled = true
			g.emission = Color.WHITE
			g.emission_energy_multiplier = 2.0
			arr.append(g)
		_glow_mats[m] = arr
		_glow_base[m] = base
		# a twin that is never seen: the glowing steel is ready when he needs it
		var twin := MeshInstance3D.new()
		twin.mesh = m.mesh
		for si in arr.size():
			twin.set_surface_override_material(si, arr[si] if arr[si] != null else m.get_active_material(si))
		twin.visible = false
		twins.append(twin)
	for twin in twins:
		sword.add_child(twin)
	_glow_light = OmniLight3D.new()
	_glow_light.visible = false
	_glow_light.omni_range = 6.0
	_glow_light.omni_attenuation = 2.0      # inverse-square falloff
	_glow_light.light_energy = 0.0
	_glow_light.shadow_enabled = false
	_glow_light.light_cull_mask = 1          # the world, not the boy
	_glow_light.position = Vector3(0, 0.75, 0)
	sword.add_child(_glow_light)
	_glow_motes = GPUParticles3D.new()
	_glow_motes.amount = 40
	_glow_motes.lifetime = 0.7
	_glow_motes.local_coords = false
	_glow_motes.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.04, 0.6, 0.04)
	pm.emission_shape_offset = Vector3(0, 0.7, 0)
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3(0, -1.2, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	_glow_motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	# a soft round glint: untextured quads drifted past the camera as big
	# flat white squares
	var mg := Gradient.new()
	mg.set_color(0, Color(1, 1, 1, 1))
	mg.add_point(0.35, Color(1, 1, 1, 0.5))
	mg.set_color(mg.get_point_count() - 1, Color(1, 1, 1, 0))
	var mt := GradientTexture2D.new()
	mt.gradient = mg
	mt.fill = GradientTexture2D.FILL_RADIAL
	mt.fill_from = Vector2(0.5, 0.5)
	mt.fill_to = Vector2(0.5, 0.0)
	mt.width = 32
	mt.height = 32
	mm.albedo_texture = mt
	mm.proximity_fade_enabled = true
	mm.proximity_fade_distance = 0.4
	q.material = mm
	_mote_mat = mm
	_glow_motes.draw_pass_1 = q
	_glow_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sword.add_child(_glow_motes)
	_flare = SwordFlare.new()
	add_child(_flare)


## The boy's own meshes leave render layer 1 for BOY_LAYER so the blade's
## light (cull mask 1) does not light him; every camera still draws him.
func _mark_boy_layer() -> void:
	for gi in find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g == _streak or g == _trail or sword.is_ancestor_of(g) or g is CPUParticles3D or g is GPUParticles3D:
			continue
		g.layers = (g.layers & ~1) | BOY_LAYER


func _set_glow(on: bool) -> void:
	_glow_light.visible = on
	var seen := is_inside_tree() and not get_viewport().disable_3d      # (in the film's light another boy is drawn, and the engine knows nothing of this one's surfaces)
	for m in (_glow_mats if seen else {}):
		var arr: Array = _glow_mats[m]
		var base: Array = _glow_base.get(m, [])
		for si in arr.size():
			var keep: Material = base[si] if si < base.size() else null
			(m as MeshInstance3D).set_surface_override_material(si, arr[si] if (on and arr[si] != null) else keep)
	_glow_motes.emitting = on
	if not on:
		_glow_light.light_energy = 0.0
		blade_bright = 0.0
		_flare.brightness = 0.0


## Blade temperature (K) one step on: heat toward the target with TAU_HEAT,
## cool with TAU_COOL; a fresh boost starts from an ember.
static func blade_temp_step(t: float, target: float, dt: float) -> float:
	var tau := TAU_HEAT if target > t else TAU_COOL
	return target + (t - target) * exp(-dt / tau)


func _tick_glow(delta: float, speed: float) -> void:
	if _glow_light == null or not surfing:
		return
	_glow_t += delta
	var boosting := false
	var body := get_parent()
	if body is Player:
		boosting = (body as Player).surf.boosting()
	if boosting and not _was_boosting:
		blade_temp = T_EMBER
	_was_boosting = boosting
	var spd_k := smoothstep(4.0, 30.0, speed)
	var target := T_BOOST if boosting else lerpf(T_CRUISE, T_FAST, spd_k)
	blade_temp = blade_temp_step(blade_temp, target, delta)
	var c := Blackbody.color(blade_temp)
	blade_col = c
	# brightness ~ (T/T0)^1.6: steep like Stefan-Boltzmann's T^4, compressed
	var b := pow(blade_temp / T_CRUISE, 1.6) * (0.92 + 0.08 * sin(_glow_t * 5.0))
	blade_bright = b
	_glow_light.light_color = c
	_glow_light.light_energy = 1.1 * b * (0.6 + 0.4 * spd_k)
	_mote_mat.albedo_color = c
	for m in _glow_mats:
		for g in _glow_mats[m]:
			if g == null:
				continue
			(g as StandardMaterial3D).emission = c
			(g as StandardMaterial3D).emission_energy_multiplier = 1.4 * b
	# the lens flare: faint while cruising, full during the boost
	_flare.temperature = blade_temp
	_flare.brightness = clampf(smoothstep(6.0, 20.0, speed) * 0.15 + (b - 1.0) * 0.25, 0.0, 0.9)


# --- On to the sword and off it ------------------------------------------------
# He throws the takouba ahead of him, low, as he leaps; it turns flat in the
# air, he turns sideways over it and comes down on it with both feet. Off it
# he jumps down running, and the sword comes up into his hand behind him.
## His feet meet the blade this long after the button (s); the sand, after he
## leaves it.
const MOUNT_LAND := 0.40
const MOUNT_RATE := 0.75               # the leap on to it, of the pace it was made at
const OFF_LAND := 0.28
const OFF_RATE := 0.76                 # the leap off it, of the pace it was made at, until his feet are down: he falls for .37 s
const OFF_FLY := 0.38                  # s the sword is on its way up into his hand
## Nobody comes down running faster than this (m/s): off the sword at speed he
## slides on over the sand on his own feet, low and side-on as he stood on the
## blade, until he has the pace he wants or stands.
const SKID_FROM := 12.5
const SKID_CLIP := "moves/DismountSkid"
const SKID_REACH := 0.25               # s into it his feet are out for the ground
const SKID_STOP := 0.34                # s into the hard stop (RunStop) he goes over to when he comes to stand
var _off_clip := "moves/Dismount"
var skids := false                     # he slides just now ...
var furrow: Array[Vector3] = [Vector3.INF, Vector3.INF]      # ... and here his feet are in the sand
## From here on, after the button, his legs reach for the blade.
const MOUNT_REACH := 0.16
var _on_blade := 0.0                   # how much they have it
var _mount_t := -1.0
var _off_t := -1.0
var _fly := Transform3D.IDENTITY       # where the sword was let go (model space)
var _fly_mid := Vector3.ZERO
var _fly_t := -1.0
var _fly_held := [Quaternion.IDENTITY, 0.0]
const FLY_BY := Vector3(0.96, 0.10, -0.26)   # where its blade points half way: out to his right
var _want_armed := false
var _threw := false                    # it left his hand, not his back
var _rig_from := Transform3D.IDENTITY
var _dip := 0.0                        # the sword gives under him when he lands (m)
var _dip_v := 0.0
const RIG_HOME := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)


func _set_surfing(on: bool) -> void:
	if on == surfing:
		return
	surfing = on
	_v_prev = Vector3.INF
	_acc = Vector3.ZERO
	_fa = 0.0
	_fa_v = 0.0
	_fa_goal = 0.0
	_bank = 0.0
	_bank_v = 0.0
	_knee = 0.35
	_knee_v = 0.0
	_afwd_lp = 0.0
	_yaw_was = global_rotation.y if is_inside_tree() else 0.0
	_yaw_v = 0.0
	if on:
		_off_t = -1.0
		_mount_t = 0.0
		_dip = 0.0
		_dip_v = 0.0
		ride.active = false
	else:
		_set_glow(false)
		_mount_t = -1.0
		ride.active = false
		_rig_from = rig.transform
		_off_t = 0.0
		_want_armed = armed
		if loose:
			_send(sword.transform, Vector3(0.22, 0.62, 0.55))
		else:
			_hold(armed)


## The sword leaves for somewhere else, from where it is now (model space).
func _send(from: Transform3D, by: Vector3) -> void:
	_fly = from
	_fly_mid = by
	_fly_t = 0.0


func _let_go() -> void:
	var x := (global_transform.affine_inverse() * sword.global_transform) if is_inside_tree() else Transform3D.IDENTITY
	if sword.get_parent():
		sword.get_parent().remove_child(sword)
	if hang:
		hang.blade = null
	sword.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	add_child(sword)
	sword.transform = x
	if sword.is_inside_tree():
		sword.reset_physics_interpolation()
	loose = true
	# from his hand it goes low; from his back, over the shoulder
	_send(x, Vector3(0.10, 0.18, -0.30) if in_hand else Vector3(0.34, 1.55, -0.45))
	_threw = in_hand
	in_hand = false


## The sword on its way through the air, `seconds` long, to `to` (which moves
## with him). It lies flat as it turns, and its blade goes round by his right
## side. (It used to turn the shorter way; from behind him to ahead under his
## feet is half a turn, so which was shorter changed on the way and the sword
## jumped through 110 degrees in one tick.)
func _flown(to: Transform3D, seconds: float, delta: float) -> Transform3D:
	if _fly_t <= 0.0:
		_fly_held = [_fly.basis.get_rotation_quaternion(), 0.0]
	_fly_t += delta
	var k := clampf(_fly_t / seconds, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var o := _fly.origin * ((1.0 - e) * (1.0 - e)) + _fly_mid * (2.0 * e * (1.0 - e)) + to.origin * (e * e)
	var d0 := _fly.basis.y.normalized()
	var d1 := to.basis.y.normalized()
	# (which way is the shorter changes while his hand moves: from the one to the
	# other by and by, or the blade goes round by 50 degrees in one tick)
	var by := FLY_BY.normalized().slerp((d0 + d1).normalized(), smoothstep(-0.1, 0.75, d0.dot(d1)))
	var q := BoySwordPath.along(_fly_held, d0, by, d1, to.basis.get_rotation_quaternion(), BoySwordPath.evenly(d0, by, d1, e))
	return Transform3D(Basis(q), o)


## How much the sword belongs to his hand: 1 while he holds it, and on its way
## through the air from one as he throws it to nothing under his feet, or up
## again into his hand.
func handed() -> float:
	if not loose:
		return 1.0 if in_hand else 0.0
	if _fly_t < 0.0:
		return 0.0
	if _off_t >= 0.0:
		return smoothstep(0.15, 1.0, _fly_t / OFF_FLY)
	return 1.0 - smoothstep(0.0, 0.8, _fly_t * MOUNT_RATE / (MOUNT_LAND - 0.16)) if _threw else 0.0


func _tick_mount(delta: float) -> void:
	if _mount_t < 0.0:
		_play("moves/RideCruise", 0.1)          # (BoyRide lays its own pose over it)
		return
	_mount_t += delta * MOUNT_RATE
	var c := anim.get_animation("moves/Mount")
	_scrub("moves/Mount", minf(_mount_t, c.length), 0.05)
	if not loose and _mount_t >= (float(c.get_meta("throw", 0.12)) if in_hand else 0.03):
		_let_go()
	if _mount_t >= MOUNT_LAND:
		_mount_t = -1.0
		_set_glow(true)
		ride.start()
		ride.active = true
		if inertia:
			inertia.transition(0.075)
		# his weight comes on to it
		_dip_v -= 1.5
		_knee = 0.25
		_knee_v = 5.5


## True while the clip of coming off the sword is his.
func _tick_dismount(delta: float, state: String, move: float, vel: Vector3) -> bool:
	if _off_t < 0.0:
		return false
	var speed := Vector2(vel.x, vel.z).length()
	if _off_t == 0.0:
		_off_clip = SKID_CLIP if speed > SKID_FROM else "moves/Dismount"
		_air_t = 0.0
	_off_t += delta * lerpf(OFF_RATE, 1.0, smoothstep(OFF_LAND - 0.02, OFF_LAND + 0.10, _off_t))
	var skid := _off_clip == SKID_CLIP
	if skid and state == "AIR" and _air_t < 0.9:
		_air_t += delta
		_off_t = minf(_off_t, SKID_REACH)       # (the sand is not there yet)
	var c := anim.get_animation(_off_clip)
	rig.transform = _rig_from.interpolate_with(RIG_HOME, smoothstep(0.0, 0.16, _off_t))
	if loose:
		# it comes up behind him to where his hand will be (after his hand as it is
		# just now it spun round in the last moment, 34 degrees in one tick)
		var hand := global_transform.affine_inverse() * _sword_hand.global_transform * HAND_SWORD
		if sword_path:
			var there := _model_xform(skel) * skel.get_bone_global_pose(skel.find_bone("UpperChest")).orthonormalized() \
				* sword_path.in_clip(skel, c, minf(OFF_FLY * OFF_RATE, SKID_REACH if skid else c.length))
			hand = there.interpolate_with(hand, smoothstep(0.55, 1.0, (_fly_t + delta) / OFF_FLY))
		sword.transform = _flown(hand, OFF_FLY, delta)
		if _fly_t >= OFF_FLY:
			_hold(true)
	var over := _off_t >= c.length or not state in ["MOVE", "AIR"]
	if _off_t > OFF_LAND + 0.12:
		over = over or (_slows < 8.0 or speed < 3.0 if skid else move < 0.06)
	if over:
		rig.transform = RIG_HOME
		_off_t = -1.0
		if loose:
			_hold(true)
		set_armed(_want_armed)
		if skid and state == "MOVE" and move < 0.2:
			# he comes to stand over the foot that is out before him
			_stop_clip = "moves/RunStopL" + ("Sword" if armed else "")
			_stop_t = anim.get_animation(_stop_clip).length - SKID_STOP
			_play_at(_stop_clip, SKID_STOP, 0.22)
			_set_stride(1.0, Vector3.ZERO)
			return true
		return false
	_scrub(_off_clip, _off_t, 0.05)
	if skid:
		_set_stride(1.0, Vector3.ZERO)
	return true


## Whether his feet slide just now: in the skid, and when he strikes out of it
## (pinned to the sand at 15 m/s, his foot was torn loose by half a metre).
func _slides(state: String, speed: float) -> bool:
	if state in ["ATTACK", "HEAVY"]:
		return speed > SKID_FROM - 1.5 or (skids and speed > 3.5)
	return state == "MOVE" and ((_off_t > OFF_LAND and _off_clip == SKID_CLIP) or (_back_t >= 0.0 and _back_v > BACK_GRIPS))


## Each foot draws a furrow, and throws the sand up.
func _plough(speed: float) -> void:
	var body := get_parent()
	if body == null or not body.is_in_group("player") or _plant == null or _plant.shown.size() < 2:
		return
	var first := not skids
	skids = true
	if first:
		Juice.play("skid", global_position, 1.0, lerpf(-10.0, -2.0, clampf((speed - 8.0) / 16.0, 0.0, 1.0)))
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	for i in 2:
		var at: Vector3 = _plant.shown[i] - Vector3(0.0, BoyFootPlant.ANKLE_H, 0.0)
		if not first and sfx and furrow[i].distance_to(at) < 2.0:
			if sfx.has_method("plough"):
				sfx.plough(furrow[i], at)
			elif sfx.has_method("carve"):
				sfx.carve(furrow[i], at, 0.15, 0.030, 0.014, 0.0)
			else:
				sfx.groove(furrow[i], at, 0.15, 0.9)
		furrow[i] = at
	_ploughed += speed * get_physics_process_delta_time()
	if _ploughed > 0.8:
		_ploughed = 0.0
		puff(furrow[0], 8)


var _ploughed := 0.0


## The sword is in his hand or on his back from now on.
func _hold(on: bool, cut := false) -> void:
	armed = on
	_fly_t = -1.0
	_put_sword(on)
	if sword_path:
		sword_path.forget(on, cut)


func _put_sword(on: bool) -> void:
	if blade_ground:
		blade_ground.forget()
	loose = false
	in_hand = on
	if sword.get_parent():
		sword.get_parent().remove_child(sword)
	if hang:
		hang.blade = null if on else sword
	sword.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT if on or hang == null else Node.PHYSICS_INTERPOLATION_MODE_OFF
	if on:
		_sword_hand.add_child(sword)
		sword.transform = HAND_SWORD
	else:
		_sword_back.add_child(sword)
		sword.transform = hang.place if hang else BACK_SWORD
	if sword.is_inside_tree():
		sword.reset_physics_interpolation()


var _yaw_was := 0.0
var _yaw_v := 0.0                      # how fast he turns (rad/s, + = left)
var _arms := 0.0
var _swing := 0.0
var _air_to := 0.0                     # how much of the jump's pose he is to have (eased twice: BoyRide's `air` follows it)
var _look := Vector2.ZERO


func _surf_pose(delta: float, info: Dictionary) -> void:
	var body := get_parent() as Node3D
	var v := Vector3.ZERO
	if body is CharacterBody3D:
		v = (body as CharacterBody3D).velocity
	if _v_prev == Vector3.INF or delta <= 0.0:
		_v_prev = v
	var a_raw := (v - _v_prev) / maxf(delta, 0.0001)
	_v_prev = v
	# measured acceleration, low-passed (~10 Hz: the terrain and the hover
	# substeps make the raw derivative noisy)
	_acc = _acc.lerp(a_raw.limit_length(60.0), 1.0 - exp(-10.0 * delta))
	var load := clampf((_acc.y + RIDER_G) / RIDER_G, 0.0, 3.5)
	var a_loc := global_basis.orthonormalized().inverse() * _acc
	var a_fwd := -a_loc.z          # models face -Z
	var a_right := a_loc.x
	var speed := Vector3(v.x, 0, v.z).length()
	var fly_h := 0.0               # how far over its hover the board is
	var ride_h := SwordSurf.RIDE
	var boosting := false
	if body is Player:
		var sf: SwordSurf = (body as Player).surf
		ride_h = sf.ride
		fly_h = sf.ride - SwordSurf.RIDE
		boosting = sf.boosting()
	var air := load < 0.5
	var g_eff := RIDER_G * maxf(load, 0.6)
	# the lean that carries the turn (tan = a_lat / g), nearly all of it: he
	# is the camera's subject, and the skater's body reads it without falling
	var bank_goal := 0.0 if air else clampf(atan2(a_right, g_eff) * 0.85, -0.66, 0.66)
	var fa_goal := 0.0 if air else clampf(atan2(a_fwd, g_eff) * 0.85, -0.4, 0.4)
	fa_goal -= 0.22 * surf_brake    # brake: sit back on the tail
	_fa_goal = lerpf(_fa_goal, fa_goal, 1.0 - exp(-delta / FA_REACT))
	# inertia acts on CHANGES of acceleration (high-pass, ~0.3 s): the snap
	# back on a kick, without cancelling the steady lean into a long push
	_afwd_lp = lerpf(_afwd_lp, a_fwd, 1.0 - exp(-delta / 0.3))
	var a_kick := a_fwd - _afwd_lp
	# the board's attitude against his own: the slope's pitch and roll
	var rel := global_basis.orthonormalized().inverse() * board_world if has_board else Basis.IDENTITY
	var down := asin(clampf(rel.z.y, -1.0, 1.0))          # + = the nose points downhill
	# how deep he goes: tall on the flat, lower with speed, on a steep face,
	# in a hard turn, under the blade's push and when he brakes
	var knee_goal := 0.16 + 0.28 * smoothstep(4.0, 20.0, speed) + 0.24 * smoothstep(0.17, 0.52, absf(down)) + (0.30 if _bank > 0.0 else 0.48) * absf(_bank) + (0.24 if boosting else 0.0) + 0.22 * surf_brake
	var n := 3
	var h := delta / n
	for i in n:
		var fa_acc := FA_W * FA_W * (_fa_goal - _fa) - 2.0 * FA_Z * FA_W * _fa_v - (0.0 if air else FA_PASSIVE * a_kick / RIDER_L)
		_fa_v += fa_acc * h
		_fa += _fa_v * h
		var b_acc := BANK_W * BANK_W * (bank_goal - _bank) - 2.0 * BANK_Z * BANK_W * _bank_v
		_bank_v += b_acc * h
		_bank += _bank_v * h
		# the load itself presses the knees (landings, hollows) and a crest
		# lets them go
		var k_acc := KNEE_W * KNEE_W * (knee_goal - _knee) - 2.0 * KNEE_Z * KNEE_W * _knee_v + clampf(load - 1.0, -0.5, 2.0) * 46.0
		_knee_v += k_acc * h
		_knee += _knee_v * h
		# the sword under him gives and comes back
		_dip_v += (-15.0 * 15.0 * _dip - 2.0 * 0.32 * 15.0 * _dip_v) * h
		_dip += _dip_v * h
	_fa = clampf(_fa, -0.5, 0.5)
	_bank = clampf(_bank, -0.7, 0.7)
	_knee = clampf(_knee, 0.0, 1.0)
	_dip = clampf(_dip, -0.12, 0.06)
	# how fast he turns, and how that changes
	var yaw := global_rotation.y
	var yv := clampf(angle_difference(_yaw_was, yaw) / maxf(delta, 0.0001), -4.0, 4.0)
	_yaw_was = yaw
	var was := _yaw_v
	_yaw_v = lerpf(_yaw_v, yv, 1.0 - exp(-9.0 * delta))
	_swing = lerpf(_swing, clampf((_yaw_v - was) / maxf(delta, 0.0001) * 0.09, -0.55, 0.55), 1.0 - exp(-7.0 * delta))
	# --- the pose
	var ez := 1.0 - exp(-7.0 * delta)
	_arms = lerpf(_arms, clampf(smoothstep(0.12, 0.5, absf(_bank)) * 0.8 + absf(_fa_goal - _fa) * 1.6 + 0.5 * surf_brake + absf(_bank_v) * 0.1, 0.0, 1.0), ez)
	ride.crouch = _knee
	ride.arms = _arms
	ride.fa = _fa
	ride.bank = _bank
	ride.swing = _swing
	# the jump: weight and phase from the flight itself
	var up := smoothstep(0.12, 0.6, fly_h) if has_board else (1.0 if air else 0.0)
	_air_to = lerpf(_air_to, up, 1.0 - exp(-14.0 * delta))
	ride.air = lerpf(ride.air, _air_to, 1.0 - exp(-14.0 * delta))
	# (touching down he stays as he came down while the jump goes out of him:
	# his fall's speed is gone in one step, and the pose went back in time with
	# it, his left hand by 10 cm)
	var phase := clampf(0.755 - v.y * (0.022 if v.y > 0.0 else 0.032), 0.60, 1.0)
	if ride.air < 0.05:
		ride.air_u = phase
	elif up < ride.air:
		ride.air_u = maxf(ride.air_u, phase)
	else:
		ride.air_u = move_toward(ride.air_u, phase, 2.5 * delta)
	# where he looks: into the turn, down the slope; a foe takes his eyes
	var want := Vector2(clampf(_yaw_v * 0.42, -0.75, 0.75), clampf(-down * 0.45, -0.35, 0.2))
	var foe: Vector3 = info.get("look_at", Vector3.INF)
	if foe != Vector3.INF:
		var to := global_basis.orthonormalized().inverse() * (foe - global_position)
		want = want.lerp(Vector2(clampf(atan2(-to.x, -to.z), -1.1, 1.1), clampf(atan2(to.y - 1.2, Vector2(to.x, to.z).length()), -0.4, 0.3)), 0.8)
	_look = _look.lerp(want, 1.0 - exp(-5.0 * delta))
	ride.look = _look
	ride.on = smoothstep(0.0, 1.0, _on_blade)
	# --- his feet are on the blade; the whole body leans about them
	var edge_b := rel * Basis(Vector3(0, 0, 1), -_bank * 0.7)
	var centre := Vector3(0, BOARD_AT.y + _dip, 0)
	# (the blade as it lies: its nose comes up as he leans back, turning about the
	# place between his feet, and they go with it. It turned about its grip, and
	# his feet did not: the front one hung up to 6 cm over it)
	var flat_b := edge_b * Basis(Vector3.RIGHT, -_fa * 0.15)
	var board_x := Transform3D(flat_b * Basis(Vector3.RIGHT, -PI / 2), centre + flat_b * Vector3(0, 0, BOARD_AT.z))
	# (on his way up he leans with it by and by: all at once, as he landed, it
	# threw his hips 11 cm forward)
	var with := 1.0 if _mount_t < 0.0 else smoothstep(0.1, MOUNT_LAND, _mount_t)
	var tilt := Basis(Vector3(0, 0, 1), -_bank * with) * Basis(Vector3.RIGHT, (-_fa * 0.6 - down * 0.3) * with)
	if _mount_t >= 0.0:
		# on the way up: the push-off foot is still on the sand, then he
		# rises over the blade and comes down on it
		var hop := 0.15 * sin(PI * clampf((_mount_t - 0.08) / (MOUNT_LAND - 0.08), 0.0, 1.0))
		var low := -maxf(ride_h, 0.0) * (1.0 - smoothstep(0.03, 0.15, _mount_t))
		rig.transform = Transform3D(tilt * RIG_HOME.basis, Vector3(0, low + hop + RIDE_FLOOR * smoothstep(0.1, 0.3, _mount_t), 0))
		if _plant:
			_plant.sand = low
		if loose:
			sword.transform = _flown(board_x, (MOUNT_LAND - 0.12 - 0.04 if _threw else MOUNT_LAND - 0.08) / MOUNT_RATE, delta)
	else:
		rig.transform = Transform3D(tilt * RIG_HOME.basis, Vector3(0, RIDE_FLOOR + _dip, 0))
		sword.transform = _flown(board_x, 0.1, delta) if _fly_t >= 0.0 and _fly_t < MOUNT_LAND / MOUNT_RATE else board_x
	_foot_l.position = centre + flat_b * Vector3(FOOT_X, FOOT_Y - BOARD_AT.y, -STANCE)
	_foot_r.position = centre + flat_b * Vector3(FOOT_X, FOOT_Y - BOARD_AT.y, STANCE)
	# the knees go the way the skater's do, a little apart
	_knee_l.position = _knee_at("LeftLowerLeg") + Vector3(0.35, 0.05, -0.12)
	_knee_r.position = _knee_at("RightLowerLeg") + Vector3(0.35, 0.05, 0.10)
	foot_keep.board_up = global_basis.orthonormalized() * flat_b.y
	foot_keep.board_nose = global_basis.orthonormalized() * -flat_b.z
	rider_debug = {"a_fwd": a_fwd, "a_right": a_right, "load": load, "fa": _fa, "fa_goal": _fa_goal, "bank": _bank, "knee": _knee, "air": ride.air, "arms": _arms, "down": down, "dip": _dip}
	_tick_glow(delta, speed)
	_tick_streak(delta, speed)


func _knee_at(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	return global_transform.affine_inverse() * (skel.global_transform * skel.get_bone_global_pose(i).origin) if i >= 0 and is_inside_tree() else Vector3.ZERO


# --- Gait: speed matching + stride warping ----------------------------------
# The feet only stay put if the clip's own ground speed matches the body's.
# Each gait clip's natural speed is measured from its planted foot (median
# backward speed of a foot on the ground in model space). What is left over
# is shared as a person shares it: with speed the steps grow longer AND
# quicker. For a ratio q = v / v_clip,
#   stride = STRIDE_LONG q^STRIDE_POW (within STRIDE_RANGE),   rate = q / stride
# the longer steps by stride warping (UE5 Animation Warping): the feet are
# spread along the velocity about the hips, and BoyFootPlant pins them where
# they land.
# The clips are recordings of people walking, jogging and running (tools/
# moves), the takouba trailing low behind him; all of them begin in the same
# step, so from one to the next the step goes on (KEEP_STEP).
## Walk below, jog, run above (m/s), and how far a pace reaches over its edge.
const JOG_FROM := 1.6
const RUN_FROM := 3.6
const PACE_HYST := 0.2
const RATE_WALK := Vector2(0.7, 1.7)
const RATE_RUN := Vector2(0.6, 1.25)
## (owner: "Kid animations are too fast", "slower legs": long steps, and more of
## a higher speed goes into them than into quicker legs)
## ... and from one move into the next he takes so much longer.
const EASE := 1.4
const STRIDE_LONG := 1.05              # (at a run; a walk has its own steps)
const STRIDE_POW := 0.55
const STRIDE_WALK := 0.45
const STRIDE_RANGE := Vector2(0.55, 1.36)
const KEEP_STEP: Array[String] = ["moves/Walk", "moves/WalkSword", "moves/GuardWalk", "moves/BlockWalk", "moves/Jog", "moves/JogSword", "moves/Run", "moves/RunSword", "moves/Sprint", "moves/SprintSword"]
const SIDE_STEP: Array[String] = ["moves/GuardStrafeR", "moves/GuardStrafeL"]
## Where in the round he starts from standing: the first step goes out.
const FIRST_STEP := 0.16
## Faster than this he leaps and lands running, and brakes when he lets go.
const LEAP_FROM := 2.0
const LAND_RATE := 0.95
const JUMP_CLIP := "moves/JumpUp"
var _leap_clip := ""
## Falling faster than this (m/s) he lands deep in his knees; slower than that
## he goes, on both feet; and he runs on out of it after so long at the earliest (s).
const LANDS_DEEP := 3.0
const LANDS_STILL := 1.2
const LANDS_LEAST := 0.10
var _landed_t := 0.0
const STOP_FROM := 2.6
const BRAKES_FROM := 8.0               # m/s2
const STOP_AT := Vector2(0.24, 0.32)   # s into the clip: the braking foot is on its way out / comes down
var _pace := 0                         # 0 walk, 1 jog, 2 run, 3 sprint
var _air_t := 0.0
var _leap_v := 0.0
var _stop_t := 0.0
var _stop_clip := ""
var _was_v := 0.0
var _slows := 0.0                      # how fast he loses speed (m/s2)
# --- on guard: a foe is near, the takouba comes up before him in both hands
const GUARD_IN := 6.0
const GUARD_OUT := 8.0
const GUARD_KEEP := 0.8
const GUARD_LOCKED := 4.0            ## (whom he keeps his eye on is met on guard from so much farther off)
var on_guard := false
var _guard_t := 0.0


func _tick_guard(delta: float, info: Dictionary, vel: Vector3) -> void:
	var foe := float(info.get("foe", INF))
	if foe < (GUARD_OUT if on_guard else GUARD_IN) + (GUARD_LOCKED if info.get("locked", false) else 0.0):
		_guard_t = GUARD_KEEP
	else:
		_guard_t = maxf(0.0, _guard_t - delta)
	on_guard = armed and _guard_t > 0.0
	var v := Vector2(vel.x, vel.z).length()
	_slows = lerpf(_slows, (_was_v - v) / maxf(delta, 1e-4), 0.5)
	_was_v = v
	_windup = float(info.get("windup", 0.28))


## Out of a run he brakes: a foot out before him, the weight behind it, then
## upright. The body itself stops within a few steps' time (GROUND_DECEL); the
## recorded stop is what his legs and trunk do meanwhile. True while it is his.
func _brakes(delta: float, speed: float) -> bool:
	if _brace_t > 0.0:                         # (he had the sword up and lets it down again)
		var at := anim.current_animation_position if anim_name == _stop_clip else 0.0
		var stop := _stop_clip.replace("StopBlock", "RunStop") + "Sword"
		_stop_t = _brace_t if at > 0.0 and speed > 0.5 and anim.has_animation(stop) else 0.0
		_brace_t = 0.0
		if _stop_t > 0.0:
			_stop_clip = stop
			_play_at(stop, at, 0.18)
	if _stop_t > 0.0:
		_stop_t -= delta
		if _slows < 6.0 and speed > 1.2:       # he goes on after all
			_stop_t = 0.0
			return false
		_play(_stop_clip, 0.12)
		_set_stride(1.0, Vector3.ZERO)
		return true
	if _slows > BRAKES_FROM and speed > STOP_FROM and _pace >= 1 and gait_dir == 0 and not on_guard and anim_name in KEEP_STEP:
		# the foot that comes forward next takes it, from where it is in its swing.
		# (Always begun at the first of the recorded braking steps, he had come to
		# rest before the last one and then went down on his haunches for nothing;
		# and the foot behind him flew round by the side)
		var ph := fposmod(anim.current_animation_position / maxf(anim.current_animation_length, 0.01) - BACK_STEP, 1.0)
		var at := lerpf(STOP_AT.x, STOP_AT.y, fposmod(ph, 0.5) * 2.0)
		_stop_clip = "moves/RunStop" + ("R" if ph >= 0.5 else "L") + ("Sword" if armed else "")
		_stop_t = anim.get_animation(_stop_clip).length - at
		_play_at(_stop_clip, at, 0.12)
		return true
	return false


# --- he blocks: the takouba up across before his brow, his left palm flat behind
# the blade, low in his knees. (The library's block is a shield bearer's: he held
# out an empty left hand, and the sword hung from the other one into the sand.)
# On the feet of his own guard, either foot ahead; a blow drives the blade towards
# his face and him into his knees (Blocked); he throws one off (Parry). Out of a
# run he brakes into it with the recorded hard stop (StopBlock), or he slid along
# on his knees; and he walks with the sword up (BlockWalk).
const BLOCKS: Array[String] = ["moves/Block", "moves/BlockR", "moves/Blocked", "moves/BlockedR", "moves/Parry", "moves/StopBlockL", "moves/StopBlockR", "moves/BlockWalk"]
const GUARD_UP := 0.36                       # s: the blade comes up before him
const BLOCK_SEEN := 0.30                     # s: so much of a caught blow is always seen
const BLOCK_WALKS := Vector2(0.25, 0.40)     # m/s: he stops, he sets off
const BLOCK_STEP := 0.10                     # where in the walk his right foot leaves the sand behind him
const PALM_OFF := Vector2(0.12, 0.22)        # s into the parry: the palm leaves the blade, on its way to the hilt
var _brace_t := 0.0                          # s left of braking into it
var _block_side := ""                        # "R": his right foot is ahead
var _with_blade_up := false                  # (for _gait)


func _blocks(delta: float, vel: Vector3, entered: bool, out_of_move: bool) -> void:
	var speed := Vector2(vel.x, vel.z).length()
	if entered:
		_brace_t = 0.0
		# the same button only tapped is a roll: until that is decided he goes
		# down in his knees, which begins either, and the sword stays where it is
		# (or it went up and down again before every roll)
		_duck_t = DUCK_TIME if out_of_move else 0.0
		if armed and out_of_move and _braces(speed):
			return
		if _duck_t > 0.0 and not armed:
			anim_name = ""
	if _brace_t > 0.0:
		_brace_t -= delta
		_duck_t = maxf(_duck_t - delta, 0.0)
		if _brace_t > 0.0:
			_play(_stop_clip, 0.12)
			_set_stride(1.0, Vector3.ZERO)
			return
		_pace = 0
	if _plant:
		_plant.stance = Vector2.ONE                # (a fighter's stance, not a child's at ease)
	if not armed:
		_duck_t -= delta
		if _duck_t > 0.0:
			_play("Roll", 0.13, DUCK_PACE)
		else:
			_play("Guarding", 0.12, _with_breath("Guarding"))
	elif speed > (BLOCK_WALKS.x if anim_name == "moves/BlockWalk" else BLOCK_WALKS.y):
		_with_blade_up = true
		_gait(speed, false, vel)
		_with_blade_up = false
	else:
		if not anim_name in ["moves/Block", "moves/BlockR"]:
			_block_side = _foot_ahead()
		_pace = 0
		_set_stride(1.0, Vector3.ZERO)
		_play("moves/Block" + _block_side, 0.16, _with_breath("moves/Block"))
	_duck_t = maxf(_duck_t - delta, 0.0)


## Out of a run (or out of stopping from one): the foot that comes forward next
## takes it, as in `_brakes`.
func _braces(speed: float) -> bool:
	var side := ""
	var at := 0.0
	if _stop_t > 0.0 and anim_name == _stop_clip:
		side = "R" if _stop_clip.begins_with("moves/RunStopR") else "L"
		at = anim.current_animation_position
	elif speed > STOP_FROM and anim_name in KEEP_STEP:
		var ph := fposmod(anim.current_animation_position / maxf(anim.current_animation_length, 0.01) - BACK_STEP, 1.0)
		side = "R" if ph >= 0.5 else "L"
		at = lerpf(STOP_AT.x, STOP_AT.y, fposmod(ph, 0.5) * 2.0)
	else:
		return false
	_stop_t = 0.0
	_stop_clip = "moves/StopBlock" + side
	_brace_t = anim.get_animation(_stop_clip).length - at
	if _brace_t <= 0.0:
		return false
	_block_side = "R" if side == "R" else ""
	_play_at(_stop_clip, at, 0.12)
	_set_stride(1.0, Vector3.ZERO)
	return true


## "R" if his right foot is the one ahead.
func _foot_ahead() -> String:
	if _plant == null or _plant.shown.size() < 2:
		return ""
	return "R" if (_plant.shown[1] - _plant.shown[0]).dot(-global_basis.z) > 0.0 else ""


## How far his left palm is behind the blade, 0..1 (the film's boy, tests).
func palm_on_blade() -> float:
	if not armed or not anim_name in BLOCKS:
		return 0.0
	var on := smoothstep(0.6, 1.0, sword_path.u)
	return on * (1.0 - smoothstep(PALM_OFF.x, PALM_OFF.y, anim.current_animation_position)) if anim_name == "moves/Parry" else on


# --- he turns back at a run: a foot out ahead, he sinks over it, comes round
# on it and pushes off the other way (a recorded runner). The clip has the turn
# taken out; how far round he is at each moment is its meta "way", and the model
# turns by that, not with the body's yaw, which is round in a tenth of a second.
const BACK_FROM := 2.6                 # m/s
const BACK_GRIPS := 2.5                # his feet slide until he is as slow as this, then they hold
const BACK_LEAD := 0.2                 # s of the clip before that: the half stride that leads up to it
const BACK_STEP := 0.46                # where in the run his right foot comes down (his left one half a round later)
var _back_t := -1.0                    # how far into the clip he is (s; < 0: he does not turn back)
var _back_rate := 2.0
var _back_clip := ""
var _back_yaw := 0.0                   # the way he faced
var _back_by := 0.0                    # how far he goes round, + to his left
var _back_old := Vector3.ZERO          # the way he went
var _back_go := Vector3.ZERO           # the way he wants to go
var _back_v := 0.0                     # how fast he still goes the old way
## He enters the recording in the middle of a half stride, where the body
## already comes round as fast as it will: that speed he takes up within a few
## steps (it was there in one, and flung the foot behind him 13 cm aside).
const BACK_TAKES := 0.06
var _back_off := Vector3.ZERO          # in x: how far he still is behind the recording's way round, and how fast he catches up
var _back_off_v := Vector3.ZERO


func _turns_back(delta: float, vel: Vector3, want: Vector3) -> bool:
	var v := Combat.flat(vel)
	var begins := _back_t < 0.0
	if begins:
		if v.length() < BACK_FROM or want.length() < 0.3 or v.normalized().dot(want.normalized()) > -0.5 or _pace < 1 or gait_dir != 0:
			return false
		if not (anim_name in KEEP_STEP or _stop_t > 0.0):
			return false
		# the foot that comes forward next takes it: on the right one he goes
		# round to his left. Not the long way, if one way is much the shorter
		var ph := fposmod(anim.current_animation_position / maxf(anim.current_animation_length, 0.01) - BACK_STEP, 1.0)
		var right := ph >= 0.5
		var lead := fposmod(ph, 0.5) * 2.0      # how much of that half stride is behind him
		if _stop_t > 0.0:
			right = _stop_clip.begins_with("moves/RunStopR")
			lead = 1.0
		_back_yaw = Combat.yaw_for(v)
		var d := angle_difference(_back_yaw, Combat.yaw_for(want))
		if absf(d) < deg_to_rad(150.0) and right != (d > 0.0):
			right = d > 0.0
			lead = 0.0
		_back_by = fposmod(d, TAU) if right else -fposmod(-d, TAU)
		_back_old = v.normalized()
		_back_go = want.normalized()
		_back_clip = "moves/TurnBack" + ("R" if right else "L") + ("Sword" if armed else "")
		_back_t = BACK_LEAD * lead
		_back_rate = (anim.get_animation(_back_clip).length - BACK_LEAD) / Player.turn_time(v.length())
		_stop_t = 0.0
		_play_at(_back_clip, _back_t, 0.18, _back_rate)
	elif want.length() < 0.3 or want.normalized().dot(_back_go) < 0.5:
		_back_t = -1.0                      # he thought better of it
		return false
	_back_t += delta * _back_rate
	_back_v = v.dot(_back_old)
	var whole := anim.get_animation(_back_clip).length
	if _back_t >= whole:
		_back_t = -1.0
		return false
	var way: Array = anim.get_animation(_back_clip).get_meta("way")
	var x := _back_t / whole * (way.size() - 1)
	var i := mini(int(x), way.size() - 2)
	var there := _back_yaw + _back_by * lerpf(way[i], way[i + 1], x - i)
	var turns_v := _back_by * (float(way[i + 1]) - float(way[i])) * (way.size() - 1) / whole * _back_rate
	if begins:
		_back_off = Vector3(wrapf(_looked - there, -PI, PI), 0.0, 0.0)
		_back_off_v = Vector3(_looked_v - turns_v, 0.0, 0.0)
	var d_ := BoyInertia.decay(_back_off, _back_off_v, BACK_TAKES, delta)
	_back_off = d_[0]
	_back_off_v = d_[1]
	_round.x = wrapf(there + _back_off.x - _way, -PI, PI)
	_round_v.x = turns_v + _back_off_v.x - _way_v
	rotation.y = _round.x
	_play(_back_clip, 0.12, _back_rate)
	_set_stride(1.0, Vector3.ZERO)
	return true


var _stand_t := 0.0                    # how long he has stood (s)


## He stands: on guard, or easy with the blade down, or with empty hands. (At
## ease the clips' fighter's stance, 55 cm from foot to foot, is a child's: 21.)
const AT_EASE := Vector2(0.42, 0.33)
func _stand() -> void:
	_set_stride(1.0, Vector3.ZERO)
	_pace = 0
	if _plant:
		_plant.stance = Vector2.ONE if on_guard else AT_EASE
	if on_guard:
		_keep_guard()
	elif armed:
		_play("moves/IdleSword", 0.25, _with_breath("moves/IdleSword"))
	else:
		_play("LightIdle", 0.25, _with_breath("LightIdle"))


## Standing he sways once with each breath: quick after a run, then calmer. (At
## the clips' own pace he bobbed 42 times a minute, a boxer before the bell.)
func _with_breath(clip: String) -> float:
	return (weight.breaths() if weight else BoyWeight.BREATH.x) * anim.get_animation(clip).length


## The recording of the guard holds still for one breath, then takes the blade
## across and back within a second: in a loop, every 2.5 s, that was a twitch.
## He keeps to the still part (he stands the same at both its ends), and every
## few breaths he shifts his guard, slowly.
const STILL := Vector2(0.53, 2.003)
const STILL_PACE := Vector2(0.41, 0.8)    # rested, out of breath
const SHIFT_PACE := Vector2(0.4, 0.55)
const SHIFT_AFTER := 3
var _breaths := 0

func _keep_guard() -> void:
	var out: float = weight.exertion if weight else 0.0
	var clip := "moves/Guard"
	if anim_name != clip or not anim.is_playing():
		_breaths = 0
		_play_at(clip, STILL.x, 0.2, lerpf(STILL_PACE.x, STILL_PACE.y, out))
		return
	var at := anim.current_animation_position
	if at > STILL.y and _breaths < SHIFT_AFTER:
		_breaths += 1
		at -= STILL.y - STILL.x
		anim.seek(at)
	elif at < STILL.x:
		_breaths = 0
	var still := at >= STILL.x and at <= STILL.y
	var pace := STILL_PACE if still else SHIFT_PACE
	anim.speed_scale = lerpf(pace.x, pace.y, out)


static var _speed_cache := {}
var gait_rate := 1.0
var gait_stride := 1.0


## Natural ground speed of a looping gait clip (m/s at play rate 1): how fast a
## foot goes back under him while it carries him. (A runner comes down on the
## ball of his foot: for the jog no ankle was ever as low as a walker's, 1 m/s
## was taken for it, and his legs went at 1.6 times their pace. And a walker's
## ankle stands still while he rolls over heel and toes: the middle of the step
## is what counts.)
func clip_speed(clip: String) -> float:
	if _speed_cache.has(clip):
		return _speed_cache[clip]
	var a := anim.get_animation(clip) if anim else null
	if a == null:
		return 1.0
	var prev_clip := anim.current_animation
	var prev_t := anim.current_animation_position
	var mx := _model_xform(skel)
	var ids := [skel.find_bone("LeftFoot"), skel.find_bone("RightFoot")]
	var n := 96
	var vs: Array[float] = []
	var at: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var low := [INF, INF]
	anim.play(clip, 0.0)
	for i in n + 1:
		anim.seek(a.length * float(i) / n, true)
		for f in 2:
			var p := mx * skel.get_bone_global_pose(ids[f]).origin
			at[f].append(p)
			low[f] = minf(low[f], p.y)
	var stand := [0.0, 0.0]
	for f in 2:
		var round_ := Vector2.ZERO
		for i in n:
			round_ += Vector2.from_angle(TAU * i / n) * (1.0 - smoothstep(0.01, 0.06, at[f][i].y - float(low[f])))
		stand[f] = fposmod(round_.angle() / TAU, 1.0)
	_stand_cache[clip] = Vector2(stand[0], stand[1])
	for f in 2:
		for i in n:
			var p := at[f][i]
			var q := at[f][i + 1]
			if p.y < low[f] + 0.02 and q.y < low[f] + 0.02:
				vs.append(Vector2(q.x - p.x, q.z - p.z).length() * n / a.length)
	vs.sort()
	var v := vs[vs.size() * 13 / 20] if vs.size() > 4 else 1.0
	_speed_cache[clip] = v
	if prev_clip != "":
		anim.play(prev_clip, 0.0)
		anim.seek(prev_t, true)
	return v


## When in its round each foot of a clip stands, the middle of it: left, right
## (read off together with its speed).
var _stand_cache := {}


## Where another clip has his feet as this one has them now: between the same
## two stands, as far along. A side step used to begin anew each time he went
## over to it: he changed his mind three times a second between forward and
## sideways, and both feet hung ten centimetres over the sand.
func _same_step(from: String, to: String, at: float) -> float:
	clip_speed(from)
	clip_speed(to)
	if not (_stand_cache.has(from) and _stand_cache.has(to)):
		return FIRST_STEP
	var a: Vector2 = _stand_cache[from]
	var b: Vector2 = _stand_cache[to]
	var half := clampf(fposmod(a.y - a.x, 1.0), 0.05, 0.95)          # from the left foot's stand to the right one's
	var q := fposmod(at - a.x, 1.0)
	if q < half:
		return fposmod(b.x + q / half * fposmod(b.y - b.x, 1.0), 1.0)
	return fposmod(b.y + (q - half) / (1.0 - half) * fposmod(b.x - b.y, 1.0), 1.0)


## Directional gaits: the travel direction relative to where he faces picks
## the nearest clip direction (forward, side step right / left, the forward
## walk played backward); BoyOrientWarp turns the legs by what is left.
## Quadrants switch with HYST of hysteresis, and only when he has gone that way
## for DIR_WAIT s, so he does not dither.
const DIR_HYST := deg_to_rad(12.0)
const DIR_WAIT := 0.12
var _dir_want := 0
var _dir_since := 0.0
var gait_dir := 0           # 0 fwd, 1 right, -1 left, 2 back
var _dir_was := 0           # (which it was a step ago: without it the hysteresis forgot at once where he came from, and he dithered)
var gait_delta := 0.0


func _gait_dir(theta: float) -> int:
	var centres := {0: 0.0, 1: PI * 0.5, -1: -PI * 0.5, 2: PI}
	var keep := absf(angle_difference(theta, centres[gait_dir])) <= PI * 0.25 + DIR_HYST
	if keep:
		_dir_want = gait_dir
		return gait_dir
	var best := 0
	var bd := INF
	for k in centres:
		var d := absf(angle_difference(theta, centres[k]))
		if d < bd:
			bd = d
			best = k
	if best != _dir_want:
		_dir_want = best
		_dir_since = _t
	return best if _t - _dir_since >= DIR_WAIT or not (anim_name in KEEP_STEP or anim_name in SIDE_STEP) else gait_dir


## On guard, at a walk, he goes every way on the same recorded steps: his hips
## turn toward the way as far as HIPS_MOST, his feet go the rest of the way
## round under him (BoyFootPlant.round_way), his chest stays with his foe. So
## people circle each other; the side steps of the clip set are a hop, and at
## this pace a hop in slow motion. Behind him he walks backward; which of the
## two it is changes only well past the side (CIRCLE_OVER).
const CIRCLES_TO := 2.4                      # (m/s)
const HIPS_MOST := deg_to_rad(50.0)
const CIRCLE_OVER := deg_to_rad(112.0)


func _circle_dir(theta: float) -> void:
	var was := gait_dir
	if gait_dir == 2:
		if absf(angle_difference(theta, PI)) > CIRCLE_OVER:
			gait_dir = 0
	elif gait_dir == 0:
		if absf(theta) > CIRCLE_OVER:
			gait_dir = 2
	else:
		gait_dir = 2 if absf(theta) > PI * 0.6 else 0
	if was != gait_dir and anim_name in ["moves/GuardWalk", "moves/BlockWalk"] and absf(wrapf(theta, -PI, PI)) < PI * 0.9:
		# his hips come round to the other side: carried over like a new clip
		if orient:
			orient.cut()
		if inertia and use_inertia:
			inertia.transition(0.18 * 0.6 * EASE)


## Setting off he takes the pace he is about to have, not one after the other: in
## a quarter of a second he went through a walk, a jog and a run, and the sword
## arm wagged with each of them.
const SETS_OFF := 3.9                  # (m/s: so much faster he will be in a moment)


func _gait(speed: float, sprinting: bool, vel: Vector3, heading_for := 0.0) -> void:
	var clip: String
	var lim: Vector2
	# travel relative to facing: 0 ahead, + to his right
	var fwd := Combat.flat(-global_basis.z).normalized()
	var flat := Vector3(vel.x, 0, vel.z)
	var theta := 0.0
	if flat.length() > 0.05:
		theta = fwd.signed_angle_to(flat.normalized(), Vector3.DOWN)
	gait_dir = _dir_was
	var circles := (on_guard or _with_blade_up) and not sprinting and speed < CIRCLES_TO and anim.has_animation("moves/GuardWalk")
	if circles:
		_circle_dir(theta)
	else:
		gait_dir = 0 if sprinting else _gait_dir(theta)
	# the pace: walk, jog, run by speed; on guard he steps, up to a jog
	var jog_from := JOG_FROM + (0.9 if on_guard else 0.0)
	if sprinting:
		_pace = 3
	elif gait_dir != 0 or _with_blade_up:
		_pace = 0
	else:
		# (only while he gathers speed: along a wall he goes slower than he wants)
		var gathers := not on_guard and (_slows < -2.0 or not (anim_name in KEEP_STEP or anim_name in SIDE_STEP))
		var soon := maxf(speed, minf(heading_for, speed + SETS_OFF)) if gathers else speed
		var up := 0 if soon < jog_from else (1 if soon < RUN_FROM else 2)
		var edge := jog_from if mini(up, mini(_pace, 2)) == 0 else RUN_FROM
		if up != _pace and (_pace == 3 or absf(up - _pace) > 1 or absf(soon - edge) > PACE_HYST):
			_pace = up
	var sign_ := 1.0
	if gait_dir == 1 or gait_dir == -1:
		clip = "moves/GuardStrafeR" if gait_dir == 1 else "moves/GuardStrafeL"
		if not armed:
			clip = "LightStrafeR" if gait_dir == 1 else "LightStrafeL"
			if not anim.has_animation(clip):
				clip = "HeavyStrafeR" if gait_dir == 1 else "HeavyStrafeL"
		# a side step is already wide: no stretching it (stride warping past
		# 1 splayed the leg out), and a measured cadence (owner: slower legs)
		lim = Vector2(RATE_WALK.x, 1.2)
	elif _pace == 0:
		clip = "moves/BlockWalk" if _with_blade_up else ("moves/GuardWalk" if on_guard else ("moves/WalkSword" if armed else "moves/Walk"))
		lim = RATE_WALK if gait_dir == 0 else Vector2(RATE_WALK.x, 2.0)
	else:
		clip = ["", "moves/Jog", "moves/Run", "moves/Sprint"][_pace] + ("Sword" if armed else "")
		lim = RATE_RUN
	if gait_dir == 2:
		sign_ = -1.0
	gait_delta = angle_difference({0: 0.0, 1: PI * 0.5, -1: -PI * 0.5, 2: PI}[gait_dir], theta)
	if orient:
		orient.delta = clampf(gait_delta, -HIPS_MOST, HIPS_MOST) if circles else gait_delta
		if _plant:
			_plant.round_way = gait_delta - orient.delta
	var nat := clip_speed(clip)
	var q := speed / maxf(nat, 0.05)
	var r := clampf(pow(q, STRIDE_WALK) if _pace == 0 else STRIDE_LONG * pow(q, STRIDE_POW), STRIDE_RANGE.x, STRIDE_RANGE.y)
	if gait_dir == 1 or gait_dir == -1:
		r = minf(r, 1.0)
	gait_rate = clampf(q / r, lim.x, lim.y)
	# in a fight (on guard, walking pace) the cadence stays slow and heavy:
	# the rate is held down and the steps lengthen a little instead
	if (on_guard or _with_blade_up) and _pace == 0 and gait_dir != 1 and gait_dir != -1:
		gait_rate = minf(gait_rate, 1.32)
	# (from standing, or up out of a roll, his body takes a moment longer to follow)
	var blend := 0.15 if _pace > 0 else 0.18
	if not (anim_name in KEEP_STEP or anim_name in SIDE_STEP):
		blend = 0.24
	_play(clip, blend, gait_rate * sign_)
	r = speed / maxf(nat * gait_rate, 0.05)
	if gait_dir == 1 or gait_dir == -1:
		r = minf(r, 1.0)
	_set_stride(r, vel)
	if not _real_steps():
		_footsteps(_pace > 0)


func _set_stride(r: float, vel: Vector3) -> void:
	gait_stride = clampf(r, STRIDE_RANGE.x, STRIDE_RANGE.y)
	if _plant:
		_plant.stride = gait_stride
		var flat := Vector3(vel.x, 0, vel.z)
		_plant.stride_dir = flat.normalized() if flat.length() > 0.05 else Vector3.ZERO


## How much of BoyWeight each state takes (lean/compression/gaze/breath).
const WEIGHT_BY_STATE := {"MOVE": 1.0, "GUARD": 0.7, "DEFENSE": 0.7, "HEAVY_CHARGE": 0.6, "ATTACK": 0.35,
	"HEAVY": 0.35, "CAST": 0.5, "SIGN": 0.5, "HITSTUN": 0.5, "DODGE": 0.15, "REST": 0.8, "DRINK": 0.8}
## Knee bend wanted on the weight-bearing leg (BoyFootPlant stand tall),
## from normal human gait: ~5-10 deg standing, ~15-20 deg mid-stance in a
## walk, ~35-45 deg in a run. Sword drawn: a little readier. In a fight
## (attacks, guard, rolls...) 0: the clips' fighter crouch is right there.
func _upright_knee(state: String, speed: float) -> float:
	if state != "MOVE" or _land_t > 0.0 or _stop_t > 0.0 or _off_t >= 0.0 or on_guard:
		return 0.0
	# (turning back he is slow for a moment, but he does not stand: he shot up
	# straight in the middle of it, and down again)
	if _back_t >= 0.0:
		return 0.0
	# (the jog and the run are a real runner's: his knees are right as they are)
	if anim_name.begins_with("moves/") and _pace > 0 and speed > 1.0:
		return 0.0
	var k: float
	if speed < 1.4:
		k = lerpf(8.0, 16.0, speed / 1.4)
	elif speed < 4.2:
		k = lerpf(16.0, 36.0, (speed - 1.4) / 2.8)
	else:
		k = lerpf(36.0, 42.0, clampf((speed - 4.2) / 2.5, 0.0, 1.0))
	return k


## States in which planted feet are pinned (BoyFootPlant foot locking).
const LOCK_STATES: Array[String] = ["MOVE", "ATTACK", "HEAVY", "GUARD", "HEAVY_CHARGE", "CAST", "DEFENSE"]
var steps := 0


func _real_steps() -> bool:
	return foot_plant and _plant != null and _plant.active and _plant.on_ground and _plant.lock_feet


## A heel strike from BoyFootPlant: the print goes where the foot actually
## landed, the dust and the thump scale with the speed he arrived at.
func _on_step(_side: int, at: Vector3, heading: Vector3, speed: float) -> void:
	if weight:
		# (a recorded runner sinks on to his foot by himself: the kick only
		# tells the ground's own give)
		weight.step(speed * (0.55 if _pace > 0 and anim_name.begins_with("moves/") else 1.0))
	var body := get_parent() as Node3D
	if body == null or not body.is_in_group("player") or surfing:
		return
	steps += 1
	if anim_name.begins_with("moves/Struck"):
		_catches(at, heading, speed)
		return
	var running := speed > 3.2
	if speed > 0.4:
		var sfx := get_tree().get_first_node_in_group("sand_fx")
		if sfx:
			sfx.footprint(at, heading, clampf(0.7 + speed * 0.12, 0.7, 1.35))
	if running:
		puff(at, 2)
	# a sand step: soft thump + crunch, louder and lower the harder he lands;
	# in water it rushes and bubbles
	var ground: Object = (body as Player).hover_ground if body is Player else null
	var wades: bool = ground != null and ground.has_method("in_water") and ground.in_water(at)
	Juice.play(("wade%d" if wades else "step%d") % (1 + steps % 3), at, lerpf(1.08, 0.9, clampf(speed / 6.0, 0.0, 1.0)), lerpf(-20.0, -9.0, clampf(speed / 6.0, 0.0, 1.0)))


## Struck, he catches himself: the foot goes deep into the sand and pushes it
## up before it.
func _catches(at: Vector3, heading: Vector3, speed: float) -> void:
	if speed < 0.25:
		return
	var hard := clampf(speed / 1.6, 0.35, 1.0)
	var body := get_parent() as Player
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx and sfx.has_method("dig"):
		sfx.dig(at, heading, Combat.flat(body.velocity) if body else Vector3.ZERO, hard)
	elif sfx:
		sfx.footprint(at, heading, 1.35)
		puff(at, 3)
	Juice.play("step%d" % (1 + steps % 3), at, lerpf(0.95, 0.80, hard), lerpf(-14.0, -6.0, hard))


func _footsteps(running: bool) -> void:
	var body := get_parent() as Node3D
	if body == null or not body.is_in_group("player"):
		return
	var pos := body.global_position
	var stride := 0.78 if running else 0.6
	if _print_from == Vector3.INF or pos.distance_to(_print_from) > stride * 4.0:
		_print_from = pos
		return
	var d := Vector3(pos.x - _print_from.x, 0, pos.z - _print_from.z)
	if d.length() < stride:
		return
	var fwd := d.normalized()
	_print_from += fwd * stride
	_print_right = not _print_right
	var side := Vector3(-fwd.z, 0, fwd.x) * (0.085 if _print_right else -0.085)
	var at := Vector3(_print_from.x, pos.y, _print_from.z) + side
	var sfx := get_tree().get_first_node_in_group("sand_fx")
	if sfx:
		sfx.footprint(at, fwd, 1.25 if running else 0.85)
	if running and _print_right:
		puff(at, 1)


## A clip change cuts straight to the new clip and BoyInertia carries the
## old pose's offset and velocity into it (halflife ~ 0.6 x the crossfade
## time it replaces): no floaty average of two clips.
func _play(clip: String, blend: float = 0.14, speed: float = 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	# (one that is over stays over. Begun anew he was hit a second time at the
	# end of a long stun, and beaten he was on his knees again after he lay)
	if clip == anim_name and (anim.is_playing() or anim.get_animation(clip).loop_mode == Animation.LOOP_NONE):
		anim.speed_scale = speed
		return
	# from one pace to the next the step goes on; out of a leap or a stop it
	# begins where that clip leaves him; from standing with the first step
	var at := 0.0
	if (clip in SIDE_STEP and (anim_name in SIDE_STEP or anim_name in KEEP_STEP)) or (clip in KEEP_STEP and anim_name in SIDE_STEP):
		at = _same_step(anim_name, clip, fposmod(anim.current_animation_position / maxf(anim.get_animation(anim_name).length, 0.01), 1.0))
	elif clip in KEEP_STEP:
		var was := anim.get_animation(anim_name) if anim.has_animation(anim_name) else null
		if anim_name in KEEP_STEP:
			at = fposmod(anim.current_animation_position / maxf(was.length, 0.01), 1.0)
		elif anim_name == "Roll":
			# (he comes up over the right foot, the left one steps out)
			at = fposmod(lerpf(0.58, 0.98, (anim.current_animation_position - 0.633) / 0.167), 1.0)
		elif clip == "moves/BlockWalk" and anim_name in BLOCKS:
			at = fposmod(BLOCK_STEP + (0.5 if _block_side == "R" else 0.0), 1.0)
		elif was and was.has_meta("into"):
			var into: Dictionary = was.get_meta("into")
			at = float(into.get(clip.get_slice("/", 1).trim_suffix("Sword"), 0.8))
		else:
			at = FIRST_STEP
	elif clip == "Roll":
		at = ROLL_FROM / anim.get_animation("Roll").length
	_play_at(clip, at * anim.get_animation(clip).length, blend, speed)


func _play_at(clip: String, at: float, blend: float, speed: float = 1.0) -> void:
	anim_name = clip
	var once_more := anim.current_animation == clip          # (the engine goes on with a clip that still runs)
	if orient:
		orient.cut()
	if inertia and use_inertia:
		anim.play(clip, 0.0)
		inertia.transition(blend * 0.6 * EASE)
		_carry_sword(clip, at, speed)
	else:
		anim.play(clip, blend)
	if at > 0.0 or once_more:
		anim.seek(at)
	anim.speed_scale = speed


## How he stands when no one is near.
const AT_REST: Array[String] = ["moves/IdleSword", "LightIdle", "InjuredIdle", "moves/Drink"]
## The blade may take this long to come over into the new clip (BoySwordPath).
var _windup := 0.28


func _carry_sword(clip: String, at: float, rate: float) -> void:
	if sword_path == null:
		return
	var t := 0.48
	if clip in ATTACK_CLIPS or clip == HEAVY_CLIP:
		# straight to where it hangs before the cut (the recordings whirl it round
		# once more on the way there, as fast as the cut itself)
		var way := way_of(clip)
		sword_path.change(BoyBlow.thrown(_windup, cut_of(clip), way).x, anim.get_animation(clip), way[2], true, true)
		return
	elif clip in AT_REST:
		t = 0.85                                 # (nothing presses him: he lets it down)
	elif clip == "Roll":
		t = 0.32                                 # (it is there when his shoulder comes to the ground)
		sword_path.change(t, anim.get_animation(clip), at + t * rate, false, false, 0.0, true)
		return
	elif clip in BLOCKS:
		# (it may still be a roll: until that is decided the sword stays where it
		# is, or it waved over his head before every roll)
		# (up out of a run or a stance in GUARD_UP s: in .2 s its point went at
		# 23 m/s, faster than in a cut; under a blow he has no time)
		t = _duck_t + (0.2 if clip in [_react_clip, "moves/Parry"] else GUARD_UP)
		sword_path.change(t, anim.get_animation(clip), at + t * rate, false, false, _duck_t)
		return
	elif clip in ["Parried", "Guarding"]:
		t = 0.22
	elif clip == _hop_clip:
		t = GUARD_UP                             # (between them when he lands)
	elif clip in ["Hurt1", "Hurt2"] or clip.begins_with("moves/Leap"):
		t = 0.34
	elif clip in KEEP_STEP:
		t = 0.42
	sword_path.change(t, anim.get_animation(clip), at + t * rate)


func _scrub(clip: String, time: float, halflife: float = 0.07) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	if clip != anim_name:
		anim_name = clip
		anim.play(clip, 0.0)
		if orient:
			orient.cut()
		if inertia and use_inertia:
			inertia.transition(halflife * EASE)
			_carry_sword(clip, time, 1.0)
	anim.speed_scale = 0.0
	# (not updated at once: that ran the whole stack of modifiers a second time
	# in every tick, with no time elapsed)
	anim.seek(clampf(time, 0.0, anim.get_animation(clip).length - 0.01))
