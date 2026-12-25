#!/bin/bash
# live.sh frame W dbg kind exposure lamp...   one live engine picture a lamp (evenly sampled, before the lens), each beside the film's
cd ${FILM_WORK}/gm; f=$1; W=$2; d=$3; k=$4; e=$5; shift 5
for l in "$@"; do a=""; for q in sky moon fill fire; do [ $q = $l ] || a="$a $q=0"; done; LIMIT=500 ./run.sh out/live/L$l f=$f w=$W dbg=$d look=${LOOK:-3} rays=${RAYS:-16} wait=${WAIT:-4} lead=${LEAD:-8} still=1 $a | grep -v "built\|drawn\|light"; echo "== $l"; ../bpyenv/bin/python tools/cmp.py out/live/L$l $f $k out/live/L${l}_$k.jpg $e $l 2>/dev/null | grep "${ONLY:-.}"; done
