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

const CUT := 0.78
const TOP := 0.45
const LOOSE := 0.075
const BACK := 0.30
## The wind-up is never less than this share of the time before the hit.
const GATHER := 0.5
const HURRY := 1.3


## How long before the hit the cut begins (s of the attack).
static func lead_of(w: float, c: PackedFloat32Array) -> float:
	return minf((c[1] - c[0]) / CUT, w * (1.0 - GATHER))


## Seconds into the recording at `t` seconds into the attack: `w` its wind-up,
## `whole` its whole length; `c` = [c0, ci, c1, end] (BoyModel.cut_of).
static func at(t: float, w: float, whole: float, c: PackedFloat32Array) -> float:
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


## How fast the recording runs at that moment (1 = as recorded).
static func pace(t: float, w: float, whole: float, c: PackedFloat32Array) -> float:
	return (at(t + 0.004, w, whole, c) - at(t - 0.004, w, whole, c)) / 0.008
