class_name Pace
extends RefCounted
## How many pixels the machine can draw in time.
##
## It only knows the time from one picture to the next (Apple's Metal tells
## nothing else), and that comes in whole beats of the screen: 17 ms or 33 ms,
## nothing between. So it does not creep down step by step in the hope of an
## answer; it goes at once to the share of pixels that should do, by how much
## too long the pictures took, and later, when all has been calm for a while,
## tries one step up. A try that fails doubles the wait for the next one: it
## settles instead of swinging to and fro.
## If even the coarsest picture does not come in time, it settles for half as
## many pictures, holds them there (`cap`) and takes sharper ones for that: an
## even thirty is better than anything that swings between thirty and sixty.
## Now and then, ever more seldom, it looks whether the full pace goes again.
## If the smallest picture is still late at half the pace, it is not the pixels
## that take the time: then back to the sharpest, and no more of it for a minute.
##
## Where the screen's beat can be switched off for a moment (`loose`), the time
## says more than that: how much room there is. Then (`room`) it takes the sharpest
## that leaves some for what comes unasked, goes there in one or two steps, knowing
## what each costs, and later looks at the real time first instead of just trying.

## how wide and high the picture is drawn, as a share of the window
const STEPS: Array[float] = [1.0, 0.85, 0.77, 0.67, 0.59, 0.5]
const LOOK := 0.7             # s of pictures for one judgement
const LATE := 1.2             # so much longer than they should take: late
const WAIT := 8.0             # s of calm before it dares a step up
const WAIT_MAX := 120.0
const LONGER := 2.0           # a try that failed: so many times as long until the next one
const WAIT_FULL := 60.0       # s of calm at half the pace before it tries the full one

var steps: Array[float] = STEPS.duplicate()
var enough := STEPS.size() - 1     # the coarsest step that is good enough for the full pace
var goal := 1.0 / 60.0        # s from picture to picture
var screen := 60.0            # pictures a second the screen shows
var even := false             # it has settled for half the pace
var looking := false          # nothing is seen yet: it tries upwards at once, until it knows the finest
var top := 0                  # it starts here and does not go above
var level := 0
var room := 0.0               # > 0: the beat can be switched off; a picture may take so large a share of its time
var costs: Array[float] = []  # what a picture takes with each step, beside each other
var probing := false          # it wants to know the real time, for a step up

var longer := LONGER
var wait_max := WAIT_MAX

var _took := PackedFloat32Array()
var _sum := 0.0
var _rest := 1.5              # s it does not judge (just begun, just changed)
var _calm := 0.0
var _wait := WAIT
var _dared := false           # the last change was a step up
var _was := 0.0               # how long they took when it began to go down
var _from := 0
var _slow := -1               # the coarsest of those that were too slow, while looking
var _wait_full := WAIT_FULL
var _back := -1               # it is trying the full pace again: from this step
var _seen: Array[int] = []    # the steps it has looked at already, while looking


func scale() -> float:
	return steps[level]


## s that a picture may take
func due() -> float:
	return goal * (2.0 if even else 1.0)


## what to hold the pictures at, a second (0: the screen does it)
func cap() -> int:
	return roundi(0.5 / goal) if even else (roundi(1.0 / goal) if screen * goal > 1.05 else 0)


## the pictures should come as fast as they can just now: their own time is wanted, not the screen's
func loose() -> bool:
	return room > 0.0 and (looking or probing)


## the sharpest level that draws no more than `most` points of a window
func begin(points: float, most: float) -> void:
	top = 0
	while top < steps.size() - 1 and points * steps[top] * steps[top] > most:
		top += 1
	_begin(top)


## while nothing is seen yet: finds the finest there is, from `at` on, in a few moments
func look(at: int) -> void:
	top = 0
	_begin(clampi(at, 0, steps.size() - 1))
	looking = true
	_rest = 0.15


func _begin(at: int) -> void:
	level = at
	even = false
	looking = false
	_rest = 1.5
	_calm = 0.0
	_wait = WAIT
	_wait_full = WAIT_FULL
	_dared = false
	_was = 0.0
	_slow = -1
	_back = -1
	_seen.clear()
	probing = false
	_forget()


