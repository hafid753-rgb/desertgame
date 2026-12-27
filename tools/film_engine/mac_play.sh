#!/bin/bash
# mac_play.sh BUILD OUT   the exported program's own data (the .pck inside the zip), played in a window here with real key presses and mouse moves
S=${FILM_WORK:?the folder that holds tz and gm}; B=$1; O=$2; mkdir -p $O; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64
[ -e $B/app ] || { mkdir $B/app; python3 -I -c "import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" $B/out/Hafid-Night-Dune-Mac.zip $B/app; }
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json XDG_DATA_HOME=$S/gm/xdg3 XDG_CONFIG_HOME=$S/gm/xdg3 XDG_CACHE_HOME=$S/gm/xdg3 DISPLAY=:${N:-77}; mkdir -p $XDG_DATA_HOME
Xvfb $DISPLAY -screen 0 1280x720x24 > /dev/null 2>&1 & X=$!; sleep 2
$G --main-pack "$(ls $B/app/*.app/Contents/Resources/*.pck)" --audio-driver Dummy ${ARGS:+-- $ARGS} > $O/log.txt 2>&1 & P=$!
t0=$(date +%s); shot() { import -window root $O/$1.png 2>/dev/null; echo "$(( $(date +%s) - t0 )) s: $1  brightness $(convert $O/$1.png -colorspace Gray -format '%[fx:mean*255]' info: 2>/dev/null)"; }
sleep 20; shot 00_start; xdotool key F3; n=0; KEYED=""
while kill -0 $P 2>/dev/null; do sleep 15; n=$((n+1)); [ -n "$FIRST" ] && [ $n -ge 9 ] && [ -z "$KEYED" ] && { xdotool key $FIRST; KEYED=1; echo "pressed $FIRST"; }; shot 01_wait; b=$(convert $O/01_wait.png -colorspace Gray -format '%[fx:int(mean*2550)]' info:); [ "${b:-0}" -gt ${LIT:-120} ] && break; [ $n -gt 80 ] && break; done
sleep 100; shot 02_sits; xdotool key space; echo "SPACE at $(( $(date +%s) - t0 )) s"
[ "$RISE" = 0 ] || for i in $(seq 1 ${RISE:-9}); do sleep 60; shot 03_rise_$i; kill -0 $P 2>/dev/null || break; done
xdotool keydown w; echo "W held"; for i in $(seq 1 ${WALK:-4}); do sleep 60; shot 04_walk_$i; done; for i in 1 2 3 4 5 6; do xdotool mousemove_relative -- 60 0; sleep 1; done; sleep ${AFTER:-20}; shot 05_mouse; for i in 1 2 3 4 5 6 7 8 9; do xdotool click 4; sleep 1; done; sleep 60; shot 05_nearer; xdotool keyup w; sleep 40; shot 06_stops; xdotool key r; sleep 60; shot 07_again; [ -n "$MORE" ] && { sleep 60; shot 08_sits; xdotool key space; for i in 1 2 3; do sleep 45; shot 09_rise_$i; done; }; xdotool key Escape; sleep 5; xdotool key Escape; sleep 10
kill -0 $P 2>/dev/null && { echo "still running after Esc twice"; sleep 30; kill -0 $P 2>/dev/null && kill $P; } || echo "left by Esc"
wait $P; echo "program ended with $?"; kill $X
