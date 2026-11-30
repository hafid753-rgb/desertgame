class_name JinnBrain
extends RefCounted
## The jinn's tactical layer on LimboAI (owner's choice): a behaviour tree
## built in code, ticked at 8 Hz by a BTPlayer in MANUAL mode (movement and
## hit detection stay at the 60 Hz physics rate in jinn.gd):
##   Selector
##     busy?            committed to an action -> the state machine runs it
##     retreat          after a blocked / parried / dodged attack
##     attack           its turn (token): utility-chosen attack
##     ring             hold a spread slot, avoid allies' attack lines

const HZ := 8.0


static func build_player(agent: Node) -> BTPlayer:
	var root := BTSelector.new()
	for path in ["res://game/actors/jinn/ai/bt_busy.gd", "res://game/actors/jinn/ai/bt_retreat.gd",
			"res://game/actors/jinn/ai/bt_attack.gd", "res://game/actors/jinn/ai/bt_ring.gd"]:
		var task: BTTask = load(path).new()
		root.add_child(task)
	var bt := BehaviorTree.new()
	bt.set_root_task(root)
	var p := BTPlayer.new()
	p.update_mode = BTPlayer.MANUAL
	# a BTPlayer made in code has no scene owner: name the scene root
	# explicitly, or LimboAI cannot instantiate the tree
	p.set_scene_root_hint(agent)
	p.behavior_tree = bt
	agent.add_child(p)
	return p
