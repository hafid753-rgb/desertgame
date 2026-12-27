#!/bin/bash
# all.sh frame [W]   the live engine picture with every light, before the finish, against the film's real frame
cd ${FILM_WORK}/gm; f=$1; W=${2:-960}; LIMIT=560 ./run.sh out/live/a$f f=$f w=$W look=0 rays=${RAYS:-32} wait=${WAIT:-4} | grep -v "built\|light"; ../bpyenv/bin/python tools/cmpall.py out/live/a$f $f ${EX:-6} out/live/a$f.jpg 2>/dev/null
