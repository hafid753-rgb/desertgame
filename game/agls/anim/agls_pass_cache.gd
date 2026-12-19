class_name AglsPassCache
extends RefCounted
## A modifier's output for the frame, kept so a second evaluation in the same
## frame repeats it. AnimationPlayer.seek(t, true) (the climbing clips are
## scrubbed: BoyModel._scrub) re-evaluates the skeleton with a zero delta, and
## that pass is the one shown; a modifier that skips zero-delta passes (its
## springs and traces step by delta) would vanish from the pose. UE evaluates
## an anim graph once per tick, so the zero-delta pass must give that tick's
## result again, not a new step.

var _snap := {}   # bone -> [pose position, pose rotation]


func clear() -> void:
	_snap.clear()


func record(sk: Skeleton3D, bones: Array) -> void:
	_snap.clear()
	for b in bones:
		if b is int and b >= 0:
			_snap[b] = [sk.get_bone_pose_position(b), sk.get_bone_pose_rotation(b)]


func replay(sk: Skeleton3D) -> void:
	for b in _snap:
		sk.set_bone_pose_position(b, _snap[b][0])
		sk.set_bone_pose_rotation(b, _snap[b][1])
