# Design research: combat, traversal, effects

What shipped games and their developers say, and what it means for North.
Each finding is marked **[in North]** (already built), **[done now]** (built
in this pass) or **[next]** (recommended).

## Combat

1. **Every attack has three phases: anticipation, active, recovery.** Dark
   Souls 3 enemy attacks are taught this way. Amalur's frame data is about
   6–7 frames of anticipation, about 5 active frames, then follow-through.
   Naughty Dog tags melee timelines with hit frames, tracking windows and
   invulnerable spans. **[in North]** Jinn have a telegraph, active and
   recovery time per attack, and facing locks at 70% of the telegraph so
   the tell can be read.
2. **A telegraph must invite an immediate reaction. A long delay is not a
   tell.** Most complaints about Elden Ring bosses are about delayed
   windups with no fair cue. Tells should be layered: animation, sound,
   VFX, voice, rumble. **[in North]** Rings and eyes flare in the attack
   colour, plus a sound cue per attack. **[done now]** The walker (30%)
   and the King (35%) sometimes hold a swipe or lunge 0.45 s longer, but
   always with a second cue: a white eye glint plus a high chime 0.25 s
   before the blow. Never a silent hold.
3. **Fight packs one attacker at a time.** God of War 2018 tuned its
   aggression tokens to reward offence with short windows of player
   advantage. **[in North]** The jinn attack token. **[done now]** After
   a jinn gives up its turn, the next waits 0.35 s, or 0.9 s if the boy
   landed blows on it during its turn (simulated time, so recordings are
   exact).
4. **A missed parry should fall back to a guard, not punish the player.**
   Sekiro's deflect is generous for exactly this reason, and Lies of P's
   Perfect Guard is the same press as guard, just timed. **[in North]**
   Guard pressed ≤150 ms before the hit is a parry; later it is a block
   that costs stamina.
5. **Posture beats HP for duels.** Sekiro drains posture with attacks and
   deflects, and a broken posture opens a deathblow. It is weaker against
   erratic non-humanoid enemies. **[done now]** Posture on the walker
   (100) and the Jinn King (160): a parry adds 34, a heavy blow 18, a
   light hit 4; it drains after 2.5 s without hits. Full = "BROKEN", a
   2.6 s stagger, and the next blade hit is a deathblow (×3, at least 35%
   of max HP). Shades stay HP-only. **[done now]** posture is readable:
   the golden rings heat toward white-hot and spin faster as it fills.
6. **Hitstop holds both bodies on the hit pose.** God of War holds Kratos
   and the target on the first frame of the hit pose. Fighting games made
   hitstop universal. Suggested length: 40–60 ms, or 1–3 frames on big
   hits. **[in North]** 45 ms light, 90 ms heavy, 120 ms parry.
7. **Cancels and input buffering.** Action games either store a command
   until its window opens (buffer) or allow instant/partial cancels.
   Buffer windows should be short, and a newer input replaces an older
   one. **[in North]** A 0.10 s buffer for attack and dodge, a combo
   queue after windup, and guard can cancel attack recovery.
8. **Camera distance is a combat decision.** God of War pulled the camera
   back to track crowds, then closed in on the Baldur boss to sell
   punches. **[done now]** The camera eases out 1.6 m when 3+ jinn are
   within 8 m and 0.5 m for two; a one-on-one lock adds 0.6 m (was a
   flat 1 m).

9a. **Pace the night like a director.** Left 4 Dead's AI Director (Booth,
   GDC 2009) tracks player intensity and cycles Build Up, Peak and Relax,
   and reads performance (struggling players get fewer infected and more
   kits). **[done now]** `JinnDirector` pacing: intensity rises when the
   boy is hurt (x2.5 the HP fraction) and while jinn are within 9 m, decays
   only when none are; at 1.0 the night peaks (spawns stop), then a 22 s+
   breather until it falls under 0.35; below 35% HP spawns come 1.6x
   slower. Tests in `journey_test.gd`.
9b. **Resources come from aggression.** Doom Eternal (Hugo Martin's
   "aggressive resource management"): each resource is earned by a combat
   action (glory kill = health), pushing the player forward instead of
   hiding. **[done now]** a posture deathblow restores 18 HP and 35
   stamina, so breaking a big jinn is also how you recover.

