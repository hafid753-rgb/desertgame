#!/bin/bash
# walk.sh OUT key=value ...   the walk without drawing (second copy of the project)
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; ./sync2.sh; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64; o=$1; shift
export XDG_DATA_HOME=$S/gm/xdg2 XDG_CONFIG_HOME=$S/gm/xdg2 XDG_CACHE_HOME=$S/gm/xdg2
timeout 120 $G --headless --path $S/gm/proj2 -s res://game/film/tests/walk_test.gd -- out=$o "$@" 2>&1 | grep -v "^$\|^Godot"
