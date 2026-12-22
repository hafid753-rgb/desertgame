#!/bin/bash
# every shader for real: effects, and the drawn things in one tiny picture
S=${FILM_WORK:?folder that holds tz, gm, bpyenv and godot}; cd $S/gm; ./imp.sh 30
timeout 120 env XDG_DATA_HOME=$S/gm/xdg XDG_CONFIG_HOME=$S/gm/xdg XDG_CACHE_HOME=$S/gm/xdg $S/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path $S/gm/proj -s res://game/film/chk_look.gd 2>&1 | grep -v "^$\|^Godot" | head -20
LIMIT=200 ./run.sh out/live/chk f=440 w=320 look=2 rays=2 wait=1 lead=1 still=1 | grep -v "built\|light"; ! grep -q "ERROR" out/live/chk.log && echo "all shaders fine"
