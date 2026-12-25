#!/bin/bash
# the rest of the moving sword shot after its render was killed: shot_rest.sh first last (code as it was when the shot began, in proj3)
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; rm -f out/shot/s.done; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64
echo 600 > /proc/self/oom_score_adj; export XDG_DATA_HOME=$S/gm/xdg5 XDG_CONFIG_HOME=$S/gm/xdg5 XDG_CACHE_HOME=$S/gm/xdg5; mkdir -p $S/gm/xdg5
timeout 280 $G --headless --path $S/gm/proj3 --import > out/shot/import.txt 2>&1
$S/bpyenv/bin/python tools/mv_png.py $S/gm/out/shot/s >> out/shot/png.log 2>&1 &
at=$1; for try in 1 2 3 4 5 6; do
  XDG_=xdg5 PROJ=proj3 LIMIT=7100 ./run.sh out/shot/s f=$at to=$2 step=0.5 w=1920 look=2 rays=8 wait=3 lead=16 grain=1 >> out/shot/run2.txt 2>&1
  n=$(ls out/shot/ | grep -o "s_[0-9]*\.\(png\|raw\)" | grep -o "[0-9]*" | sort -n | tail -1); n=$((10#$n)); echo "try $try reached $n" >> out/shot/run2.txt; [ $n -ge $2 ] && break; at=$n; sleep 30
done
touch out/shot/s.done; wait
