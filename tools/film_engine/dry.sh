#!/bin/bash
# dry.sh NAME key=value ...   the self-played stretch without pictures: what happens when (about as fast as it would be played)
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; n=$1; shift
LIMIT=${LIMIT:-150} LINES_=0 ./jbot.sh $n dry=1 to=${TO:-45} w=320 "$@" > /dev/null 2>&1
grep "SCRIPT ERR\|^ERROR" out/$n/a.log | head -5
if [ -n "$ALL" ]; then grep "s: \|ERR" out/$n/a.log | cut -c1-190; else grep "s: " out/$n/a.log | grep -v "s: state\|picture" | cut -c1-170; fi
