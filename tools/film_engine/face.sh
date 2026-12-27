#!/bin/bash
# the close-up alone in the second copy of the project: face.sh NAME frame ... [-- key=value ...]   -> out/NAME/a_0072.raw and /tmp/film_sz/NAME.jpg
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; echo 1000 > /proc/self/oom_score_adj; n=$1; shift; F=(); while [ $# -gt 0 ] && [ "$1" != "--" ]; do F+=($1); shift; done; shift; mkdir -p out/$n; ./sync2.sh; [ -n "$NOIMP" ] || rm -f proj2/.godot/imported/face.glsl-*
export XDG_DATA_HOME=$S/gm/xdg2 XDG_CONFIG_HOME=$S/gm/xdg2 XDG_CACHE_HOME=$S/gm/xdg2; [ -n "$NOIMP" ] || timeout 280 $S/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path $S/gm/proj2 --import 2>&1 | grep -i "error" | head
PROJ=proj2 SCENE=face XDG_=xdg2 LIMIT=${LIMIT:-280} ./run.sh out/$n/a f=$(IFS=,; echo "${F[*]}") w=${W:-960} "$@" | grep -v "drawn\|built"
$S/bpyenv/bin/python tools/face_cmp.py out/$n/a /tmp/film_sz/$n.jpg ${F[*]} $CMP
