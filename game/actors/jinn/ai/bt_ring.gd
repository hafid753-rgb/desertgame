extends BTAction
## Hold a slot on the ring around the boy, spread from the other waiting
## jinn (p_i = p_player + r (cos theta_i, 0, sin theta_i)), and step out of
## an ally's attack line by turning the circling direction away from it.
func _tick(_delta: float) -> Status:
	agent.tactic = "ring"
	var me: Node3D = agent
	var tgt: Node3D = agent.target
	if tgt == null:
		return FAILURE
	var waiting: Array = []
	var attacking: Array = []
	for j in agent.get_tree().get_nodes_in_group("jinn"):
		if not (j is Jinn) or j.is_dead() or j.target != tgt:
			continue
		if j.state in [Jinn.S.TELEGRAPH, Jinn.S.ATTACK]:
			attacking.append(j)
		elif j.state in [Jinn.S.CIRCLE, Jinn.S.CHASE]:
			waiting.append(j)
	waiting.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())
	var idx := waiting.find(me)
	if idx >= 0 and waiting.size() > 1:
		agent.ring_angle = JinnUtility.slot_angle(idx, waiting.size(), 0.0)
	else:
		agent.ring_angle = NAN
	# an ally attacking just ahead along our circling direction: go the other way
	var my_a := atan2(me.global_position.z - tgt.global_position.z, me.global_position.x - tgt.global_position.x)
	for o in attacking:
		if o == me:
			continue
		var oa := atan2(o.global_position.z - tgt.global_position.z, o.global_position.x - tgt.global_position.x)
		var ahead: float = angle_difference(my_a, oa) * float(agent.circle_dir)
		if ahead > 0.0 and ahead < deg_to_rad(60.0):
			agent.circle_dir = -agent.circle_dir
	return SUCCESS
