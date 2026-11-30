extends BTAction
## After a blocked, parried or dodged attack, back off for a moment instead
## of pressing into a punish (the jinn learned that opening is closed).
func _tick(_delta: float) -> Status:
	if agent.retreat_t > 0.0:
		agent.tactic = "retreat"
		return SUCCESS
	return FAILURE