## the time since the last picture; true when the level (or the pace) has changed
func feed(dt: float) -> bool:
	if dt > 0.25:                                   # something was loaded, the window was dragged: says nothing
		return false
	if _rest > 0.0:
		_rest -= dt
		return false
	_took.append(dt)
	_sum += dt
	if _sum < (LOOK * 0.4 if looking else LOOK) or _took.size() < 12:
		return false
	_took.sort()
	var m := _took[_took.size() / 2]
	var all := _sum
	_forget()
	if probing:
		return _knows(m)
	if looking and room > 0.0:
		return _look_round(m)
	if m <= due() * LATE:
		return _in_time(all)
	_calm = 0.0
	if _dared:
		_dared = false
		_wait = minf(_wait * longer, wait_max)
		return _go(level + 1)
	if looking:
		_slow = maxi(_slow, level)
	if _was == 0.0:
		_was = m
		_from = level
	var coarsest := steps.size() - 1 if even else enough
	if level < coarsest:
		return _go(mini(_step(m, level + 1), coarsest))
	if not even:                                    # not in time, however coarse
		even = true
		_slow = -1
		var to := _back
		if to < 0:                                  # (fewer pixels, and not a bit sooner: then all of them)
			to = _from if m > _was * 0.9 and _from < level else _step(m, top)
		_back = -1
		_was = 0.0
		return _go(to)
	if m > _was * 0.9 and _from < level:
		_was = 0.0
		_go(_from)
		_rest = 60.0
		looking = false
		return true
	looking = false
	return false


## while nothing is seen yet, with the real time m
func _look_round(m: float) -> bool:
	var had := even
	var to := _afford(m)
	if to == level and m > due() * 0.97 and not even:       # not in time, however coarse: half the pace, and sharper for that
		even = true
		to = _afford(m)
	if to != level and not _seen.has(to):
		_seen.append(level)
		return _go(to)
	looking = false
	if to > level or even != had:
		return _go(maxi(to, level))
	return false


## while he plays, and all has been calm for a while: this is the real time, is there room for the full pace, or for a sharper picture?
func _knows(m: float) -> bool:
	probing = false
	if even and m * costs[enough] / costs[level] <= goal * room:
		even = false
		_wait = WAIT
		return _go(_afford(m))
	if level > top and m * costs[level - 1] / costs[level] <= due() * room:
		_wait = WAIT
		return _go(level - 1)
	_calm = 0.0
	_wait = minf(_wait * longer, wait_max)
	_rest = 0.4
	return false


## the sharpest step that leaves some room, when this one takes m
func _afford(m: float) -> int:
	var last := steps.size() - 1 if even else enough
	for k in range(top, last):
		if m * costs[k] / costs[level] <= due() * room:
			return k
	return last


func _in_time(all: float) -> bool:
	_was = 0.0
	_back = -1
	if looking:
		if level - 1 > maxi(_slow, top - 1):
			return _go(level - 1)
		looking = false
		return false
	_calm += all
	if _dared and _calm > 3.0:                      # it went well: the next one may come soon
		_dared = false
		_wait = WAIT
	if room > 0.0:
		if (level > top or even) and _calm > _wait:
			probing = true
			_rest = 0.15
		return false
	if level > top and _calm > _wait:
		_dared = true
		return _go(level - 1)
	if even and _calm > _wait_full:
		even = false
		_wait_full *= 2.0
		_back = level
		return _go(maxi(level, enough))
	return false


## the sharpest step, from `first` on, that should come in time when this one takes m
func _step(m: float, first: int) -> int:
	var want := steps[level] * sqrt(due() / m) * 1.05
	var to := first
	while to < steps.size() - 1 and steps[to] > want:
		to += 1
	return to


func _go(to: int) -> bool:
	level = clampi(to, 0, steps.size() - 1)
	_rest = 0.15 if looking else 0.4
	_calm = 0.0
	return true


func _forget() -> void:
	_took.clear()
	_sum = 0.0
