class_name BoyBlow
extends RefCounted
## Which moment of the recorded blow is shown at each moment of an attack.
##
## The game says when a blow lands (wind-up, live, recovery); the recording has
## its own pace. Three straight lines used to join the two. They played the cut
## up to the hit at full speed and the rest of it at a quarter of that: the
## blade rushed at the enemy and died half way through him (measured at the
## tip: 70 m/s, one tick later 20).
##
## Now the cut goes through in one piece, at CUT of the pace it was recorded
## at, and passes the enemy at the moment the game has the hit. With c0, ci, c1
## the recording's beginning, hit and end of the cut and T the attack's time:
##   wind-up   T < T1 = W - (ci - c0) / CUT:  the pace falls from (2 - TOP) to
##             TOP of its mean, he gathers at the top of it (when it is short,
##             as in a finishing blow, the recording's beginning is left out:
##             HURRY is the most it is hurried on the mean)
##   the cut   c = ci + CUT (T - W)
##   after     the pace dies away (LOOSE), the sword hangs at the end of the
##             swing, and in the last BACK seconds the recorded way back into
##             the guard has begun. The pace of the hang is what is left over:
##               D = r (S - K - B/2) + CUT K + B/2,   K = LOOSE (1 - e^(-S/LOOSE))
##             (S seconds to go after the cut, D of the recording to show).

##
## The boy's blows are drawn by hand, and in them the sword starts and stops at
## full speed (measured: from 6 to 56 degrees a tick in one tick, its tip at
## 120 m/s). So for him the cut goes by the way of the tip and not by the clock
## of the recording: with `way` = the moments of the recording at equal shares of
## that way (the blade's, his shoulders' or his hips', whichever is the hardest
## pressed), from where the sword hangs before the cut to where it comes to rest, he has gone
## the share
##   S(x) = k (6x^2 - 8x^3 + 3x^4) + g (x - x^2 + x^3/3),   k = 1 - g/3
## of it at x of the cut's time: the sword gets under way (g: as fast as the
## wind-up leaves it), is at its fastest at a third and runs out, as a weight
## does that an arm throws and then has to catch. It passes the enemy at the
## same moment as before.

const CUT := 0.78
const TOP := 0.45
const LOOSE := 0.075
const BACK := 0.30
## The follow-through is held this long (s; the owner's wish, Player.ATTACK_HOLD),
## at the most this share of what is left; then he comes back into the guard, at
## the most at this pace of the recording. (The recordings stand still for half
## a second after the cut, and the attack was over before they had moved again:
## he crouched there like a stone for .8 s.)
## A recording may ask for longer (the seventh number of its cut): after the
## heavy blow he springs back a hand's breadth out of his knees, and hurried
## through that his head jerked up at 5 m/s.
const HOLD := 0.3
const HOLD_SHARE := 0.45
const BACK_PACE := 1.05
## The wind-up is never less than this share of the time before the hit.
const GATHER := 0.5
const HURRY := 1.3
## The cut of `way`: how fast it begins, of its mean, the tip's mean speed (m/s;
## it was 33: owner, "too fast"), and the shortest and longest it takes (s).
const GOING := 0.2
const SPEED := 17.5
const LONG := Vector2(0.34, 0.56)
## The wind-up goes by the way his body goes (`rise`: the moments of the
## recording at equal shares of it): out of rest, evenly, and nearly to rest at
## the top, where he gathers. This is how fast it begins and how fast it ends, of
## its mean. (By the recording's own clock he was down in the crouch before the
## second cut in a tenth of a second: he sank faster than he struck.)
const RISE_IN := 0.3
const RISE_OUT := 0.15
## The way back into the guard as well (`home`: by his body and his feet): from
## the stillness of the follow-through, and it ends in his guard, which goes on.
## (The recordings pull the hind foot in within three pictures: he hung in the
## lunge and popped up out of it, the foot at 5.5 m/s.)
const HOME_OUT := 0.35


