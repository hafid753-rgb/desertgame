# Combat and body study: FromSoftware, Team Ico, and what Hafid takes

How the Souls games and Sekiro make a fight satisfying, and how Ico and
Shadow of the Colossus make a small body feel heavy, mapped to Hafid's
systems with the numbers used. Each idea is something the code does and a
test checks. Community-measured figures are marked as such.

## 1. What makes a FromSoftware fight satisfying

| Principle | In their games | In Hafid | Where | Test |
| --- | --- | --- | --- | --- |
| **Commitment** | Attacks can't be cancelled once the blade is live; you "commit to your actions and think about your inputs" (Bandai Namco's official Elden Ring combat guide) | No roll during the active frames; roll-cancel opens at 50-60 % of recovery; turning is bounded per phase (540, 240, 45, 120 deg/s) | player.gd `_tick_attack` | combat_test "no roll during the active frames", "cannot snap 180 deg" |
| **Stamina economy** | DS3: 45/s regen, 0.7 s delay, a roll grants 12 i-frames (0.4 s) | Same numbers; light 16, heavy 30, roll 18, sign 35 | player.gd constants | combat_test |
| **Readable timing** | A DS3 straight sword R1 chains every 0.633 s, a greatsword every ~1.02 s (heyobi/ds3-frame-dps, from the game's own animation data) | The takouba sits between them: 0.78 s light cycle, 1.35 s heavy. In the journey the boy swings it at a greatsword's pace, a cut a second, and each does 1.35 times as much (owner: "Kid animations are too fast"; `ATTACK_SLOW`, `ATTACK_WEIGHT`) | `COMBO`, `HEAVY_ATTACK` | combat_test "light cycle between" |
| **Poise and hyperarmour** | Elden Ring enemies carry a hidden poise pool, 15-65 for normal enemies and 80-120 for bosses (community wiki); big weapons have hyperarmour late in the swing (DS3) | Jinn posture with regen delay; the heavy has hyperarmour from 15 to 75 % | jinn.gd, `in_hyperarmour` | combat_test "heavy hyperarmour" |
| **The guard counter** | Elden Ring: a heavy right after a block, a "slow yet powerful swing that can stance-break enemies" (official guide); community-measured stance damage of 36 for a colossal weapon, against a boss's ~80 (Margit) | `GUARD_COUNTER`: within 0.6 s of a block, attack answers with a fast heavy (0.30 s windup, hyperarmour), posture x3.4, the highest of any normal attack | player.gd `_on_attack_pressed` | combat_test "guard counter" |
| **Deflect and parry** | Sekiro: a deflect damages posture, and mashing guard does not work | Parry window 0.15 s from the guard press; a parry opens a 1 s counter window and a 96 riposte | player.gd `receive_attack` | combat_test "parry", "riposte" |
| **Criticals** | Ripostes and backstabs on a broken stance | Riposte 96, backstab 80, stagger | `RIPOSTE`, `BACKSTAB` | combat_test "criticals" |
| **The wall bounce** | In Dark Souls a big weapon swung into a wall rebounds and the swing is lost | The live blade is swept against the world; a steep face struck with the outer 3/4 of the blade before the swing is through recoils: sparks, a clang, 4 frames of hitstop, 0.42 s of recoil | `_blade_meets_world` | journey_test "wall bounce" |
| **Delayed strikes, telegraphs** | Enemies hold their windups to punish panic rolls | Jinn telegraph rings and delayed strikes; a utility AI with a reaction delay | jinn.gd, jinn_utility.gd | combat_test "delayed strike", jinn_ai_test |

## 2. Hit feel: the freeze, the bite, the ground

**Hitstop grows with the hit.** FromSoftware never publishes its freeze
frames. The best-documented model is Super Smash Bros. Melee's hitlag,
reverse-engineered by the community (SmashWiki "Hitlag"):

    frames = floor(d / 3 + 3)        (60 Hz)

Reading Hafid's damage as Smash percent gives a light cut (~10) 6 frames and
a heavy (~32) 13. Criticals hold 1.5x, because FromSoftware lingers on
ripostes. The result is clamped to 3..16 frames.
`CombatMath.hitstop_frames`. The old freeze was a flat 0.045 / 0.09 s.

**Cut resistance.** After the freeze the swing slows while the blade passes
through the body, then recovers:

    r(t) = 1 - c e^(-t / tau),   c = clamp(m / 300, 0.12, 0.45),   tau = 0.07 s

The time lost over the cut is c·tau: 8 ms on a shade, 32 ms on a walker. That
is enough to feel the mass without breaking the attack timeline.
`CombatMath.bite_rate`, applied in `_tick_attack`.

**The sand.** With the clips' true grip (section 4) the diagonal chops come
down front-right and low. On a rise they bite the sand: a spray scaled by
blade speed, a gash pressed into the deform map, and a 2-frame catch. Contact
is swept along the blade and along the paths of three points on it each tick,
because a chop that comes down flat crosses the surface between two ticks
without the blade's own line ever touching it. On flat reg the tip passes
about 10 cm over the sand and nothing happens, which is the honest result.

**Sound.** The hit pitch drops with the damage (1.08 down to 0.78), so heavy
blows ring lower.

**No camera shake** (owner rule). The weight comes from hitstop, the bite,
flashes, sparks and sound.

## 3. A body with weight: Ico and Shadow of the Colossus

Team Ico built their characters' presence from procedural layers over
keyframes. Masanobu Tanaka's CEDEC 2017 talk on procedural animation across
the Team Ico games cites ICO's foot matching to steps of different heights,
and Agro and the colossi in Shadow of the Colossus. Hafid uses the same idea,
built from published developer techniques:

| Layer | Technique (source) | Numbers | Where |
| --- | --- | --- | --- |
| Clip changes keep their momentum | Inertialization (David Bollo, GDC 2018) in Daniel Holden's spring form (orangeduck/Motion-Matching, MIT, ported) | Halflife ~0.6x the old crossfade time; worst pose change 11.6 deg/frame against 17.7 for the crossfade | boy_inertia.gd |
| Feet don't slide | Holden's `contact_update` foot locking: pin on landing, release by the clip or past 0.2 m, both inertialized. The heel strike stops dead, because the ground's impulse is not carried into the spring | Planted feet move 0.0 cm after the strike | boy_foot_plant.gd |
| Turning on the spot steps round | A planted foot lets go once the body has turned 29 deg since it landed, one foot at a time, and re-plants on arrival | The stance gains +33 deg of twist over a 90 deg turn (+51 without), and the legs never cross | boy_foot_plant.gd |
| The gait matches the ground speed | Speed matching plus stride warping (UE5 Animation Warping): each clip's natural speed is measured from its planted foot (walk 0.66, run 4.2, sprint 6.4 m/s); play rate within natural limits, and stride warping covers the rest | Step lengths 0.71 m walking, 1.2 m running | boy_model.gd `_gait` |
| Footsteps | Prints, dust and a sand step (thump plus granular crunch, 3 takes) fire on the real heel strike, where the foot landed | | boy_model.gd `_on_step` |
| Lean into speed | An inverted pendulum stays over its feet only at theta* = atan(a/g) | 0.22 rad on a sprint start, back on braking, into turns | boy_weight.gd |
| Heel-strike compression | Pelvis kick dv = -k v; the legs fold through the IK and rebound | 1-3 cm at a run | boy_weight.gd |
| Gaze | The vestibulo-ocular reflex: the fast part of the head's pitch and roll is cancelled, and he glances at the threat or the thing at hand (neck 40 %, head 60 %) | | boy_weight.gd |
| Breath | Rate and depth rise with exertion, then recover | 0.28 to 0.75 Hz | boy_weight.gd |
| A child's carriage at rest | After ~2 s still, the shoulders round and drop and the head bows a little (half with the sword drawn); it lifts as soon as he moves. With nothing to look at he glances off and back every few seconds, like Ico's characters | | boy_weight.gd |
| The blade's inertia | I = mL^2/3 reaction torque on the pelvis and chest | | swing_weight.gd |

## 4. The grip, two hands, and the sand

**The mount is fitted to the clips' own motion.** The heavy clips came with a
weapon mounted differently from the template's one-handed sword. With either
the thumb-side or the little-finger mount, the arms swept sideways while the
blade stood up like a pole and passed over the enemy's head. The mount is
fitted over the fast frames (hand speed > 50 % of peak, 38 frames) of the four
attack clips:

- **Direction.** The blade lies in the swing plane (spanned by shoulder→hand
  and the hand's velocity) and near the arm's line, as a cut extends the arms.
  Out of plane went from 74.9 to 7.5 deg; the angle to the arm line from 88.6
  to 31.7 deg.
- **Roll.** The edge leads along the path. This is hasuji, the test-cutter's
  rule that the blade enters on the same angle as the swing, with no twist.
  The edge-lead error went from 55.3 to 11.7 deg.

Re-measured from the new mount, every cut lands in front of him (+4, +27,
−6, +1 deg). The old mount threw the chops ~55 deg right, and an aiming offset
had been compensating for it.

**Two hands on the grip (BoyOffHand).** The clips swing one-handed: the left
hand stays 0.6–1.25 m from the grip. In a two-handed grip the lead hand sits
by the guard and the rear hand on the handle just above the pommel; the lead
hand is the fulcrum, the rear hand the lever (Döbringer, Meyer; kenjutsu's
left hand at the kashira end). From the right hand's final pose, the left
wrist target sits 10 cm (a child's fist plus a gap) down the handle, and a
two-bone IK solves the left arm. When the grip is out of reach, the chest
turns into it, then the collarbone comes forward (each limited to 20 deg).
The hand then turns so its fingers wrap the handle the same way as the right.
The median gap between the hands through the swings is 0.18 m (the clips:
0.6–1.25 m). At the widest moments the left hand still misses the grip by up
to ~0.2 m, beyond what a child's arm can reach even with the turn.

**The sand stops the blade (BoyBladeGround).** With the fitted mount, the
chops' follow-through drives the blade toward the ground. When the tip would
sink deeper than 3 cm, the right wrist turns the blade in its own vertical
plane until it bites 3 cm in. The bite keeps the tip's path crossing the
surface, so the sand strike (spray and gash) still registers. The lowest tip
through all four attacks is −0.030 m (it was −0.56).

## 5. Sources

- Bandai Namco, "ELDEN RING Introduction Part 4 - Combat Guide" (guard counters, commitment): https://www.bandainamcoent.com/news/elden-ring-introduction-part-4-combat-guide
- Elden Ring stance and poise (community): https://eldenring.wiki.fextralife.com/Stance, https://eldenring.wiki.gg/wiki/Stance, https://steamcommunity.com/app/1245620/discussions/0/3729575042620520686/
- Elden Ring poise (community): https://progameguides.com/elden-ring/how-poise-stance-breaking-and-super-armor-works-in-elden-ring/
- Sekiro posture (community): https://sekiroshadowsdietwice.wiki.fextralife.com/Posture
- DS3 frame data: heyobi/ds3-frame-dps (MIT; data from the game's animation files)
- Hitlag formula (community): https://www.ssbwiki.com/Hitlag
- Masanobu Tanaka, procedural animation in the Team Ico games (CEDEC 2017); interview: https://gendesign.co.jp/qa_01/interview04en.html
- Daniel Holden, Motion-Matching (MIT): https://github.com/orangeduck/Motion-Matching; "Spring-It-On": https://theorangeduck.com/page/spring-roll-call
- David Bollo, "Inertialization: High-Performance Animation Transitions in Gears of War", GDC 2018
- Cat Prisbrey, Souls-like Template (Unlicense): https://github.com/catprisbrey/Cats-Godot4-Modular-Souls-like-Template
- Hasuji and test-cutting alignment: https://sites.google.com/site/rakushinkan/blog/article-on-hasuji, https://kendojidai.com/2021/12/27/hasuji-and-shinogi-yagisawa-makoto/
- Two-handed grip (longsword): https://swordfight.uk/gripping-the-sword/, https://myarmoury.com/feature_arms_gls.html

## 6. Not done yet

- The wall recoil reuses the library's Parried clip; there is no dedicated rebound clip.
- Jump attacks (Elden Ring's jumping heavy breaks stance).
- Weapon-on-weapon clashes (two attacks meeting).
- Walker overhead and sweep attacks (the showcase uses a shade).
