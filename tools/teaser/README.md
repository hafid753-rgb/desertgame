# The teaser film

26 seconds, made in Blender by script. It is not game footage.

A boy sits on the crest of a dune at night. A meteor storm lights his face, and
the stars under his skin show whenever a light finds them: the Big Dipper on
his right cheek, Cassiopeia on his left, the Little Dipper on his brow. The
camera pulls back to show him alone on the dune. From behind, he reaches for
his takouba, stands up and draws it out of the sand. At the end the same three
constellations wake in the sky.

| Time | What happens |
| --- | --- |
| 0:00 to 0:10 | Close on his face. The light changes from flash to pearl, ice, midnight, violet, rose, gold and ember. In the dark only the stars and the red shine of his eyes are left. |
| 0:10 to 0:12.7 | The camera pulls back: the dune, the sword, the Milky Way behind him. |
| 0:12.7 to 0:25.5 | From behind: he turns to the sword, takes it, stands up, pulls it free. The last meteor is the big one. |
| 0:25.5 to 0:26.2 | Dark. Only his constellations. |

- **Video:** `media/videos/hafid-teaser.mp4`, 1920 x 806, 24 pictures a second,
  with sound. It contains strobing light: the flash check below passes, but warn
  people when you post it.
- **Stills at full quality:** `media/stills/teaser/`.

![His face in the pearl light](../../media/stills/teaser/face.jpg)
![The sword shot](../../media/stills/teaser/sword.jpg)

## Changing things

These need no new render, only `src/post.py` and `src/assemble.py` again
(delete the finished PNGs first, they are kept when newer than the render):

| What | Where |
| --- | --- |
| Size, brightness, glow and twinkle of the stars on his skin | `STARS` in `src/comp.py` |
| Exposure and contrast | `src/tone.py` (his eyes are rendered to suit it: a big change needs the face shot again) |
| Sky, meteors, blown sand, the sand pouring off the blade | `src/fx.py`, `src/sky.py` |
| Sound | `src/sound.py` (made from noise, sines and plucked strings, timed by the light) |

These need a new render of the shot:

| What | Where |
| --- | --- |
| When each light comes, and its colour | `EV` in `src/light.py`; run `startrack.py face` and `sound.py` again |
| Colours of the lamps and of his eyes | `src/states.py`, `src/eyelook.py` |
| The camera | `src/cams.py` |
| His movement | `src/anim.py` (then the cloth and hair steps of `build.sh`) |
| His face and hair | `src/cast.py`, `src/face.py`, `src/curls.py` |

`src/assemble.py` prints a flash check with every film it makes. Keep it under
the limit: more than three flashes in one second can trigger seizures.

## Making it again

1. Two Python environments: one with `requirements.txt` (Python 3.13, Blender
   5.3 as a module), one with `requirements-cloth.txt` for the cloth solver.
   `ffmpeg` is needed for the video.
2. The downloads below, in `dl/`. They are not in this repository.
3. `PY=<first env>/bin/python SIM=<second env>/bin/python ./build.sh`
4. `PY=<first env>/bin/python ./render.sh` (`PREVIEW=1` in front for a quick, soft version)

`build.sh` writes about 3 GB to `cache/`. The render needs up to 9 GB of memory.
On four processor cores without a graphics card a frame of the sword shot takes
about 45 seconds and a close-up of his face about two and a half minutes. The
render can be stopped at any time and goes on where it was.

| Folder in `dl/` | What | From |
| --- | --- | --- |
| `ict-facekit/` | ICT-FaceKit, the scanned face model | github.com/ICT-VGL/ICT-FaceKit @ da5f95a |
| `mpfb2/` | MakeHuman's body, bones and skin weights | github.com/makehumancommunity/mpfb2 @ 30c159e |
| `cmu-mocap/data/140/140_08.bvh`, `cmu-mocap/data/111/111_06.bvh` | motion capture of sitting, standing up and standing | github.com/una-dinosauria/cmu-mocap @ 09a07f5 |
| `d3-celestial/` | star catalogue and the outline of the Milky Way | npm package `d3-celestial` 0.7.35, unpacked so that `d3-celestial/data/stars.8.json` exists |
| `gaia16k/` | NASA's star map as six pictures, `posx.jpg` to `negz.jpg` | github.com/pyvista/data, `Data/cubemap_space/16k.zip` |

Nothing from the reference clip is in this folder. The colours measured from it
are numbers in `src/states.py`, `src/eyelook.py` and `data/eye_cal.json`.

## What the scripts are

- **The boy:** `cast` (face), `skin_maps`, `eye_maps`, `kidgeo` and `head_bl`
  (head in Blender), `pearl` and `starmap` (what he wears on his skin), `face`
  (blinks, gaze, breath), `curls`, `head_guides` and `hair_sim` (hair),
  `body_build`, `rig`, `mocap`, `anim` (performance).
- **Clothes and sword:** `garments`, `xpbd`, `garment_sim` (cloth), `bazin`,
  `crinkle` (its surface), `hide` (keeps the body under the robe), `takouba`.
- **Place:** `terrain`, `dune`, `sky`, `deepsky`, `fx`.
- **Film:** `light` (every light, and what follows it), `states`, `eyelook`,
  `cams`, `film` (the scene), `seq` (renders), `passes`, `tone`, `comp`, `post`
  (grade), `startrack`, `sound`, `assemble`.
- **For looking at work in progress:** `still`, `sheet`, `closeup`,
  `playblast`, `prev_anim`, `prev_cloth`.

## Credits to give with the film

- Face: ICT-FaceKit, (c) 2020 USC Institute for Creative Technologies, MIT.
- Body: MakeHuman, CC0.
- Motion: "The data used in this project was obtained from mocap.cs.cmu.edu.
  The database was created with funding from NSF EIA-0196217."
- Stars: d3-celestial, (c) 2015 Olaf Frohn, BSD-3-Clause.
- Milky Way: "NASA/Goddard Space Flight Center Scientific Visualization Studio.
  Gaia DR2: ESA/Gaia/DPAC."
