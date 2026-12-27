#!/bin/bash
# mac3_play.sh BUILD OUT all|menu|fight   the exported program's own data (the .pck inside the zip), played in a window here with real key presses.
# all: the whole beginning (face, seat, stand up, run, ride, jump, read the sky); menu: he stands; the menu and all its pages; fight: a jinn comes up, he strikes, rolls
S=${FILM_WORK}; B=$(realpath $1); O=$2; W=${3:-all}; mkdir -p $O; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64
[ -e $B/app ] || { mkdir $B/app; python3 -I -c "import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" $B/out/Hafid-North-Night-Mac.zip $B/app; }
# (the jinn think with the LimboAI add-on: its Linux library has to lie where the program looks for it, under the folder it is started from)
mkdir -p $B/run/addons/limboai/bin $O; O=$(realpath $O); ln -sf /home/user/desertgame/addons/limboai/bin/liblimboai.linux.editor.x86_64.so $B/run/addons/limboai/bin/; cd $B/run
x=$S/gm/xdg_app$W; mkdir -p $x; export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json XDG_DATA_HOME=$x XDG_CONFIG_HOME=$x XDG_CACHE_HOME=$x DISPLAY=:${N:-91}
Xvfb $DISPLAY -screen 0 ${SCREEN:-960x540}x24 > /dev/null 2>&1 & X=$!; sleep 2
[ $W = menu ] && ARGS="skip=1 seed=3 $ARGS"; [ $W = fight ] && ARGS="skip=1 seed=3 $ARGS"
$G --main-pack "$(ls $B/app/*.app/Contents/Resources/*.pck)" --audio-driver Dummy ${ARGS:+-- $ARGS} > $O/log.txt 2>&1 & P=$!; echo 700 > /proc/$P/oom_score_adj
t0=$(date +%s); T() { echo $(( $(date +%s) - t0 )); }
shot() { import -window root $O/$1.png 2>/dev/null; echo "$(T) s: $1  brightness $(convert $O/$1.png -colorspace Gray -format '%[fx:mean*255]' info: 2>/dev/null)"; }
on() { kill -0 $P 2>/dev/null; }
bright() { convert $O/$1.png -colorspace Gray -format '%[fx:int(mean*2550)]' info:; }
key() { xdotool keydown $1; sleep ${2:-1.2}; xdotool keyup $1; echo "$(T) s: key $1"; }
sleep 25; shot 00_start; key F3; sleep 4; key 3; echo "$(T) s: quickest picture"
for i in $(seq 1 60); do on || break; sleep 10; shot 01_wait; b=$(bright 01_wait); [ "${b:-0}" -gt ${LIT:-80} ] && break; done
if [ $W = all ]; then
	for i in 1 2; do sleep ${E:-30}; shot 02_face_$i; done; key space; echo "(on to the dune)"
	for i in 1 2 3; do sleep ${E:-30}; shot 03_sits_$i; done; key space; echo "(stand up)"
	for i in $(seq 1 ${RISE:-10}); do sleep ${E2:-45}; shot 04_rise_$i; on || break; done
	xdotool keydown w; echo "$(T) s: W held"; for i in 1 2 3; do sleep ${E:-30}; shot 05_run_$i; done
	key l; for i in 1 2 3 4; do sleep ${E:-30}; shot 06_ride_$i; done; key e; sleep ${E:-30}; shot 06_boost
	key space; for i in 1 2; do sleep 20; shot 07_jump_$i; done
	key l; sleep ${E:-30}; shot 08_off; xdotool keyup w; sleep ${E:-30}; shot 09_stops; key f; for i in 1 2 3 4; do sleep 25; shot 10_sky_$i; done
elif [ $W = menu ]; then
	sleep 20; shot 11_stands; key Escape; sleep 10; shot 12_menu; for i in 1 2 3 4 5 6; do key Down 0.6; sleep 4; shot 13_down_$i; done; key Up 0.6; key Escape; sleep 10; shot 14_back
else
	for i in $(seq 1 ${WAIT:-6}); do sleep 30; shot 11_stands_$i; on || break; done
	for i in $(seq 1 ${BLOWS:-6}); do key Tab 1; for k in 1 2 3; do key j 1.5; sleep 5; done; shot 12_blow_$i; key k 1; sleep 10; shot 13_roll_$i; done
fi
key Escape; sleep 10; shot 20_menu; key Up 0.8; sleep 3; shot 21_leave; key Return 0.8; sleep 20
on && { echo "still running"; kill $P; } || echo "left by the menu"
wait $P; echo "program ended with $?"; kill $X; grep -c "ERROR" $O/log.txt; grep "ERROR" $O/log.txt | sort | uniq -c | sort -rn | head -8
