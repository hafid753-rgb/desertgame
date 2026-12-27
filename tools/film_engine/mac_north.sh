#!/bin/bash
# mac3.sh: the whole journey in the film's light as a Mac program, always from an empty folder -> mac_build/<time>/out/Hafid-North-Night-Mac.zip
# (from the scratch copy gp/ of the game; data packs from pack3/)
S=${FILM_WORK}; cd $S/gm; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64; M=$S/gm/mac_build/$(date +%m%d_%H%M%S); P=${PACK:-pack3}
mkdir -p $M/game/film/data $M/game/art/boy $M/game/art/jinn $M/game/art/characters $M/game/art/third_party $M/addons/limboai/bin $M/out
cp mac3/project.godot mac3/export_presets.cfg mac3/icon.png $M/; touch $M/out/.gdignore
(cd proj/game/film && tar cf - --exclude=./data --exclude=./tests .) | (cd $M/game/film && tar xf -); cp $P/film_*.pack $M/game/film/data/
for d in actors audio autoload camera combat fx input render shaders world journey; do cp -rL gp/game/$d $M/game/; done
find $M/game/journey $M/game/world $M/game/render -name "*.tscn" -delete                                    # (the scene builds the journey's world itself)
cp -L gp/game/art/character_art.gd* $M/game/art/; for d in rig garment pixel painterly; do cp -rL gp/game/art/$d $M/game/art/; done
cp -L gp/game/art/boy/boy2.glb* gp/game/art/boy/takouba2.glb* gp/game/art/boy/face_paint.png* $M/game/art/boy/; cp -L gp/game/art/boy/*.png* $M/game/art/boy/ 2>/dev/null; cp -L gp/game/art/boy/moves.res $M/game/art/boy/; cp -L gp/game/art/jinn/moves.res $M/game/art/jinn/; cp -L gp/game/art/characters/jinn.glb* $M/game/art/characters/
for d in ual2 souls_like polygonal_mind flo_bit; do cp -rL gp/game/art/third_party/$d $M/game/art/third_party/; done
A=/home/user/desertgame/addons/limboai; cp -r $A/LICENSE.md $A/version.txt $A/icons $M/addons/limboai/; cp -r $A/bin/limboai.gdextension $A/bin/limboai.gdextension.uid $A/bin/liblimboai.linux.editor.x86_64.so $A/bin/liblimboai.macos.template_release.framework $A/bin/liblimboai.macos.editor.framework $M/addons/limboai/bin/
find $M -name "*.tscn" | head -20; du -sm $M
[ "$1" = copy ] && { echo $M; exit; }
unset FILM_RAW; export XDG_DATA_HOME=$HOME/.local/share
timeout 1500 $G --headless --path $M --import > $M/out/import.log 2>&1; echo "import $?"
timeout 1500 $G --headless --path $M --export-release macOS $M/out/Hafid-North-Night-Mac.zip > $M/out/export.log 2>&1; echo "export $?"
python3 -I -c "import sys,zipfile; z=zipfile.ZipFile(sys.argv[1],'a',zipfile.ZIP_DEFLATED); z.write(sys.argv[2],'READ ME FIRST.txt'); z.write(sys.argv[3],'CREDITS.txt'); z.close()" $M/out/Hafid-North-Night-Mac.zip "$S/gm/mac3/READ ME FIRST.txt" $S/gm/mac3/CREDITS.md
grep -i "error\|warn" $M/out/import.log $M/out/export.log | sort | uniq -c | sort -rn | head -20; ls -la $M/out; echo $M > mac_build/last
