#!/bin/bash
# mac2_play.sh BUILD OUT all|fight   the exported program's own data (the .pck inside the zip), played in a window here with real key presses.
# all: the whole beginning (his face, skipped with Space; he sits, stands up, runs, rides, jumps, again, Esc twice); fight: he stands on level sand and waits for the jinn, strikes, rolls
S=${FILM_WORK:?the folder that holds tz and gm}; B=$(realpath $1); O=$2; W=${3:-all}; mkdir -p $O; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64
[ -e $B/app ] || { mkdir $B/app; python3 -I -c "import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" $B/out/Hafid-Night-Dune-Mac.zip $B/app; }
# (the jinn think with the LimboAI add-on: its Linux library has to lie where the program looks for it, under the folder it is started from)
mkdir -p $B/run/addons/limboai/bin $O; O=$(realpath $O); ln -sf /home/user/desertgame/addons/limboai/bin/liblimboai.linux.editor.x86_64.so $B/run/addons/limboai/bin/; cd $B/run
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json XDG_DATA_HOME=$S/gm/xdg3 XDG_CONFIG_HOME=$S/gm/xdg3 XDG_CACHE_HOME=$S/gm/xdg3 DISPLAY=:${N:-91}; mkdir -p $XDG_DATA_HOME
Xvfb $DISPLAY -screen 0 ${SCREEN:-960x540}x24 > /dev/null 2>&1 & X=$!; sleep 2
[ $W = fight ] && ARGS="skip=1 home=62,-222 seed=3 $ARGS"
$G --main-pack "$(ls $B/app/*.app/Contents/Resources/*.pck)" --audio-driver Dummy ${ARGS:+-- $ARGS} > $O/log.txt 2>&1 & P=$!
t0=$(date +%s); T() { echo $(( $(date +%s) - t0 )); }
shot() { import -window root $O/$1.png 2>/dev/null; echo "$(T) s: $1  brightness $(convert $O/$1.png -colorspace Gray -format '%[fx:mean*255]' info: 2>/dev/null)"; }
on() { kill -0 $P 2>/dev/null; }
bright() { convert $O/$1.png -colorspace Gray -format '%[fx:int(mean*2550)]' info:; }
sleep 25; shot 00_start; xdotool key F3; sleep 5; xdotool key 3; echo "$(T) s: quickest picture"
for i in $(seq 1 60); do on || break; sleep 15; shot 01_wait; b=$(bright 01_wait); [ "${b:-0}" -gt ${LIT:-80} ] && break; done
if [ $W = all ]; then
	for i in 1 2 3; do sleep ${E:-40}; shot 02_face_$i; done; xdotool key space; echo "$(T) s: Space (on to the dune)"
	for i in 1 2 3 4; do sleep ${E:-40}; shot 03_sits_$i; done; xdotool key space; echo "$(T) s: Space (stand up)"
	for i in $(seq 1 ${RISE:-10}); do sleep 60; shot 04_rise_$i; on || break; done
	xdotool keydown w; echo "$(T) s: W held"; for i in 1 2 3; do sleep ${E:-40}; shot 05_run_$i; done
	xdotool key l; echo "$(T) s: L (ride)"; for i in 1 2 3 4 5; do sleep ${E:-40}; shot 06_ride_$i; done
	xdotool key space; echo "$(T) s: Space (jump)"; for i in 1 2; do sleep 20; shot 07_jump_$i; done
	xdotool key l; sleep ${E:-40}; shot 08_off; xdotool keyup w; sleep ${E:-40}; shot 09_stops
	xdotool key BackSpace; echo "$(T) s: Backspace (again)"; for i in 1 2; do sleep ${E:-40}; shot 10_again_$i; done
else
	for i in $(seq 1 ${WAIT:-10}); do sleep 40; shot 11_stands_$i; on || break; done
	for i in $(seq 1 ${BLOWS:-6}); do xdotool key Tab; sleep 1; for k in 1 2 3; do xdotool keydown j; sleep 1.5; xdotool keyup j; sleep 6; done; shot 12_blow_$i; xdotool keydown k; sleep 1; xdotool keyup k; sleep 12; shot 13_roll_$i; on || break; done
fi
xdotool key Escape; sleep 8; xdotool key Escape; sleep 15; on && { xdotool key Escape; sleep 20; }
on && { echo "still running after Esc"; kill $P; } || echo "left by Esc"
wait $P; echo "program ended with $?"; kill $X; grep -c "ERROR" $O/log.txt; grep "ERROR" $O/log.txt | sort | uniq -c | sort -rn | head -8
