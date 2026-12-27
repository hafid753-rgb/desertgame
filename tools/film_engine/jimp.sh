#!/bin/bash
# the scratch game project (gp) learns about changed scripts and shaders of the film
S=${FILM_WORK:?the folder that holds tz and gm}; P=$S/gm/gp; rm -f "${P:?}"/.godot/imported/*.glsl-*; export XDG_DATA_HOME=$S/gm/xdg4 XDG_CONFIG_HOME=$S/gm/xdg4 XDG_CACHE_HOME=$S/gm/xdg4
timeout 300 $S/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path $P --import 2>&1 | grep -i "error\|warn" | grep -v "leaked\|ObjectDB\|resources still" | head -${1:-14}
