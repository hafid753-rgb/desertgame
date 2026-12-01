extends Node
## CPU frame-cost probe for the journey (headless): average process and
## physics times over N frames, optionally with a system disabled.
##   godot --headless --path . res://tools/perf_probe.tscn -- [no_crawlers] [no_jinn]

func _ready() -> void:
	var j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	for i in 30:
		await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if "no_crawlers" in args:
		for c in j.crawlers:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	var proc := 0.0
	var phys := 0.0
	var n := 600
	for i in n:
		await get_tree().process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("PERF %s process=%.2f ms physics=%.2f ms objects=%d nodes=%d" % [" ".join(args), proc / n * 1000.0, phys / n * 1000.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	get_tree().quit()
