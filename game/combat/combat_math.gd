class_name CombatMath
extends RefCounted
## The physically informed damage model (docs/COMBAT_PLAN.md step 3). Pure
## functions, unit-tested in tests/blade_test.gd.
##   v_rel = v_blade - v_target
##   v_cut = |v_rel . e_cut|   (slash: the part across the blade; thrust: along)
##   K     = clamp((v_cut / V_REF)^ALPHA, K_MIN, K_MAX)
##   A     = edge alignment: a clean cut (velocity across the blade) 1.0, a
##           dragging / flat contact (velocity along the blade) 0.5
##   D_raw = base * K * A * L * C       (base = attack rating x motion value)
##   D     = D_raw * D_raw / (D_raw + R) (bounded resistance)
## Knockback is the impulse of the blow over the target's mass,
##   dv = m_eff * v_cut / m_target,  m_target ~ size^3 (mass scales with volume)
## clamped so a bug or a freak velocity can never launch anything.

const V_REF := 24.0         # m/s: cut speed of a clean light swing at contact, measured
                            # on the boy's real animated swing (tests/blade_test: ~26 m/s)
const ALPHA := 0.5
const K_MIN := 0.6
const K_MAX := 1.3
const M_EFF_LIGHT := 12.0   # kg: the body behind a light cut
const M_EFF_HEAVY := 26.0
const KNOCK_MAX := 6.0


static func cut_speed(v_rel: Vector3, blade_dir: Vector3, thrust: bool) -> float:
	var along := v_rel.dot(blade_dir)
	if thrust:
		return absf(along)
	return (v_rel - blade_dir * along).length()


static func impact_strength(v_cut: float) -> float:
	return clampf(pow(maxf(v_cut, 0.0) / V_REF, ALPHA), K_MIN, K_MAX)


static func alignment(v_rel: Vector3, v_cut: float) -> float:
	var ratio := v_cut / maxf(v_rel.length(), 1e-4)
	return lerpf(0.5, 1.0, smoothstep(0.3, 0.8, ratio))


static func resisted(d_raw: float, resistance: float) -> float:
	if resistance <= 0.0:
		return d_raw
	return d_raw * d_raw / (d_raw + resistance)


static func mass_for_scale(scale_ratio: float, base_mass: float = 60.0) -> float:
	return base_mass * pow(maxf(scale_ratio, 0.1), 3.0)


static func knockback(v_cut: float, heavy: bool, mass: float) -> float:
	var m_eff := M_EFF_HEAVY if heavy else M_EFF_LIGHT
	return clampf(m_eff * v_cut / maxf(mass, 1.0), 0.0, KNOCK_MAX)


## Hitstop (docs/COMBAT_STUDY.md): the freeze a hit earns grows with the hit.
## Super Smash Bros. Melee's hitlag, floor(d / 3 + 3) frames at 60 Hz
## (SmashWiki "Hitlag"), with Hafid's damage read as Smash percent: a light
## cut (~10) freezes 6 frames, a heavy (~32) 13. Criticals (ripostes,
## backstabs) hold 1.5x, as FromSoft lingers on them. Clamped to 3..16
## frames so neither a scratch nor a crit stalls the fight.
static func hitstop_frames(damage: float, critical: bool = false) -> int:
	var f := floori(maxf(damage, 0.0) / 3.0 + 3.0)
	if critical:
		f = floori(f * 1.5)
	return clampi(f, 3, 16)


## Cut resistance after the freeze: the swing slows while the blade passes
## through the body, then recovers, r(t) = 1 - c e^{-t / tau}, with the bite
## c growing with the target's mass (a shade barely holds it, a walker
## does): c = clamp(m / 300, 0.12, 0.45), tau = 0.07 s. The time lost over
## the cut is c tau (5-30 ms), enough to feel without breaking the timeline.
const BITE_TAU := 0.07
static func bite_depth(mass: float) -> float:
	return clampf(mass / 300.0, 0.12, 0.45)


static func bite_rate(t: float, c: float) -> float:
	return 1.0 - c * exp(-maxf(t, 0.0) / BITE_TAU)
