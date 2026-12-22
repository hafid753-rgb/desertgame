#!/bin/bash
S=${FILM_WORK:?folder that holds tz, gm, bpyenv and godot}; rm -f $S/gm/proj/.godot/imported/*.glsl-*; export XDG_DATA_HOME=$S/gm/xdg XDG_CONFIG_HOME=$S/gm/xdg XDG_CACHE_HOME=$S/gm/xdg; timeout 200 $S/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path $S/gm/proj --import 2>&1 | grep -i "error\|warn" | head -${1:-12}
