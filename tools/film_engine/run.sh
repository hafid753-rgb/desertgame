#!/bin/bash
# run.sh OUT key=value ...   renders one frame in the engine (software Vulkan); log in OUT.log
S=${FILM_WORK:?folder that holds tz, gm, bpyenv and godot}; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64; o=$(realpath -m $1); shift
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json XDG_DATA_HOME=$S/gm/xdg XDG_CONFIG_HOME=$S/gm/xdg XDG_CACHE_HOME=$S/gm/xdg; mkdir -p $S/gm/xdg
timeout ${LIMIT:-280} xvfb-run -a -s "-screen 0 640x360x24" $G --path $S/gm/proj --audio-driver Dummy res://game/film/${SCENE:-match}.tscn -- out=$o "$@" > $o.log 2>&1; r=$?
grep -v "^$\|^Godot Engine\|^Vulkan\|^OpenGL\|leaked\|at: \|GDScript backtrace\|^ *\[[0-9]\]" $o.log | head -${LINES_:-30}; [ $r = 0 ] || echo "exit $r"
