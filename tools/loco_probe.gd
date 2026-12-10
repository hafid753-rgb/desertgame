extends Node
## AGLS motion matching on the hero: a scripted run (idle, start, run, 90 deg
## turn, 180 deg reversal, stop, a turn in place, aimed strafe, stop). Logs
## each database/clip the matcher picks, search cost and time, foot slide.
##   godot --headless --path . --fixed-fps 30 res://tools/loco_probe.tscn
## Video (needs a display):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/loco.avi res://tools/loco_probe.tscn
var s: Node
var h: ShooterHero
var t := 0.0
var last := ""
var worst_us := 0
var sum_us := 0
var n_search := 0
## user arg trace=a-b: every frame between a and b seconds
var _trace := Vector2(INF, INF)
## rifle vs chest motion per scripted step: [n, sum, sumsq] of heights
var _gun := {}
var _step := ""
const SCRIPT := [
	[1.5, Vector2.ZERO, false, "idle"],
	[2.5, Vector2(0, 1), false, "start + run forward"],
	[1.6, Vector2(1, 0), false, "turn right 90"],
	[1.6, Vector2(-1, 0), false, "reverse 180"],
	[1.6, Vector2.ZERO, false, "stop"],
	[0.2, Vector2(0, -1), false, "tap back"],
	[2.0, Vector2.ZERO, false, "settle / turn in place"],
	[2.0, Vector2(-1, 0), true, "aimed strafe left"],
	[1.0, Vector2(0, -1), true, "aimed back-pedal"],
	[1.5, Vector2.ZERO, true, "stop aimed"],
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("trace="):
			var p := a.trim_prefix("trace=").split("-")
			_trace = Vector2(float(p[0]), float(p[1]))
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	s.cam.yaw = h.rotation.y
	if s.cam.has_method("set"):
		s.cam.target = h.model
	await get_tree().create_timer(0.5).timeout
	var total := 0.0
	for step in SCRIPT:
		print("--- ", step[3])
		_step = step[3]
		h.ctl["move"] = step[1]
		h.ctl["aim"] = step[2]
		var end := total + float(step[0])
		while t < end:
			await get_tree().physics_frame
		total = end
	for k in _gun:
		var g: Dictionary = _gun[k]
		var n: float = g["n"]
		var sd := func(a: String) -> float: return sqrt(maxf(g[a + "2"] / n - pow(g[a] / n, 2), 0.0)) * 100.0
		print("GUN %-24s chest bob %4.1f cm  gun bob %4.1f cm  gun-vs-chest %4.1f cm  gun yaw vs hips %4.1f deg" % [k, sd.call("c"), sd.call("g"), sd.call("r"), sd.call("y") / 100.0])
	print("searches %d, mean %d us, worst %d us" % [n_search, sum_us / maxi(n_search, 1), worst_us])
	get_tree().quit()


func _physics_process(delta: float) -> void:
	if h == null:
		return
	t += delta
	var mm: AglsMotionMatching = h.model.mm
	if mm == null:
		return
	mm.debug_explain = OS.get_cmdline_user_args().has("explain")
	if mm.debug_us > 0:
		n_search += 1
		sum_us += mm.debug_us
		worst_us = maxi(worst_us, mm.debug_us)
		mm.debug_us = 0
	if _step != "" and h.rifle:
		var sk: Skeleton3D = h.model.skel
		var uc := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperChest"))
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))
		var gun: Transform3D = h.rifle.global_transform
		var vals := {"c": uc.origin.y - h.global_position.y, "g": gun.origin.y - h.global_position.y,
			"r": (uc.affine_inverse() * gun.origin).y,
			"y": rad_to_deg(angle_difference(hips.basis.get_euler().y, gun.basis.get_euler().y)) * 100.0}
		var g: Dictionary = _gun.get(_step, {"n": 0.0, "c": 0.0, "c2": 0.0, "g": 0.0, "g2": 0.0, "r": 0.0, "r2": 0.0, "y": 0.0, "y2": 0.0})
		g["n"] += 1.0
		for k in vals:
			g[k] += vals[k]
			g[k + "2"] += vals[k] * vals[k]
		_gun[_step] = g
	if t >= _trace.x and t <= _trace.y:
		print("   %5.2f %-10s %-34s t=%.2f yaw_off=%4.0f cap=%4.0f vis=%4.0f v=%.2f" % [t, mm.group, mm.clip.trim_prefix("MM_Neutral_"), mm.time,
			rad_to_deg(mm.yaw_offset), rad_to_deg(h.rotation.y), rad_to_deg(h.rotation.y + mm.yaw_offset), Vector2(h.velocity.x, h.velocity.z).length()])
	var key := mm.group + " " + mm.clip
	if key != last:
		last = key
		var v := Vector2(h.velocity.x, h.velocity.z).length()
		print("%5.2f %-11s %-44s t=%.2f cost=%.2f v=%.2f yaw_off=%.0f" % [t, mm.group, mm.clip.trim_prefix("MM_Neutral_"), mm.time, mm.debug_cost, v, rad_to_deg(mm.yaw_offset)])
