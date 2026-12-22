#!/bin/bash
# the whole sword shot in the engine, twice as many pictures as the film has (a faster screen would have more still): shot.sh first last
S=${FILM_WORK:?folder that holds tz, gm, bpyenv and godot}; cd $S/gm; rm -f out/shot/s.done
$S/bpyenv/bin/python tools/mv_png.py $S/gm/out/shot/s > out/shot/png.log 2>&1 &
LIMIT=7100 ./run.sh out/shot/s f=$1 to=$2 step=0.5 w=1920 look=2 rays=8 wait=3 lead=16 > out/shot/run.txt 2>&1; echo "end $?" >> out/shot/run.txt; touch out/shot/s.done; wait
