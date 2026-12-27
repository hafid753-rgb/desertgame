#!/bin/bash
# made.sh GODOT OUT   makes the programs the game draws with ready for Apple's graphics cards, for the finished Mac app: puts the app together, plays it with an empty store, lets
# Apple's compiler go through the texts the engine has kept there (bake.py) and puts the app together once more, now with OUT/made in it. Then says how long the first start took
# before and takes now. Needs a Mac with Xcode, and python's zstandard
set -e
G=$1; mkdir -p "$2"; O=$(cd "$2" && pwd); R=$(cd "$(dirname "$0")/../.." && pwd); cd "$R"
U="$HOME/Library/Application Support/Hafid North"                                                                  # (the app's own folder, see tools/app/project.godot)
fresh() { rm -rf "$U"; find "$(getconf DARWIN_USER_CACHE_DIR)" -maxdepth 4 -name "com.apple.metal*" -prune -exec rm -rf {} + 2> /dev/null || true; }      # (as if the app had never run here)
starts() {   # NAME APP SECONDS arguments ...   starts the finished app and says how it went
	n=$1; a=$2; most=$3; shift 3; echo "::group::$n"; t0=$(date +%s); b=$(ls "$a"/Contents/MacOS/* | head -1)
	env $(plutil -convert json -o - "$a/Contents/Info.plist" | python3 -c "import json,sys; print(' '.join(k+'='+v for k,v in json.load(sys.stdin)['LSEnvironment'].items()))") \
		"$b" --audio-driver Dummy --resolution 1280x800 --windowed --verbose "$@" > "$O/$n.txt" 2>&1 &
	p=$!; while kill -0 $p 2> /dev/null; do [ $(($(date +%s) - t0)) -gt "$most" ] && { echo "stopped after $most s"; kill -9 $p; }; sleep 1; done; wait $p || true
	echo "== $n: $(($(date +%s) - t0)) s in all"; grep -a "STAGE\|TRIED\|Using Device" "$O/$n.txt" || true
	echo "-- not ready made: $(grep -ac 'Shader cache miss' "$O/$n.txt")"; grep -a "Shader cache miss" "$O/$n.txt" | sed 's/.*miss for //; s#/.*##' | sort | uniq -c | sort -rn | head -40 || true
	echo "-- what went wrong, and how often"; grep -a "SCRIPT ERROR\|SHADER ERROR\|error:\|ERROR" "$O/$n.txt" | grep -v "leaked\|still in use\|ObjectDB" | sort | uniq -c | sort -rn | head -20 || true
	echo "::endgroup::"
}
app() { bash tools/app/app.sh mac "$G" "$O/$1"; (cd "$O/$1" && unzip -q Hafid-North-Mac.zip -d app); ls -d "$O/$1"/app/*.app | head -1 > "$O/$1/path"; }
TRY="stages=1 try=1"                                                                                              # (he gets up by himself, goes through all that can be done, and the app ends: game/film/film_play.gd)
echo "::group::the app"; app plain; echo "::endgroup::"; A=$(cat "$O/plain/path")
mkdir -p "$O/texts/film" "$O/made"; fresh
FILM_MAKE="$O/texts/film" starts texts "$A" 900 -- $TRY
cp -r "$U/shader_cache" "$O/texts/engine"
fresh; starts before_first "$A" 600 -- $TRY; starts before_second "$A" 300 -- $TRY
for w in engine film; do python3 tools/apple/bake.py "$O/texts/$w" "$O/made/$w"; done
find game/film \( -name "*.glsl" -o -name "*.glslinc" \) | LC_ALL=C sort | xargs shasum -a 256 > "$O/made/texts.sha256"                       # (what they were made from: tools/app/addon/plugin.gd)
echo "::group::the app with them"; MADE="$O/made" app ready; echo "::endgroup::"; grep -ha "^made: .*programs\|goes without" "$O/ready/export.log" || true; A=$(cat "$O/ready/path")
fresh; starts now_first "$A" 600 -- $TRY; starts now_second "$A" 300 -- $TRY
du -sh "$O/made" "$O"/*/Hafid-North-Mac.zip
