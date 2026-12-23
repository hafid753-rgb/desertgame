#!/bin/bash
# final2.sh PREFIX WIDTH VIEW PROJECT "from to" ...   the whole self-played stretch in parts at once, out of a frozen project (freeze.sh) -> out/PREFIX{1,2,..}/a_0000.png ...
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; p=$1; w=$2; v=$3; pr=$4; shift 4
i=0; for span in "$@"; do i=$((i+1)); set -- $span; n=$p$i; mkdir -p out/$n; cp $v out/$n/lens.view
  (OOM=300 FROZEN=$S/gm/$pr LIMIT=${LIMIT:-40000} setsid nohup ./jbot.sh $n w=$w from=$1 to=$2 edge=${EDGE:-4} moments=81 smear=2 view=$S/gm/out/$n/lens.view rest=5.6 > /tmp/film_sz/$n.txt 2>&1 &)
  (setsid nohup $S/bpyenv/bin/python tools/raws.py out/$n > /tmp/film_sz/$n.raws.txt 2>&1 &); sleep ${GAP:-20}; done
