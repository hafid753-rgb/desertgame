#!/bin/bash
# a second copy of the project (code only, the data is shared), so that checking does not touch what is rendering
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; mkdir -p proj2/game/film
rm -rf proj2/game/film/*.gd proj2/game/film/*.uid proj2/game/film/*.tscn proj2/game/film/tests; (cd proj && tar cf - --exclude=./.godot --exclude=./game/film/data .) | (cd proj2 && tar xf -)
[ -e proj2/game/film/data ] || ln -s $S/gm/proj/game/film/data proj2/game/film/data
