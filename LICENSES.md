# Third-party license manifest

Every file not written for Hafid must be listed here before it is committed.
Rule: no Nintendo-derived code, data or ROM content, ever (see docs/adr/0002-no-decomp-code.md).

| Component | Version | License | Where | Notes |
| --- | --- | --- | --- | --- |
| Godot Engine | 4.6.3-stable | MIT | engine (not vendored) | https://godotengine.org/license |
| Jolt Physics (built into Godot) | engine module | MIT | engine | |
| Outline shader (inverted hull) | gdquest-demos/godot-shaders @ 2026-11-19 | MIT (code only; their CC-BY-NC-SA art is NOT used) | game/shaders/outline.gdshader | Adapted; credit in file header |
| Universal Animation Library 2 [Standard] (Quaternius), via Prashanna135/Souls-Like-Controller | 2026-12-01 | CC0 1.0 | game/art/third_party/ual2/ | Retargeted to the humanoid profile; Mixamo FBX from that repo not used |
| Blender (bpy 5.3.0 from PyPI) | 5.3.0 | GPL-3.0 (the tool) | tools/blender/ only, not shipped | Models it generates are our own output, not GPL |
| OpenCastle (castle-forge town planner) | wrong-nebula/opencastle @ main, 2026-11-30 | MIT, (c) 2026 OpenCastle contributors | game/journey/town_planner.gd | Ported to GDScript (geom.js raster + plane geometry, castle.js enclosure/gate/towers/curtains/keep/bailey/chapel/well, town.js walk/main street/market/lanes/plotsAlong/building); no OpenCastle assets or kits used. Credit + licence summary in file header |
| Motion-Matching (inertialization + foot locking) | orangeduck/Motion-Matching @ main, 2026-11-30 | MIT, (c) 2021 Daniel Holden (code only; its Ubisoft LaFAN1 data is CC BY-NC-ND and NOT used) | game/actors/boy/boy_inertia.gd, game/actors/boy/boy_foot_plant.gd | Ported to GDScript: decay_spring_damper_exact, halflife_to_damping, inertialize_transition/update, contact_update (unlock radius 0.2 m, halflife 0.1 s). Credit in file headers |
| The boy's face (painting and sketch) | owner's own artwork, 2026-12-01 | owner's copyright, made for Hafid | game/art/boy/source/, game/art/boy/face_paint.png | Painted by the project owner; prepared by tools/art/face_paint.py (levelled, three-quarter skew straightened, bare canvas filled, saturation x0.55) and projected by tools/blender/boy_face.py |
| ICT-FaceKit | ICT-VGL/ICT-FaceKit @ da5f95a | MIT, (c) 2020 USC Institute for Creative Technologies (full text in game/film/CREDITS.md) | not vendored; the solved head is in game/film/data/film_1..4.pack; shown in media/videos/hafid-teaser.mp4 and media/stills/teaser/ | The teaser boy's head is solved from its scanned face model (tools/teaser/src/ict_load.py, cast.py) |
| MakeHuman base body, bones and skin weights, through MPFB2 | makehumancommunity/mpfb2 @ 30c159e | CC0 1.0 (assets only; its GPL-3.0 code is NOT used) | not vendored; his body, bones and skin weights are in game/film/data/film_1..4.pack; shown in media/videos/hafid-teaser.mp4 and media/stills/teaser/ | The teaser boy's body (tools/teaser/src/body_build.py) |
| CMU Graphics Lab Motion Capture Database, clips 140_08, 111_06 and 07_04 | una-dinosauria/cmu-mocap @ 09a07f5 | free for all uses, credit asked | not vendored; his motion is in game/film/data/film_1..4.pack; shown in media/videos/hafid-teaser.mp4 and media/stills/teaser/ | Sitting, standing up and standing in the teaser (tools/teaser/src/mocap.py, anim.py); his walk in game/film is measured from 07_04 (tools/film_engine/tools/gait.py). "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217." |
| d3-celestial (star catalogue) | npm 0.7.35 | BSD-3-Clause, (c) 2015 Olaf Frohn (full text in game/film/CREDITS.md) | not vendored; the places of the stars are in game/film/data/film_1..4.pack; shown in media/videos/hafid-teaser.mp4 and media/stills/teaser/ | Star positions of the teaser's sky and of the constellations on his face (tools/teaser/src/stars_parse.py, starmap.py, sky.py) |
| Deep Star Maps 2020 (the Milky Way) | svs.gsfc.nasa.gov/4851, through pyvista/data | public domain, credit asked | not vendored; the sky made from it is in game/film/data/film_1..4.pack; shown in media/videos/hafid-teaser.mp4 and media/stills/teaser/ | NASA/Goddard Space Flight Center Scientific Visualization Studio. Gaia DR2: ESA/Gaia/DPAC (tools/teaser/src/deepsky.py) |
| Blender Cycles: light under the skin (random walk), the lean of a normal towards the viewer | projects.blender.org/blender/cycles, read in December 2026 | Apache-2.0, (c) Blender Foundation | game/film/face/skin.gdshader, game/film/film_cloth.gdshader, tools/film_engine/tools/face_sss.py | Followed, written anew; no file of Cycles is included |
| LimboAI (behaviour trees) | limbonaut/limboai, see addons/limboai/version.txt | MIT, (c) 2023-2025 Serhii Snitsaruk and the LimboAI contributors (addons/limboai/LICENSE.md) | addons/limboai/ | The jinn's decisions (game/actors/jinn/ai/) |
| Godot fallback font | bundled with engine | OFL / engine license | used by HUD via ThemeDB | Replace with an Arabic+Latin font (e.g. Noto Sans Arabic, OFL) before localisation |

Character models in `game/art/characters/*.glb` are original, generated by
`tools/blender/build_characters.py`. All code under `game/`, `tests/`, `tools/`, all placeholder geometry and all sounds in
`game/audio/` (generated by `tools/gen_sfx.py`) are original to this project.
Planned addons (Phantom Camera MIT, netfox MIT) are **not yet included**; add a row when vendored.
