# Combat overhaul: audit and plan (for discussion, nothing implemented yet)

Goal: deliberate, readable, weighty soulslike combat where damage comes from the
blade's real motion, built by extending what Hafid already has.

## 1. Audit: what exists today

| System | Where | State | Verdict |
| --- | --- | --- | --- |
| Stamina (100 pool, 45/s regen, 0.7 s delay, act on 1 point, floor -60) | player.gd | DS3-based, works | **Keep** |
| Roll (0.42 s, i-frames 0.03-0.43 s, cost 20), perfect dodge (0.22 s) | player.gd | works | **Keep**, retune cost |
| Parry (0.15 s window), counter window (1 s, +30 %), riposte (96), backstab (80) | player.gd | works | **Keep** |
| Lock-on (18 m, scored candidates, camera duel framing) | player.gd, camera_rig.gd | works, but snaps | **Extend**: bounded turning, target switching |
| Light combo (3 hits), heavy, charged heavy | player.gd `COMBO`, `HEAVY_ATTACK` | far too fast, cheap | **Retune + new timeline** |
| Melee hit test: `Combat.in_arc(distance, angle)` once per swing | player.gd `_melee_hit` | arbitrary, can hit through walls, ignores the blade | **Replace** with swept blade |
| Attack facing: `_soft_aim()` snaps `rotation.y` to the target; `lunge` 2.5-5 m/s forward | player.gd | magnetic, teleport-y | **Replace** with bounded yaw + root motion |
| Animation: BoyModel scrubs the souls-like clips by windup/active fractions; `impact_of(clip)` from hand speed | boy_model.gd | good base | **Keep**, add blade sampling |
| Elements (Wind, Fire, Water, Earth enchant; casts; jinn harm rules) | player.gd, combat.gd | works | **Keep**, add a Witcher-style Fire sign |
| Jinn: state machine (CHASE/CIRCLE/TELEGRAPH/ATTACK/RECOVER/STAGGER), attack tokens, posture + ring heat, delayed strikes | jinn.gd | works | **Extend**: utility choice, swept limbs |
| Director pacing (BUILD/PEAK/RELAX) | jinn_director.gd | works | **Keep** |
| Tests: combat 111, journey 51, village 29, light 16, crawler 12 | tests/ | green, in CI | **Extend** |

The main findings:

1. **Light attacks are faster than a Dark Souls straight sword.** Hafid's light
   cycle is 0.10 + 0.10 + 0.26 = 0.46 s. In DS3 (read from the game's own
   animation data, heyobi/ds3-frame-dps) a chained one-handed straight-sword R1
   cycles every 0.633 s, and a greatsword-class two-handed R1 every ~1.02 s.
   An oversized takouba should sit between the two (~0.8-0.9 s), and the
   windup alone should be 0.25-0.35 s. This is most of the "weightless" feel.
2. **A light attack costs 7 stamina, a roll 20, a heavy 18.** The light attack
   is almost free; the ratio heavy:light (2.6) is right but both are low
   against a 100 pool. Proposed: light 16, heavy 30, charged 40, roll 18,
   fire sign 35.
3. **Damage ignores the sword.** One distance/arc check per swing: it hits
   behind walls, hits targets the blade never touched, and cannot tell tip
   from handle.
4. **Facing and lunge are magnetic.** The boy turns instantly to the target
   and slides up to 5 m/s during the windup.

## 2. External code and data: licenses