9c. **Dark Souls 3's numbers (community mechanics sheet, gastevens).**
   Stamina regenerates 45/s; 1 point is enough to act and an action may
   drive it to -60 (no action until it is positive again); a roll grants
   12 i-frames = 0.4 s; hits during the enemy's active frames do +30%
   (counter attack); a parried enemy is open to a riposte, a turned back to
   a backstab (critical attacks: a weapon-specific multiplier); a hidden
   100-point poise bar resets after 30 s out of combat. **[done now]**
   STAMINA_REGEN 45, STAMINA_FLOOR -60 (1 point to act), IFRAME window
   0.40 s, COUNTER_HIT x1.3 on jinn in their active frames, ripostes on
   parried jinn and backstabs on turned backs (invincible criticals, ~3x
   / ~2.5x heavy - approximate, the sheet gives no universal multiplier).
   The Shadow of the Colossus climb is off (owner: Dark Souls, not SotC).

## Traversal

9. **Stamina is the brake, not walls.** Breath of the Wild lets you climb
   almost anything and lets stamina, hidden ledges and rest points turn
   every climb into a puzzle. Miyamoto cut a trick to regain stamina by
   hanging from a stabbed weapon. **[in North]** Climb anywhere, stamina
   cost, mantle at the top. **[next]** Rest ledges on ksar walls and rock
   outcrops (flat 30 cm lips) placed deliberately on tall faces.
10. **Climbing on moving things.** Shadow of the Colossus made the boss
    the level: a grip meter that drains while hanging. Ueda notes that
    simpler grip points cause fewer problems but cost scale. **[done now]**
    The walker and the Jinn King carry a climbable body on the world layer
    that moves with them; the boy's climb rides its motion and turning each
    frame (stamina is the grip meter), Attack while clinging drives the
    takouba in (26 damage + posture, costs stamina), and the creature
    shakes every few seconds, which drains grip twice as fast. Tests in
    `journey_test.gd`.
11. **Forgiveness is invisible.** Celeste uses coyote time (about 5
    frames), jump buffering (jump on the landing frame if pressed
    shortly before), corner correction and a softer jump apex. **[in
    North]** 0.12 s coyote time. **[done now]** A 0.13 s jump buffer,
    with a test. From Thorson's own thread (2020, ten "game-feel"
    items, "everything is fudged a tiny bit in the player's favor"): half
    gravity at the jump peak while jump is held, wall jumps from 2 px away,
    platform momentum kept for a few frames after it stops, a super
    wall-jump that converts after the fact. Measured elsewhere: coyote ~6
    frames, buffer ~4 (secondary, inconsistent). **[done now]** the apex
    hang: holding jump halves gravity while |vy| < 2.2 m/s (test: 34 vs 46
    frames of airtime). **[done now]** the 3D versions of the other two:
    an air kick off any wall within 0.95 m without grabbing it (the "2 px"
    wall jump), and momentum storage: letting go of a moving creature keeps
    its velocity (clamped 12 m/s). Tests in `journey_test.gd`.
12. **Surfing exists because walking alone wasn't fun.** Journey added
    sand surfing as a flowing alternative to walking (a jump button made
    players hop) and added surf zones after playtests to restore
    excitement. **[in North]** The hover sword-surf (a spring field
    holding 0.5 m, a grip-limited turn radius v²/a, natural crest
    launches).
13. **Guide with the world, not the HUD.** Ghost of Tsushima's Guiding
    Wind is a single vector from hero to goal that drives the grass and
    particles; no fluid simulation. **[done now]** Pressing Act with
    nothing to interact with means "read the sky": the global wind swings
    (0.9 rad/s) to blow from the boy toward the nearest working well and
    freshens for 25 s, so grass, palms, dust and the daraa all point the
    way; then it eases back to the prevailing wind. Tests in
    `journey_test.gd`.
14. **Procedural foot placement sells uneven ground.** AC3 predicted
    where Connor's feet would land and adapted the legs. Guerrilla
    (Horizon Zero Dawn traversal): the animation decides WHEN a foot is
    planted, code decides WHERE; ray from knee height, two-bone IK, and
    lower the pelvis. Ubisoft's GDC 2016 "Fitting the World" keeps more of
    the clip with a biomechanical solve. **[done now]** `BoyFootPlant`:
    a skeleton modifier before the TwoBoneIK3D casts a ray under each foot,
    moves planted feet (by their clip height) to the sand and drops the
    pelvis by the deeper foot; grounded states only (`tools/probe_slope`).

