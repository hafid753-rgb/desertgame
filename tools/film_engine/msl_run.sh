#!/bin/bash
# msl_run.sh DIR   every shader a run has handed to the driver (MESA_SPIRV_DUMP_PATH=DIR), drawn ones too, turned into Apple's Metal language as the engine does it on a Mac: what fails, and why
D=$1; T=/tmp/film_msl_run; rm -rf /tmp/film_msl_run; mkdir -p $T; n=0; bad=0
for f in $D/*.spirv; do b=$(basename $f .spirv); n=$((n+1)); spirv-cross $f --msl --msl-version 30100 --msl-argument-buffers --msl-argument-buffer-tier 1 --msl-force-active-argument-buffer-resources --output $T/$b.metal 2> $T/$b.err || { bad=$((bad+1)); echo "$(head -1 $T/$b.err | cut -c1-160)"; }; done | sort | uniq -c | sort -rn | head -20
ls $D/*.spirv | wc -l; ls $T/*.metal 2>/dev/null | wc -l; grep -l "^fragment\|\bfragment " $T/*.metal | wc -l; grep -l "\bvertex " $T/*.metal | wc -l; grep -l "\bkernel " $T/*.metal | wc -l
