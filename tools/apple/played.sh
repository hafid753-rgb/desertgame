#!/bin/bash
# played.sh GODOT   the game as somebody plays it on this Mac: which pictures come late, what was new just then, and how it looks (game/film/tests/played.gd)
G=$1; o=$PWD/played_out; mkdir -p "$o"
fresh() { find "$(getconf DARWIN_USER_CACHE_DIR)" -maxdepth 4 -name "com.apple.metal*" -prune -exec rm -rf {} + 2> /dev/null; }      # (as if the program had never run here)
play() {   # NAME SECONDS what is done
	echo "::group::$1"; t0=$(date +%s)
	"$G" --path . --rendering-driver metal --audio-driver Dummy --resolution 1280x800 res://game/film/tests/played.tscn -- skip=1 seed=3 "do=$3" > "$o/$1.txt" 2>&1 &
	p=$!; while kill -0 $p 2> /dev/null; do [ $(($(date +%s) - t0)) -gt "$2" ] && { echo "stopped after $2 s"; kill -9 $p; }; sleep 1; done
	echo "== $1: $(($(date +%s) - t0)) s in all"
	grep -a "PLAYED" "$o/$1.txt"
	echo "-- what went wrong, and how often"
	grep -a "SCRIPT ERROR\|SHADER ERROR\|error:\|ERROR\|WARNING" "$o/$1.txt" | grep -v "leaked\|still in use\|ObjectDB" | sort | uniq -c | sort -rn | head -30
	echo "::endgroup::"
	echo "::group::pictures of $1"; grep -a "^PICTURE" "$o/$1.txt"; echo "::endgroup::"
}
export GODOT_MTL_SHADER_LOAD_STRATEGY=lazy                                          # (as the finished app has it)
WAY="0:part,stands;1.5:save,1_stands;2:part,runs;2:key,W,down;5:save,2_runs;14:part,rides;14:tap,special;17:save,3_rides;22:hold,element;24:let,element;30:part,runs again;30:tap,special;34:key,W,up"
FIGHT="34:part,jinn;34:jinn,0.5,-4,1.0;34:jinn,-2,-5,1.2;36:save,4_jinn;36.2:tap,lock;36.6:tap,attack;37.6:tap,attack;38.6:save,5_cuts;39:tap,attack;40.5:tap,dodge;42:tap,attack;43:tap,attack;45:save,6_fight;48:end"
# (what the engine makes new while he plays must be nothing: then no picture comes late the first time he meets somebody)
fresh; play first_time 420 "$WAY;$FIGHT"
play second_time 300 "$WAY;$FIGHT"
play small_picture 300 "0:fine,3;$WAY;$FIGHT"
