#!/bin/bash
# the finished close-up in the second copy of the project: flook.sh NAME frame ... [-- key=value ...]   -> out/NAME/a_0072.raw and /tmp/film_sz/NAME.jpg (env W=960, NOIMP=1 when no shader changed, CMP="crop=...")
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; echo 1000 > /proc/self/oom_score_adj; n=$1; shift; F=(); while [ $# -gt 0 ] && [ "$1" != "--" ]; do F+=($1); shift; done; shift; mkdir -p out/$n; ./sync2.sh
export XDG_DATA_HOME=$S/gm/xdg2 XDG_CONFIG_HOME=$S/gm/xdg2 XDG_CACHE_HOME=$S/gm/xdg2; [ -n "$NOIMP" ] || { rm -f proj2/.godot/imported/*.glsl-*; timeout 280 $S/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path $S/gm/proj2 --import 2>&1 | grep -i "error" | head; }
rm -f out/$n/a_*.raw out/$n/a.raw; f=$(IFS=,; echo "${F[*]}"); for try in 1 2 3 4 5; do [ $(ls out/$n/a*.raw 2>/dev/null | wc -l) -ge ${#F[@]} ] && break; [ $try = 1 ] || { echo "(not enough memory, waiting to try again)"; sleep 25; }
PROJ=proj2 SCENE=match XDG_=xdg2 LIMIT=${LIMIT:-280} ./run.sh out/$n/a f=$f w=${W:-960} boy=${BOY:-0} terr=${TERR:-0} look=2 rays=4 wait=1 lead=${LEAD:-8} step=0.5 grain=${GRAIN:-0} "$@" | grep -v "drawn\|built\|  light\|Killed\|exit 137"; done
[ ${#F[@]} = 1 ] && [ -e out/$n/a.raw ] && mv out/$n/a.raw out/$n/a_$(printf %04d ${F[0]}).raw
$S/bpyenv/bin/python tools/face_look.py out/$n/a /tmp/film_sz/$n.jpg ${F[*]} w=${W:-960} $CMP
