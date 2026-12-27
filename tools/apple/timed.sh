#!/bin/bash
# timed.sh GODOT   what this Mac needs to start the scene and for each part of a picture: game/film/tests/pipes.gd and timed.gd
G=$1; o=$PWD/timed_out; mkdir -p "$o"
fresh() { find "$(getconf DARWIN_USER_CACHE_DIR)" -maxdepth 4 -name "com.apple.metal*" -prune -exec rm -rf {} + 2> /dev/null; }      # (as if the program had never run here: macOS keeps what its compiler made)
run() {   # NAME SECONDS arguments for godot ...   at most so many seconds
	n=$1; most=$2; shift 2; echo "::group::$n"; t0=$(date +%s)
	"$G" --path . --rendering-driver metal --audio-driver Dummy --disable-vsync --resolution 640x360 --verbose "$@" > "$o/$n.txt" 2>&1 &
	p=$!; top=0
	while kill -0 $p 2> /dev/null; do
		r=$(ps -o rss= -p $p | tr -d ' '); [ "${r:-0}" -gt $top ] && top=$r
		[ $(($(date +%s) - t0)) -gt "$most" ] && { echo "stopped after $most s"; kill -9 $p; }
		sleep 1
	done
	echo "== $n: $(($(date +%s) - t0)) s in all, at most $((top / 1024)) MB resident"
	grep -a "TIMED\|PIPE\|STAGE\|Using Device" "$o/$n.txt"
	echo "-- what went wrong, and how often"
	grep -a "SCRIPT ERROR\|SHADER ERROR\|error:\|ERROR" "$o/$n.txt" | grep -v "leaked\|still in use\|ObjectDB" | sort | uniq -c | sort -rn | head -40
	echo "::endgroup::"
}
swift tools/apple/card.swift || true
SCENE="--fixed-fps 60 res://game/film/play.tscn -- skip=1 north=1 fps=60 every=1000000 from=0 w=1920 fine=4 to=900 place=23,319 fires=60,60 stages=1"; GOES="plan=0:0,0,0;0.3:0,1,0;900:0,0,0"
# PARTS=all: also every compute shader by itself and what each part of a picture costs (20 minutes more)
if [ "$PARTS" = all ]; then
	fresh; run shaders_one_by_one 400 -s res://game/film/tests/pipes.gd
	fresh; run shaders_all_at_once 400 -s res://game/film/tests/pipes.gd -- all
fi
L=GODOT_MTL_SHADER_LOAD_STRATEGY                                                                   # lazy: only what is drawn is compiled, as on the iPhone; else every variant of every surface at once
fresh; export $L=lazy; run first_start_lazy 600 $SCENE auto="$o/a" "$GOES" timed=2,12,4,nothing,1
run second_start_lazy 300 $SCENE auto="$o/b" "$GOES" timed=2,12,4,nothing,1
unset $L; fresh; run first_start 600 $SCENE auto="$o/c" "$GOES" timed=2,12,4,nothing,1
if [ "$PARTS" = all ]; then run each_part 1300 $SCENE auto="$o/d" "$GOES" timed=4,12,4,,5; fi
for n in first_start_lazy first_start; do echo "::group::end of $n"; tail -40 "$o/$n.txt"; echo "::endgroup::"; done
