#!/bin/bash
# freeze.sh NAME   the scratch game project as it is now, on its own (NAME/), so that a long drawing is not touched by what is written meanwhile. Run jimp.sh first.
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; N=$S/gm/$1; [ -e $N ] && { echo "$1 is there already"; exit 1; }
mkdir -p $N/game/film; cp -r gp/.godot gp/project.godot $N/; for f in addons icon.svg icon.svg.import; do cp -P gp/$f $N/; done
for f in gp/game/*; do b=$(basename $f); case $b in film|actors) ;; *) cp -P $f $N/game/;; esac; done; cp -r gp/game/actors $N/game/actors
(cd proj/game/film && tar cf - --exclude=./data .) | (cd $N/game/film && tar xf -); ln -s $S/gm/proj/game/film/data $N/game/film/data; du -sm $N
