#!/bin/bash
# scripts and compute shaders of the second copy, without drawing anything
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; ./sync2.sh; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64
export XDG_DATA_HOME=$S/gm/xdg2 XDG_CONFIG_HOME=$S/gm/xdg2 XDG_CACHE_HOME=$S/gm/xdg2; mkdir -p $S/gm/xdg2; rm -f proj2/.godot/imported/*.glsl-*
timeout 280 $G --headless --path $S/gm/proj2 --import 2>&1 | grep -i "error\|warn\|at:" | head -${1:-40}
timeout 120 $G --headless --path $S/gm/proj2 -s res://game/film/tests/chk_look.gd 2>&1 | grep -v "^$\|^Godot" | head -${1:-40}
