# Jinn overhaul: research and plan

Status: owner decisions in (see the end). The Zawba'a is dropped. The jinn
now **emulate the boy**: they are built on his skeleton, mesh and toon art
(`KinModel`, `KinBones`) and play the same souls-like clips. Review scene:
`tools/kin_review.tscn`. Tone: melancholy. Fireballs kept and rebuilt as
smokeless fire (`Fireball`, `FireBurst`, `fire_ball.gdshader`). Not wired
into the night fights yet. Combat target: Dark Souls, not Shadow of the
Colossus (no climbing the jinn for now).

## The kin: jinn in the boy's shape

**Look (owner reference, latest):** every enemy is a **shadow figure**: the
borrowed shape drawn in black ink with long brush strokes and a dry-brush
edge (`ink_shadow.gdshader`), a pale chalky mask with one dark vertical
hole (`ink_mask.gdshader`; the 'Ifrit's hole glows at 1500 K), and ink
ribbons streaming off head, shoulders, hips and hands (`InkRibbons`):
each ribbon is the path of ink shed from a bone and carried by the air, a
free vortex around the figure (v = Gamma / 2 pi r) plus wind and lift, so
the ribbons sweep in arcs around the body like the reference.

Jinn take borrowed shapes (the ghul is literally "the shape-changer"); these
have borrowed the boy's, and each copy is wrong in one way. That is where
the melancholy comes from: the desert does not have monsters; it has
imperfect copies of a child who passed through it. (In the tradition every
person has a *qarin*, a jinn double; the 'Ifrit below is close to that idea.)

| Jinn | Built from the boy | What is wrong with the copy |
| --- | --- | --- |
| Nasnas | his body, daraa faded by sun, his takouba gone dull | only half: left arm, leg and eye collapse into the body (bone scale), the empty sleeve folds away; it hops |
| Ghul | his body grown to a man (1.75 m), indigo robe, the hawli slit empty | it stretches to 2.8 m, too tall and too thin (vertical scale), forearms lengthening |
| 'Ifrit | his exact shape | made of smokeless fire: heat shimmer, flame edge at a blackbody temperature, 1.3x |

## Why the current jinn read as "AI generated"

1. **One body for every type.** Shade, walker and watcher are the same
   mannequin silhouette made of smoke, scaled. Nothing distinguishes them
   at 30 m except size.
2. **Stock tropes.** Glowing white dot eyes, orbiting golden rings and black
   smoke are the most common generated-art shorthand for "spirit". They
   carry no meaning about these creatures or this desert.
3. **Symmetry and no contradiction.** Upright, symmetrical, idle-floating
   poses. Miyazaki asks that each boss carry a contradiction and a layer of
   meaning, "more than just a guy in armour"; ours carry neither.
4. **No material story.** Smoke on a mannequin says nothing. In the
   tradition jinn are made of *smokeless* fire (marij min nar); sand, heat
   and wind are the material of this world.
5. **Motion without physics.** They glide; nothing in their motion follows
   from a body, a mass or the wind.

## Pillars

1. **Grounded in the tradition, not generic fantasy.** The Saharan and
   classical sources give us distinct, specific beings (below).
2. **Silhouette first.** Each type must be identifiable as a black
   silhouette at 30 m and while moving. One dominant, asymmetric shape per
   type.
3. **Physics decides shape and motion** (owner rule). A whirlwind body
   follows a vortex; a one-legged hopper follows ballistics; a shimmer
   follows heat refraction. No hand-waved motion.
4. **Dark Souls readability.** Every attack has an anticipation the player
   can read, an active window and a punishable recovery, with numbers
   (below). Readability is never traded for difficulty (Death's Gambit GDC).
5. **A contradiction per jinn** (Miyazaki): something beautiful in the
   terrible, or kind in the dangerous, so they are memorable, not monsters.

## Sources in the tradition

- Classical classes (Britannica): **ghul**, a treacherous spirit of changing
  shape; **si'la**, a treacherous spirit of invariable form; **'ifrit**, a
  powerful, diabolical one (named once in the Qur'an, the jinn who offers to
  bring Sheba's throne to Solomon). **Marid**, the most powerful, linked to
  water.
- Popular lore (varies between sources, treat as inspiration): the
  **nasnas**, half a body (one eye, one arm, one leg); the **shiqq**, a
  half-formed lower jinn.
- Saharan / Tuareg: the **Kel Essuf**, "people of the wild, of solitude"
  (essuf is both the empty land and the loneliness it brings). They cause
  slow, wasting illness rather than sudden strikes; mediums keep pacts with
  them; **iron and silver amulets** (the Cross of Agadez) protect. The boy
  already wears a leather amulet with a silver plate.
- Jinn are made of smokeless fire: heat without smoke, the shimmer over hot
  sand.

## Proposed roster

Frame data is in seconds at 30 fps logic (DS3 convention). Anticipation
covers the readable telegraph; recovery is the punish window.

### (Dropped) Zawba'a: the whirlwind

Removed by the owner. The Rankine field stays as a tested utility for
ambient dust devils.

### 2. Nasnas: the half-man (replaces the walker)

- **Silhouette:** the boy, halved: one leg, one arm dragging his dulled
  takouba, one eye in the hawli slit, the empty side's sleeve folded away.
- **Physics:** moves only by hopping. Each hop is projectile motion computed
  to land at a chosen point: v0 from range and launch angle,
  t = 2 v0 sin(theta) / g. The landing point is known at takeoff, so the
  shadow on the sand is the telegraph.
- **Contradiction:** it is pitiable; it hums a broken song and offers half a
  gift (a dropped date) before it attacks.
- **Moves:** *hop-slam* (anticipation = the crouch + the shadow, 0.7 s;
  active at landing 0.1 s; recovery 0.9 s as it rebalances, the big punish),
  *club sweep* on its armed side only (0.6 s; 0.15 s; 0.6 s; dodge to its
  empty side), *delayed hop* (holds the crouch with a second cue: the eye
  flashes 0.25 s before launch).
- **Weakness:** its empty side. Backstabs land from that side.

### 3. Ghul: the shape-changer (new, dusk and night)

- **Silhouette at range:** a lone traveller in indigo on a far crest, the
  boy grown up, eyes gone from the slit. **Up close:** it stretches to 2.8 m
  over 1.2 s (smoothstep, no snap), too tall and too thin, forearms
  lengthening toward the sand.
- **Contradiction:** it asks for water in a human voice before it changes.
- **Moves:** *feint* (starts a swipe, stops; the real swipe follows with a
  second cue), *lunge* (0.9 s anticipation, low and long), *grab* (unblock-
  able, slow 1.2 s anticipation, the arms spread; roll through).
- **Weakness:** iron. The takouba staggers it more (posture x1.5).

### 4. 'Ifrit: smokeless fire (the fireball thrower, rare)

- **Silhouette:** the boy's own shape, only visible as heat shimmer edged with
  a flame line whose colour is a blackbody temperature, no smoke at all;
  1.3x his size.
- **Physics/rendering:** a screen-space refraction offset from a noise
  field drifting upward at buoyant speed; flames are an emission edge where
  the shimmer meets the air. The sand under it scorches to glass.
- **Contradiction:** it is courteous; it offers a bargain (a pact like the
  Kel Essuf mediums keep) before it fights.
- **Moves:** *fireball* (kept, rebuilt: 0.85 s throw, homing 1.6 rad/s;
  smokeless fire, colour from temperature, flame streaming along the
  relative wind bent up by buoyancy, embers cooling by Newton's law until
  the Draper point, burst growing as a Sedov-Taylor blast R ~ t^(2/5)),
  *flame line* along the sand (0.9 s, the sand glows first along the path),
  *heat burst* (1.2 s, the shimmer intensifies; 0.2 s; 1.0 s recovery).
- **Weakness:** water from a well (an elemental enchantment).

### 5. Kel Essuf: the people of solitude (replaces the watcher)

- **Never fights directly.** Seen only at the edge of vision; looking at one
  makes it gone. Its presence slowly drains stamina regeneration and
  steadies the wind into silence (audio drops out).
- **Counter:** the amulet. Holding Act raises it; the silver catches the
  light and they withdraw. Wells and other people (villagers) keep them
  away.
- **Contradiction:** they are lonely, not evil; at dawn one may leave a gift
  at a well.

### 6. The Jinn King: a marid of the oasis (later)

- Water-bound: rises from the oasis pool, body of moving water and sand.
  Phase 2 drains the pool. Posture and deathblow (already built) fit here.

## Shared standards (Dark Souls readability)

- **Anticipation >= 0.5 s** for anything that hits hard (human simple visual
  reaction is ~0.25 s; 0.5 s leaves time to choose). Fast attacks
  (0.3-0.4 s) do little damage.
- **Delayed variants always have a second cue** (eye flash, sound) 0.25 s
  before the strike (already built for the walker and the King).
- **Active windows 0.1-0.2 s**, recovery 0.5-1.0 s; the bigger the attack,
  the longer the punish window.
- **Ripostes, backstabs, counter hits (+30%), posture** (built) apply to
  every type (all are humanoid now: they are built on the boy).
- **One attacker at a time** (token system, built), the night paced by the
  director (built).
- **Telegraph layers:** silhouette change + sound + light on the sand. No
  floating UI.

## Technology needed

| Need | Approach |
| --- | --- |
| Kin bodies | The boy's rig and mesh (`KinModel`), per-bone scale on top of the clips (`KinBones`), palette tints |
| Half body (Nasnas) | Bone scale ~0 on one arm, leg and eye; ballistic hop solver (`NasnasProto`) |
| Unfolding body (Ghul) | Two rigs or bone-length animation; IK legs on terrain |
| Heat shimmer ('Ifrit) | Screen refraction shader (back buffer read, drawn after opaque), emission edge |
| Peripheral-only (Kel Essuf) | Visibility from camera angle: fade when inside the central 30 deg cone |
| Sounds | Wind, sand hiss, humming; each telegraph has a distinct sound |

## Phases

1. **Silhouettes (1 week of work):** greybox each type in Blender; a
   silhouette test scene (black on sand at 10/30/60 m). Owner review.
2. **Bodies and materials:** vortex, half-body rig, shimmer shader, ghul
   unfolding. Owner review on stills.
3. **Movesets:** frame data per the table above, unit tests for timings
   (like the existing telegraph tests), the ballistic hop and vortex pull
   verified numerically.
4. **Behaviour and pacing:** director roster per night phase (dusk omen =
   ghul at range; Nasnas in troughs; 'Ifrit rare).
5. **Audio and polish; video.**

## Decisions (owner, answered)

1. Which first? Owner unsure; chosen: **Nasnas, Ghul, 'Ifrit** (the Zawba'a
   is dropped).
2. Tone: **melancholy**.
3. Fireballs: **keep, make them look better** (done, see the 'Ifrit).
4. The amulet: the owner asked what it is. The boy wears a leather amulet
   with a silver plate (Tuareg amulets, like the Cross of Agadez, are worn
   against the Kel Essuf, the spirits of solitude). Proposal: the Kel Essuf
   never attack; near them stamina regenerates slower and the wind goes
   quiet; holding Act raises the amulet, the silver catches the light and
   they withdraw. Waiting for a yes/no.

## Sources

- [Britannica: jinni (ghul, si'la, 'ifrit classes)](https://www.britannica.com/topic/jinni)
- [Cultural Survival: the Kel Essuf](https://www.culturalsurvival.org/node/3880) · [Rasmussen, oral tradition and Tuareg spirits](https://journal.oraltradition.org/wp-content/uploads/files/articles/13ii/2_rasmussen.pdf)
- [EBSCO research starter: jinn](https://www.ebsco.com/research-starters/ethnic-and-cultural-studies/jinn-genie)
- [Medievalists: demons, djinns and devils (al-Qazwini)](https://www.medievalists.net/2020/10/demons-djinns-devils/)
- [Elden Ring: it's all about the boss (Miyazaki on contradiction and meaning)](https://www.cookandbecker.com/en/article/295/elden-ring-it-s-all-about-the-boss.html)
- [Designing for difficulty: readability in ARPGs (Death's Gambit GDC)](https://www.gamedeveloper.com/game-platforms/designing-for-difficulty-readability-in-arpgs)
- [Inverse: Bloodborne enemy design](https://inverse.com/gaming/bloodborne-enemy-designs-fromsoftware-best-monsters/amp)
