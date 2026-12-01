class_name WatcherJinn
extends Jinn
## The third jinn: enormous, slow, untouchable. Steel passes through it. It
## drifts across the dunes; once it has seen the boy it follows, and its
## smoke ring is wide and heavy. The answer is to leave: break line of
## sight behind a crest, outpace it on the sword, or reach a well's light.


func _init() -> void:
	max_hp = 9999.0
	radius = 1.4
	visual_scale = 4.2
	chase_speed = 2.6
	tempo = 0.7
	attacks = Jinn.ATTACKS.duplicate(true)
	attacks["burst"]["range"] = 7.0
	attacks["burst"]["damage"] = 45.0
	attacks["burst"]["telegraph"] = 1.6
	attacks["swipe"]["range"] = 5.0
	attacks["swipe"]["damage"] = 35.0
	attacks["lunge"]["damage"] = 40.0


func take_damage(info: Dictionary) -> void:
	if state == S.DEAD:
		return
	_pass_through(info, Combat.Element.NONE)