| Source | License | Use |
| --- | --- | --- |
| catprisbrey/Cats-Godot4-Modular-Souls-like-Template | Unlicense (public domain) | Already our animation source (MeleeLib, Mannyquin). Free to reuse code |
| salandered/Godot-Souls-like-Game-Template | Code MIT; assets CC BY-NC 4.0; music proprietary | Code ideas/patterns only (hitbox/hurtbox, debug draw). **No assets** (NC) |
| gdquest-demos/godot-4-hitbox-hurtbox | Code MIT; art CC-BY-NC-SA | Hitbox/hurtbox separation pattern. **No art** |
| limbonaut/limboai | MIT | Optional. It is a C++ GDExtension: a binary per platform (incl. iOS/Android). I do **not** think we need it (see 6) |
| heyobi/ds3-frame-dps | MIT (data derived from the game) | Quantitative reference only (timings) |
| Prashanna135/Souls-Like-Controller | **No license file** | All rights reserved by default: **read only, copy nothing** |
| bloodborne-wiki.com pages | n/a | **Could not be fetched** (host not allowed in this session's network). Numbers from those pages are not in this plan yet |

No proprietary animations, models or game files would be added; frame data is
used only as tuning reference.

## 3. Mathematical blade (the core)

Three points in sword-local space: base B, middle M, tip T. Every physics tick
(60 Hz, independent of rendering):

    P_world(t) = T_skeleton(t) * T_hand(t) * T_weapon * P_local

taken from the hand bone's **final** pose (after IK), read inside a
SkeletonModifier that runs last (the same technique FluteSync already uses, so
it is proven in this codebase).

    d(t) = normalize(T - B),  dtheta = acos(clamp(d(t-1) . d(t), -1, 1)),  omega = dtheta / dt
    v(P) = (P(t) - P(t-1)) / dt     (the tip naturally outruns the base)

**Swept collision.** Between ticks the blade pose is interpolated (position
lerp + quaternion slerp of the hand frame, not Euler), subdivided

    N = ceil(max(dx_max / eps, dtheta / theta_max)),  eps = 0.07 m, theta_max = 7 deg

and each sub-step casts the blade's 4 overlapping capsule segments
(PhysicsDirectSpaceState3D.intersect_shape with a reused query) against a new
HURTBOX layer. A ray from the grip to the contact point against the world
layer rejects hits through walls. One hit per hurtbox owner per swing (a set
cleared at swing start); several enemies per swing allowed. Only during the
timeline's active window. Contact location along the blade s = |P - B| / L
tells handle (s < 0.25) from edge from tip (s > 0.85).

**Hurtboxes** (separate from movement colliders): bone-attached Area3D
capsules on head, torso, arms, legs for the jinn (KinModel shares the boy's
skeleton, so one table serves every humanoid jinn), small ones for the
crawler. Location multipliers L: head 1.2, torso 1.0, limbs 0.8.

## 4. One attack timeline (single source of truth)

Each attack is a resource with, in seconds: anticipation, windup, active,
follow-through, recovery; combo window; dodge-cancel window; max turn rate per
phase; stamina; motion value (MV); posture MV; hyperarmour window. Phase
u = t / duration drives the clip scrub (as now), the hit window, turning and
the cancel rules.

Starting values (Hafid tuning, to calibrate in the lab; the DS3 cycle times
above are the anchor):

| Attack | Windup | Active | Recovery | Cycle | Stamina | MV | Posture |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Light 1 horizontal | 0.28 | 0.14 | 0.36 | 0.78 | 16 | 1.00 | 1.0 |
| Light 2 diagonal | 0.26 | 0.14 | 0.38 | 0.78 | 16 | 1.05 | 1.0 |
| Light 3 thrust | 0.30 | 0.10 | 0.45 | 0.85 | 18 | 1.15 | 1.2 |
| Heavy overhead | 0.55 | 0.18 | 0.62 | 1.35 | 30 | 1.70 | 2.5 |
| Charged heavy | 0.9-1.3 | 0.22 | 0.80 | ~2.2 | 40 | 2.4-3.0 | 4.0 |
| Riposte / backstab | kept | | | | 0 | criticals | |

Combo window: the last 40 % of recovery; dodge-cancel from 60 % of recovery
(never during the active frames: commitment).

## 5. Damage and reactions

    v_rel = v_blade(contact) - v_target
    v_cut = |v_rel . e_cut|          (thrust: the blade direction)
    K = clamp((v_cut / v_ref)^0.5, 0.6, 1.3)
    D_raw = AR * MV * K * A * L * C
    D = D_raw * D_raw / (D_raw + R) * (1 - absorption)

v_ref = the tip speed of a clean light swing measured in the lab; the square
root and the clamp keep speed meaningful but unexploitable. A (alignment):
edge 1.0, flat 0.5, tip on a thrust 1.1, handle 0.3. C: counter-hit 1.3
(kept), criticals as now. Elements and the jinn harm rules are applied after,
unchanged.

Posture: P_dmg = MV_posture * K * A * vulnerability; regenerates only after
1.5 s without a hit. Break -> riposte window (exists).

Reaction from the hit direction in the enemy frame
h = inverse(R_enemy) * normalize(v_rel): front / back / left / right, upper /
lower. Impulse J = m_eff * v_rel, knockback dv = J / m_target, clamped per
size: a shade (light) flies, a walker barely shifts, the King ignores lights.
Small hits are additive local flinches (a spring on spine/head bones,
x'' + 2 zeta w0 x' + w0^2 x = 0); only heavy hits or posture breaks play the
full stagger clip.

## 6. Sword weight, turning, IK

* Rotational inertia of the blade about the grip I = m L^2 / 3 sets how fast
  the procedural layer lets the swing accelerate and brake (alpha = tau / I):
  a takouba of ~1.6 kg effective, 1.1 m, accelerates late and overshoots into
  the follow-through.
* Turning during an attack: dyaw = clamp(theta, -w_max dt, +w_max dt) with
  w_max per phase (anticipation 540 deg/s, windup 240, active 45, recovery
  120). No instant 180s.
* Root motion from the clip's hips (clamped by collision) replaces the flat
  lunge.
* Damped springs (wrist, shoulders, torso twist, pelvis counter-rotation) on
  top of the clips; the off hand pinned to the grip by IK on two-handed
  swings; the foot planting that already exists keeps the feet down.

## 7. Elemental attack: the Fire sign (like the Witcher's Igni)

A short cone of fire from the off hand: 0.35 s windup (the hand comes up),
0.3 s active, 0.5 s recovery, 35 stamina. The cone (4 m long, 50 deg wide)
is tested against hurtboxes with a line-of-sight ray; damage falls with
distance, burning applies the existing burn, shades are pushed back. Flames
use the blackbody fire already built (no smoke). Other elements keep their
current behaviour.

## 8. Enemy intelligence

Keep jinn.gd's state machine and the token system; replace `_choose_attack`
with utility scoring evaluated at 8 Hz:

    U(a) = w_d D + w_a A + w_o O + w_r R - w_c C - w_s S,  D = exp(-(d - d_ideal)^2 / (2 sigma^2))

O rises when the player is in recovery, out of stamina or has rolled the same
way three times; S penalises repeats; choice is softmax-random, not argmax.
Perception has a 0.2-0.35 s reaction delay (no input reading). Ring positions
for the pack: p_i = p_player + r (cos theta_i, 0, sin theta_i). Jinn limbs
use the same swept-hit and timeline code as the boy.

**LimboAI:** skipped (owner's decision); not needed. Our state machine is small and tested; LimboAI
would add a native binary per platform (iOS and Android builds included) for
behaviour we can express in ~150 lines of utility scoring.

Per type (no new species, lore unchanged): shades fast, low posture, short
pokes, pack pressure; walkers slow, wide delayed swings, high posture, light
hits barely move them; the King longer strings, directional weak points,
adapts to repeated tactics; watchers untouched.

## 9. Combat lab and tests

A lab scene (tools/combat_lab) with a dummy jinn: debug draw of the blade
points, previous blade positions, the swept volumes, contacts, hurtboxes, live
readouts (tip speed, swing angle, phase, D and its factors, posture, utility
scores, frame time).

New tests: blade trajectory vs the clip; a fast swing does not tunnel; hits
and misses at angles and heights; wall blocks; one hit per swing; two enemies
in one swing; i-frames; directional reactions; posture/hyperarmour; combo
buffer and cancel windows; group token limits; identical results at 30, 60
and 120 rendered fps (the sim is fixed 60 Hz). Existing 219 tests stay green.

## 10. Order of work (each step playable and tested)

1. Attack timeline resource + retuned timings/stamina; bounded turning; root
   motion instead of lunge. (Feel changes immediately.)
2. Blade sampler (last-run modifier) + hurtboxes + swept hits; replace
   `_melee_hit`; lab debug draw.
3. Damage model, posture, directional additive reactions.
4. Fire sign.
5. Jinn: utility choice, perception delay, swept limbs, per-type tuning.
6. Lock-on polish (switching, framing), IK weight layer, animation pass.

## Questions for you

1. The stamina and timing numbers above make combat noticeably slower and more
   committal. Is that the direction you want?
2. Should the Fire sign replace the current Fire enchant, or sit beside it on
   its own button?
3. Lock-on target switching on mobile: flick the camera stick, or tap the
   enemy?
4. LimboAI: skipped (owner's decision). The jinn keep their own state machine.