14a. **Carving physics checks the surf model.** The ideal-carving
    equation (Jentschura & Fahrbach, arXiv physics/0310086): a carved turn
    has radius R = R_sc cos(phi) (sidecut radius, edge angle) and the rider
    leans so gravity and centripetal force pass through the board:
    tan(phi) = v^2 / (g R). Together: **sin(phi) = v^2 / (g R_sc)**, so a
    pure carve is only possible below v = sqrt(g R_sc) (~8.3 m/s for a 7 m
    sidecut); faster, the turn must skid or widen. **[in North]** the rider's
    bank is atan(a_lat / g_eff) - the same balance - and the keel's grip
    limit (omega = mu F / (m v), radius v^2 / (mu g)) makes fast turns widen
    and skid instead of tightening, as the equation demands.

## Effects

15. **Visual weight must match gameplay weight.** Riot's VFX guide sets
    importance through size, shape, timing, value, saturation and
    opacity. Small attacks look small and ultimates look loud.
    Readability first: one primary shape, quiet secondaries.
16. **Effect timing: anticipation, impact, dissipation.** Peak within
    the first quarter of the effect's life, then a fast fade so it never
    clutters the next read. Slash trails are wide at the head and narrow
    at the tail (speed). **[in North]** The SlashFx arc peaks early and
    tapers; the blade trail is slerped, 0.2 s. **[next]** Heavy-hit arcs
    should be visibly bigger and brighter than light ones (now only
    ~1.3x); parry should get its own shape (a starburst), not a reused
    burst.
17. **Screen shake: trauma, squared, smooth noise.** Eiserloh (GDC 2016):
    hits add trauma 0–1, it decays linearly, shake = trauma², and
    offsets are sampled from Perlin noise over time instead of random
    per frame. Mostly rotation, including roll; keep it short (0.1–0.3
    s) and offer a "reduce shake" option. **[done now]** The camera rig
    uses this model (additive trauma, trauma², Perlin noise on pitch,
    yaw and roll plus a small offset).
18. **Juice is layering.** "Juice it or lose it" (Jonasson and Purho,
    2012) turns a flat Breakout into a fun one only through flashes,
    shake, particles and sound. The academic warning: too much juice
    hides which systems matter. **[in North]** Hit flash, hitstop, shake,
    sparks, smoke, popups and sound per hit.
19. **Sand is a material study.** Journey's team went to the beach to
    run and slide, and spent three years iterating sand rendering
    (glitter, ocean sheen, detail normals). **[in North]** Glitter,
    ocean-specular sheen, deformation, geosweep plumes, lingering dust.

## Painterly rendering (owner's art direction)

20. **Kuwahara-family filters** give a painted post-process: several
    overlapping kernels, output the mean of the lowest-variance one (edge
    preserving); the directional/anisotropic variants rotate the kernel to
    the local structure tensor (Kang et al. 2009) and leave brush-like
    marks. **[tried, dropped]** a depth-ramped anisotropic Kuwahara quad:
    in Godot a screen-reading material renders in the transparent pass
    from a copy taken before transparents, so it erased the clouds and
    the sand cloud, and the gain on the already-painted far terrain was
    small. Doing it right needs a post-transparent CompositorEffect
    (compute); not worth it while every surface is painted in world space.
21. **Strokes that stick to surfaces.** Meier's Disney work drives 2D
    strokes from 3D particles on the surface so strokes do not swim when
    the camera moves. **[in North]** every painterly shader here is world-
    or object-space (rock dabs, sand smears, bark plates, tuft cards,
    cloud dabs), so strokes stay put on the world.
22. **Paint height, not just colour.** Stroke-height maps (bump from the
    stroke layer) make paint read as paint. **[done now]** the rock's
    coarse stroke layer is a height: its edges bend the lighting normal
    (`paint_height`), so each knife stroke reads as a raised slab of paint.

## Built in this pass
- `game/actors/jinn/jinn.gd`: posture, BROKEN, deathblow (tests in
  `combat_test.gd`).
- `game/camera/camera_rig.gd`: combat framing by crowd size.
- `game/fx/slash_fx.gd`: heavier heavy hits, `SlashFx.parry` starburst.

- `game/camera/camera_rig.gd`: trauma-model camera shake (Perlin noise,
  additive, squared, roll).
- `game/actors/player/player.gd`: `JUMP_BUFFER` 0.13 s; a jump pressed in
  the air jumps again on the landing frame.
- `tests/combat_test.gd`: `_test_jump_buffer`.
- `tools/tech_demo.gd`: the demo's night fight is now a reactive fighter
  (guard in the last 0.1 s before a blow or fireball, counter on stagger),
  the same skill a player uses.

## Sources

