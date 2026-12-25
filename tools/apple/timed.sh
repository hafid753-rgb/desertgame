#!/bin/bash
# timed.sh GODOT   what each part of a picture takes on this Mac: game/film/tests/timed.gd, in the scenes named below
G=$1; o=$PWD/timed_out; mkdir -p "$o"
run() {   # NAME SECONDS key=value ...   at most so many seconds
	n=$1; most=$2; shift 2; echo "::group::$n"; t0=$(date +%s)
	"$G" --path . --rendering-driver metal --audio-driver Dummy --disable-vsync --fixed-fps 60 --resolution 640x360 --verbose res://game/film/play.tscn -- auto="$o/$n" skip=1 north=1 fps=60 every=1000000 from=0 "$@" > "$o/$n.txt" 2>&1 &
	p=$!; top=0
	while kill -0 $p 2> /dev/null; do
		r=$(ps -o rss= -p $p | tr -d ' '); [ "${r:-0}" -gt $top ] && top=$r
		[ $(($(date +%s) - t0)) -gt "$most" ] && { echo "stopped after $most s"; kill -9 $p; }
		sleep 2
	done
	echo "== $n: $(($(date +%s) - t0)) s in all, at most $((top / 1024)) MB resident"
	grep -a "TIMED\|Using Device" "$o/$n.txt"
	echo "-- what went wrong, and how often"
	grep -a "SCRIPT ERROR\|SHADER ERROR\|error:\|ERROR" "$o/$n.txt" | grep -v "leaked\|still in use\|ObjectDB" | sort | uniq -c | sort -rn | head -40
	echo "::endgroup::"
}
swift tools/apple/card.swift || true
AT="to=900 place=23,319 fires=60,60"; GOES="plan=0:0,0,0;0.3:0,1,0;900:0,0,0"
run plain 1000 w=1920 fine=4 $AT "$GOES" timed=4,40,4
run cloth_as_it_was 400 w=1920 fine=4 $AT "$GOES" cloth=groups timed=4,40,2,cloth+without
for n in plain; do echo "::group::end of $n"; tail -60 "$o/$n.txt"; echo "::endgroup::"; done
