#!/bin/bash
# app.sh mac|iphone GODOT OUT [LIBRARY]   Hafid: North in the teaser's look as an app of its own, from this repository: puts its project together in OUT/project (always anew), and makes
# OUT/Hafid-North-Mac.zip or OUT/iphone/HafidNorth.xcodeproj of it. Needs the engine's export templates (macos.zip, ios.zip). LIBRARY: which of LimboAI's libraries the engine
# that runs here loads (default: by the system). MADE=FOLDER: with these programs in it, ready for
# Apple's graphics cards (tools/apple/made.sh); without them the first start on a Mac takes a minute or more
set -e
WHAT=$1; G=$2; O=$3; R=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$O"; O=$(cd "$O" && pwd); M=$O/project
[ -e "$M" ] && { echo "$M is there already"; exit 1; }
mkdir -p "$M"/game/art/{boy,jinn,characters,third_party} "$M/addons/limboai/bin"; cd "$R"
cp tools/app/{project.godot,export_presets.cfg,icon.png} "$M/"
tar cf - --exclude=./tests -C game/film . | (mkdir "$M/game/film" && tar xf - -C "$M/game/film")
for d in actors audio autoload camera combat fx input render shaders world journey; do cp -r "game/$d" "$M/game/"; done
find "$M/game/journey" "$M/game/world" "$M/game/render" -name "*.tscn" -delete                 # (the scene builds the journey's world itself)
cp game/art/character_art.gd* "$M/game/art/"; for d in rig garment pixel painterly; do cp -r "game/art/$d" "$M/game/art/"; done
cp game/art/boy/{boy2.glb,takouba2.glb,face_paint.png}* game/art/boy/moves.res "$M/game/art/boy/"; cp game/art/jinn/moves.res "$M/game/art/jinn/"; cp game/art/characters/jinn.glb* "$M/game/art/characters/"
for d in ual2 souls_like polygonal_mind flo_bit; do cp -r "game/art/third_party/$d" "$M/game/art/third_party/"; done
mkdir -p "$M/tools" && cp -r tools/import "$M/tools/"                                          # (takes the maps nobody looks at out of plants and rocks)
cp -r tools/app/addon "$M/addons/made"; [ -n "$MADE" ] && cp -r "$MADE" "$M/made" && touch "$M/made/.gdignore"      # (MADE: the folder of programs that tools/apple/made.sh has made ready for Apple's cards)
A=addons/limboai; cp -r $A/LICENSE.md $A/version.txt $A/icons "$M/$A/"; cp $A/bin/limboai.gdextension* "$M/$A/bin/"
here=${4:-$([ "$(uname)" = Darwin ] && echo macos.editor || echo linux.editor)}
for l in $here $([ "$WHAT" = mac ] && echo macos.template_release macos.editor || echo ios.template_release); do for f in $A/bin/liblimboai.$l*; do [ -e "$M/$f" ] || cp -r "$f" "$M/$A/bin/"; done; done
"$G" --headless --path "$M" --import > "$O/import.log" 2>&1 || true
if [ "$WHAT" = mac ]; then "$G" --headless --path "$M" --export-release macOS "$O/Hafid-North-Mac.zip" > "$O/export.log" 2>&1 || true
else mkdir -p "$O/iphone"; "$G" --headless --path "$M" --export-release iPhone "$O/iphone/HafidNorth.ipa" > "$O/export.log" 2>&1 || true
	python3 -I tools/app/slim.py "$O/iphone"; fi
grep -hi "error\|warn" "$O/import.log" "$O/export.log" | sort | uniq -c | sort -rn | head -20
ls -la "$O"
if [ "$WHAT" = mac ]; then [ -e "$O/Hafid-North-Mac.zip" ]; else ls -la "$O/iphone"; fi                        # (nothing there: then this has failed)
