#!/bin/bash
# jplay.sh NAME key=value ...   the playable scene inside the scratch game project, played by itself -> out/NAME/a_0000.raw ...
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; n=$1; shift; mkdir -p out/$n; export FILM_RAW=daraa_colour.tex REPO=${FROZEN:-$S/gm/gp} FPS=${FPS:-24}
(echo ${OOM:-1000} > /proc/self/oom_score_adj; exec ./game.sh play out/$n/a skip=1 face=0 fps=$FPS every=${EVERY:-1} "$@")
