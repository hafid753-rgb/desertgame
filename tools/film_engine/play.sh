#!/bin/bash
# play.sh DIR key=value ...: a whole self-played run in the second copy, into a new folder; the pictures are turned into png as they come
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; d=$1; shift
[ -e "$d" ] && { echo "$d is already there: take a new name"; exit 1; }
mkdir -p "$d"; $S/bpyenv/bin/python tools/mv_png.py $S/gm/$d/p > $d/png.log 2>&1 &
sleep 1; PROJ=proj2 XDG_=xdg2 SCENE=play LIMIT=${LIMIT:-7000} ./run.sh $d/p auto=$S/gm/$d/p "$@" > $d/run.txt 2>&1; echo "end $?" >> $d/run.txt; touch $d/p.done; wait