- [Physics of Skiing: the ideal-carving equation (arXiv physics/0310086)](https://arxiv.org/abs/physics/0310086) · [Physics of a snowboard carved turn](https://nicholaswmin.github.io/alpine/articles/carving-physics/article.html) · [Carved turn (Wikipedia)](https://en.wikipedia.org/wiki/Carved_turn)

- [DS3 mechanics cheat sheet (raw)](https://raw.githubusercontent.com/gastevens/dark-souls-3-mechanics-cheat-sheet/master/ds3mechanicscheatsheet.md)

- [The AI Systems of Left 4 Dead (Booth, Valve)](https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf) · [Replayable cooperative game design (GDC 2009)](https://cdn.fastly.steamstatic.com/apps/valve/2009/GDC2009_ReplayableCooperativeGameDesign_Left4Dead.pdf) · [The aggressive resource management of Doom Eternal](https://www.gamedeveloper.com/design/the-aggressive-resource-management-of-i-doom-eternal-i-) · [Doom's push-forward design](https://www.gamedeveloper.com/design/how-doom-s-push-forward-design-cured-my-hoarder-syndrome)

- [Fitting the World: A Biomechanical Approach to Foot IK (GDC 2016)](https://gdcvault.com/play/1023009/Fitting-the-World-A-Biomechanical) · [Horizon Zero Dawn traversal (Guerrilla)](https://www2.slideshare.net/guerrillagames/player-traversal-mechanics-in-the-vast-world-of-horizon-zero-dawn) · [Foot placement on uneven terrain](https://docs.vulkan.org/tutorial/latest/Advanced_glTF/Procedural_Animation_IK/04_foot_placement.html)
- [Kang et al. 2009, image and video abstraction by anisotropic Kuwahara](https://umsl.edu/~kangh/Papers/kang_cgf09.pdf) · [On Crafting Painterly Shaders](https://blog.maximeheckel.com/posts/on-crafting-painterly-shaders) · [UE4 paint filter tutorial](https://www.kodeco.com/100-unreal-engine-4-paint-filter-tutorial?page=1) · [Meier 1996, painterly rendering for animation](https://www.cs.princeton.edu/courses/archive/fall00/cs597b/papers/meier96.pdf)

- [Thorson's Celeste game-feel thread](https://threadreaderapp.com/thread/1238338574220546049.html) · [DS3 mechanics cheat sheet (startup/active/recovery, parry frames)](https://github.com/gastevens/dark-souls-3-mechanics-cheat-sheet/blob/master/ds3mechanicscheatsheet.md)
- [Anatomy of an Enemy Attack in Dark Souls 3](https://www.gamedeveloper.com/game-platforms/anatomy-of-an-enemy-attack-in-dark-souls-3)
- [How Naughty Dog defined melee in The Last of Us Part II](https://gamedeveloper.com/design/how-naughty-dog-defined-melee-attacks-and-behaviors-in-i-the-last-of-us-part-ii-i-)
- [Aztez: The Amalur problem (frame data)](https://aztez.com/blog/2012/05/24/the-amalur-problem/)
- [Enemy attacks and telegraphing](https://gamedeveloper.com/design/enemy-attacks-and-telegraphing)
- [Elden Ring telegraph vs delay discussion](https://steamcommunity.com/app/1245620/discussions/0/3719440044270966891)
- [Combat Canceled: God of War & action game design](https://www.gamedeveloper.com/game-platforms/combat-canceled-i-god-of-war-i-action-game-design)
- [Game developers explain God of War (2018) combat](https://blog.playstation.com/?p=370399)
- [Behind the scenes of God of War's first boss](https://blog.playstation.com/2018/08/16/fighting-a-god-behind-the-scenes-of-god-of-wars-first-boss-battle/)
- [The Art and Science of Sekiro's Combat](https://www.superjumpmagazine.com/the-art-and-science-of-sekiros-combat/)
- [Breaking down Sekiro's combat](https://game-wisdom.com/critical/breakdown-sekiros-combat-broken)
- [Lies of P guard system](https://www.ginx.tv/en/guard-system)
- [BotW: gravity to go forward](https://gamedeveloper.com/design/breath-of-the-wild-open-world-analysis-gravity-to-go-forward)
- [BotW cut stamina-regain idea](https://www.siliconera.com/breath-wild-cut-idea-made-possible-regain-stamina-climbing/)
- [BotW climbing as adventure](https://gamesradar.com/the-legend-of-zelda-breath-of-the-wilds-climbing-is-the-secret-ingredient-that-finally-adds-real-adventure-to-open-world-gaming)
- [The Art of Shadow of the Colossus: gameplay](https://gamedeveloper.com/design/the-art-of-shadow-of-the-colossus-2-6-gameplay-and-story)
- [Celeste forgiveness (coverage)](https://gigazine.net/gsc_news/en/20200317-celeste-action-feel-things) · [Maddy Thorson: Celeste & Forgiveness](https://maddymakesgames.com/articles/celeste_and_forgiveness/)
- [Journey design (Siliconera)](https://www.siliconera.com/the-inspiration-and-goal-behind-thatgamecompanys-journey/) · [Designing Journey (Adventure Gamers)](https://adventuregamers.com/article/designing_journey) · [Sand Rendering in Journey (GDC)](https://gdcvault.com/play/1017742/Sand-Rendering-in)
- [Ghost of Tsushima Guiding Wind (GDC 2021)](https://gdconf.com/news/see-how-ghost-tsushima’s-guiding-wind-came-life-gdc-2021) · [Using vorticles to simulate wind](https://gamedeveloper.com/design/using-vorticles-to-simulate-wind-in-i-ghost-of-tsushima-i-)
- [AC3 procedural animation (GDC 2013)](https://www.pcgamer.com/gdc-2013-the-ai-tricks-behind-xcom-assassins-creed-3-and-warframe)
- [League of Legends VFX style guide](https://nexus.leagueoflegends.com/en-us/2017/10/dev-leagues-vfx-style-guide/) · [10 tips from it](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)
- [Math for Game Programmers: Juicing Your Cameras With Math (GDC 2016)](https://gdcvault.com/play/1023146/Math-for-Game-Programmers-Juicing) · [Bevy trauma shake example](https://bevy.org/examples/camera/2d-screen-shake/)
- [Game feel (Wikipedia)](https://Www.wikipedia.org/wiki/Game_feel) · [Juice that matters](https://molbv.github.io/blog/2025-06-24-juice-polish.html) · [arXiv: juice critique](https://arxiv.org/pdf/2011.09201)

## Speed, light and fire (owner: motion blur, sword light like the reference clip, better fireballs)

- **Motion blur is a shutter, not a smear.** A film camera integrates light
  while its shutter is open: exposure = (shutter angle / 360) / fps. Per
  pixel, blur = screen velocity x exposure. Godot 4's velocity buffer holds
  `prev_uv - uv` per frame (forward_clustered shader, `motion_vector`), so
  blur(uv) = velocity x exposure x fps, which keeps the same length at 30
  and 60 fps (`tests/light_test.gd`). Taps whose own velocity is much
  smaller than the centre's are rejected so a foreground that moves with
  the camera (the boy) does not smear into the background (the idea behind
  McGuire et al., "A reconstruction filter for plausible motion blur", I3D
  2012). Applied after transparents on the HDR buffer, before glow and
  tonemapping, as light accumulates. Exposure ramps 0 -> 1/100 s between
  8 and 30 m/s: combat stays sharp (Dark Souls readability).
- **Lateral chromatic aberration** grows linearly with field height in a
  real lens; a slight amount, scaled by speed, sells velocity without shake.
- **The reference clip's rainbow spokes are a crossed diffraction grating.**
  Grating equation d sin(theta) = m lambda; a crossed grating has orders on a
  lattice (m, n), each at angle ~ lambda |(m, n)| / d in direction (m, n).
  So each order is a dash running violet (inner) to red (outer); orders on
  one lattice line make a spoke of repeating rainbows; orders 2 and 3
  overlap (3 x 380 nm < 2 x 700 nm). Orders up to 2 give the 16 spoke
  directions seen in the clip. Each wavelength is weighted by the source's
  Planck spectrum, so a red-hot blade throws spokes with no blue.
  Monochromatic spectral colours lie outside sRGB; they are mapped to the
  gamut edge.
- **Colour from temperature.** Planck's law integrated against the CIE 1931
  colour-matching functions (Wyman, Sloan and Shirley 2013 multi-lobe fit,
  JCGT 2(2)) then XYZ -> linear sRGB. 1500 K ember red, 6500 K white,
  16000 K blue-white: the clip's red -> white -> blue sequence is a body
  heating up. The blade heats with a first-order lag (tau 0.18 s) and cools
  by Newton's law (tau 0.6 s).
- **Smokeless fire.** Below the Draper point (~798 K) a hot body or gas
  gives no visible light, so fire that does not soot simply ends at its
  edge. Embers cool by Newton's law and vanish at that temperature: no smoke,
  no ash (the jinn are made of *marij min nar*, smokeless fire).
- **A flame streams along the relative wind and rises by buoyancy.** Rise
  speed of hot gas (Froude scaling) u = sqrt(g L dT / T_air): a 0.6 m ball at
  1900 K in 310 K air rises at ~5.5 m/s, so at 10.5 m/s the tail sits ~28 deg
  above the flight line.
- **Blasts grow as R ~ t^(2/5)** (Sedov-Taylor, R = xi (E t^2 / rho)^(1/5)):
  fast at first, then slowing; a ground burst is a hemisphere.
- Sources: [Godot forward_clustered shader (motion vectors)](https://github.com/godotengine/godot/blob/4.4-stable/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl) · [Godot CompositorEffect docs](https://docs.godotengine.org/en/stable/classes/class_compositoreffect.html) · [McGuire et al. 2012, plausible motion blur](https://casual-effects.com/research/McGuire2012Blur/index.html) · [Wyman, Sloan, Shirley 2013, analytic CIE fits](https://jcgt.org/published/0002/02/01/) · [Diffraction grating (HyperPhysics)](http://hyperphysics.phy-astr.gsu.edu/hbase/phyopt/grating.html) · [Draper point](https://en.wikipedia.org/wiki/Draper_point) · [Taylor-von Neumann-Sedov blast wave](https://en.wikipedia.org/wiki/Taylor%E2%80%93von_Neumann%E2%80%93Sedov_blast_wave)

## The lowland ksar and its town (owner: "create another village ... using OpenCastle")

Source: [OpenCastle](https://github.com/wrong-nebula/opencastle) castle-forge (MIT). Its planner is a rule-based
**land raster** planner (not WFC, not a shape grammar): every placement asks a 1 m grid what each cell already is,
then paints its own footprint. Ported to GDScript in `game/journey/town_planner.gd` (the plan is data; the build is
`journey_world.gd` in the game's own mud architecture: `_mud_block`, `_arch`, `_house`, `_minaret`, date palms).

| OpenCastle (file: function) | Kept as | Re-dressed for the Sahara |
| --- | --- | --- |
| geom.js `Raster` fill/free/stroke | identical (1 m cells, cell-centre test) | + an exact polygon test for sub-metre slivers the raster misses (caught by `town_test`) |
| castle.js `enclosure` (quad/polygon) | identical, corners off by up to 1 m | the ksar's rectangle |
| castle.js gate side: max `outward(i)·u`, sides < 18 m penalised | identical | `u` = toward the nearest point of the caravan route |
| castle.js towers at corners + every `towerEvery`; curtains end `r·0.55` inside towers; `foot` to the lowest ground outside | identical | square battered mud towers, stepped merlons |
| castle.js `placeKeep`: farthest corner from the gate, slid toward the centre until clear, shrunk ×0.85 | identical | the **agadir** (fortified granary) |
| castle.js `placeBailey`: backs against the curtains, longest first, gate side last | houses wall to wall all round the inside, a passage every 4th | the ksar's own houses |
| castle.js `chapel`: turned east, spiral search | identical yaws (−π/2 ± 0.35, 0.75) | the **mosque**, qibla wall east, minaret at the far corner |
| town.js `walk`: bend, turn along slopes > 1:10, turn from anything built, stop at a street | identical | — |
| town.js main street → market → roads → lanes | identical order | stalls with cloth awnings in the square |
| town.js `plotsAlong`: convex quads square to the front, sides within 0.35 of square, shared sides round bends | identical | plots 11–17 m deep (not a 28–58 m burgage) |
| town.js `building` + `site.base` | house at the street front, foundation to the lowest ground, none on > 2.45 m fall | a **courtyard house**: block 55–75 % of the plot, walled court behind, a date palm in some |

Not ported: OpenCastle's terrain edits (ditch, levelled court; our dunes are a bake), its kits/genomes/MAP-Elites
(the look is ours), the town wall, churches' yards, burgage back-buildings.
Site: the flat trough at (160, 370), 90th-percentile slope 3.6° over the town's footprint, 158 m off the route; the town grows toward the route but stops ~45 m short of it (the route and its dunes stay open to ride).
`tests/town_test.gd` (14 checks): determinism, gate toward the route, curtains end in towers, no shared ground,
no house in a street, every door on a street, qibla east, agadir at the far side, nothing on > 2.45 m fall.

![overview](images/town_overview.png) ![street](images/town_street.png) ![plan](images/town_plan.png)
