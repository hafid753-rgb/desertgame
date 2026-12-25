#!/bin/bash
# game.sh SCENE OUT key=value ...   a scene of game/film (play, tests/mirror) inside the real game's project (desertgame), software Vulkan, played by itself
# FPS=48 makes the engine's own clock go by the picture (needed for the game's player)
S=${FILM_WORK:?the folder that holds tz and gm}; R=${REPO:-/home/user/desertgame}; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64; sc=$1; o=$(realpath -m $2); shift 2
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json XDG_DATA_HOME=$S/gm/xdg4 XDG_CONFIG_HOME=$S/gm/xdg4 XDG_CACHE_HOME=$S/gm/xdg4; mkdir -p $XDG_DATA_HOME $(dirname $o)
timeout ${LIMIT:-560} xvfb-run -a -s "-screen 0 640x360x24" $G --path $R --audio-driver Dummy --fixed-fps ${FPS:-48} ${MORE_:-} res://game/film/$sc.tscn -- out=$o auto=$o "$@" > $o.log 2>&1; r=$?
grep -v "^$\|^Godot Engine\|^Vulkan\|^OpenGL\|leaked\|at: \|GDScript backtrace\|^ *\[[0-9]*\]" $o.log | head -${LINES_:-30}; [ $r = 0 ] || echo "exit $r"
