# The game in the teaser's look

`game/film/` is the teaser film (`tools/teaser`) as a place in the game: first his face, close, while the lights change; then he sits on the crest of a
dune under the falling stars, you press a button, he takes his sword and stands up exactly as he does in the film, and then he is yours.

**The dune lies in the journey's own land.** Everything the game has stands there and is drawn as the film would: the fortress on its rock, the walled town
with its market, the empty villages half under the sand, the cliffs and their gorge, the houses round the well that has water, the pond with its palms and
rushes, the far village he looks for with its windows lit. The ink jinn come up out of the open sand; they do not come near a well with a lantern. Drink there
and he is whole again, and there he wakes when he has fallen. When he stands still, F lets him read the sky: a star falls where he has to go.
(`dune=1` after `--` gives the film's own empty dunes instead.)

**Play it:** open this repository in Godot 4.7.2 and press F5. Or

    godot --path . res://game/film/play.tscn

| Key | What it does |
| --- | --- |
| Space, Enter, pad A | he takes the sword and stands up |
| from then on | **the game's own keys**: W A S D or the left stick runs (a stick held a little walks), J or the left mouse button strikes, K rolls (held: guard), Space jumps, L rides the sword (E: faster), Tab looks at an enemy, R is his fire, F drinks at a well or reads the sky |
| Mouse, right stick | look round; wheel or two fingers: nearer, farther |
| Backspace | again from the beginning |
| 1 2 3, 0 | finest, middle, quickest picture; 0: it finds out by itself (as it does at the start, while the screen is black) |
| F3 | how fast it runs |
| Esc, pad Start | the menu: go on, wake at the last well, from the beginning, picture, whole screen, leave |
| F11 | whole screen |

**He is the game's own player.** From the moment he stands, `live/film_hero.gd` puts the real `Player` on the film's desert (`live/film_ground.gd`
gives him its ground), and `live/film_mirror.gd` lays every pose of the game's boy on the film's boy: his runs, rolls, blows, jumps, his feet on the
sand, the sword in his hand, on his back or under his feet. Nothing of the game's player is changed. While he only stands or walks slowly he holds
himself as in the film. The program for a Mac (`mac.sh`) has all of it. Where the game is missing (the folder on its own) he only walks: W A S D,
Shift quicker, R begins again.

**They are the game's own jinn.** `live/film_foes.gd` puts the real `Jinn` on this sand (what it wants, its blows, how it is hurt: the game's), and
`live/film_jinn.gd` says where round its bones the film's black smoke comes from: a hood, limbs, a cloak of strands that hang and swing, a few long strokes
that sweep round it; in the hood is a chalk mask with an ember behind the eye, and pale hands melt into the smoke at the wrists. It draws itself up out of
the sand, and blows away; only its mask stays lying there for a while.

**The smoke is real smoke** (`film_smoke.gd`, `smoke/*.glsl`; owner: "Can we make the jinn smokey less sharp"). Each jinn stands in a box of small cells
(96 x 96 x 80; coarser when the picture is) that goes with it. Every picture the smoke in it is carried along by the wind, by its own rising and by
swirls (`move`), comes fresh out of the body, is thrown aside by the blade and by whoever walks through, and thins out. Moon, meteors, fires and sky are
followed into it (`light`), the land's shadows too (`ground`), and the picture looks through it cell by cell and skips the empty ones (`most`, `draw`): it hides
what is behind it as far as it is thick. `smoke=0` brings the ink of before back.

