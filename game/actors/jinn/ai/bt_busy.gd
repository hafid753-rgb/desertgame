extends BTCondition
## The jinn is committed (telegraph, attack, recovery, stagger, idle, away):
## the low-level state machine runs it; tactics wait.
func _tick(_delta: float) -> Status:
	return FAILURE if agent.state in [Jinn.S.CIRCLE, Jinn.S.CHASE] else SUCCESS