## How long before the hit the cut begins (s of the attack).
static func lead_of(w: float, c: PackedFloat32Array, way := PackedFloat32Array()) -> float:
	if way.size() > 0:
		return w - thrown(w, c, way).x
	return minf((c[1] - c[0]) / CUT, w * (1.0 - GATHER))


## The share of the way after the share x of the cut's time.
static func gone(x: float) -> float:
	return (1.0 - GOING / 3.0) * x * x * (6.0 - 8.0 * x + 3.0 * x * x) + GOING * x * (1.0 - x + x * x / 3.0)


## The share of the wind-up's way after the share x of its time.
static func risen(x: float) -> float:
	return _eased(x, RISE_IN, RISE_OUT)


## From 0 to 1, beginning at the pace a and ending at the pace b (of the mean).
static func _eased(x: float, a: float, b: float) -> float:
	return (((a + b - 2.0) * x + 3.0 - 2.0 * a - b) * x + a) * x


## `way` = [metres, the first moment of the recording that is shown, then the
## moments at equal shares of the way]: when the cut of a blow begins and how
## long it takes (s).
static func thrown(w: float, c: PackedFloat32Array, way: PackedFloat32Array) -> Vector2:
	var n := way.size() - 3
	var hit := 1.0
	for i in n:
		if c[1] < way[i + 3]:
			hit = (i + (c[1] - way[i + 2]) / (way[i + 3] - way[i + 2])) / n
			break
	var x := 0.5
	for i in 12:
		x += (hit - gone(x)) / maxf((gone(x + 0.01) - gone(x - 0.01)) / 0.02, 0.3)
	var long := minf(clampf(way[0] / SPEED, LONG.x, LONG.y), w * GATHER / x)
	return Vector2(w - x * long, long)


## The moment of the recording at the share s of the way.
static func along(way: PackedFloat32Array, s: float) -> float:
	return _of_shares(way.slice(2), s)


## The moment at the share s, of moments at equal shares.
static func _of_shares(m: PackedFloat32Array, s: float) -> float:
	var n := m.size() - 1
	var f := clampf(s, 0.0, 1.0) * n
	var i := mini(int(f), n - 1)
	var a := m[i]
	var b := m[i + 1]
	return cubic_interpolate(a, b, m[i - 1] if i > 0 else a - (b - a), m[i + 2] if i < n - 1 else b + (b - a), f - i)


## Seconds into the recording at `t` seconds into the attack: `w` its wind-up,
## `whole` its whole length; `c` = [c0, ci, c1, end] (BoyModel.cut_of), `way`,
## `rise` and `home` of the boy's blows (BoyModel.way_of, rise_of, home_of).
static func at(t: float, w: float, whole: float, c: PackedFloat32Array, way := PackedFloat32Array(), rise := PackedFloat32Array(), home := PackedFloat32Array()) -> float:
	if way.size() > 0:
		return _thrown_at(t, w, whole, c, way, rise, home)
	var lead := lead_of(w, c)
	var t1 := w - lead
	if t < t1:
		var x := clampf(t / maxf(t1, 1e-3), 0.0, 1.0)
		var b := maxf(c[0] - HURRY * t1, 0.0)
		return b + (c[0] - b) * ((2.0 - TOP) * x - (1.0 - TOP) * x * x)
	if t < w:
		return lerpf(c[0], c[1], (t - t1) / maxf(lead, 1e-3))
	var t3 := w + (c[2] - c[1]) / CUT
	if t < t3:
		return c[1] + (t - w) * CUT
	var s := maxf(whole - t3, 0.05)
	var q := clampf(t - t3, 0.0, s)
	var back := minf(BACK, s * 0.4)
	var k := LOOSE * (1.0 - exp(-s / LOOSE))
	var r := clampf((c[3] - c[2] - CUT * k - back * 0.5) / maxf(s - k - back * 0.5, 0.05), 0.03, 1.2)
	var y := clampf((q - (s - back)) / back, 0.0, 1.0)
	return c[2] + r * q + (CUT - r) * LOOSE * (1.0 - exp(-q / LOOSE)) + (1.0 - r) * back * (y * y * y - 0.5 * y * y * y * y)