The small one with eight legs that lives in the empty village (`InkCrawler`: how it walks, crouches and leaps is the game's)
is of the same smoke (`live/film_crawler.gd`). They darken the light like everything else (`boy/mask.glsl`). The fire they throw, and his own, is a lamp that lights sand,
walls, robe and masks and throws shadows, with sparks that cool from white to red (`live/film_fire.gd`). They do not vanish and come up behind him here.
Once in a while the enormous one (`WatcherJinn`) stands on the dunes against the stars and watches him; it comes slowly once he is near, and falls apart when he
has left it far behind or a well's light reaches it (`live/film_north.gd`, `_far_off`).

It needs a computer with the Forward+ renderer; the phone build leaves `game/film/` out. So far it has only run with Vulkan, on a processor that
plays graphics card. When a computer draws fewer than 20 pictures a second everything slows down together (his clothes need their small steps). For a Mac everything it asks of Metal is allowed on paper (every shader translates, no picture is used in a way Apple's
cards refuse), but nobody has started it on one yet, and how fast it runs on a real card is not measured. F3 shows it.

## What is where

- `game/film/film_scene.gd` sets everything for one moment: moon, meteors, sky, haze. `film_night.gd` is the film's own table of them.
- `film_boy.gd` + `boy/*.glsl`: his body, clothes and hair on the graphics card, and the light on him. Every point of him looks round for sky, sand
  and cloth, as the film's renderer does, and remembers it for a third of a second.
- `live/`: his bones (`film_rig.gd`), his walk (`film_walk.gd`), the wind (`film_wind.gd`) and the clothes and hair that move by themselves
  (`film_live.gd`, `cloth.glsl`, `curls.glsl`): the film's own cloth solver, 720 small steps a second. `film_hero.gd`, `film_ground.gd` and
  `film_mirror.gd` are the bridge to the game's player.
- `live/film_place.gd`: the journey's land and everything built on it, in the film's light: `film_mud`, `film_stone`, `film_rock`, `film_plain`, `film_bark`,
  `film_clay` (one body, `film_solid.gdshaderinc`), lit doors and flames (`film_lit`), leaves and twigs (`film_leaf`, `film_twig`), and which lamps count where
  he stands. `film_rock.gd` breaks the cliffs and stones, `film_green.gd` grows palms, rushes, grass and thorn. `film_north.gd`: the rules of the journey (wells,
  waking, where jinn come up, the star that shows the way). `film_menu.gd`: the menu. The pond is made in `look/pool.glsl`, before the lens sees the picture.
- `live/film_foes.gd`, `film_jinn.gd`, `film_crawler.gd`, `film_ink.gdshader`, `film_chalk.gdshader`, `film_smoke.gd`, `smoke/`: the jinn. `live/film_spray.gd`, `look/sparks.glsl`: sand that flies up
  from the sword he rides, from feet, rolls and blows. `live/film_bot.gd`: plays by itself for videos and tests.
- `land/`: the dunes, drawn up from the film's height function out to the horizon; ripples and footprints in two fine sheets that follow him.
- `film_look.gd` + `look/*.glsl`: the film's lens, stars, meteors, sand in the air, glow and print.
- `film_*.gdshader`: what sand, cloth, skin, hair and metal are made of, fitted to the film's renderer.
- `face/`: the close-up: skin with light under it, eyes, star freckles.
- `film_play.gd`: the play itself. `film_data.gd`: opens the packs in `data/` (118 MB; `tools/pack.py` makes them).
- `CREDITS.md`: whose free work is in the packs.
- `tests/`: `mirror.tscn` shows any clip of the game's boy on the film's; `match.tscn` draws single moments to be laid beside the film's own pictures; `hand.tscn` plays the scene with key presses;
  `walk_test.gd` walks him without a picture; `chk_look.gd` compiles everything; `dump_spv.gd` writes the shaders out for other tools.

## The tools here

`tools/*.py` turn the film's data into what the scene loads, and measure the game's pictures against the film's. The `*.sh` run the engine
without a screen. They need `FILM_WORK`: a folder with the film's work folder (`tz`, see `tools/teaser/build.sh`) and the engine's (`gm`).

| | |
| --- | --- |
| `shot.sh` | the whole shot, 48 pictures a second, two for each of the film's |
| `play.sh` | the scene plays itself: sits, stands up, walks by a plan |
| `game.sh` | the same inside the game's project, with the game's player and its buttons |
| `jbot.sh`, `dry.sh`, `final2.sh` | the stretch of the gameplay video: he runs, rides his sword and fights by himself; `dry.sh` without pictures, `final2.sh` the whole of it in parts at once |
| `fight_mix.py` | the sound of such a stretch, from the list of what was heard |
| `slip.sh` | walks him at any picture rate without drawing and measures whether his clothes stay in place |
| `mac_north.sh`, `mac_north_play.sh` | the whole journey as a Mac program; plays the finished file's own data here, in a window, with real key presses |
| `mac.sh` | the film's dunes alone as a Mac program |
| `mac2_play.sh` | plays the finished Mac program's own data here, in a window, with real key presses |
| `msl.sh` | puts every compute shader through the way it goes on a Mac (SPIRV-Cross to Metal) and says what would fail there |
| `msl_run.sh` | the same for every shader a run has given to the driver, the drawn ones too (`MESA_SPIRV_DUMP_PATH=folder` while it runs) |
| `cmpall.py`, `cmplook.py`, `drift.py` | how far a game picture is from the film's, by surface, by distance, by place |
| `clip.py`, `pairs.py`, `three.py` | film and game together, as a video or a picture |
| `pack.py` | all data into the packs |
| `gait.py`, `live_data.py`, `land_tab.py`, `play_sound.py` | his walk from the measured one, his clothes' threads, the dunes' numbers, the sounds |

Credits are those of the film, see `tools/teaser/README.md`, and one more measured walk (CMU 07_04).
