#!/bin/bash
# Makes everything the film needs (cache/), in order. The downloads listed in README.md have to be in dl/ first.
# usage: PY=/path/to/bpy-env/bin/python SIM=/path/to/cloth-env/bin/python ./build.sh
set -euo pipefail
cd "$(dirname "$0")"
PY=${PY:-python3}; SIM=${SIM:-python3}
mkdir -p cache/bvh cache/eye cache/skin out
step() { echo "== $*"; "$@"; }

# the downloads as plain arrays
step "$PY" src/ict_load.py dl/ict-facekit cache/ict.npz
step "$PY" src/body_build.py cache/body.npz
step "$PY" src/stars_parse.py dl/d3-celestial/data cache/stars.npz
cp dl/cmu-mocap/data/140/140_08.bvh dl/cmu-mocap/data/111/111_06.bvh cache/bvh/

# the boy: face, skin, eyes
step "$PY" src/cast.py cache/ict.npz cache/kid.npz
step "$PY" src/skin_maps.py cache/kid.npz cache/skin 4096
step "$PY" src/eye_maps.py cache/eye
cp data/eye_cal.json cache/eye/cal.json          # his eyes' colours, already measured (src/eyecal.py makes it again)

# the performance, then the clothes and the hair over it
step "$PY" src/anim.py
step "$PY" src/eyes_path.py                       # the cameras need it, so does hide.py
step "$PY" src/prep.py geo
step "$SIM" src/garment_sim.py 25.5
step "$PY" src/prep.py cloth terr terrf terrb tex
rm -f cache/body_raw.pc2                          # hide.py keeps the body as it was in this file
step "$PY" src/hide.py write
step "$PY" src/hair_sim.py
step "$PY" src/crinkle.py
step "$PY" src/bazin.py

# the sky over Chinguetti
step "$PY" src/deepsky.py
step "$PY" src/sky.py build
step "$PY" src/sky.py cam

# where the lights under his skin stand in every frame, and the sound
step "$PY" src/startrack.py face
step "$PY" src/sound.py out/teaser.wav
echo "ready: now ./render.sh"
