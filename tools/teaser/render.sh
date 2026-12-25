#!/bin/bash
# Renders the film, grades it, puts the sound on and checks it for flashes. Stop it any time:
# started again it goes on with the frames that are missing. One process only, a frame takes up to 9 GB of memory.
# usage: PY=/path/to/bpy-env/bin/python ./render.sh          PREVIEW=1 for a quick, soft version
set -euo pipefail
cd "$(dirname "$0")"
PY=${PY:-python3}
if [ -n "${PREVIEW:-}" ]; then D=frames_preview; W=640;  S=8;  BACK="hair=30000"; FACE="hair=22000 fuzz=0";     SIZE="1280 536"; CRF=18
else                            D=frames;         W=1920; S=10; BACK="hair=60000"; FACE="hair=60000 fuzz=26000"; SIZE="1920 806"; CRF=15; fi
$PY src/seq.py "$D" back 305 612 1 $W $S $BACK parts=True denoise=False
$PY src/seq.py "$D" face 0 304 1 $W $S $FACE parts=True denoise=False
$PY src/post.py "$D" "$D/png" 0 628 1 $SIZE "${JOBS:-4}"
$PY src/assemble.py "$D/png" "out/$D.mp4" 1 $CRF out/teaser.wav
