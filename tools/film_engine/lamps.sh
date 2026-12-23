#!/bin/bash
# lamps.sh frame W dbg kind exposure lamp...   one engine picture a lamp, each beside the film's
cd ${FILM_WORK}/gm; f=$1; W=$2; d=$3; k=$4; e=$5; shift 5
for l in "$@"; do a=""; for q in sky moon fill fire; do [ $q = $l ] || a="$a $q=0"; done; LIMIT=200 ./run.sh out/L$l f=$f w=$W dbg=$d hair=0.02 $a | grep -v "built\|drawn"; echo "== $l"; ../bpyenv/bin/python tools/cmp.py out/L$l $f $k out/L${l}_$k.jpg $e $l 2>/dev/null; done
