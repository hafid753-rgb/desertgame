class_name JinnUtility
extends RefCounted
## Attack choice by utility (docs/COMBAT_PLAN.md step 5):
##   U(a) = w_d D + w_a A + w_o O + w_r R - w_c C - w_s S
##   D = exp(-(d - d_ideal)^2 / (2 sigma^2))      distance suitability
##   A = facing suitability (the boy turned away favours gap-closers)
##   O = opportunity (the boy recovering, out of stamina, rolling the same
##       way again and again -> delayed / tracking attacks)
##   R = tactical reward (damage, posture pressure)
##   C = cooldown penalty, S = repetition penalty
## The pick is a softmax over U at a temperature (controlled randomness,
## not argmax), so jinn stay readable but never mechanical. TEMPERATURE is
## the softmax temperature.

const W_D := 2.2
const W_A := 0.6
const W_O := 1.0
const W_R := 0.5
const W_C := 1.5
const W_S := 1.2
const TEMPERATURE := 0.35

## ideal distance and spread (m), reward, which opportunities it exploits
const PROFILES := {
	"swipe": {"d": 2.2, "sigma": 0.7, "reward": 0.6, "gap": 0.0, "delayed": 0.0},
	"burst": {"d": 1.6, "sigma": 0.6, "reward": 0.8, "gap": 0.0, "delayed": 0.3},
	"lunge": {"d": 4.5, "sigma": 1.2, "reward": 0.7, "gap": 1.0, "delayed": 0.6},
	"fireball": {"d": 8.0, "sigma": 3.0, "reward": 0.5, "gap": 0.3, "delayed": 0.0},
	"vanish": {"d": 6.0, "sigma": 3.0, "reward": 0.4, "gap": 0.6, "delayed": 0.8},
}


static func distance_term(d: float, d_ideal: float, sigma: float) -> float:
	return exp(-(d - d_ideal) * (d - d_ideal) / (2.0 * sigma * sigma))


## ctx: {dist, facing_away (0..1), recovering (bool), stamina_low (bool),
##       roll_repeat (0..1), cooldown {name: 0..1}, recent [names]}
static func score(name: String, ctx: Dictionary) -> float:
	var p: Dictionary = PROFILES.get(name, {"d": 2.5, "sigma": 1.0, "reward": 0.5, "gap": 0.0, "delayed": 0.0})
	var dterm := distance_term(float(ctx.get("dist", 3.0)), float(p["d"]), float(p["sigma"]))
	var aterm := float(ctx.get("facing_away", 0.0)) * float(p["gap"])
	var oterm := 0.0
	if ctx.get("recovering", false) or ctx.get("stamina_low", false):
		oterm += 0.8
	oterm += float(ctx.get("roll_repeat", 0.0)) * float(p["delayed"])
	var cterm := float((ctx.get("cooldown", {}) as Dictionary).get(name, 0.0))
	var recent: Array = ctx.get("recent", [])
	var sterm := 0.0
	for i in recent.size():
		if recent[i] == name:
			sterm += 0.5 + 0.5 * float(i) / maxf(recent.size() - 1, 1.0)   # the latest weighs most
	return W_D * dterm + W_A * aterm + W_O * oterm + W_R * float(p["reward"]) - W_C * cterm - W_S * sterm


## Softmax pick over the available attacks.
static func pick(names: Array, ctx: Dictionary, rng: RandomNumberGenerator) -> String:
	if names.is_empty():
		return ""
	var scores: Array[float] = []
	var mx := -1e9
	for n in names:
		var u := score(n, ctx)
		scores.append(u)
		mx = maxf(mx, u)
	var total := 0.0
	var w: Array[float] = []
	for u in scores:
		var e := exp((u - mx) / TEMPERATURE)
		w.append(e)
		total += e
	var r := rng.randf() * total
	for i in names.size():
		r -= w[i]
		if r <= 0.0:
			return names[i]
	return names[names.size() - 1]


## Ring slot angles for n waiting jinn around the boy, spread evenly:
##   p_i = p_player + r (cos theta_i, 0, sin theta_i)
static func slot_angle(index: int, count: int, phase: float) -> float:
	return phase + TAU * float(index) / float(maxi(count, 1))