static func _thrown_at(t: float, w: float, whole: float, c: PackedFloat32Array, way: PackedFloat32Array, rise: PackedFloat32Array, home: PackedFloat32Array) -> float:
	var cut := thrown(w, c, way)
	if t < cut.x:
		var x := clampf(t / maxf(cut.x, 1e-3), 0.0, 1.0)
		var b := maxf(way[2] - HURRY * cut.x, way[1])
		if rise.size() > 1 and b <= way[1] + 1e-4:
			return _of_shares(rise, risen(x))
		return b + (way[2] - b) * ((2.0 - TOP) * x - (1.0 - TOP) * x * x)
	if t < cut.x + cut.y:
		return along(way, gone((t - cut.x) / cut.y))
	# he catches it and holds it, then he comes back into the guard: two pieces
	# of a curve that never turns back (Fritsch and Carlson 1980)
	var rest := way[way.size() - 1]
	var s := maxf(whole - cut.x - cut.y, 0.05)
	var q := clampf(t - cut.x - cut.y, 0.0, s)
	var hold := _held(s, c)
	if home.size() > 1:
		if q < hold:
			return _curve(rest, 0.0, home[0], 0.0, hold, q)
		# (with little time left, only a part of the way: BACK_PACE)
		var part := minf(BACK_PACE * (s - hold) / (home[home.size() - 1] - home[0]), 1.0)
		return _of_shares(home, part * _eased((q - hold) / (s - hold), 0.0, HOME_OUT))
	var held := (c[3] - rest) / hold
	var back := minf(((c[5] if c.size() > 5 else c[3] + 0.4) - c[3]) / (s - hold), BACK_PACE)
	var mid := 2.0 * held * back / (held + back)
	if q < hold:
		return _curve(rest, 0.0, c[3], mid, hold, q)
	return _curve(c[3], mid, c[3] + back * (s - hold), back, s - hold, q - hold)


## When the blade begins to come back into the guard (s into the attack) ...
static func goes_back(w: float, whole: float, c: PackedFloat32Array, way: PackedFloat32Array) -> float:
	if way.is_empty():
		return INF
	var cut := thrown(w, c, way)
	var s := maxf(whole - cut.x - cut.y, 0.05)
	return cut.x + cut.y + minf(HOLD, s * HOLD_SHARE)


## ... and when he does himself: at the same time, or he stays down a little longer.
static func gets_up(w: float, whole: float, c: PackedFloat32Array, way: PackedFloat32Array) -> float:
	var cut := thrown(w, c, way)
	return cut.x + cut.y + _held(maxf(whole - cut.x - cut.y, 0.05), c)


static func _held(s: float, c: PackedFloat32Array) -> float:
	return minf(c[6] if c.size() > 6 else HOLD, s * HOLD_SHARE)


## From `a` (at the pace va) to `b` (at the pace vb) in `long` seconds: where it is at q.
static func _curve(a: float, va: float, b: float, vb: float, long: float, q: float) -> float:
	var x := q / long
	var y := x * x * (3.0 - 2.0 * x)
	return a + (b - a) * y + long * (va * x * (1.0 - x) * (1.0 - x) - vb * x * x * (1.0 - x))


## How fast the recording runs at that moment (1 = as recorded).
static func pace(t: float, w: float, whole: float, c: PackedFloat32Array, way := PackedFloat32Array(), rise := PackedFloat32Array(), home := PackedFloat32Array()) -> float:
	return (at(t + 0.004, w, whole, c, way, rise, home) - at(t - 0.004, w, whole, c, way, rise, home)) / 0.008
