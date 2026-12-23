#!/bin/bash
# slip.sh NAME key=value ...   does the robe stay on him when the pictures come slowly? nothing is drawn, only the cloth is worked out
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; o=out/slip1/$1; shift
SCENE=play LIMIT=${LIMIT:-560} LINES_=80 ./run.sh $o auto=$S/gm/$o skip=1 w=320 from=9999 every=9999 seed=7 plan="0:0,1,0" "$@" | grep "watch\|clothes\|exit\|ERROR\|state"
