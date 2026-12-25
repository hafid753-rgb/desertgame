extends BTAction
## When it is this jinn's turn (the attack token) and it has circled long
## enough, choose an attack by utility (JinnUtility) and commit to it.
func _tick(_delta: float) -> Status:
	if agent.state != Jinn.S.CIRCLE or agent.state_time < agent.circle_time:
		return FAILURE
	if agent.means != "":
		return SUCCESS                      # it is on its way there
	if not agent._take_token():
		return FAILURE
	var pick: String = agent.utility_pick()
	if pick == "":
		agent._release_token()
		return FAILURE
	agent.go_for(pick)
	return SUCCESS
