# Jinn overhaul: research and plan

Status: plan for review (owner). Phase 1 started with the suggested first
three: the Zawba'a body is built from its vortex (`ZawbaaBody`, Rankine
field in `Rankine.gd` + `zawbaa_sand.gdshader`, unit tests in
`tests/rankine_test.gd`); Nasnas and Ghul are greyboxes; silhouette test in
`tools/jinn_silhouettes.tscn` (lit + pure black). Not wired into the game. Combat target:
Dark Souls, not Shadow of the Colossus (no climbing the jinn for now).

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

### 1. Zawba'a: the whirlwind (replaces the shade)

- **Silhouette:** a tall, narrow funnel of sand, wider at the top, a few
  tatters of cloth and dry thorn caught in it. No face, no limbs; it leans
  into its path.
- **Physics:** a Rankine vortex. Tangential speed v = Gamma r / (2 pi R^2)
  inside the core radius R, Gamma / (2 pi r) outside; an updraft lifts
  grains, which fall out ballistically at the rim. Its lean follows its
  velocity (pressure gradient). Sand and debris particles use exactly this
  field; the boy's daraa and scarf feel it.
- **Contradiction:** it is the most common sight in the desert and harmless
  most of the time; only some of them are jinn.
- **Moves:** *pull* (anticipation 0.8 s, the funnel widens; active 1.2 s,
  inward radial velocity drags the boy; counter: roll out tangentially),
  *lash* (0.5 s, a tatter whips; 0.15 s active; 0.6 s recovery), *burst*
  (1.0 s, it tightens and brightens; 0.2 s ring of sand; 0.9 s recovery,
  the collapsed funnel is exposed).
- **Weakness:** at the end of a burst the core is visible: strike it.

### 2. Nasnas: the half-man (replaces the walker)

- **Silhouette:** half a body split vertically: one long leg, one arm that
  drags a stone or bone club, half a head with one eye, the open side
  wrapped in rags. Immediately readable and unlike anything else.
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

- **Silhouette at range:** a lone traveller with a camel on a far crest, the
  current omen. **Up close:** it unfolds into something too tall and too
  thin, hyena-like hindquarters, long forearms, its traveller's robe now a
  hide.
- **Physics/animation:** the unfolding is a rig transition (bones lengthen
  over 1.2 s); limbs placed by IK on the sand, so it climbs dunes properly.
- **Contradiction:** it asks for water in a human voice before it changes.
- **Moves:** *feint* (starts a swipe, stops; the real swipe follows with a
  second cue), *lunge* (0.9 s anticipation, low and long), *grab* (unblock-
  able, slow 1.2 s anticipation, the arms spread; roll through).
- **Weakness:** iron. The takouba staggers it more (posture x1.5).

### 4. 'Ifrit: smokeless fire (the fireball thrower, rare)

- **Silhouette:** a figure only visible as heat shimmer, edged with a thin
  flame line, no smoke at all. Taller than a man, horns of shimmer.
- **Physics/rendering:** a screen-space refraction offset from a noise
  field drifting upward at buoyant speed; flames are an emission edge where
  the shimmer meets the air. The sand under it scorches to glass.
- **Contradiction:** it is courteous; it offers a bargain (a pact like the
  Kel Essuf mediums keep) before it fights.
- **Moves:** *fireball* (current, kept: 0.85 s throw, homing 1.6 rad/s),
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
  every humanoid type; the Zawba'a has no back and cannot be parried
  (it has a core instead).
- **One attacker at a time** (token system, built), the night paced by the
  director (built).
- **Telegraph layers:** silhouette change + sound + light on the sand. No
  floating UI.

## Technology needed

| Need | Approach |
| --- | --- |
| Vortex body (Zawba'a) | GPU particles advected by an analytic Rankine field + a swept cloth/sand shell mesh |
| Half body (Nasnas) | Blender: split the humanoid rig, rebuild the open side as rags; ballistic hop solver |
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
   ghul at range; Zawba'a in wind; Nasnas in troughs; 'Ifrit rare).
5. **Audio and polish; video.**

## Decisions for the owner

1. Which three first? Suggestion: Zawba'a, Nasnas, Ghul (they replace the
   current shade/walker/omen with the most distinct silhouettes).
2. Tone: mythic and melancholy (contradictions above), or closer to horror?
3. Keep the 'Ifrit's fireballs as the ranged threat?
4. Should the Kel Essuf use the boy's amulet as a mechanic?

## Sources

- [Britannica: jinni (ghul, si'la, 'ifrit classes)](https://www.britannica.com/topic/jinni)
- [Cultural Survival: the Kel Essuf](https://www.culturalsurvival.org/node/3880) · [Rasmussen, oral tradition and Tuareg spirits](https://journal.oraltradition.org/wp-content/uploads/files/articles/13ii/2_rasmussen.pdf)
- [EBSCO research starter: jinn](https://www.ebsco.com/research-starters/ethnic-and-cultural-studies/jinn-genie)
- [Medievalists: demons, djinns and devils (al-Qazwini)](https://www.medievalists.net/2020/10/demons-djinns-devils/)
- [Elden Ring: it's all about the boss (Miyazaki on contradiction and meaning)](https://www.cookandbecker.com/en/article/295/elden-ring-it-s-all-about-the-boss.html)
- [Designing for difficulty: readability in ARPGs (Death's Gambit GDC)](https://www.gamedeveloper.com/game-platforms/designing-for-difficulty-readability-in-arpgs)
- [Inverse: Bloodborne enemy design](https://inverse.com/gaming/bloodborne-enemy-designs-fromsoftware-best-monsters/amp)
