# The game is to be online: a study (26 December, 10:05)

He: "The game should be an online game, that's the point of it". And at 09:56: "We're just studying what to do". Nothing of this is built.
**Read it before building anything new for the shooter: what is made for one player now has to be made again.**

## Where we stand
- Nothing in the shooter speaks to a network. 401 places in 20 of its files speak of "the hero": the town round him, loot, the ways of the dead, the display.
- What helps:
  - The player's body is steered by a short list (`ShooterHero.ctl`: move, look, aim, fire, roll …). Keys fill it, the phone's controls fill it, and for the people the
    game plays a small mind does (`Fighter extends ShooterHero`). A player on another device is one more who fills it.
  - `Breakdown` already runs eight such bodies at once (four round the pickup, four robbers) and up to fifteen of the dead.
  - The town is files, the same on every device. Doors and loot follow from one number (`game_seed`). Broken walls only look broken (docs/BROKEN_WALLS.md).
- Measured without a picture, as a server would run it (the avenue, seven raiders, six of the dead, the whole town standing; two slow cores, 2.1 GHz): 1.3 GB of
  memory, about 25 ms a step (script 17.3, physics 7.3) with every pose worked out. Thirty steps a second leave 33 ms.

## AGLS has no online part
Its author says so: "NOT replicated", made for single-player games (https://www.patreon.com/cw/JakubW/posts). Its files agree: not one server call in them. So for this part
"AGLS strictly" cannot hold, and these are the references:
- **Epic: "Understanding Networked Movement in the Character Movement Component"**, the movement we ported
  (https://dev.epicgames.com/documentation/unreal-engine/understanding-networked-movement-in-the-character-movement-component-for-unreal-engine). One's own
  body moves at once; the server decides; everybody else's is shown from what the server sends, smoothed.
- **ALS-Community** (MIT, https://github.com/ShadowfallStudios/ALS-Community): the system AGLS grew out of, made for online play. Read in `ALSBaseCharacter.h`: it sends the
  acceleration and the view, the wanted gait, stance and way of turning, the view mode and what is in his hands; and as single calls the roll's or climb's clip,
  jump, landing, ragdoll on and off. No bones: every device works out the animation itself.
- Motion matching asks for the path ahead. Sent wrongly, the others' bodies glitch in curves; so acceleration and view go along and each device predicts the path
  itself, as ours already does for its own.
- **Godot:** "High-level multiplayer" (ENet) and "Exporting for dedicated servers" (the same project without a picture), both in the 4.7 manual.
  **netfox** (MIT, https://github.com/foxssake/netfox, 24 November 2026; its publisher marks that version unstable): one clock for all, smoothing, prediction;
  netfox.noray gets through home routers.

## What I would do
**One server program:** the same project without a picture, first on a computer in the same Wi-Fi, later on a rented one. Not on a phone: iOS soon suspends an app that
leaves the screen (Apple, TN2277), and the match would stop for everybody.

| What | Who decides | What is sent |
|---|---|---|
| his own movement | his own device; the server checks that it is possible | place, speed, acceleration, view, gait, stance, weapon, many times a second |
| climbing, rolls, reloads, the car's door | his device begins, the server allows | which clip, where, when |
| shots | his device sees the hit, the server checks it and takes the health | from, to, whom |
| the dead, the robbers, the car | the server | place and state, less often |
| doors, loot | the server | only what changes |
| town, light, broken walls | nobody | nothing |

**The order, each step tried on two devices, with delay and loss added on purpose:**
1. Two people walk in the street, with AGLS's animation on both sides.
2. Shots and health.
3. `Breakdown` for four players together: the dead, the pickup. Who drops out is taken over by the game's own mind.
4. Doors, loot, and the town standing round each of them.
5. The four robbers as players too: four against four. Only here do lag compensation and cheating really matter.

## What it changes for the rest
- New houses and better broken walls stay useful (files, nothing to send), but step 1 comes first: the iPhone has to carry several full bodies, and nobody has measured it.
  A body of the player's kind takes 2.3 ms a step on this workspace.
- `city_stream.gd` stands the town round one person; the server needs all of it, or round each.

## Open
- Together first, or against each other from the start? (Recommended: together.) How many? (Four.) Where? (One Wi-Fi first.)
- **The animations' licence.** AGLS builds on Epic's Game Animation Sample, which is "UE-Only Content": Epic's terms allow it only in products that need Unreal
  Engine to run (https://www.unrealengine.com/eula-change-log/unreal, the terms themselves at https://www.unrealengine.com/eula/content). His supervisor is fine with it for the
  university. Before strangers install the game this has to be settled with Epic and AGLS's author, or the clips replaced; the system that plays them stays.
