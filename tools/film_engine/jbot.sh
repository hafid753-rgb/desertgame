#!/bin/bash
# jbot.sh NAME key=value ...   the self-played stretch in the scratch game (dry=1: only what happens); stops at the first script error
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; n=$1; shift; mkdir -p out/$n; rm -f out/$n/a.log
./jplay.sh $n bot=1 seed=${SEED:-3} fires=${FIRES:-1.9,3.4} home=${HOME_AT:-146,-186.5} way="${WAY:-143.4,-190.5;140.6,-195.5;137.4,-200.5;134,-205.5;130.5,-210.5}" ride="${RIDE:-120,-213;109,-217;96,-215.5;82,-221;70,-221.5}" foes="${FOES:-56,-222,1.35,0.8;59.5,-227,1.0,0.2;60.5,-216.5,1.0,0.14}" "$@" > /dev/null 2>&1 & p=$!
while kill -0 $p 2>/dev/null; do sleep 1; if grep -q "SCRIPT ERROR\|SHADER ERROR\|did not compile" out/$n/a.log 2>/dev/null; then sleep 1; pkill -f "auto=$S/gm/out/$n/a " ; pkill -f "out/$n/a " ; break; fi; done
grep -v "^$\|leaked\|at: \|UID dupl\|Godot Engine\|Vulkan 1" out/$n/a.log | cut -c1-${CUT:-170} | head -${LINES_:-90}
