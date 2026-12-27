#!/bin/bash
# msl.sh [PROJECT]   every compute shader of the scene turned into Apple's Metal language, as the engine does it on a Mac (needs spirv-cross): says what fails, how many went through, and which pictures are read and written at once
S=${FILM_WORK:?the folder that holds tz and gm}; cd $S/gm; G=$S/godot/Godot_v4.7.2-stable_linux.x86_64; T=/tmp/film_msl; mkdir -p $T/spv $T/out
timeout 100 $G --headless --path $S/gm/${1:-gp} -s res://game/film/tests/dump_spv.gd -- $T/spv 2>&1 | grep "ERROR"
for f in $T/spv/*.spv; do n=$(basename $f .spv); spirv-cross $f --msl --msl-version 30100 --msl-argument-buffers --msl-argument-buffer-tier 1 --msl-force-active-argument-buffer-resources --output $T/out/$n.metal 2> $T/out/$n.err || echo "FAILED $n: $(head -2 $T/out/$n.err)"; done
ls $T/out/*.metal | wc -l; grep -h "access::read_write" $T/out/*.metal | sort | uniq -c
